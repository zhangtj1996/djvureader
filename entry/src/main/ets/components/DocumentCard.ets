import { DocumentInfo, DocumentFormat } from '../models/DocumentInfo';

@Component
export struct DocumentCard {
  @ObjectLink document: DocumentInfo;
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
            .fontColor($r('app.color.text_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
          
          Row() {
            Text(this.getFormatText())
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .margin({ right: 8 })
            
            if (this.document.lastReadPage > 0) {
              Text(`已读 ${this.document.lastReadPage} / ${this.document.pageCount} 页`)
                .fontSize(12)
                .fontColor($r('app.color.accent_green'))
            } else {
              Text(`${this.document.pageCount} 页`)
                .fontSize(12)
                .fontColor($r('app.color.text_secondary'))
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
    .backgroundColor($r('app.color.card_background'))
    .borderRadius(8)
    .shadow({ radius: 2, color: '#1A000000', offsetX: 0, offsetY: 1 })
    .onClick(() => {
      this.onCardClick(this.document);
    })
  }
  
  private getFormatIcon(): Resource {
    return $r('app.media.foreground');
  }
  
  private getFormatText(): string {
    if (this.document.format === DocumentFormat.DJVU) {
      return 'DjVu';
    } else if (this.document.format === DocumentFormat.PDF) {
      return 'PDF';
    }
    return '文档';
  }
}