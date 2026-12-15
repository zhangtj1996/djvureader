import { DocumentInfo, DocumentFormat } from '../models/DocumentInfo';

@Component
export struct DocumentCard {
  @ObjectLink document: DocumentInfo;
  @Prop selectionMode: boolean = false;
  @Prop isSelected: boolean = false;
  onCardClick: (doc: DocumentInfo) => void = () => {};
  onCardDelete: (doc: DocumentInfo) => void = () => {};
  onCardLongPress: (doc: DocumentInfo) => void = () => {};
  onCardToggleSelect: (doc: DocumentInfo) => void = () => {};

  build() {
    Row() {
      if (this.selectionMode) {
        Column() {
          SymbolGlyph(this.isSelected ? $r('sys.symbol.checkmark_circle_fill') : $r('sys.symbol.circle'))
            .fontSize(24)
            .fontColor([this.isSelected ? $r('app.color.brand_blue') : $r('app.color.text_tertiary')])
        }
        .width(36)
        .height(36)
        .justifyContent(FlexAlign.Center)
        .margin({ right: 10 })
      } else {
        Column() {
          SymbolGlyph(this.getFormatSymbol())
            .fontSize(18)
            .fontColor([this.getFormatFg()])
        }
        .width(36)
        .height(36)
        .borderRadius(10)
        .backgroundColor(this.getFormatBg())
        .justifyContent(FlexAlign.Center)
        .margin({ right: 10 })
      }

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
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.getFormatFg())
            .padding({ left: 6, right: 6, top: 2, bottom: 2 })
            .backgroundColor(this.getFormatBg())
            .borderRadius(4)

          if (this.document.pageCount > 0) {
            Text($r('app.string.pages_count', this.document.pageCount))
              .fontSize(12)
              .fontColor($r('app.color.text_secondary'))
              .margin({ left: 8 })
          }

          if (this.document.size > 0) {
            Text(this.formatSize(this.document.size))
              .fontSize(12)
              .fontColor($r('app.color.text_hint'))
              .margin({ left: 8 })
          }
        }
        .width('100%')
        .margin({ top: 6 })

        if (this.document.lastReadPage > 0 && this.document.pageCount > 0) {
          Row() {
            Progress({ value: this.document.lastReadPage, total: this.document.pageCount, type: ProgressType.Linear })
              .layoutWeight(1)
              .color($r('app.color.accent_green'))
              .backgroundColor($r('app.color.progress_track'))
              .style({ strokeWidth: 4 })

            Text(`${this.document.lastReadPage} / ${this.document.pageCount}`)
              .fontSize(11)
              .fontColor($r('app.color.accent_green'))
              .margin({ left: 8 })
          }
          .width('100%')
          .margin({ top: 8 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (!this.selectionMode) {
        Column() {
          SymbolGlyph($r('sys.symbol.ohos_trash'))
            .fontSize(20)
            .fontColor([$r('app.color.icon_secondary')])
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor($r('app.color.icon_button_bg'))
        .justifyContent(FlexAlign.Center)
        .margin({ left: 12 })
        .onClick(() => {
          this.onCardDelete(this.document);
        })
      }
    }
    .width('100%')
    .padding(14)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.selectionMode && this.isSelected ? $r('app.color.card_selected_bg') : $r('app.color.card_background'))
    .borderRadius(16)
    .border({ width: this.selectionMode && this.isSelected ? 1.5 : 0, color: $r('app.color.brand_blue') })
    .shadow({ radius: 8, color: '#14000000', offsetX: 0, offsetY: 2 })
    .onClick(() => {
      if (this.selectionMode) {
        this.onCardToggleSelect(this.document);
      } else {
        this.onCardClick(this.document);
      }
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onCardLongPress(this.document);
    }))
  }

  private getFormatSymbol(): Resource {
    if (this.document.format === DocumentFormat.DJVU) {
      return $r('sys.symbol.book_pages');
    }
    return $r('sys.symbol.doc_text');
  }

  private getFormatFg(): Resource {
    if (this.document.format === DocumentFormat.DJVU) {
      return $r('app.color.format_djvu_fg');
    } else if (this.document.format === DocumentFormat.PDF) {
      return $r('app.color.format_pdf_fg');
    }
    return $r('app.color.badge_neutral_fg');
  }

  private getFormatBg(): Resource {
    if (this.document.format === DocumentFormat.DJVU) {
      return $r('app.color.format_djvu_bg');
    } else if (this.document.format === DocumentFormat.PDF) {
      return $r('app.color.format_pdf_bg');
    }
    return $r('app.color.badge_neutral_bg');
  }

  private getFormatText(): string {
    if (this.document.format === DocumentFormat.DJVU) {
      return 'DjVu';
    } else if (this.document.format === DocumentFormat.PDF) {
      return 'PDF';
    }
    return 'DOC';
  }

  private formatSize(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`;
    } else if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    } else if (bytes < 1024 * 1024 * 1024) {
      return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
    }
    return `${(bytes / (1024 * 1024 * 1024)).toFixed(1)} GB`;
  }
}
