/**
 * DjVu 解码器头文件
 * 
 * 定义 NAPI 接口，用于 ArkTS 调用 Native 层的 DjVu 解码功能
 */

#ifndef DJVU_DECODER_H
#define DJVU_DECODER_H

#include <napi/native_api.h>
#include <hilog/log.h>

// 日志标签
#undef LOG_DOMAIN
#undef LOG_TAG
#define LOG_DOMAIN 0x0000
#define LOG_TAG "DjVuDecoder"

#ifndef DECLARE_NAPI_FUNCTION
#define DECLARE_NAPI_FUNCTION(name, func) \
    { #name, nullptr, func, nullptr, nullptr, nullptr, napi_default_method, nullptr }
#endif

/**
 * DjVu 文档句柄结构
 */
struct DjVuDocumentHandle {
    void* context;      // ddjvu_context_t*
    void* document;     // ddjvu_document_t*
    int pageCount;      // 总页数
    char* filePath;     // 文件路径
};

/**
 * NAPI 方法：打开 DjVu 文档
 */
napi_value OpenDocument(napi_env env, napi_callback_info info);

/**
 * NAPI 方法：关闭 DjVu 文档
 */
napi_value CloseDocument(napi_env env, napi_callback_info info);

/**
 * NAPI 方法：获取页面信息
 */
napi_value GetPageInfo(napi_env env, napi_callback_info info);

/**
 * NAPI 方法：渲染页面
 */
napi_value RenderPage(napi_env env, napi_callback_info info);

/**
 * NAPI 方法：获取总页数
 */
napi_value GetPageCount(napi_env env, napi_callback_info info);

/**
 * 模块初始化
 */
static napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        { "openDocument", nullptr, OpenDocument, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "closeDocument", nullptr, CloseDocument, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getPageInfo", nullptr, GetPageInfo, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "renderPage", nullptr, RenderPage, nullptr, nullptr, nullptr, napi_default, nullptr },
        { "getPageCount", nullptr, GetPageCount, nullptr, nullptr, nullptr, napi_default, nullptr },
    };
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}

/**
 * HarmonyOS NAPI 模块注册
 */
static napi_module djvuModule = {
    .nm_version = 1,
    .nm_flags = 0,
    .nm_filename = nullptr,
    .nm_register_func = Init,
    .nm_modname = "djvu_native",
    .nm_priv = nullptr,
    .reserved = { 0 },
};

extern "C" __attribute__((constructor)) void RegisterDjVuModule(void) {
    napi_module_register(&djvuModule);
}

#endif // DJVU_DECODER_H
