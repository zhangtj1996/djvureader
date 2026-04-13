# 签名配置指南

当前签名配置存在问题，需要重新配置。以下是解决方案：

## 方案一：使用 DevEco Studio 自动签名（推荐）

1. 打开 DevEco Studio
2. 打开项目：`D:\workspace\djvureader`
3. 点击菜单：`File -> Project Structure -> Signing Configs`
4. 勾选 `Automatically generate signature`
5. 点击 `OK` 保存
6. 重新构建项目

## 方案二：手动配置签名

### 1. 生成新的签名密钥

在 DevEco Studio 中：
1. 点击菜单：`Build -> Generate Key and CSR`
2. 填写密钥信息：
   - Key Alias: `djvureader`
   - Password: 设置密码
   - Validity Years: 25
   - First and Last Name: `DjVu Reader`
3. 点击 `OK` 生成密钥文件

### 2. 申请调试证书

1. 登录华为开发者联盟：https://developer.huawei.com
2. 进入 `AppGallery Connect -> 用户与访问 -> 证书管理`
3. 上传 CSR 文件申请调试证书
4. 下载证书文件（.cer 和 .p7b）

### 3. 配置签名

在 `build-profile.json5` 中配置：

```json5
{
  "app": {
    "signingConfigs": [
      {
        "name": "default",
        "type": "HarmonyOS",
        "material": {
          "certpath": "证书路径.cer",
          "keyAlias": "djvureader",
          "keyPassword": "密钥密码",
          "profile": "profile路径.p7b",
          "signAlg": "SHA256withECDSA",
          "storeFile": "密钥库路径.p12",
          "storePassword": "密钥库密码"
        }
      }
    ],
    "products": [
      {
        "name": "default",
        "signingConfig": "default",
        ...
      }
    ]
  }
}
```

## 方案三：使用测试签名（临时方案）

如果只是测试，可以使用以下方法：

### 使用 hdc 安装未签名应用

某些开发设备支持安装未签名应用：

```bash
# 检查设备是否支持
hdc shell param get const.product.devicetype

# 尝试安装（某些设备可能支持）
hdc install -r entry/build/default/outputs/default/entry-default-unsigned.hap
```

### 使用模拟器测试

HarmonyOS 模拟器通常对签名要求较宽松：

1. 在 DevEco Studio 中启动模拟器
2. 直接运行项目（DevEco Studio 会自动处理签名）

## 常见问题

### Q1: 签名失败 - Init keystore failed

**原因**：密钥库密码不正确或文件损坏

**解决**：
- 检查密码是否正确
- 重新生成密钥库
- 确保密钥库文件路径正确

### Q2: 找不到签名文件

**原因**：签名文件路径配置错误

**解决**：
- 使用绝对路径
- 确保文件存在
- Windows 路径使用双反斜杠或正斜杠

### Q3: 证书过期

**原因**：调试证书有效期通常为 1 年

**解决**：
- 重新申请调试证书
- 检查证书有效期

## 下一步

建议使用 **方案一**（DevEco Studio 自动签名），这是最简单的方法。

1. 在 DevEco Studio 中打开项目
2. 配置自动签名
3. 重新构建
4. 安装测试
