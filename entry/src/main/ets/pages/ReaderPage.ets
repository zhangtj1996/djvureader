import { ReadingState } from '../models/DocumentInfo';
import { DocumentService } from '../services/DocumentService';
import { DjVuDecoder } from '../services/DjVuDecoder';
import { PDFDecoder } from '../services/PDFDecoder';
import { FileService } from '../services/FileService';
import router from '@ohos.router';
import image from '@ohos.multimedia.image';
import imagePixelMap from '@ohos.multimedia.image';
import { pdfViewManager, PdfView } from '@kit.PDFKit';
import pdfService from '@hms.officeservice.pdfservice';
import common from '@ohos.app.ability.common';
import promptAction from '@ohos.promptAction';
import display from '@ohos.display';
import { window } from '@kit.ArkUI';

const PREVIEW_RENDER_WIDTH = 900;

@Entry
@Component
struct ReaderPage {
  @State documentPath: string = '';
  @State documentName: string = '';
  @State readingState: ReadingState = new ReadingState();
  @State currentPageImage: imagePixelMap.PixelMap | null = null;
  @State isLoading: boolean = true;
  @State errorMessage: string = '';
  @State showControlBar: boolean = true;
  @State isPdfMode: boolean = false;
  @StorageLink('refreshCounter') refreshCounter: number = 0;
  @State offsetX: number = 0;
  @State offsetY: number = 0;
  @State isLandscape: boolean = false;
  @State cutoutTop: number = 0;
  @State cutoutBottom: number = 0;
  @State cutoutLeft: number = 0;
  @State cutoutRight: number = 0;
  private lastOffsetX: number = 0;
  private lastOffsetY: number = 0;
  private lastZoomLevel: number = 1.0;
  private fitZoomLevel: number = 1.0;
  private renderToken: number = 0;
  private appliedSeq: number = 0;
  private pendingPage: number = 0;
  private pendingMaxWidth: number = 0;
  private isRendering: boolean = false;
  private suppressTapToggle: boolean = false;
  private pdfTouchStartX: number = 0;
  private pdfTouchStartY: number = 0;
  private pdfTouchLastX: number = 0;
  private pdfTouchLastY: number = 0;
  private pdfTouchStartTime: number = 0;
  private pdfTouchMulti: boolean = false;

  private documentService: DocumentService = new DocumentService();
  private pdfController: pdfViewManager.PdfController | null = null;
  private fileService: FileService | null = null;
  private progressSaved: boolean = false;
  private windowObj: window.Window | null = null;
  private avoidAreaChangeCallback: ((data: window.AvoidAreaOptions) => void) | null = null;

  aboutToAppear() {
    const params = router.getParams() as Record<string, string>;
    if (params) {
      this.documentPath = params['documentPath'] || '';
      this.documentName = params['documentName'] || '';
    }

    this.isPdfMode = this.documentPath.toLowerCase().endsWith('.pdf');

    const context = getContext(this) as common.UIAbilityContext;
    this.fileService = new FileService(context);

    if (this.isPdfMode) {
      this.initPdfController();
    } else {
      this.initDocumentService();
      this.openDocument();
    }

    const defaultDisplay = display.getDefaultDisplaySync();
    this.isLandscape = defaultDisplay.orientation === display.Orientation.LANDSCAPE;

    display.on('change', () => {
      const d = display.getDefaultDisplaySync();
      this.isLandscape = d.orientation === display.Orientation.LANDSCAPE;
    });

    this.enterImmersive();
  }

