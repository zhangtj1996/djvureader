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

/**
 * DjVu 文档句柄结构
 */
typedef struct {
    void* context;      // DjVu 上下文指针
    int pageCount;      // 总页数
    char* filePath;     // 文件路径
} DjVuDocumentHandle;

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
 * 模块初始化
 */
static napi_value Init(napi_env env, napi_value exports) {
    napi_property_descriptor desc[] = {
        DECLARE_NAPI_FUNCTION("openDocument", OpenDocument),
        DECLARE_NAPI_FUNCTION("closeDocument", CloseDocument),
        DECLARE_NAPI_FUNCTION("getPageInfo", GetPageInfo),
        DECLARE_NAPI_FUNCTION("renderPage", RenderPage),
    };
    
    napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
    return exports;
}

// 模块注册
extern "C" __attribute__((visibility("default"))) void NAPI_GetDjVuDecoder(napi_env env, napi_value exports) {
    Init(env, exports);
}

#endif // DJVU_DECODER_H
