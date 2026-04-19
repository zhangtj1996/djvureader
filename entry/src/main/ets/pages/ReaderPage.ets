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
  @State displayZoomLevel: number = 1.0;
  @State isPinching: boolean = false;

  private documentService: DocumentService = new DocumentService();
  private pdfController: pdfViewManager.PdfController | null = null;
  private fileService: FileService | null = null;
  private progressSaved: boolean = false;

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
  }

  onBackPress(): boolean {
    this.saveProgressToStorage();
    return false;
  }

  aboutToDisappear() {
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

      await this.renderCurrentPage();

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
          Text('←')
            .fontSize(24)
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.saveProgressToStorage();
              router.back();
            })
            .padding(12)

          Text(this.documentName)
            .fontSize(16)
            .fontColor('#FFFFFF')
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .height(56)
        .padding({ left: 8, right: 16 })
        .backgroundColor('#80000000')
      }

      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(48)
            .height(48)
            .color('#2196F3')

          Text('正在加载文档...')
            .fontSize(16)
            .fontColor('#666666')
            .margin({ top: 16 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.errorMessage) {
        Column() {
          Text('⚠️')
            .fontSize(60)

          Text(this.errorMessage)
            .fontSize(16)
            .fontColor('#FF5722')
            .margin({ top: 16 })
            .textAlign(TextAlign.Center)

          Button('返回')
            .margin({ top: 24 })
            .onClick(() => {
              router.back();
            })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .padding({ left: 32, right: 32 })
      } else if (this.isPdfMode) {
        PdfView({
          controller: this.pdfController!,
          pageLayout: pdfService.PageLayout.LAYOUT_SINGLE,
          isContinuous: false,
          showScroll: true,
          pageFit: pdfService.PageFit.FIT_PAGE
        })
        .width('100%')
        .layoutWeight(1)
      } else {
        Stack() {
          if (this.currentPageImage) {
            Image(this.currentPageImage)
              .width('100%')
              .height('100%')
              .objectFit(ImageFit.Contain)
              .scale({
                x: this.displayZoomLevel,
                y: this.displayZoomLevel
              })
              .rotate({ angle: this.readingState.rotation })
              .gesture(
                GestureGroup(GestureMode.Parallel,
                  TapGesture({ count: 1 })
                    .onAction(() => {
                      this.toggleControlBar();
                    }),
                  TapGesture({ count: 2 })
                    .onAction(() => {
                      this.toggleZoomLevel();
                    }),
                  PinchGesture()
                    .onActionStart(() => {
                      this.isPinching = true;
                    })
                    .onActionUpdate((event: GestureEvent) => {
                      const newZoom = this.readingState.zoomLevel * event.scale;
                      this.displayZoomLevel = Math.min(Math.max(newZoom, 0.5), 4.0);
                    })
                    .onActionEnd((event: GestureEvent) => {
                      this.isPinching = false;
                      const finalZoom = this.readingState.zoomLevel * event.scale;
                      this.readingState.zoomLevel = Math.min(Math.max(finalZoom, 0.5), 4.0);
                      this.displayZoomLevel = this.readingState.zoomLevel;
                      this.renderCurrentPage();
                    })
                )
              )
          } else {
            Text('加载页面失败')
              .fontSize(16)
              .fontColor('#999999')
          }
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor('#333333')
      }

      if (this.showControlBar && !this.isLoading && !this.errorMessage) {
        Row() {
          if (!this.isPdfMode) {
            Text('−')
              .fontSize(24)
              .fontColor('#FFFFFF')
              .padding(12)
              .onClick(() => {
                this.zoomOut();
              })
          }

          Text('◀')
            .fontSize(24)
            .fontColor('#FFFFFF')
            .padding(12)
            .onClick(() => {
              this.prevPage();
            })

          Text(`${this.readingState.currentPage} / ${this.readingState.totalPages}`)
            .fontSize(16)
            .fontColor('#FFFFFF')
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
            .onClick(() => {
              this.showPageJumpDialog();
            })

          Text('▶')
            .fontSize(24)
            .fontColor('#FFFFFF')
            .padding(12)
            .onClick(() => {
              this.nextPage();
            })

          if (!this.isPdfMode) {
            Text('+')
              .fontSize(24)
              .fontColor('#FFFFFF')
              .padding(12)
              .onClick(() => {
                this.zoomIn();
              })
          }
        }
        .width('100%')
        .height(56)
        .padding({ left: 16, right: 16 })
        .backgroundColor('#80000000')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#333333')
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

  private async renderCurrentPage(): Promise<void> {
    const decoder = this.documentService.getCurrentDecoder();

    if (!decoder) {
      return;
    }

    try {
      const pageInfo = await decoder.getPageInfo(this.readingState.currentPage);

      const width = Math.round(pageInfo.width * this.readingState.zoomLevel);
      const height = Math.round(pageInfo.height * this.readingState.zoomLevel);

      const renderResult = await decoder.renderPage(
        this.readingState.currentPage,
        width,
        height
      );

      this.currentPageImage = await this.createPixelMapFromBuffer(renderResult);

    } catch (error) {
      console.error('[ReaderPage] 渲染页面失败:', error);
    }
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

  private async goToPage(page: number): Promise<void> {
    if (page < 1 || page > this.readingState.totalPages) {
      return;
    }
    this.onPageChanged(page);
    await this.renderCurrentPage();
  }

  private toggleControlBar(): void {
    this.showControlBar = !this.showControlBar;
  }

  private toggleZoomLevel(): void {
    if (this.readingState.zoomLevel === 1.0) {
      this.readingState.zoomLevel = 2.0;
    } else {
      this.readingState.zoomLevel = 1.0;
    }
    this.displayZoomLevel = this.readingState.zoomLevel;
    this.renderCurrentPage();
  }

  private zoomIn(): void {
    const newZoom = Math.min(this.readingState.zoomLevel + 0.25, 4.0);
    if (newZoom !== this.readingState.zoomLevel) {
      this.readingState.zoomLevel = newZoom;
      this.displayZoomLevel = newZoom;
      this.renderCurrentPage();
    }
  }

  private zoomOut(): void {
    const newZoom = Math.max(this.readingState.zoomLevel - 0.25, 0.5);
    if (newZoom !== this.readingState.zoomLevel) {
      this.readingState.zoomLevel = newZoom;
      this.displayZoomLevel = newZoom;
      this.renderCurrentPage();
    }
  }
}