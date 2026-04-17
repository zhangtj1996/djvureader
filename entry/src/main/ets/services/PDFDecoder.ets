import { IDocumentDecoder } from './DocumentService';
import { DocumentInfo, DocumentFormat, PageInfo } from '../models/DocumentInfo';
import { pdfViewManager } from '@kit.PDFKit';
import pdfService from '@hms.officeservice.pdfservice';
import image from '@ohos.multimedia.image';

/**
 * PDF 解码器 - 使用 HarmonyOS PDFKit
 */
export class PDFDecoder implements IDocumentDecoder {
  private pdfController: pdfViewManager.PdfController | null = null;
  private totalPages: number = 0;
  private documentPath: string = '';
  
  /**
   * 打开 PDF 文档
   */
  async openDocument(path: string): Promise<DocumentInfo> {
    try {
      // 创建 PdfController
      this.pdfController = new pdfViewManager.PdfController();
      
      // 加载文档
      const parseResult = await this.pdfController.loadDocument(path);
      
      // 检查解析结果
      if (parseResult !== pdfService.ParseResult.PARSE_SUCCESS) {
        const errorMsg = this.getParseErrorMessage(parseResult);
        throw new Error(`加载 PDF 失败: ${errorMsg}`);
      }
      
      this.totalPages = this.pdfController.getPageCount();
      this.documentPath = path;
      
      const info = new DocumentInfo();
      info.id = `pdf_${Date.now()}`;
      info.name = path.substring(path.lastIndexOf('/') + 1);
      info.path = path;
      info.pageCount = this.totalPages;
      info.format = DocumentFormat.PDF;
      info.lastModified = Date.now();
      
      return info;
    } catch (error) {
      const errMsg = error instanceof Error ? error.message : String(error);
      console.error('[PDFDecoder] 打开文档失败:', errMsg);
      throw new Error(`打开 PDF 文档失败: ${errMsg}`);
    }
  }
  
  /**
   * 获取解析错误的描述信息
   */
  private getParseErrorMessage(result: pdfService.ParseResult): string {
    switch (result) {
      case pdfService.ParseResult.PARSE_ERROR_FILE:
        return '文件错误';
      case pdfService.ParseResult.PARSE_ERROR_FORMAT:
        return '格式错误';
      case pdfService.ParseResult.PARSE_ERROR_PASSWORD:
        return '密码错误';
      case pdfService.ParseResult.PARSE_ERROR_HANDLER:
        return '处理器错误';
      case pdfService.ParseResult.PARSE_ERROR_CERT:
        return '证书错误';
      default:
        return '未知错误';
    }
  }
  
  /**
   * 关闭文档
   */
  async closeDocument(): Promise<void> {
    if (this.pdfController) {
      this.pdfController.releaseDocument();
      this.pdfController = null;
    }
    this.totalPages = 0;
    this.documentPath = '';
  }
  
  /**
   * 获取页面信息
   */
  async getPageInfo(pageNumber: number): Promise<PageInfo> {
    const pageInfo = new PageInfo();
    pageInfo.pageNumber = pageNumber;
    // PDF 默认 A4 尺寸 (72 DPI)
    pageInfo.width = 595;
    pageInfo.height = 842;
    pageInfo.dpi = 72;
    return pageInfo;
  }
  
  /**
   * 渲染页面为图片
   */
  async renderPage(pageNumber: number, width: number, height: number): Promise<ArrayBuffer> {
    if (!this.pdfController) {
      throw new Error('PDF 文档未打开');
    }
    
    try {
      // 获取页面 PixelMap (页码从0开始)
      const pixelMap = await this.pdfController.getPagePixelMap(pageNumber - 1, true);
      
      // 将 PixelMap 转换为 ArrayBuffer (PNG 格式)
      const buffer = await this.pixelMapToArrayBuffer(pixelMap);
      
      return buffer;
    } catch (error) {
      const errMsg = error instanceof Error ? error.message : String(error);
      console.error('[PDFDecoder] 渲染页面失败:', errMsg);
      throw new Error(`渲染页面失败: ${errMsg}`);
    }
  }
  
  /**
   * 将 PixelMap 转换为 ArrayBuffer (PNG 格式)
   */
  private async pixelMapToArrayBuffer(pixelMap: image.PixelMap): Promise<ArrayBuffer> {
    const imagePackerApi = image.createImagePacker();
    const packOptions: image.PackingOption = {
      format: 'image/png',
      quality: 100
    };
    
    const data = await imagePackerApi.packing(pixelMap, packOptions);
    
    // 创建 ArrayBuffer 副本
    const buffer = new ArrayBuffer(data.byteLength);
    const uint8Array = new Uint8Array(buffer);
    uint8Array.set(new Uint8Array(data));
    
    return buffer;
  }
  
  /**
   * 获取总页数
   */
  getTotalPages(): number {
    return this.totalPages;
  }
  
  /**
   * 是否支持该格式
   */
  isSupported(format: DocumentFormat): boolean {
    return format === DocumentFormat.PDF;
  }
}