  private async enterImmersive(): Promise<void> {
    try {
      const win = await window.getLastWindow(getContext(this));
      this.windowObj = win;
      await win.setWindowLayoutFullScreen(true);
      await win.setWindowSystemBarEnable([]);
      this.updateCutoutAvoidArea(win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT));
      this.avoidAreaChangeCallback = (data: window.AvoidAreaOptions) => {
        if (data.type === window.AvoidAreaType.TYPE_CUTOUT) {
          this.updateCutoutAvoidArea(data.area);
        }
      };
      win.on('avoidAreaChange', this.avoidAreaChangeCallback);
    } catch (error) {
      console.error('[ReaderPage] 设置沉浸式失败:', error);
    }
  }

  private updateCutoutAvoidArea(area: window.AvoidArea): void {
    const uiContext = this.getUIContext();
    this.cutoutTop = uiContext.px2vp(area.topRect.height);
    this.cutoutBottom = uiContext.px2vp(area.bottomRect.height);
    this.cutoutLeft = uiContext.px2vp(area.leftRect.width);
    this.cutoutRight = uiContext.px2vp(area.rightRect.width);
  }

  private async exitImmersive(): Promise<void> {
    if (!this.windowObj) {
      return;
    }
    try {
      await this.windowObj.setWindowSystemBarEnable(['status', 'navigation']);
      await this.windowObj.setWindowLayoutFullScreen(false);
    } catch (error) {
      console.error('[ReaderPage] 恢复系统栏失败:', error);
    }
  }

  onBackPress(): boolean {
    this.saveProgressToStorage();
    return false;
  }

  aboutToDisappear() {
    display.off('change');
    if (this.windowObj && this.avoidAreaChangeCallback) {
      try {
        this.windowObj.off('avoidAreaChange', this.avoidAreaChangeCallback);
      } catch (error) {
        console.error('[ReaderPage] 移除避让区监听失败:', error);
      }
      this.avoidAreaChangeCallback = null;
    }
    this.exitImmersive();
    this.renderToken++;
    this.saveProgressToStorage();
    if (!this.progressSaved) {
      this.fileService?.saveReadingProgress(this.documentPath, this.readingState.currentPage);
      this.progressSaved = true;
    }

    if (this.isPdfMode && this.pdfController) {
      this.pdfController.releaseDocument();
      this.pdfController = null;
    } else if (this.documentService) {
      this.documentService.closeDocument();
    }
  }

  private saveProgressToStorage(): void {
    const currentPage = this.readingState.currentPage;
    const totalPages = this.readingState.totalPages;
    const docPath = this.documentPath;
    if (docPath && currentPage > 0) {
      AppStorage.setOrCreate('lastReadDocPath', docPath);
      AppStorage.setOrCreate('lastReadPage_' + docPath, currentPage);
      AppStorage.setOrCreate('lastTotalPages_' + docPath, totalPages);
      this.refreshCounter++;
      AppStorage.setOrCreate('refreshCounter', this.refreshCounter);
    }
  }

  private onPageChanged(page: number): void {
    if (this.readingState.currentPage !== page) {
      this.readingState.currentPage = page;
      this.saveProgressToStorage();
    }
  }

  private initPdfController(): void {
    this.pdfController = new pdfViewManager.PdfController();
    this.loadPdfDocument();
  }

  private async loadPdfDocument(): Promise<void> {
    if (!this.documentPath || !this.pdfController) {
      this.errorMessage = '文档路径为空';
      this.isLoading = false;
      return;
    }

    this.isLoading = true;
    this.errorMessage = '';

    try {
      console.info('[ReaderPage] 加载 PDF，路径:', this.documentPath);

      const parseResult = await this.pdfController.loadDocument(this.documentPath);

      if (parseResult !== pdfService.ParseResult.PARSE_SUCCESS) {
        throw new Error(`加载 PDF 失败，错误码: ${parseResult}`);
      }

      const pageCount = this.pdfController.getPageCount();
      this.readingState.totalPages = pageCount;

      if (this.fileService) {
        const lastPage = await this.fileService.getReadingProgress(this.documentPath);
        if (lastPage > 0 && lastPage <= pageCount) {
          this.readingState.currentPage = lastPage;
          this.pdfController.goToPage(lastPage - 1);
        } else {
          this.readingState.currentPage = 1;
        }
      } else {
        this.readingState.currentPage = 1;
      }

      this.pdfController.registerPageChangedListener((pageIndex: number) => {
        this.onPageChanged(pageIndex + 1);
      });

      console.info('[ReaderPage] PDF 加载成功，总页数:', pageCount);
    } catch (error) {
      console.error('[ReaderPage] 打开 PDF 失败:', error);
      this.errorMessage = `打开文档失败: ${error}`;
    } finally {
      this.isLoading = false;
    }
  }

  private initDocumentService(): void {
    const djvuDecoder = new DjVuDecoder();
    this.documentService.registerDecoder(djvuDecoder);

    const pdfDecoder = new PDFDecoder();
    this.documentService.registerDecoder(pdfDecoder);
  }

  private async openDocument(): Promise<void> {
    if (!this.documentPath) {
      this.errorMessage = '文档路径为空';
      this.isLoading = false;
      return;
    }

    this.isLoading = true;
    this.errorMessage = '';

    try {
      const docInfo = await this.documentService.openDocument(this.documentPath);

      this.readingState.totalPages = docInfo.pageCount;

      if (this.fileService) {
        const lastPage = await this.fileService.getReadingProgress(this.documentPath);
        if (lastPage > 0 && lastPage <= docInfo.pageCount) {
          this.readingState.currentPage = lastPage;
        } else {
          this.readingState.currentPage = 1;
        }
      } else {
        this.readingState.currentPage = 1;
      }

      this.renderToken++;
      await this.renderCurrentPage(this.readingState.currentPage, this.renderToken, 0);

    } catch (error) {
      console.error('[ReaderPage] 打开文档失败:', error);
      this.errorMessage = `打开文档失败: ${error}`;
    } finally {
      this.isLoading = false;
    }
  }

  build() {
    Column() {
      if (this.showControlBar) {
        Row() {
          Column() {
            SymbolGlyph($r('sys.symbol.arrow_left'))
              .fontSize(20)
              .fontColor([Color.White])
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor('#33FFFFFF')
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            this.saveProgressToStorage();
            router.back();
          })

          Text(this.documentName)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#FFFFFF')
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ left: 12 })
        }
        .width('100%')
        .height(56 + this.cutoutTop)
        .padding({
          left: 16 + this.cutoutLeft,
          right: 16 + this.cutoutRight,
          top: this.cutoutTop,
          bottom: 0
        })
        .backgroundColor('#CC1A1A1A')
      }

      if (!this.isLandscape) {
        this.buildContent()

        if (this.showControlBar && !this.isLoading && !this.errorMessage) {
          this.buildPortraitControlBar()
        }
      } else {
        Row() {
          this.buildContent()

          if (this.showControlBar && !this.isLoading && !this.errorMessage) {
            this.buildLandscapeControlBar()
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#333333')
  }

  @Builder
  buildContent() {
    if (this.isLoading) {
      Column() {
        LoadingProgress()
          .width(48)
          .height(48)
          .color('#6EA8FF')

        Text($r('app.string.loading_document'))
          .fontSize(15)
          .fontColor('#AAAAAA')
          .margin({ top: 16 })
      }
      .width('100%')
      .height('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
    } else if (this.errorMessage) {
      Column() {
        SymbolGlyph($r('sys.symbol.exclamationmark_triangle'))
          .fontSize(56)
          .fontColor(['#FF6B57'])

        Text(this.errorMessage)
          .fontSize(15)
          .fontColor('#FFB4AB')
          .margin({ top: 16 })
          .textAlign(TextAlign.Center)

        Button($r('app.string.back_button'))
          .fontSize(15)
          .fontColor(Color.White)
          .height(40)
          .padding({ left: 24, right: 24 })
          .backgroundColor('#2459D6')
          .borderRadius(20)
          .margin({ top: 24 })
          .onClick(() => {
            router.back();
          })
      }
      .width('100%')
      .height('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .padding({ left: 16, right: 16 })
    } else if (this.isPdfMode) {
      Stack() {
        PdfView({
          controller: this.pdfController!,
          pageLayout: pdfService.PageLayout.LAYOUT_SINGLE,
          isContinuous: false,
          showScroll: true,
          pageFit: this.isLandscape ? pdfService.PageFit.FIT_WIDTH : pdfService.PageFit.FIT_PAGE
        })
        .width('100%')
        .height('100%')
        .onTouch((event: TouchEvent) => {
          this.handlePdfTouch(event);
        })
      }
      .width('100%')
      .height('100%')
      .layoutWeight(1)
      .gesture(
        TapGesture({ count: 1 })
          .onAction(() => {
            this.toggleControlBar();
          })
      )
    } else {
      Stack() {
        if (this.currentPageImage) {
          Image(this.currentPageImage)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Contain)
            .translate({ x: this.offsetX, y: this.offsetY })
            .scale({
              x: this.readingState.zoomLevel,
              y: this.readingState.zoomLevel
            })
            .rotate({ angle: this.readingState.rotation })
            .gesture(
              GestureGroup(GestureMode.Parallel,
                TapGesture({ count: 1 })
                  .onAction(() => {
                    if (this.suppressTapToggle) {
                      return;
                    }
                    this.toggleControlBar();
                  }),
                TapGesture({ count: 2 })
                  .onAction(() => {
                    this.toggleZoomLevel();
                  }),
                PanGesture()
                  .onActionStart(() => {
                    this.suppressTapToggle = true;
                    this.lastOffsetX = this.offsetX;
                    this.lastOffsetY = this.offsetY;
                  })
                  .onActionUpdate((event: GestureEvent) => {
                    if (this.readingState.zoomLevel > this.fitZoomLevel + 0.01) {
                      this.offsetX = this.lastOffsetX + event.offsetX;
                      this.offsetY = this.lastOffsetY + event.offsetY;
                    }
                  })
                  .onActionEnd((event: GestureEvent) => {
                    if (this.readingState.zoomLevel <= this.fitZoomLevel + 0.01) {
                      const swipeX = event.offsetX;
                      const swipeY = event.offsetY;
                      if (Math.abs(swipeX) > 60 && Math.abs(swipeX) > Math.abs(swipeY)) {
                        if (swipeX < 0) {
                          this.nextPage();
                        } else {
                          this.prevPage();
                        }
                      }
                    }
                  }),
                PinchGesture()
                  .onActionStart(() => {
                    this.suppressTapToggle = true;
                    this.lastOffsetX = this.offsetX;
                    this.lastOffsetY = this.offsetY;
                    this.lastZoomLevel = this.readingState.zoomLevel;
                  })
                  .onActionUpdate((event: GestureEvent) => {
                    const newZoom = this.lastZoomLevel * event.scale;
                    this.readingState.zoomLevel = Math.min(Math.max(newZoom, 0.5), 4.0);
                    this.offsetX = this.lastOffsetX * event.scale;
                    this.offsetY = this.lastOffsetY * event.scale;
                  })
                  .onActionEnd(() => {
                    this.lastOffsetX = this.offsetX;
                    this.lastOffsetY = this.offsetY;
                  })
              )
            )
        } else {
          Text($r('app.string.load_page_failed'))
            .fontSize(16)
            .fontColor('#BBBBBB')
        }
      }
      .width('100%')
      .height('100%')
      .layoutWeight(1)
      .backgroundColor('#333333')
      .onTouch((event: TouchEvent) => {
        if (event.type === TouchType.Down) {
          this.suppressTapToggle = false;
        }
      })
    }
  }

  @Builder
  buildPortraitControlBar() {
    Column() {
      Slider({
        value: this.readingState.currentPage,
        min: 1,
        max: this.readingState.totalPages,
        step: 1,
        style: SliderStyle.OutSet
      })
        .width('100%')
        .height(20)
        .blockColor('#FFFFFF')
        .trackColor('#4DFFFFFF')
        .selectedColor('#6EA8FF')
        .showTips(true)
        .onChange((value: number, mode: SliderChangeMode) => {
          const targetPage = Math.round(value);
          if (this.isPdfMode && this.pdfController) {
            if (targetPage !== this.readingState.currentPage) {
              this.pdfController.goToPage(targetPage - 1);
            }
            return;
          }
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.goToPage(targetPage, 0, true);
          } else if (targetPage !== this.readingState.currentPage) {
            this.goToPage(targetPage, PREVIEW_RENDER_WIDTH, false);
          }
        })

      Row() {
        Column() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(20)
            .fontColor([Color.White])
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor('#33FFFFFF')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.prevPage();
        })

        Text(`${this.readingState.currentPage} / ${this.readingState.totalPages}`)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.showPageJumpDialog();
          })

        Column() {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(20)
            .fontColor([Color.White])
        }
        .width(40)
        .height(40)
        .borderRadius(20)
        .backgroundColor('#33FFFFFF')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.nextPage();
        })

        if (!this.isPdfMode) {
          Column() {
            SymbolGlyph($r('sys.symbol.minus'))
              .fontSize(18)
              .fontColor([Color.White])
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor('#33FFFFFF')
          .justifyContent(FlexAlign.Center)
          .margin({ left: 8 })
          .onClick(() => {
            this.zoomOut();
          })

          Column() {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(18)
              .fontColor([Color.White])
          }
          .width(40)
          .height(40)
          .borderRadius(20)
          .backgroundColor('#33FFFFFF')
          .justifyContent(FlexAlign.Center)
          .margin({ left: 8 })
          .onClick(() => {
            this.zoomIn();
          })
        }
      }
      .width('100%')
      .margin({ top: 6 })
    }
    .width('100%')
    .padding({
      left: 16 + this.cutoutLeft,
      right: 16 + this.cutoutRight,
      top: 12,
      bottom: 12 + this.cutoutBottom
    })
    .backgroundColor('#CC1A1A1A')
    .borderRadius({ topLeft: 20, topRight: 20 })
  }

  @Builder
  buildLandscapeControlBar() {
    Column() {
      Slider({
        value: this.readingState.currentPage,
        min: 1,
        max: this.readingState.totalPages,
        step: 1,
        style: SliderStyle.OutSet,
        direction: Axis.Vertical
      })
        .width(20)
        .layoutWeight(1)
        .blockColor('#FFFFFF')
        .trackColor('#4DFFFFFF')
        .selectedColor('#6EA8FF')
        .showTips(true)
        .onChange((value: number, mode: SliderChangeMode) => {
          const targetPage = Math.round(value);
          if (this.isPdfMode && this.pdfController) {
            if (targetPage !== this.readingState.currentPage) {
              this.pdfController.goToPage(targetPage - 1);
            }
            return;
          }
          if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
            this.goToPage(targetPage, 0, true);
          } else if (targetPage !== this.readingState.currentPage) {
            this.goToPage(targetPage, PREVIEW_RENDER_WIDTH, false);
          }
        })
        .margin({ top: 8, bottom: 8 })

      Text(`${this.readingState.currentPage}/${this.readingState.totalPages}`)
        .fontSize(11)
        .fontColor('#FFFFFF')
        .textAlign(TextAlign.Center)
        .width('100%')
        .onClick(() => {
          this.showPageJumpDialog();
        })

      Column() {
        Column() {
          SymbolGlyph($r('sys.symbol.chevron_left'))
            .fontSize(18)
            .fontColor([Color.White])
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor('#33FFFFFF')
        .justifyContent(FlexAlign.Center)
        .onClick(() => {
          this.prevPage();
        })

        Column() {
          SymbolGlyph($r('sys.symbol.chevron_right'))
            .fontSize(18)
            .fontColor([Color.White])
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor('#33FFFFFF')
        .justifyContent(FlexAlign.Center)
        .margin({ top: 8 })
        .onClick(() => {
          this.nextPage();
        })

        if (!this.isPdfMode) {
          Column() {
            SymbolGlyph($r('sys.symbol.minus'))
              .fontSize(16)
              .fontColor([Color.White])
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor('#33FFFFFF')
          .justifyContent(FlexAlign.Center)
          .margin({ top: 8 })
          .onClick(() => {
            this.zoomOut();
          })

          Column() {
            SymbolGlyph($r('sys.symbol.plus'))
              .fontSize(16)
              .fontColor([Color.White])
          }
          .width(36)
          .height(36)
          .borderRadius(18)
          .backgroundColor('#33FFFFFF')
          .justifyContent(FlexAlign.Center)
          .margin({ top: 8 })
          .onClick(() => {
            this.zoomIn();
          })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Center)
      .margin({ top: 8 })
    }
    .width(64 + this.cutoutRight)
    .height('100%')
    .padding({ left: 0, right: this.cutoutRight, top: 12, bottom: 12 + this.cutoutBottom })
    .backgroundColor('#CC1A1A1A')
    .borderRadius({ topLeft: 20, bottomLeft: 20 })
    .justifyContent(FlexAlign.SpaceEvenly)
  }

  private handlePdfTouch(event: TouchEvent): void {
    if (!this.pdfController) {
      return;
    }
    if (event.type === TouchType.Down) {
      const point = event.touches[0];
      this.pdfTouchStartX = point.x;
      this.pdfTouchStartY = point.y;
      this.pdfTouchLastX = point.x;
      this.pdfTouchLastY = point.y;
      this.pdfTouchStartTime = Date.now();
      this.pdfTouchMulti = event.touches.length > 1;
    } else if (event.type === TouchType.Move) {
      if (event.touches.length > 1) {
        this.pdfTouchMulti = true;
      }
      const point = event.touches[0];
      this.pdfTouchLastX = point.x;
      this.pdfTouchLastY = point.y;
    } else if (event.type === TouchType.Up) {
      if (this.pdfTouchMulti) {
        return;
      }
      const deltaX = this.pdfTouchLastX - this.pdfTouchStartX;
      const deltaY = this.pdfTouchLastY - this.pdfTouchStartY;
      const duration = Date.now() - this.pdfTouchStartTime;
      if (this.pdfController.getPageZoom() <= 1.0 &&
        Math.abs(deltaX) > 60 && Math.abs(deltaX) > Math.abs(deltaY) * 1.5 && duration < 800) {
        if (deltaX < 0) {
          this.nextPage();
        } else {
          this.prevPage();
        }
      }
    }
  }

  private prevPage(): void {
    if (this.readingState.currentPage > 1) {
      if (this.isPdfMode && this.pdfController) {
        this.pdfController.goToPage(this.readingState.currentPage - 2);
      } else {
        this.goToPage(this.readingState.currentPage - 1);
      }
    }
  }

  private nextPage(): void {
    if (this.readingState.currentPage < this.readingState.totalPages) {
      if (this.isPdfMode && this.pdfController) {
        this.pdfController.goToPage(this.readingState.currentPage);
      } else {
        this.goToPage(this.readingState.currentPage + 1);
      }
    }
  }

  private showPageJumpDialog(): void {
    promptAction.showToast({
      message: `当前第 ${this.readingState.currentPage} 页，共 ${this.readingState.totalPages} 页`,
      duration: 2000
    });
  }

  private async renderCurrentPage(page: number, token: number, maxWidth: number): Promise<void> {
    const decoder = this.documentService.getCurrentDecoder();

    if (!decoder) {
      return;
    }

    try {
      const pageInfo = await decoder.getPageInfo(page);
      if (token < this.appliedSeq) {
        return;
      }

      const nativeWidth = Math.round(pageInfo.width);
      const nativeHeight = Math.round(pageInfo.height);
      let renderWidth = nativeWidth;
      let renderHeight = nativeHeight;
      if (maxWidth > 0 && nativeWidth > maxWidth) {
        renderWidth = maxWidth;
        renderHeight = Math.round(nativeHeight * maxWidth / nativeWidth);
      }

      const renderResult = await decoder.renderPage(page, renderWidth, renderHeight);
      if (token < this.appliedSeq) {
        return;
      }

      const pixelMap = await this.createPixelMapFromBuffer(renderResult);
      if (token < this.appliedSeq) {
        return;
      }
      this.appliedSeq = token;
      this.currentPageImage = pixelMap;

      if (this.isLandscape && !this.isPdfMode && nativeWidth > 0) {
        const defaultDisplay = display.getDefaultDisplaySync();
        const displayWidthVp = px2vp(defaultDisplay.width);
        this.fitZoomLevel = displayWidthVp / nativeWidth;
        this.readingState.zoomLevel = this.fitZoomLevel;
      } else {
        this.fitZoomLevel = 1.0;
      }

    } catch (error) {
      console.error('[ReaderPage] 渲染页面失败:', error);
    }
  }

  private requestRender(page: number, maxWidth: number): void {
    this.renderToken++;
    this.pendingPage = page;
    this.pendingMaxWidth = maxWidth;
    this.pumpRender();
  }

  private pumpRender(): void {
    if (this.isRendering || this.pendingPage === 0) {
      return;
    }
    const page = this.pendingPage;
    const maxWidth = this.pendingMaxWidth;
    const token = this.renderToken;
    this.pendingPage = 0;
    this.isRendering = true;
    this.renderCurrentPage(page, token, maxWidth).then(() => {
      this.isRendering = false;
      this.pumpRender();
    }).catch(() => {
      this.isRendering = false;
      this.pumpRender();
    });
  }

  private async createPixelMapFromBuffer(buffer: ArrayBuffer): Promise<imagePixelMap.PixelMap | null> {
    try {
      const imageSource = image.createImageSource(buffer);
      if (!imageSource) {
        console.error('[ReaderPage] createImageSource 返回 null');
        return null;
      }

      const pixelMap = await imageSource.createPixelMap();
      return pixelMap;
    } catch (error) {
      console.error('[ReaderPage] 创建 PixelMap 失败:', error);
      return null;
    }
  }

  private goToPage(page: number, maxWidth: number = 0, saveProgress: boolean = true): void {
    if (page < 1 || page > this.readingState.totalPages) {
      return;
    }
    this.offsetX = 0;
    this.offsetY = 0;
    this.lastOffsetX = 0;
    this.lastOffsetY = 0;
    this.readingState.zoomLevel = 1.0;
    this.readingState.currentPage = page;
    if (saveProgress) {
      this.saveProgressToStorage();
    }
    this.requestRender(page, maxWidth);
  }

  private toggleControlBar(): void {
    this.showControlBar = !this.showControlBar;
  }

  private toggleZoomLevel(): void {
    if (Math.abs(this.readingState.zoomLevel - this.fitZoomLevel) < 0.01) {
      this.readingState.zoomLevel = this.fitZoomLevel * 2;
    } else {
      this.readingState.zoomLevel = this.fitZoomLevel;
      this.offsetX = 0;
      this.offsetY = 0;
      this.lastOffsetX = 0;
      this.lastOffsetY = 0;
    }
  }

  private zoomIn(): void {
    this.readingState.zoomLevel = Math.min(this.readingState.zoomLevel + 0.25, 4.0);
  }

  private zoomOut(): void {
    const newZoom = Math.max(this.readingState.zoomLevel - 0.25, 0.5);
    if (Math.abs(newZoom - this.fitZoomLevel) < 0.01) {
      this.offsetX = 0;
      this.offsetY = 0;
      this.lastOffsetX = 0;
      this.lastOffsetY = 0;
    }
    this.readingState.zoomLevel = newZoom;
  }
}