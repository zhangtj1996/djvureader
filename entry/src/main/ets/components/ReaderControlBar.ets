import { ReadingState } from '../models/DocumentInfo';

/**
 * 阅读控制栏组件
 */
@Component
export struct ReaderControlBar {
  @Link state: ReadingState;
  onPageChange: (page: number) => void = () => {};
  onZoomChange: (zoom: number) => void = () => {};
  onRotate: () => void = () => {};
  
  build() {
    Row() {
      // 上一页按钮
      Button({ type: ButtonType.Circle }) {
        Text('◀')
          .fontSize(18)
          .fontColor('#FFFFFF')
      }
      .width(40)
      .height(40)
      .backgroundColor('#33000000')
      .enabled(this.state.currentPage > 1)
      .onClick(() => {
        if (this.state.currentPage > 1) {
          this.onPageChange(this.state.currentPage - 1);
        }
      })
      
      // 页码显示
      Row() {
        Text(`${this.state.currentPage}`)
          .fontSize(16)
          .fontColor('#FFFFFF')
        
        Text(' / ')
          .fontSize(16)
          .fontColor('#FFFFFF')
        
        Text(`${this.state.totalPages}`)
          .fontSize(16)
          .fontColor('#FFFFFF')
      }
      .margin({ left: 16, right: 16 })
      .onClick(() => {
        // TODO: 显示页码选择器
      })
      
      // 下一页按钮
      Button({ type: ButtonType.Circle }) {
        Text('▶')
          .fontSize(18)
          .fontColor('#FFFFFF')
      }
      .width(40)
      .height(40)
      .backgroundColor('#33000000')
      .enabled(this.state.currentPage < this.state.totalPages)
      .onClick(() => {
        if (this.state.currentPage < this.state.totalPages) {
          this.onPageChange(this.state.currentPage + 1);
        }
      })
      
      Blank()
      
      // 缩放控制
      Row() {
        Button({ type: ButtonType.Circle }) {
          Text('-')
            .fontSize(20)
            .fontColor('#FFFFFF')
        }
        .width(40)
        .height(40)
        .backgroundColor('#33000000')
        .onClick(() => {
          const newZoom = Math.max(0.5, this.state.zoomLevel - 0.25);
          this.onZoomChange(newZoom);
        })
        
        Text(`${Math.round(this.state.zoomLevel * 100)}%`)
          .fontSize(14)
          .fontColor('#FFFFFF')
          .width(60)
          .textAlign(TextAlign.Center)
        
        Button({ type: ButtonType.Circle }) {
          Text('+')
            .fontSize(20)
            .fontColor('#FFFFFF')
        }
        .width(40)
        .height(40)
        .backgroundColor('#33000000')
        .onClick(() => {
          const newZoom = Math.min(3.0, this.state.zoomLevel + 0.25);
          this.onZoomChange(newZoom);
        })
      }
      .margin({ right: 16 })
      
      // 旋转按钮
      Button({ type: ButtonType.Circle }) {
        Text('↻')
          .fontSize(20)
          .fontColor('#FFFFFF')
      }
      .width(40)
      .height(40)
      .backgroundColor('#33000000')
      .onClick(() => {
        this.onRotate();
      })
    }
    .width('100%')
    .height(60)
    .backgroundColor('#80000000')
    .padding({ left: 16, right: 16 })
  }
}
