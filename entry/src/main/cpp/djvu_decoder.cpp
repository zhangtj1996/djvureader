/**
 * DjVu 解码器 - HarmonyOS NAPI 实现
 *
 * 使用 DjVuLibre (ddjvu) 库进行 DjVu 文档解码
 *
 * 依赖:
 *   - entry/libs/arm64-v8a/libdjvu.so (运行时)
 *   - DjVuLibre headers (编译时)
 *
 * 线程模型:
 *   DjVuLibre 的 ddjvu context/document 具有线程亲和性，所有 ddjvu 调用必须
 *   在同一个线程执行。本模块使用一个常驻的专用工作线程承载全部 ddjvu 操作
 *   （open/close/getPageInfo/render/getPageCount），NAPI 接口以 Promise 异步
 *   返回，避免阻塞 UI 主线程。
 */

#include "include/djvu_decoder.h"
#include <cstring>
#include <cstdlib>
#include <cstdio>
#include <string>
#include <map>
#include <mutex>
#include <atomic>
#include <thread>
#include <condition_variable>
#include <deque>
#include <functional>
#include <vector>

// DjVuLibre ddjvu API
#include <libdjvu/ddjvuapi.h>
#include <libdjvu/miniexp.h>

#undef LOG_TAG
#define LOG_TAG "DjVuDecoder"

