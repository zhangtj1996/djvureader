import router from '@ohos.router';

/**
 * 启动页 - 跳转到文件列表页
 */
@Entry
@Component
struct Index {
  build() {
    Column() {
      Text('DjVu 阅读器')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#2196F3')
        .margin({ bottom: 16 })
      
      Text('支持 DjVu 和 PDF 格式')
        .fontSize(16)
        .fontColor('#666666')
        .margin({ bottom: 32 })
      
      Button('开始使用')
        .fontSize(18)
        .width(200)
        .height(50)
        .backgroundColor('#2196F3')
        .onClick(() => {
          router.pushUrl({
            url: 'pages/FileListPage'
          }).catch((error: Error) => {
            console.error('路由跳转失败:', error);
          });
        })
      
      Text('版权信息')
        .fontSize(14)
        .fontColor('#999999')
        .margin({ top: 32 })
        .onClick(() => {
          router.pushUrl({
            url: 'pages/CopyrightPage'
          }).catch((error: Error) => {
            console.error('路由跳转失败:', error);
          });
        })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#FFFFFF')
  }
}