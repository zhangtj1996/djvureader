/**
 * DjVu 解码器实现
 * 
 * 使用 DjVuLibre 库进行 DjVu 文档解码
 * DjVuLibre 源码：https://sourceforge.net/projects/djvu/
 */

#include "include/djvu_decoder.h"
#include <string>
#include <map>
#include <cstring>
#include <cstdlib>

// DjVuLibre 头文件
extern "C" {
#include "ddjvu.h"
}

// 日志标签
#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0x0000
#define LOG_TAG "DjVuDecoder"

// 文档句柄管理
static std::map<int, DjVuDocumentHandle*> g_documents;
static int g_nextHandleId = 1;

/**
 * 将 napi_value 转换为 UTF-8 字符串
 */
static bool GetStringFromNapi(napi_env env, napi_value value, char* buffer, size_t bufferSize) {
    size_t strLength = 0;
    napi_get_value_string_utf8(env, value, nullptr, 0, &strLength);
    
    if (strLength >= bufferSize) {
        return false;
    }
    
    napi_get_value_string_utf8(env, value, buffer, bufferSize, &strLength);
    return true;
}

/**
 * 打开 DjVu 文档
 */
napi_value OpenDocument(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    
    if (argc < 1) {
        napi_throw_error(env, nullptr, "缺少文件路径参数");
        return nullptr;
    }
    
    // 获取文件路径
    char pathBuffer[1024];
    if (!GetStringFromNapi(env, args[0], pathBuffer, sizeof(pathBuffer))) {
        napi_throw_error(env, nullptr, "文件路径过长");
        return nullptr;
    }
    
    OH_LOG_INFO(LOG_APP, "DjVu: Opening document: %{public}s", pathBuffer);
    
    // 创建 DjVu 上下文
    ddjvu_context_t* ctx = ddjvu_context_create("DjVuReader");
    if (!ctx) {
        napi_throw_error(env, nullptr, "无法创建 DjVu 上下文");
        return nullptr;
    }
    
    // 打开文档
    ddjvu_document_t* doc = ddjvu_document_create_by_filename(ctx, pathBuffer, FALSE);
    if (!doc) {
        // 尝试另一种方式
        ddjvu_document_t* doc2 = ddjvu_document_create_by_filename(ctx, pathBuffer, TRUE);
        if (!doc2) {
            OH_LOG_ERROR(LOG_APP, "DjVu: Failed to open document");
            ddjvu_context_release(ctx);
            napi_throw_error(env, nullptr, "无法打开 DjVu 文档");
            return nullptr;
        }
        doc = doc2;
    }
    
    // 等待文档加载
    ddjvu_status_t status;
    while ((status = ddjvu_document_get_status(doc)) < DDJVU_JOB_OK) {
        // 处理消息
        ddjvu_message_t* msg = ddjvu_message_wait(ctx);
        if (msg) {
            ddjvu_message_release(ctx, msg);
        }
    }
    
    // 获取页数
    int pageCount = ddjvu_document_get_pagenum(doc);
    if (pageCount <= 0) {
        OH_LOG_ERROR(LOG_APP, "DjVu: Invalid page count: %{public}d", pageCount);
        ddjvu_document_release(doc);
        ddjvu_context_release(ctx);
        napi_throw_error(env, nullptr, "文档页数为0或无效");
        return nullptr;
    }
    
    // 创建文档句柄
    int handleId = g_nextHandleId++;
    DjVuDocumentHandle* handle = new DjVuDocumentHandle();
    handle->context = ctx;
    handle->document = doc;
    handle->pageCount = pageCount;
    handle->filePath = strdup(pathBuffer);
    
    g_documents[handleId] = handle;
    
    OH_LOG_INFO(LOG_APP, "DjVu: Opened document successfully, handle=%{public}d, pages=%{public}d",
                handleId, pageCount);
    
    // 返回结果
    napi_value result;
    napi_create_object(env, &result);
    
    napi_value handleValue;
    napi_create_int32(env, handleId, &handleValue);
    napi_set_named_property(env, result, "handle", handleValue);
    
    napi_value pageCountValue;
    napi_create_int32(env, pageCount, &pageCountValue);
    napi_set_named_property(env, result, "pageCount", pageCountValue);
    
    return result;
}

/**
 * 关闭 DjVu 文档
 */
