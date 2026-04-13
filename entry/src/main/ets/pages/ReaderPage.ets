import { ReadingState, PageInfo } from '../models/DocumentInfo';
import { DocumentService } from '../services/DocumentService';
import { DjVuDecoder } from '../services/DjVuDecoder';
import { PDFDecoder } from '../services/PDFDecoder';
import { ReaderControlBar } from '../components/ReaderControlBar';
import router from '@ohos.router';
import image from '@ohos.multimedia.image';
import imagePixelMap from '@ohos.multimedia.image';

/**
 * 阅读页面
 */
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
  
  private documentService: DocumentService = new DocumentService();
  private lastTouchTime: number = 0;
  
  aboutToAppear() {
    // 获取路由参数
    const params = router.getParams() as Record<string, string>;
    if (params) {
      this.documentPath = params['documentPath'] || '';
      this.documentName = params['documentName'] || '';
    }
    
    // 初始化文档服务
    this.initDocumentService();
    
    // 打开文档
    this.openDocument();
  }
  
  aboutToDisappear() {
    // 关闭文档
    this.documentService.closeDocument();
  }
  
  build() {
    Stack() {
      // 文档显示区域
      Column() {
        if (this.isLoading) {
          // 加载中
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
          // 错误状态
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
        } else {
          // 页面显示
          Stack() {
            if (this.currentPageImage) {
              Image(this.currentPageImage)
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Contain)
                .scale({
                  x: this.readingState.zoomLevel,
                  y: this.readingState.zoomLevel
                })
                .rotate({ angle: this.readingState.rotation })
                .gesture(
                  GestureGroup(GestureMode.Exclusive,
                    // 单击手势 - 显示/隐藏控制栏
                    TapGesture({ count: 1 })
                      .onAction(() => {
                        this.toggleControlBar();
                      }),
                    // 双击手势 - 缩放
                    TapGesture({ count: 2 })
                      .onAction(() => {
                        if (this.readingState.zoomLevel === 1.0) {
                          this.readingState.zoomLevel = 2.0;
                        } else {
                          this.readingState.zoomLevel = 1.0;
                        }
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
      }
      .width('100%')
      .height('100%')
      
      // 标题栏
      if (this.showControlBar) {
        Row() {
        Button({ type: ButtonType.Circle }) {
          Text('←')
            .fontSize(20)
            .fontColor('#FFFFFF')
        }
        .width(40)
        .height(40)
        .backgroundColor(Color.Transparent)
        .onClick(() => {
          router.back();
        })
          
          Text(this.documentName)
            .fontSize(16)
            .fontColor('#FFFFFF')
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ left: 8, right: 8 })
        }
        .width('100%')
        .height(56)
        .padding({ left: 8, right: 16 })
        .backgroundColor('#80000000')
        .align(Alignment.TopStart)
      }
      
      // 底部控制栏
      if (this.showControlBar && !this.isLoading && !this.errorMessage) {
        Column() {
          Blank()
          
          ReaderControlBar({
            state: $readingState,
            onPageChange: (page: number) => {
              this.goToPage(page);
            },
            onZoomChange: (zoom: number) => {
              this.readingState.zoomLevel = zoom;
            },
            onRotate: () => {
              this.rotatePage();
            }
          })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#333333')
  }
  
  /**
   * 初始化文档服务
   */
  private initDocumentService(): void {
    // 注册 DjVu 解码器
    const djvuDecoder = new DjVuDecoder();
    this.documentService.registerDecoder(djvuDecoder);
    
    // 注册 PDF 解码器
    const pdfDecoder = new PDFDecoder();
    this.documentService.registerDecoder(pdfDecoder);
  }
  
  /**
   * 打开文档
   */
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
      this.readingState.currentPage = 1;
      
      // 渲染第一页
      await this.renderCurrentPage();
      
    } catch (error) {
      console.error('[ReaderPage] 打开文档失败:', error);
      this.errorMessage = `打开文档失败: ${error}`;
    } finally {
      this.isLoading = false;
    }
  }
  
  /**
   * 渲染当前页
   */
  private async renderCurrentPage(): Promise<void> {
    const decoder = this.documentService.getCurrentDecoder();
    
    if (!decoder) {
      return;
    }
    
    try {
      // 获取页面信息
      const pageInfo = await decoder.getPageInfo(this.readingState.currentPage);
      
      // 计算渲染尺寸
      const width = Math.round(pageInfo.width * this.readingState.zoomLevel);
      const height = Math.round(pageInfo.height * this.readingState.zoomLevel);
      
      // 渲染页面 - PDF 直接返回 PixelMap，DjVu 返回 ArrayBuffer
      const renderResult = await decoder.renderPage(
        this.readingState.currentPage,
        width,
        height
      );
      
      // 判断返回类型
      if (this.isPixelMap(renderResult)) {
        // PDF 解码器直接返回 PixelMap
        this.currentPageImage = renderResult as imagePixelMap.PixelMap;
      } else {
        // DjVu 解码器返回 ArrayBuffer，需要转换
        this.currentPageImage = await this.createPixelMapFromBuffer(renderResult as ArrayBuffer);
      }
      
    } catch (error) {
      console.error('[ReaderPage] 渲染页面失败:', error);
    }
  }
  
  /**
   * 判断是否为 PixelMap
   */
  private isPixelMap(value: Object): boolean {
    if (!value) {
      return false;
    }
    const typeStr = JSON.stringify(value);
    return typeStr.includes('PixelMap') || typeStr.includes('pixelMap');
  }
  
  /**
   * 将 ArrayBuffer 转换为 PixelMap
   */
  private async createPixelMapFromBuffer(buffer: ArrayBuffer): Promise<imagePixelMap.PixelMap | null> {
    try {
      const imageSource = image.createImageSource(buffer);
      if (!imageSource) {
        console.error('[ReaderPage] 创建 ImageSource 失败');
        return null;
      }
      
      const pixelMap = await imageSource.createPixelMap();
      return pixelMap;
    } catch (error) {
      console.error('[ReaderPage] 创建 PixelMap 失败:', error);
      return null;
    }
  }
  
  /**
   * 跳转到指定页
   */
  private async goToPage(page: number): Promise<void> {
    if (page < 1 || page > this.readingState.totalPages) {
      return;
    }
    
    this.readingState.currentPage = page;
    await this.renderCurrentPage();
  }
  
  /**
   * 旋转页面
   */
  private rotatePage(): void {
    this.readingState.rotation = (this.readingState.rotation + 90) % 360;
  }
  
  /**
   * 切换控制栏显示
   */
  private toggleControlBar(): void {
    this.showControlBar = !this.showControlBar;
  }
}
