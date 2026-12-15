/**
 * DjVu 解码器 - HarmonyOS NAPI 实现
 * 
 * 使用 DjVuLibre (ddjvu) 库进行 DjVu 文档解码
 * 
 * 依赖: 
 *   - entry/libs/arm64-v8a/libdjvu.so (运行时)
 *   - DjVuLibre headers (编译时)
 */

#include "include/djvu_decoder.h"
#include <cstring>
#include <cstdlib>
#include <cstdio>
#include <string>
#include <map>
#include <mutex>
#include <atomic>

// DjVuLibre ddjvu API
#include <libdjvu/ddjvuapi.h>
#include <libdjvu/miniexp.h>

#undef LOG_TAG
#define LOG_TAG "DjVuDecoder"

#define LOG_DEBUG(fmt, ...) \
    fprintf(stderr, "[DjVu-Native] " fmt "\n", ##__VA_ARGS__)

// 文档句柄映射
static std::map<int, DjVuDocumentHandle*> g_documents;
static std::atomic<int> g_nextHandleId { 1 };
static std::mutex g_handleMutex;
static std::mutex g_renderMutex;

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

static napi_value CreateJsObject(napi_env env, 
                                 int handleId, int pageCount,
                                 int width, int height, int dpi) {
    napi_value result;
    napi_create_object(env, &result);
    
    napi_value handleVal, pageCountVal, widthVal, heightVal, dpiVal;
    napi_create_int32(env, handleId, &handleVal);
    napi_set_named_property(env, result, "handle", handleVal);
    
    napi_create_int32(env, pageCount, &pageCountVal);
    napi_set_named_property(env, result, "pageCount", pageCountVal);
    
    napi_create_int32(env, width, &widthVal);
    napi_set_named_property(env, result, "width", widthVal);
    
    napi_create_int32(env, height, &heightVal);
    napi_set_named_property(env, result, "height", heightVal);
    
    napi_create_int32(env, dpi, &dpiVal);
    napi_set_named_property(env, result, "dpi", dpiVal);
    
    return result;
}

// =====================================================================
// ddjvu 消息处理（简化版：同步等待）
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
// NAPI 函数实现
// =====================================================================

napi_value OpenDocument(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    
    if (argc < 1) {
        napi_throw_error(env, nullptr, "Missing file path argument");
        return nullptr;
    }
    
    char pathBuffer[1024];
    if (!GetStringFromNapi(env, args[0], pathBuffer, sizeof(pathBuffer))) {
        napi_throw_error(env, nullptr, "File path too long or invalid");
        return nullptr;
    }
    
    LOG_DEBUG("OpenDocument: %s", pathBuffer);
    
    // 创建 ddjvu context 和 document
    ddjvu_context_t* ctx = ddjvu_context_create("DjVuReader");
    if (!ctx) {
        LOG_DEBUG("OpenDocument: failed to create context");
        napi_throw_error(env, nullptr, "Failed to create ddjvu context");
        return nullptr;
    }
    LOG_DEBUG("OpenDocument: context created");
    
    // 使用 utf8 版本打开文件
    ddjvu_document_t* doc = ddjvu_document_create_by_filename_utf8(ctx, pathBuffer, TRUE);
    if (!doc) {
        LOG_DEBUG("OpenDocument: failed to create document for %s", pathBuffer);
        ddjvu_context_release(ctx);
        napi_throw_error(env, nullptr, "Failed to create ddjvu document");
        return nullptr;
    }
    LOG_DEBUG("OpenDocument: document created, waiting for ready");
    
    // 等待文档解析完成
    WaitForDocumentReady(ctx, doc);
    LOG_DEBUG("OpenDocument: document ready");
    
    if (ddjvu_document_decoding_error(doc)) {
        LOG_DEBUG("OpenDocument: decoding error");
        ddjvu_document_release(doc);
        ddjvu_context_release(ctx);
        napi_throw_error(env, nullptr, "Document decoding error");
        return nullptr;
    }
    
    int pageCount = ddjvu_document_get_pagenum(doc);
    LOG_DEBUG("OpenDocument: pageCount=%d", pageCount);
    if (pageCount <= 0) {
        pageCount = 1;
    }
    
    // 获取第一页的尺寸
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
    
    // 创建句柄
    int handleId = g_nextHandleId.fetch_add(1);
    DjVuDocumentHandle* handle = new DjVuDocumentHandle();
    handle->context = ctx;
    handle->document = doc;
    handle->pageCount = pageCount;
    handle->filePath = strdup(pathBuffer);
    
    {
        std::lock_guard<std::mutex> lock(g_handleMutex);
        g_documents[handleId] = handle;
    }
    
    LOG_DEBUG("OpenDocument: returning handleId=%d pages=%d size=%dx%d", handleId, pageCount, width, height);
    return CreateJsObject(env, handleId, pageCount, width, height, dpi);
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
    napi_get_value_int32(env, args[0], &handleId);
    
    DjVuDocumentHandle* handle = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_handleMutex);
        auto it = g_documents.find(handleId);
        if (it != g_documents.end()) {
            handle = it->second;
            g_documents.erase(it);
        }
    }
    
    if (handle) {
        {
            std::lock_guard<std::mutex> renderLock(g_renderMutex);
            if (handle->document) {
                ddjvu_document_release((ddjvu_document_t*)handle->document);
            }
            if (handle->context) {
                ddjvu_context_release((ddjvu_context_t*)handle->context);
            }
        }
        if (handle->filePath) {
            free(handle->filePath);
        }
        delete handle;
        LOG_DEBUG("Closed DjVu doc: handle=%d", handleId);
    }
    
    return nullptr;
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
    napi_get_value_int32(env, args[0], &handleId);
    napi_get_value_int32(env, args[1], &pageIndex);
    
    DjVuDocumentHandle* handle = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_handleMutex);
        auto it = g_documents.find(handleId);
        if (it != g_documents.end()) {
            handle = it->second;
        }
    }
    
    if (!handle) {
        napi_throw_error(env, nullptr, "Invalid document handle");
        return nullptr;
    }
    
    ddjvu_context_t* ctx = (ddjvu_context_t*)handle->context;
    ddjvu_document_t* doc = (ddjvu_document_t*)handle->document;
    
    int width = 0, height = 0, dpi = 0;
    {
        std::lock_guard<std::mutex> renderLock(g_renderMutex);
        ddjvu_page_t* page = ddjvu_page_create_by_pageno(doc, pageIndex);
        if (!page) {
            napi_throw_error(env, nullptr, "Failed to create page");
            return nullptr;
        }
        
        WaitForPageReady(ctx, page);
        
        width = ddjvu_page_get_width(page);
        height = ddjvu_page_get_height(page);
        dpi = ddjvu_page_get_resolution(page);
        
        ddjvu_page_release(page);
    }
    
    if (width <= 0) width = 595;
    if (height <= 0) height = 842;
    if (dpi <= 0) dpi = 300;
    
    napi_value result;
    napi_create_object(env, &result);
    
    napi_value wVal, hVal, dVal, pVal;
    napi_create_int32(env, width, &wVal);
    napi_set_named_property(env, result, "width", wVal);
    
    napi_create_int32(env, height, &hVal);
    napi_set_named_property(env, result, "height", hVal);
    
    napi_create_int32(env, dpi, &dVal);
    napi_set_named_property(env, result, "dpi", dVal);
    
    napi_create_int32(env, pageIndex + 1, &pVal);
    napi_set_named_property(env, result, "pageNumber", pVal);
    
    return result;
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
    
    napi_get_value_int32(env, args[0], &handleId);
    napi_get_value_int32(env, args[1], &pageIndex);
    napi_get_value_int32(env, args[2], &renderWidth);
    napi_get_value_int32(env, args[3], &renderHeight);
    
    LOG_DEBUG("RenderPage: handle=%d page=%d size=%dx%d", handleId, pageIndex, renderWidth, renderHeight);
    
    DjVuDocumentHandle* handle = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_handleMutex);
        auto it = g_documents.find(handleId);
        if (it != g_documents.end()) {
            handle = it->second;
        }
    }
    
    if (!handle) {
        LOG_DEBUG("RenderPage: invalid handle %d", handleId);
        napi_throw_error(env, nullptr, "Invalid document handle");
        return nullptr;
    }
    
    ddjvu_context_t* ctx = (ddjvu_context_t*)handle->context;
    ddjvu_document_t* doc = (ddjvu_document_t*)handle->document;
    
    napi_value arrayBuffer = nullptr;
    int bmpSize = 0;
    {
    std::lock_guard<std::mutex> renderLock(g_renderMutex);
    // 获取页面
    ddjvu_page_t* page = ddjvu_page_create_by_pageno(doc, pageIndex);
    if (!page) {
        LOG_DEBUG("RenderPage: failed to create page");
        napi_throw_error(env, nullptr, "Failed to create page for rendering");
        return nullptr;
    }
    
    WaitForPageReady(ctx, page);
    
    int pageWidth = ddjvu_page_get_width(page);
    int pageHeight = ddjvu_page_get_height(page);
    LOG_DEBUG("RenderPage: page dimensions=%dx%d", pageWidth, pageHeight);
    
    if (pageWidth <= 0 || pageHeight <= 0) {
        LOG_DEBUG("RenderPage: invalid page dimensions %dx%d", pageWidth, pageHeight);
        ddjvu_page_release(page);
        napi_throw_error(env, nullptr, "Invalid page dimensions");
        return nullptr;
    }
    
    // 如果没有指定渲染尺寸，使用页面原始尺寸
    if (renderWidth <= 0) renderWidth = pageWidth;
    if (renderHeight <= 0) renderHeight = pageHeight;
    
    // 计算缩放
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
    bmpSize = 54 + rowSize * scaledHeight;
    
    LOG_DEBUG("RenderPage: allocating %d bytes for BMP", bmpSize);
    
    void* bufferData = nullptr;
    napi_status allocStatus = napi_create_arraybuffer(env, bmpSize, &bufferData, &arrayBuffer);
    if (allocStatus != napi_ok || !bufferData) {
        LOG_DEBUG("RenderPage: napi_create_arraybuffer failed");
        ddjvu_page_release(page);
        napi_throw_error(env, nullptr, "Failed to allocate buffer");
        return nullptr;
    }
    
    unsigned char* bmpBuffer = (unsigned char*)bufferData;
    memset(bmpBuffer, 0, bmpSize);
    
    // 填充BMP头部
    // BITMAPFILEHEADER (14 bytes)
    bmpBuffer[0] = 'B'; bmpBuffer[1] = 'M';
    *((unsigned int*)&bmpBuffer[2]) = bmpSize;
    *((unsigned int*)&bmpBuffer[6]) = 0;
    *((unsigned int*)&bmpBuffer[10]) = 54;
    
    // BITMAPINFOHEADER (40 bytes) - 正高度bottom-up格式
    *((unsigned int*)&bmpBuffer[14]) = 40;
    *((int*)&bmpBuffer[18]) = scaledWidth;
    *((int*)&bmpBuffer[22]) = scaledHeight;
    *((unsigned short*)&bmpBuffer[26]) = 1;
    *((unsigned short*)&bmpBuffer[28]) = 24;
    *((unsigned int*)&bmpBuffer[30]) = 0;
    *((unsigned int*)&bmpBuffer[34]) = rowSize * scaledHeight;
    *((int*)&bmpBuffer[38]) = 2835;
    *((int*)&bmpBuffer[42]) = 2835;
    *((unsigned int*)&bmpBuffer[46]) = 0;
    *((unsigned int*)&bmpBuffer[50]) = 0;
    
    // 分配临时RGB缓冲区
    unsigned char* rgbPixels = new unsigned char[rgbSize];
    // 默认填充白色
    memset(rgbPixels, 255, rgbSize);
    
    // 创建像素格式
    ddjvu_format_t* format = ddjvu_format_create(DDJVU_FORMAT_RGB24, 0, nullptr);
    if (format) {
        // 设置渲染区域
        // ddjvu_page_render 先把整页缩放到 pagerect 尺寸，再拷贝 renderrect 指定的区域。
        // pagerect 必须等于目标缩放尺寸，否则只会拷贝原生分辨率页面的左上角裁剪块。
        ddjvu_rect_t pageRect = {0, 0, scaledWidth, scaledHeight};
        ddjvu_rect_t renderRect = {0, 0, scaledWidth, scaledHeight};
        
        // 执行渲染
        // 注意：stride必须是4字节对齐的rowSize，否则ddjvu_page_render会越界写入
        int result = ddjvu_page_render(page, DDJVU_RENDER_COLOR, 
                                       &pageRect, &renderRect, 
                                       format, rowSize, (char*)rgbPixels);
        
        if (result) {
            LOG_DEBUG("RenderPage: ddjvu_page_render succeeded");
        } else {
            LOG_DEBUG("RenderPage: ddjvu_page_render returned 0, using placeholder");
        }
        
        ddjvu_format_release(format);
    } else {
        LOG_DEBUG("RenderPage: ddjvu_format_create failed");
    }
    
    // 将RGB转换为BMP格式 (BGR, 无需翻转，负高度已是top-down)
    unsigned char* pixelData = bmpBuffer + 54;
    for (unsigned int y = 0; y < scaledHeight; y++) {
        for (unsigned int x = 0; x < scaledWidth; x++) {
            unsigned int srcIdx = y * rowSize + x * 3;
            unsigned int dstIdx = y * rowSize + x * 3;
            pixelData[dstIdx] = rgbPixels[srcIdx + 2];     // B
            pixelData[dstIdx + 1] = rgbPixels[srcIdx + 1]; // G
            pixelData[dstIdx + 2] = rgbPixels[srcIdx];     // R
        }
    }
    
    delete[] rgbPixels;
    ddjvu_page_release(page);
    }
    
    LOG_DEBUG("RenderPage: returning BMP buffer size=%d", bmpSize);
    return arrayBuffer;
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
    napi_get_value_int32(env, args[0], &handleId);
    
    DjVuDocumentHandle* handle = nullptr;
    {
        std::lock_guard<std::mutex> lock(g_handleMutex);
        auto it = g_documents.find(handleId);
        if (it != g_documents.end()) {
            handle = it->second;
        }
    }
    
    napi_value result;
    if (handle) {
        ddjvu_document_t* doc = (ddjvu_document_t*)handle->document;
        int pageCount = 0;
        {
            std::lock_guard<std::mutex> renderLock(g_renderMutex);
            pageCount = ddjvu_document_get_pagenum(doc);
        }
        if (pageCount <= 0) pageCount = handle->pageCount;
        napi_create_int32(env, pageCount, &result);
    } else {
        napi_create_int32(env, 0, &result);
    }
    
    return result;
}