#define LOG_DEBUG(fmt, ...) \
    fprintf(stderr, "[DjVu-Native] " fmt "\n", ##__VA_ARGS__)

// 文档句柄映射（仅在工作线程中访问）
static std::map<int, DjVuDocumentHandle*> g_documents;
static std::atomic<int> g_nextHandleId { 1 };

// =====================================================================
// 专用工作线程
// =====================================================================

class DjVuWorker {
public:
    static DjVuWorker& Instance() {
        static DjVuWorker worker;
        return worker;
    }

    void Post(std::function<void()> task) {
        std::lock_guard<std::mutex> lock(mutex_);
        if (!started_) {
            started_ = true;
            thread_ = std::thread([this]() { Run(); });
        }
        queue_.push_back(std::move(task));
        cv_.notify_one();
    }

private:
    DjVuWorker() = default;
    ~DjVuWorker() = default;

    void Run() {
        for (;;) {
            std::function<void()> task;
            {
                std::unique_lock<std::mutex> lock(mutex_);
                cv_.wait(lock, [this]() { return !queue_.empty(); });
                task = std::move(queue_.front());
                queue_.pop_front();
            }
            task();
        }
    }

    std::thread thread_;
    std::mutex mutex_;
    std::condition_variable cv_;
    std::deque<std::function<void()>> queue_;
    bool started_ = false;
};

// =====================================================================
// NAPI 工具函数
// =====================================================================

static bool GetStringFromNapi(napi_env env, napi_value value,
                               char* buffer, size_t bufferSize) {
    size_t strLength = 0;
    napi_status status = napi_get_value_string_utf8(env, value, nullptr, 0, &strLength);
    if (status != napi_ok) return false;

    if (strLength >= bufferSize) return false;

    status = napi_get_value_string_utf8(env, value, buffer, bufferSize, &strLength);
    return (status == napi_ok);
}

// =====================================================================
// ddjvu 消息处理（始终在工作线程调用）
// =====================================================================

static void WaitForDocumentReady(ddjvu_context_t* ctx, ddjvu_document_t* doc) {
    if (!doc) return;

    while (!ddjvu_document_decoding_done(doc)) {
        const ddjvu_message_t* msg = ddjvu_message_wait(ctx);
        if (msg && msg->m_any.tag == DDJVU_ERROR) {
            LOG_DEBUG("ddjvu error: %s", msg->m_error.message);
            break;
        }
        if (msg) {
            ddjvu_message_pop(ctx);
        }
    }

    while (ddjvu_message_peek(ctx)) {
        ddjvu_message_pop(ctx);
    }
}

static void WaitForPageReady(ddjvu_context_t* ctx, ddjvu_page_t* page) {
    if (!page) return;

    while (!ddjvu_page_decoding_done(page)) {
        const ddjvu_message_t* msg = ddjvu_message_wait(ctx);
        if (msg && msg->m_any.tag == DDJVU_ERROR) {
            LOG_DEBUG("ddjvu page error: %s", msg->m_error.message);
            break;
        }
        if (msg) {
            ddjvu_message_pop(ctx);
        }
    }

    while (ddjvu_message_peek(ctx)) {
        ddjvu_message_pop(ctx);
    }
}

// =====================================================================
// 异步请求结构
// =====================================================================

enum class OpKind {
    Open,
    Close,
    GetPageInfo,
    Render,
    GetPageCount,
};

struct AsyncRequest {
    OpKind kind = OpKind::Open;
    napi_deferred deferred = nullptr;
    napi_threadsafe_function tsfn = nullptr;

    // 输入
    char path[1024] = {0};
    int handleId = 0;
    int pageIndex = 0;
    int renderWidth = 0;
    int renderHeight = 0;

    // 输出
    bool ok = false;
    std::string error;
    int outHandle = 0;
    int pageCount = 0;
    int width = 0;
    int height = 0;
    int dpi = 0;
    int pageNumber = 0;
    std::vector<unsigned char> buffer;
};

static void ResolveRequest(napi_env env, AsyncRequest* req, napi_value value) {
    (void)env;
    if (req->deferred) {
        napi_resolve_deferred(env, req->deferred, value);
    }
}

// =====================================================================
// 工作线程执行体
// =====================================================================

static DjVuDocumentHandle* FindHandle(int handleId) {
    auto it = g_documents.find(handleId);
    if (it != g_documents.end()) {
        return it->second;
    }
    return nullptr;
}

static void ExecuteOpen(AsyncRequest* req) {
    LOG_DEBUG("OpenDocument: %s", req->path);

    ddjvu_context_t* ctx = ddjvu_context_create("DjVuReader");
    if (!ctx) {
        LOG_DEBUG("OpenDocument: failed to create context");
        req->error = "Failed to create ddjvu context";
        return;
    }

    ddjvu_document_t* doc = ddjvu_document_create_by_filename_utf8(ctx, req->path, TRUE);
    if (!doc) {
        LOG_DEBUG("OpenDocument: failed to create document for %s", req->path);
        ddjvu_context_release(ctx);
        req->error = "Failed to create ddjvu document";
        return;
    }

    LOG_DEBUG("OpenDocument: document created, waiting for ready");
    WaitForDocumentReady(ctx, doc);
    LOG_DEBUG("OpenDocument: document ready");

    if (ddjvu_document_decoding_error(doc)) {
        LOG_DEBUG("OpenDocument: decoding error");
        ddjvu_document_release(doc);
        ddjvu_context_release(ctx);
        req->error = "Document decoding error";
        return;
    }

    int pageCount = ddjvu_document_get_pagenum(doc);
    LOG_DEBUG("OpenDocument: pageCount=%d", pageCount);
    if (pageCount <= 0) {
        pageCount = 1;
    }

    int width = 595, height = 842, dpi = 300;
    ddjvu_page_t* firstPage = ddjvu_page_create_by_pageno(doc, 0);
    if (firstPage) {
        WaitForPageReady(ctx, firstPage);
        width = ddjvu_page_get_width(firstPage);
        height = ddjvu_page_get_height(firstPage);
        dpi = ddjvu_page_get_resolution(firstPage);
        LOG_DEBUG("OpenDocument: first page %dx%d dpi=%d", width, height, dpi);
        ddjvu_page_release(firstPage);
    } else {
        LOG_DEBUG("OpenDocument: failed to create first page");
    }

    if (width <= 0) width = 595;
    if (height <= 0) height = 842;
    if (dpi <= 0) dpi = 300;

    int handleId = g_nextHandleId.fetch_add(1);
    DjVuDocumentHandle* handle = new DjVuDocumentHandle();
    handle->context = ctx;
    handle->document = doc;
    handle->pageCount = pageCount;
    handle->filePath = strdup(req->path);
    g_documents[handleId] = handle;

    req->outHandle = handleId;
    req->pageCount = pageCount;
    req->width = width;
    req->height = height;
    req->dpi = dpi;
    req->ok = true;

    LOG_DEBUG("OpenDocument: returning handleId=%d pages=%d size=%dx%d", handleId, pageCount, width, height);
}

static void ExecuteClose(AsyncRequest* req) {
    auto it = g_documents.find(req->handleId);
    if (it == g_documents.end()) {
        req->error = "Invalid document handle";
        return;
    }
    DjVuDocumentHandle* handle = it->second;
    g_documents.erase(it);

    if (handle->document) {
        ddjvu_document_release((ddjvu_document_t*)handle->document);
    }
    if (handle->context) {
        ddjvu_context_release((ddjvu_context_t*)handle->context);
    }
    if (handle->filePath) {
        free(handle->filePath);
    }
    delete handle;

    req->ok = true;
    LOG_DEBUG("Closed DjVu doc: handle=%d", req->handleId);
}

static void ExecuteGetPageInfo(AsyncRequest* req) {
    DjVuDocumentHandle* handle = FindHandle(req->handleId);
    if (!handle) {
        req->error = "Invalid document handle";
        return;
    }

    ddjvu_context_t* ctx = (ddjvu_context_t*)handle->context;
    ddjvu_document_t* doc = (ddjvu_document_t*)handle->document;

    ddjvu_page_t* page = ddjvu_page_create_by_pageno(doc, req->pageIndex);
    if (!page) {
        req->error = "Failed to create page";
        return;
    }

    WaitForPageReady(ctx, page);

    int width = ddjvu_page_get_width(page);
    int height = ddjvu_page_get_height(page);
    int dpi = ddjvu_page_get_resolution(page);

    ddjvu_page_release(page);

    if (width <= 0) width = 595;
    if (height <= 0) height = 842;
    if (dpi <= 0) dpi = 300;

    req->width = width;
    req->height = height;
    req->dpi = dpi;
    req->pageNumber = req->pageIndex + 1;
    req->ok = true;
}

static void ExecuteRender(AsyncRequest* req) {
    DjVuDocumentHandle* handle = FindHandle(req->handleId);
    if (!handle) {
        req->error = "Invalid document handle";
        return;
    }

    ddjvu_context_t* ctx = (ddjvu_context_t*)handle->context;
    ddjvu_document_t* doc = (ddjvu_document_t*)handle->document;

    LOG_DEBUG("RenderPage: handle=%d page=%d size=%dx%d",
              req->handleId, req->pageIndex, req->renderWidth, req->renderHeight);

    ddjvu_page_t* page = ddjvu_page_create_by_pageno(doc, req->pageIndex);
    if (!page) {
        LOG_DEBUG("RenderPage: failed to create page");
        req->error = "Failed to create page for rendering";
        return;
    }

    WaitForPageReady(ctx, page);

    int pageWidth = ddjvu_page_get_width(page);
    int pageHeight = ddjvu_page_get_height(page);
    LOG_DEBUG("RenderPage: page dimensions=%dx%d", pageWidth, pageHeight);

    if (pageWidth <= 0 || pageHeight <= 0) {
        LOG_DEBUG("RenderPage: invalid page dimensions %dx%d", pageWidth, pageHeight);
        ddjvu_page_release(page);
        req->error = "Invalid page dimensions";
        return;
    }

    int renderWidth = req->renderWidth;
    int renderHeight = req->renderHeight;
    if (renderWidth <= 0) renderWidth = pageWidth;
    if (renderHeight <= 0) renderHeight = pageHeight;

    double scaleX = (double)renderWidth / pageWidth;
    double scaleY = (double)renderHeight / pageHeight;
    double scale = (scaleX < scaleY) ? scaleX : scaleY;

    unsigned int scaledWidth = (unsigned int)(pageWidth * scale);
    unsigned int scaledHeight = (unsigned int)(pageHeight * scale);
    if (scaledWidth < 1) scaledWidth = 1;
    if (scaledHeight < 1) scaledHeight = 1;

    LOG_DEBUG("RenderPage: scaled to %dx%d scale=%.3f", scaledWidth, scaledHeight, scale);

    // BMP需要每行4字节对齐
    int rowSize = ((scaledWidth * 3 + 3) / 4) * 4;
    // RGB24缓冲区必须按对齐后的rowSize分配：ddjvu_page_render以rowSize为stride写入，
    // 若按scaledWidth*3分配会在宽度非4对齐时越界写入并导致图像错乱
    int rgbSize = rowSize * scaledHeight;
    int bmpSize = 54 + rowSize * scaledHeight;

    std::vector<unsigned char> bmp((size_t)bmpSize, 0);
    unsigned char* bmpBuffer = bmp.data();

    // 填充BMP头部
    bmpBuffer[0] = 'B'; bmpBuffer[1] = 'M';
    *((unsigned int*)&bmpBuffer[2]) = (unsigned int)bmpSize;
    *((unsigned int*)&bmpBuffer[6]) = 0;
    *((unsigned int*)&bmpBuffer[10]) = 54;

    // BITMAPINFOHEADER (40 bytes)
    *((unsigned int*)&bmpBuffer[14]) = 40;
    *((int*)&bmpBuffer[18]) = (int)scaledWidth;
    *((int*)&bmpBuffer[22]) = (int)scaledHeight;
    *((unsigned short*)&bmpBuffer[26]) = 1;
    *((unsigned short*)&bmpBuffer[28]) = 24;
    *((unsigned int*)&bmpBuffer[30]) = 0;
    *((unsigned int*)&bmpBuffer[34]) = (unsigned int)(rowSize * scaledHeight);
    *((int*)&bmpBuffer[38]) = 2835;
    *((int*)&bmpBuffer[42]) = 2835;
    *((unsigned int*)&bmpBuffer[46]) = 0;
    *((unsigned int*)&bmpBuffer[50]) = 0;

    std::vector<unsigned char> rgbPixels((size_t)rgbSize, 255);

    ddjvu_format_t* format = ddjvu_format_create(DDJVU_FORMAT_RGB24, 0, nullptr);
    if (format) {
        ddjvu_rect_t pageRect = {0, 0, scaledWidth, scaledHeight};
        ddjvu_rect_t renderRect = {0, 0, scaledWidth, scaledHeight};

        int result = ddjvu_page_render(page, DDJVU_RENDER_COLOR,
                                       &pageRect, &renderRect,
                                       format, rowSize, (char*)rgbPixels.data());
        if (result) {
            LOG_DEBUG("RenderPage: ddjvu_page_render succeeded");
        } else {
            LOG_DEBUG("RenderPage: ddjvu_page_render returned 0, using placeholder");
        }

        ddjvu_format_release(format);
    } else {
        LOG_DEBUG("RenderPage: ddjvu_format_create failed");
    }

    // 将RGB转换为BGR写入BMP像素区
    unsigned char* pixelData = bmpBuffer + 54;
    for (unsigned int y = 0; y < scaledHeight; y++) {
        for (unsigned int x = 0; x < scaledWidth; x++) {
            unsigned int idx = y * (unsigned int)rowSize + x * 3;
            pixelData[idx] = rgbPixels[idx + 2];
            pixelData[idx + 1] = rgbPixels[idx + 1];
            pixelData[idx + 2] = rgbPixels[idx];
        }
    }

    ddjvu_page_release(page);

    req->buffer = std::move(bmp);
    req->ok = true;
    LOG_DEBUG("RenderPage: returning BMP buffer size=%d", bmpSize);
}

static void ExecuteGetPageCount(AsyncRequest* req) {
    DjVuDocumentHandle* handle = FindHandle(req->handleId);
    if (!handle) {
        req->error = "Invalid document handle";
        return;
    }

    ddjvu_document_t* doc = (ddjvu_document_t*)handle->document;
    int pageCount = ddjvu_document_get_pagenum(doc);
    if (pageCount <= 0) pageCount = handle->pageCount;
    req->pageCount = pageCount;
    req->ok = true;
}

// =====================================================================
// NAPI 异步完成回调（JS 线程）
// =====================================================================

static napi_value CreatePageInfoObject(napi_env env, AsyncRequest* req) {
    napi_value result;
    napi_create_object(env, &result);

    napi_value wVal, hVal, dVal, pVal;
    napi_create_int32(env, req->width, &wVal);
    napi_set_named_property(env, result, "width", wVal);
    napi_create_int32(env, req->height, &hVal);
    napi_set_named_property(env, result, "height", hVal);
    napi_create_int32(env, req->dpi, &dVal);
    napi_set_named_property(env, result, "dpi", dVal);
    napi_create_int32(env, req->pageNumber, &pVal);
    napi_set_named_property(env, result, "pageNumber", pVal);

    return result;
}

static napi_value CreateOpenResultObject(napi_env env, AsyncRequest* req) {
    napi_value result;
    napi_create_object(env, &result);

    napi_value handleVal, pageCountVal, widthVal, heightVal, dpiVal;
    napi_create_int32(env, req->outHandle, &handleVal);
    napi_set_named_property(env, result, "handle", handleVal);
    napi_create_int32(env, req->pageCount, &pageCountVal);
    napi_set_named_property(env, result, "pageCount", pageCountVal);
    napi_create_int32(env, req->width, &widthVal);
    napi_set_named_property(env, result, "width", widthVal);
    napi_create_int32(env, req->height, &heightVal);
    napi_set_named_property(env, result, "height", heightVal);
    napi_create_int32(env, req->dpi, &dpiVal);
    napi_set_named_property(env, result, "dpi", dpiVal);

    return result;
}

static void CallJs(napi_env env, napi_value js_cb, void* context, void* data) {
    (void)js_cb;
    (void)context;

    AsyncRequest* req = (AsyncRequest*)data;
    if (!req) return;

    if (!env) {
        if (req->tsfn) {
            napi_release_threadsafe_function(req->tsfn, napi_tsfn_release);
        }
        delete req;
        return;
    }

    if (!req->ok) {
        napi_value msg;
        napi_value err;
        napi_create_string_utf8(env, req->error.empty() ? "DjVu operation failed" : req->error.c_str(),
                                NAPI_AUTO_LENGTH, &msg);
        napi_create_error(env, nullptr, msg, &err);
        napi_reject_deferred(env, req->deferred, err);
    } else {
        napi_value result = nullptr;
        switch (req->kind) {
            case OpKind::Open:
                result = CreateOpenResultObject(env, req);
                break;
            case OpKind::Close: {
                napi_get_undefined(env, &result);
                break;
            }
            case OpKind::GetPageInfo:
                result = CreatePageInfoObject(env, req);
                break;
            case OpKind::Render: {
                void* bufferData = nullptr;
                size_t size = req->buffer.size();
                if (napi_create_arraybuffer(env, size, &bufferData, &result) == napi_ok && bufferData) {
                    if (size > 0) {
                        memcpy(bufferData, req->buffer.data(), size);
                    }
                } else {
                    napi_get_undefined(env, &result);
                }
                break;
            }
            case OpKind::GetPageCount: {
                napi_create_int32(env, req->pageCount, &result);
                break;
            }
        }
        if (result == nullptr) {
            napi_get_undefined(env, &result);
        }
        napi_resolve_deferred(env, req->deferred, result);
    }

    if (req->tsfn) {
        napi_release_threadsafe_function(req->tsfn, napi_tsfn_release);
    }
    delete req;
}

static void CompleteAsync(AsyncRequest* req) {
    if (!req->tsfn) {
        delete req;
        return;
    }
    napi_status status = napi_call_threadsafe_function(req->tsfn, req, napi_tsfn_blocking);
    if (status != napi_ok) {
        LOG_DEBUG("CompleteAsync: napi_call_threadsafe_function failed: %d", (int)status);
        napi_release_threadsafe_function(req->tsfn, napi_tsfn_release);
        delete req;
    }
}

// =====================================================================
// NAPI 函数实现
// =====================================================================

static bool BeginAsync(napi_env env, AsyncRequest* req, napi_value* promiseOut) {
    napi_value promise;
    napi_deferred deferred;
    if (napi_create_promise(env, &deferred, &promise) != napi_ok) {
        return false;
    }

    napi_value resourceName;
    napi_create_string_utf8(env, "DjVuAsync", NAPI_AUTO_LENGTH, &resourceName);

    napi_threadsafe_function tsfn = nullptr;
    napi_status status = napi_create_threadsafe_function(
        env, nullptr, nullptr, resourceName, 0, 1, nullptr, nullptr, nullptr, CallJs, &tsfn);
    if (status != napi_ok || !tsfn) {
        LOG_DEBUG("BeginAsync: napi_create_threadsafe_function failed: %d", (int)status);
        napi_value msg;
        napi_value err;
        napi_create_string_utf8(env, "Failed to create async bridge", NAPI_AUTO_LENGTH, &msg);
        napi_create_error(env, nullptr, msg, &err);
        napi_reject_deferred(env, deferred, err);
        return false;
    }

    req->deferred = deferred;
    req->tsfn = tsfn;
    *promiseOut = promise;
    return true;
}

napi_value OpenDocument(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    if (argc < 1) {
        napi_throw_error(env, nullptr, "Missing file path argument");
        return nullptr;
    }

    AsyncRequest* req = new AsyncRequest();
    req->kind = OpKind::Open;
    if (!GetStringFromNapi(env, args[0], req->path, sizeof(req->path))) {
        delete req;
        napi_throw_error(env, nullptr, "File path too long or invalid");
        return nullptr;
    }

    napi_value promise = nullptr;
    if (!BeginAsync(env, req, &promise)) {
        delete req;
        return nullptr;
    }

    DjVuWorker::Instance().Post([req]() {
        ExecuteOpen(req);
        CompleteAsync(req);
    });

    return promise;
}

napi_value CloseDocument(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    if (argc < 1) {
        napi_throw_error(env, nullptr, "Missing handle argument");
        return nullptr;
    }

    int32_t handleId = 0;
    if (napi_get_value_int32(env, args[0], &handleId) != napi_ok) {
        napi_throw_error(env, nullptr, "Invalid handle argument");
        return nullptr;
    }

    AsyncRequest* req = new AsyncRequest();
    req->kind = OpKind::Close;
    req->handleId = handleId;

    napi_value promise = nullptr;
    if (!BeginAsync(env, req, &promise)) {
        delete req;
        return nullptr;
    }

    DjVuWorker::Instance().Post([req]() {
        ExecuteClose(req);
        CompleteAsync(req);
    });

    return promise;
}

napi_value GetPageInfo(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value args[2];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    if (argc < 2) {
        napi_throw_error(env, nullptr, "Missing arguments: handle, pageIndex");
        return nullptr;
    }

    int32_t handleId = 0, pageIndex = 0;
    if (napi_get_value_int32(env, args[0], &handleId) != napi_ok ||
        napi_get_value_int32(env, args[1], &pageIndex) != napi_ok) {
        napi_throw_error(env, nullptr, "Invalid arguments");
        return nullptr;
    }

    AsyncRequest* req = new AsyncRequest();
    req->kind = OpKind::GetPageInfo;
    req->handleId = handleId;
    req->pageIndex = pageIndex;

    napi_value promise = nullptr;
    if (!BeginAsync(env, req, &promise)) {
        delete req;
        return nullptr;
    }

    DjVuWorker::Instance().Post([req]() {
        ExecuteGetPageInfo(req);
        CompleteAsync(req);
    });

    return promise;
}

napi_value RenderPage(napi_env env, napi_callback_info info) {
    size_t argc = 4;
    napi_value args[4];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    if (argc < 4) {
        napi_throw_error(env, nullptr, "Missing arguments: handle, pageIndex, width, height");
        return nullptr;
    }

    int32_t handleId = 0, pageIndex = 0;
    int32_t renderWidth = 0, renderHeight = 0;

    if (napi_get_value_int32(env, args[0], &handleId) != napi_ok ||
        napi_get_value_int32(env, args[1], &pageIndex) != napi_ok ||
        napi_get_value_int32(env, args[2], &renderWidth) != napi_ok ||
        napi_get_value_int32(env, args[3], &renderHeight) != napi_ok) {
        napi_throw_error(env, nullptr, "Invalid arguments");
        return nullptr;
    }

    AsyncRequest* req = new AsyncRequest();
    req->kind = OpKind::Render;
    req->handleId = handleId;
    req->pageIndex = pageIndex;
    req->renderWidth = renderWidth;
    req->renderHeight = renderHeight;

    napi_value promise = nullptr;
    if (!BeginAsync(env, req, &promise)) {
        delete req;
        return nullptr;
    }

    DjVuWorker::Instance().Post([req]() {
        ExecuteRender(req);
        CompleteAsync(req);
    });

    return promise;
}

napi_value GetPageCount(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);

    if (argc < 1) {
        napi_throw_error(env, nullptr, "Missing handle argument");
        return nullptr;
    }

    int32_t handleId = 0;
    if (napi_get_value_int32(env, args[0], &handleId) != napi_ok) {
        napi_throw_error(env, nullptr, "Invalid handle argument");
        return nullptr;
    }

    AsyncRequest* req = new AsyncRequest();
    req->kind = OpKind::GetPageCount;
    req->handleId = handleId;

    napi_value promise = nullptr;
    if (!BeginAsync(env, req, &promise)) {
        delete req;
        return nullptr;
    }

    DjVuWorker::Instance().Post([req]() {
        ExecuteGetPageCount(req);
        CompleteAsync(req);
    });

    return promise;
}