napi_value CloseDocument(napi_env env, napi_callback_info info) {
    size_t argc = 1;
    napi_value args[1];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    
    if (argc < 1) {
        napi_throw_error(env, nullptr, "缺少句柄参数");
        return nullptr;
    }
    
    int32_t handleId = 0;
    napi_get_value_int32(env, args[0], &handleId);
    
    auto it = g_documents.find(handleId);
    if (it != g_documents.end()) {
        DjVuDocumentHandle* handle = it->second;
        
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
        g_documents.erase(it);
        
        OH_LOG_INFO(LOG_APP, "DjVu: Closed document handle=%{public}d", handleId);
    }
    
    return nullptr;
}

/**
 * 获取页面信息
 */
napi_value GetPageInfo(napi_env env, napi_callback_info info) {
    size_t argc = 2;
    napi_value args[2];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    
    if (argc < 2) {
        napi_throw_error(env, nullptr, "缺少参数");
        return nullptr;
    }
    
    int32_t handleId = 0;
    napi_get_value_int32(env, args[0], &handleId);
    
    int32_t pageNumber = 0;
    napi_get_value_int32(env, args[1], &pageNumber);
    
    auto it = g_documents.find(handleId);
    if (it == g_documents.end()) {
        napi_throw_error(env, nullptr, "无效的文档句柄");
        return nullptr;
    }
    
    DjVuDocumentHandle* handle = it->second;
    ddjvu_document_t* doc = (ddjvu_document_t*)handle->document;
    ddjvu_context_t* ctx = (ddjvu_context_t*)handle->context;
    
    // 页面索引从 0 开始
    int pageIndex = pageNumber - 1;
    if (pageIndex < 0 || pageIndex >= handle->pageCount) {
        napi_throw_error(env, nullptr, "页码超出范围");
        return nullptr;
    }
    
    // 获取页面
    ddjvu_page_t* page = ddjvu_page_create_by_index(doc, pageIndex);
    if (!page) {
        OH_LOG_ERROR(LOG_APP, "DjVu: Failed to get page %{public}d", pageNumber);
        napi_throw_error(env, nullptr, "无法获取页面");
        return nullptr;
    }
    
    // 等待页面渲染准备就绪
    ddjvu_status_t status;
    while ((status = ddjvu_page_get_status(page)) < DDJVU_JOB_OK) {
        ddjvu_message_t* msg = ddjvu_message_wait(ctx);
        if (msg) {
            ddjvu_message_release(ctx, msg);
        }
    }
    
    // 获取页面尺寸 (单位: 点, 72 DPI)
    int width = ddjvu_page_get_width(page);
    int height = ddjvu_page_get_height(page);
    int dpi = ddjvu_page_get_resolution(page);
    
    ddjvu_page_release(page);
    
    OH_LOG_INFO(LOG_APP, "DjVu: Page info - number=%{public}d, size=%{publicdx}%{public}d, dpi=%{public}d",
                pageNumber, width, height, dpi);
    
    // 返回结果
    napi_value result;
    napi_create_object(env, &result);
    
    napi_value widthValue;
    napi_create_int32(env, width, &widthValue);
    napi_set_named_property(env, result, "width", widthValue);
    
    napi_value heightValue;
    napi_create_int32(env, height, &heightValue);
    napi_set_named_property(env, result, "height", heightValue);
    
    napi_value dpiValue;
    napi_create_int32(env, dpi, &dpiValue);
    napi_set_named_property(env, result, "dpi", dpiValue);
    
    return result;
}

/**
 * 渲染页面
 */
