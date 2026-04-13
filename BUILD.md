# 构建和运行指南

## 环境要求

- DevEco Studio 4.0 或更高版本
- HarmonyOS SDK API 9 或更高版本
- Node.js 14.x 或更高版本

## 配置 DevEco 环境

### 1. 设置环境变量

```bash
# Windows
set DEVECO_HOME=C:\Program Files\Huawei\DevEco Studio

# macOS/Linux
export DEVECO_HOME=/Applications/DevEco Studio.app
```

### 2. 打开项目

使用 DevEco Studio 打开项目目录：

```bash
# 在 DevEco Studio 中
File -> Open -> 选择 D:\workspace\djvureader
```

## 构建项目

### 方式一：使用 DevEco Studio

1. 打开项目后，等待 Gradle 同步完成
2. 点击菜单 `Build -> Build Hap(s)/APP(s) -> Build App(s)`
3. 构建产物位于 `entry/build/default/outputs/default/` 目录

### 方式二：使用命令行

```bash
# 设置 DEVECO_HOME 环境变量后
hvigorw assembleApp
```

## 运行项目

### 1. 启动模拟器

在 DevEco Studio 中：
1. 点击菜单 `Tools -> Device Manager`
2. 创建或启动一个模拟器

### 2. 运行应用

1. 选择模拟器作为目标设备
2. 点击运行按钮（绿色三角形）
3. 应用将自动安装并启动

## 常见问题

### Q1: 找不到 DevEco Studio

**解决方案**：
- 确保已安装 DevEco Studio
- 设置 `DEVECO_HOME` 环境变量指向安装目录

### Q2: Gradle 同步失败

**解决方案**：
- 检查网络连接
- 清理项目：`Build -> Clean Project`
- 重新同步：`File -> Sync Project with Gradle Files`

### Q3: 找不到 HarmonyOS SDK

**解决方案**：
- 在 DevEco Studio 中：`File -> Settings -> HarmonyOS SDK`
- 下载并安装 API 9 或更高版本的 SDK

### Q4: 编译错误 - 找不到模块

**解决方案**：
- 检查 `oh-package.json5` 中的依赖
- 运行 `ohpm install` 安装依赖

## 项目结构说明

```
djvureader/
├── entry/                  # 主模块
│   ├── src/main/
│   │   ├── ets/           # ArkTS 源码
│   │   ├── cpp/           # Native C++ 源码
│   │   └── resources/     # 资源文件
│   └── build-profile.json5 # 构建配置
├── AppScope/              # 应用全局配置
├── build-profile.json5    # 项目构建配置
└── hvigorfile.ts         # Hvigor 构建脚本
```

## 下一步

1. **集成 DjVuLibre**：参考 `README.md` 中的说明集成 DjVu 解码库
2. **添加图标资源**：参考 `entry/src/main/resources/base/media/README.md`
3. **测试功能**：使用实际的 DjVu 文件测试阅读功能

## 技术支持

- [HarmonyOS 开发文档](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/)
- [DevEco Studio 使用指南](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/ide-guide-overview-0000001055)
- [ArkTS 语言指南](https://developer.huawei.com/consumer/cn/doc/harmonyos-guides/arkts-get-started)
