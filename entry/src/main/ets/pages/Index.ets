import router from '@ohos.router';

@Entry
@Component
struct Index {
  build() {
    Column() {
      Text('DjVu 阅读器')
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.loading_color'))
        .margin({ bottom: 16 })
      
      Text('支持 DjVu 和 PDF 格式')
        .fontSize(16)
        .fontColor($r('app.color.text_secondary'))
        .margin({ bottom: 32 })
      
      Button('开始使用')
        .fontSize(18)
        .width(200)
        .height(50)
        .backgroundColor($r('app.color.title_bar_background'))
        .onClick(() => {
          router.pushUrl({
            url: 'pages/FileListPage'
          }).catch((error: Error) => {
            console.error('路由跳转失败:', error);
          });
        })
      
      Text('版权信息')
        .fontSize(14)
        .fontColor($r('app.color.text_hint'))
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
    .backgroundColor($r('app.color.card_background'))
  }
}