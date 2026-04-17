import { DocumentInfo, DocumentFormat } from '../models/DocumentInfo';

/**
 * 文档卡片组件
 */
@Component
export struct DocumentCard {
  @Prop document: DocumentInfo = new DocumentInfo();
  onCardClick: (doc: DocumentInfo) => void = () => {};
  onCardDelete: (doc: DocumentInfo) => void = () => {};
  
  build() {
    Column() {
      Row() {
        Image(this.getFormatIcon())
          .width(40)
          .height(40)
          .margin({ right: 12 })
        
        Column() {
          Text(this.document.name)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          
          Row() {
            Text(this.getFormatText())
              .fontSize(12)
              .fontColor('#666666')
              .margin({ right: 8 })
            
            if (this.document.lastReadPage > 0) {
              Text(`已读 ${this.document.lastReadPage} / ${this.document.pageCount} 页`)
                .fontSize(12)
                .fontColor('#4CAF50')
            } else {
              Text(`${this.document.pageCount} 页`)
                .fontSize(12)
                .fontColor('#666666')
            }
          }
          .margin({ top: 4 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        
        Text('🗑')
          .fontSize(20)
          .margin({ left: 8 })
          .onClick(() => {
            this.onCardDelete(this.document);
          })
      }
      .width('100%')
      .padding(16)
    }
    .width('100%')
    .backgroundColor('#FFFFFF')
    .borderRadius(8)
    .shadow({ radius: 2, color: '#1A000000', offsetX: 0, offsetY: 1 })
    .onClick(() => {
      this.onCardClick(this.document);
    })
  }
  
  /**
   * 获取格式图标
   */
  private getFormatIcon(): Resource {
    // 使用现有资源作为占位符
    return $r('app.media.foreground');
  }
  
  /**
   * 获取格式文本
   */
  private getFormatText(): string {
    if (this.document.format === DocumentFormat.DJVU) {
      return 'DjVu';
    } else if (this.document.format === DocumentFormat.PDF) {
      return 'PDF';
    }
    return '文档';
  }
}
