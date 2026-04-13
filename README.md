# DjVu 阅读器

一个支持 DjVu 格式的 HarmonyOS 文档阅读器应用。

## 功能特性

- ✅ 支持 DjVu 格式文档打开和阅读
- ✅ 支持文档缩放（双指缩放、按钮缩放）
- ✅ 支持页面翻页（上一页、下一页、页码跳转）
- ✅ 支持页面旋转（90°、180°、270°）
- ✅ 支持文件选择和管理
- ✅ 支持文档搜索

## 项目结构

```
entry/src/main/
├── ets/
│   ├── common/          # 公共工具类
│   ├── components/      # UI 组件
│   │   ├── DocumentCard.ets      # 文档卡片组件
│   │   └── ReaderControlBar.ets  # 阅读控制栏组件
│   ├── models/          # 数据模型
│   │   └── DocumentInfo.ets      # 文档信息模型
│   ├── pages/           # 页面
│   │   ├── Index.ets             # 启动页
│   │   ├── FileListPage.ets      # 文件列表页
│   │   └── ReaderPage.ets        # 阅读页
│   └── services/        # 服务层
│       ├── DocumentService.ets   # 文档服务
│       ├── DjVuDecoder.ets       # DjVu 解码器
│       └── FileService.ets       # 文件服务
└── cpp/                 # Native 层
    ├── include/
    │   └── djvu_decoder.h        # DjVu 解码器头文件
    ├── djvu_decoder.cpp          # DjVu 解码器实现
    └── CMakeLists.txt            # CMake 配置
```

## 集成 DjVuLibre

### 1. 下载 DjVuLibre 源码

```bash
git clone https://gitlab.com/kornel-djvulibre/djvulibre.git
```

### 2. 编译 DjVuLibre 为 HarmonyOS 兼容库

需要将 DjVuLibre 编译为 HarmonyOS 支持的动态库：

```bash
# 配置交叉编译环境
export OHOS_NDK_HOME=/path/to/ohos-ndk

# 编译
cd djvulibre
./configure --host=aarch64-linux-ohos
make
```

### 3. 集成到项目

将编译好的库文件放入项目：

```
entry/libs/
├── arm64-v8a/
│   └── libdjvulibre.so
└── x86_64/
    └── libdjvulibre.so
```

### 4. 更新 CMakeLists.txt

在 `entry/src/main/cpp/CMakeLists.txt` 中添加：

```cmake
# 添加 DjVuLibre 库
add_library(djvulibre SHARED IMPORTED)
set_target_properties(djvulibre PROPERTIES
    IMPORTED_LOCATION ${CMAKE_SOURCE_DIR}/../libs/${OHOS_ARCH}/libdjvulibre.so
)

# 链接 DjVuLibre
target_link_libraries(djvu_native
    PUBLIC
    djvulibre
)
```

### 5. 实现 Native 解码逻辑

在 `djvu_decoder.cpp` 中实现实际的解码逻辑：

```cpp
#include <libdjvu/ddjvuapi.h>

// 打开文档
ddjvu_context_t* ctx = ddjvu_context_create("DjVuReader");
ddjvu_document_t* doc = ddjvu_document_create_by_filename(ctx, path);

// 获取页数
int pageCount = ddjvu_document_get_pagenum(doc);

// 渲染页面
ddjvu_page_t* page = ddjvu_page_create_by_pageno(doc, pageNumber - 1);
ddjvu_render_page(page, ...);
```

## 使用说明

### 打开文档

1. 启动应用后进入文件列表页
2. 点击右上角"选择文件"按钮
3. 选择 DjVu 或 PDF 文件
4. 自动跳转到阅读页面

### 阅读操作

- **翻页**：点击左右箭头或滑动屏幕
- **缩放**：双击屏幕或使用缩放按钮
- **旋转**：点击旋转按钮
- **显示/隐藏控制栏**：单击屏幕

## 开发说明

### 添加新的文档格式支持

1. 创建新的解码器类实现 `IDocumentDecoder` 接口：

```typescript
export class NewDecoder implements IDocumentDecoder {
  async openDocument(path: string): Promise<DocumentInfo> {
    // 实现打开文档逻辑
  }
  
  // 实现其他接口方法...
}
```

2. 在 `DocumentService` 中注册解码器：

```typescript
const newDecoder = new NewDecoder();
documentService.registerDecoder(newDecoder);
```

### 自定义 UI

所有 UI 组件都在 `components/` 目录下，可以根据需求自定义：

- `DocumentCard.ets` - 文档卡片样式
- `ReaderControlBar.ets` - 控制栏样式

## 权限说明

应用需要以下权限：

- `ohos.permission.READ_MEDIA` - 读取媒体文件
- `ohos.permission.WRITE_MEDIA` - 写入媒体文件
- `ohos.permission.FILE_ACCESS_MANAGER` - 访问文件系统

## 技术栈

- **UI 框架**：ArkUI (ArkTS)
- **Native 层**：C++ + NAPI
- **解码库**：DjVuLibre
- **最低 API**：API 9

## 许可证

MIT License

## 参考资料

- [DjVuLibre 官方网站](http://djvu.sourceforge.net/)
- [DjVuLibre 源码](https://gitlab.com/kornel-djvulibre/djvulibre)
- [HarmonyOS 开发文档](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/)
- [ArkUI 组件参考](https://developer.huawei.com/consumer/cn/doc/harmonyos-references/)
