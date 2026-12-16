import router from '@ohos.router';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;

@Entry
@Component
struct Index {
  @StorageLink('openFilePath') @Watch('onOpenFilePathChanged') openFilePath: string = '';

  onOpenFilePathChanged() {
    hilog.info(DOMAIN, 'testTag', 'Index openFilePath changed: %{public}s', this.openFilePath);
    this.checkAndOpenFile();
  }

  aboutToAppear() {
    hilog.info(DOMAIN, 'testTag', 'Index aboutToAppear, openFilePath: %{public}s', this.openFilePath);
    this.checkAndOpenFile();
  }

  private checkAndOpenFile(): void {
    if (this.openFilePath && this.openFilePath.length > 0) {
      const filePath = this.openFilePath;
      
      hilog.info(DOMAIN, 'testTag', 'Index: External file detected, navigating to FileListPage: %{public}s', filePath);
      // 使用 replaceUrl 替换 Index，这样 FileListPage 成为根页面
      setTimeout(() => {
        router.replaceUrl({
          url: 'pages/FileListPage'
        }).then(() => {
          hilog.info(DOMAIN, 'testTag', 'Index: navigate to FileListPage succeeded');
        }).catch((err: Error) => {
          hilog.error(DOMAIN, 'testTag', 'Index: navigate to FileListPage failed: %{public}s', JSON.stringify(err));
        });
      }, 100);
    }
  }

  build() {
    Column() {
      Text($r('app.string.index_app_name'))
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.loading_color'))
        .margin({ bottom: 16 })
      
      Text($r('app.string.app_description'))
        .fontSize(16)
        .fontColor($r('app.color.text_secondary'))
        .margin({ bottom: 32 })
      
      Button($r('app.string.start_using'))
        .fontSize(18)
        .width(200)
        .height(50)
        .fontColor(Color.White)
        .backgroundColor($r('app.color.title_bar_background'))
        .onClick(() => {
          router.pushUrl({
            url: 'pages/FileListPage'
          }).catch((error: Error) => {
            console.error('路由跳转失败:', error);
          });
        })
      
      Text($r('app.string.copyright_info'))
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