napi_value RenderPage(napi_env env, napi_callback_info info) {
    size_t argc = 4;
    napi_value args[4];
    napi_get_cb_info(env, info, &argc, args, nullptr, nullptr);
    
    if (argc < 4) {
        napi_throw_error(env, nullptr, "缺少参数");
        return nullptr;
    }
    
    int32_t handleId = 0;
    napi_get_value_int32(env, args[0], &handleId);
    
    int32_t pageNumber = 0;
    napi_get_value_int32(env, args[1], &pageNumber);
    
    int32_t width = 0;
    napi_get_value_int32(env, args[2], &width);
    
    int32_t height = 0;
    napi_get_value_int32(env, args[3], &height);
    
    auto it = g_documents.find(handleId);
    if (it == g_documents.end()) {
        napi_throw_error(env, nullptr, "无效的文档句柄");
        return nullptr;
    }
    
    DjVuDocumentHandle* handle = it->second;
    ddjvu_document_t* doc = (ddjvu_document_t*)handle->document;
    ddjvu_context_t* ctx = (ddjvu_context_t*)handle->context;
    
    // 页面索引从 0 开始
    int pageIndex = pageNumber - 1;
    if (pageIndex < 0 || pageIndex >= handle->pageCount) {
        napi_throw_error(env, nullptr, "页码超出范围");
        return nullptr;
    }
    
    // 获取页面
    ddjvu_page_t* page = ddjvu_page_create_by_index(doc, pageIndex);
    if (!page) {
        napi_throw_error(env, nullptr, "无法获取页面");
        return nullptr;
    }
    
    // 等待页面渲染准备就绪
    ddjvu_status_t status;
    while ((status = ddjvu_page_get_status(page)) < DDJVU_JOB_OK) {
        ddjvu_message_t* msg = ddjvu_message_wait(ctx);
        if (msg) {
            ddjvu_message_release(ctx, msg);
        }
    }
    
    // 渲染页面为像素数据 (BGRA32 格式)
    int rowSize = width * 4;  // 4 bytes per pixel (BGRA)
    int imageSize = rowSize * height;
    
    // 创建 ArrayBuffer
    napi_value arrayBuffer;
    void* bufferData = nullptr;
    napi_create_arraybuffer(env, imageSize, &bufferData, &arrayBuffer);
    
    if (!bufferData) {
        ddjvu_page_release(page);
        napi_throw_error(env, nullptr, "无法分配图像内存");
        return nullptr;
    }
    
    // 获取页面原始尺寸
    int pageWidth = ddjvu_page_get_width(page);
    int pageHeight = ddjvu_page_get_height(page);
    
    // 缩放因子
    double scaleX = (double)width / pageWidth;
    double scaleY = (double)height / pageHeight;
    double scale = (scaleX < scaleY) ? scaleX : scaleY;
    
    // 渲染
    int renderWidth = (int)(pageWidth * scale);
    int renderHeight = (int)(pageHeight * scale);
    
    // 创建临时渲染缓冲区
    unsigned char* renderBuffer = (unsigned char*)malloc(renderWidth * renderHeight * 4);
    if (!renderBuffer) {
        ddjvu_page_release(page);
        napi_throw_error(env, nullptr, "无法分配渲染内存");
        return nullptr;
    }
    
    // 清零 (初始化为白色背景)
    memset(renderBuffer, 0xFF, renderWidth * renderHeight * 4);
    
    // 渲染页面
    ddjvu_format_style_t style = DDJVU_FORMAT_BGRA32;
    ddjvu_format_t* format = ddjvu_format_create(style, 0, nullptr);
    
    ddjvu_page_render(page, DDJVU_RENDER_COLOR, 
                     nullptr, // 全页面渲染
                     format,
                     renderWidth * 4,
                     renderBuffer,
                     0, 0); // 起始位置
    
    // 缩放到目标尺寸 (简单的最近邻插值)
    unsigned char* destBuffer = (unsigned char*)bufferData;
    double srcXStep = (double)renderWidth / width;
    double srcYStep = (double)renderHeight / height;
    
    for (int y = 0; y < height; y++) {
        int srcY = (int)(y * srcYStep);
        if (srcY >= renderHeight) srcY = renderHeight - 1;
        
        for (int x = 0; x < width; x++) {
            int srcXPos = (int)(x * srcXStep);
            if (srcXPos >= renderWidth) srcXPos = renderWidth - 1;
            
            unsigned char* srcPixel = renderBuffer + (srcY * renderWidth + srcXPos) * 4;
            unsigned char* destPixel = destBuffer + (y * width + x) * 4;
            
            // BGRA -> RGBA (OpenGL 期望 RGBA，但 ArkUI 可能需要不同顺序)
            destPixel[0] = srcPixel[2];  // R <- B
            destPixel[1] = srcPixel[1];  // G <- G
            destPixel[2] = srcPixel[0];  // B <- R
            destPixel[3] = srcPixel[3];  // A <- A
        }
    }
    
    // 清理
    free(renderBuffer);
    ddjvu_format_destroy(format);
    ddjvu_page_release(page);
    
    OH_LOG_INFO(LOG_APP, "DjVu: Rendered page %{public}d to %{public}dx%{public}d",
                pageNumber, width, height);
    
    return arrayBuffer;
}