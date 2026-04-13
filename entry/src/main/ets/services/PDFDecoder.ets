import { IDocumentDecoder } from './DocumentService';
import { DocumentInfo, DocumentFormat, PageInfo } from '../models/DocumentInfo';
import pdf from '@kit.PDFKit';
import image from '@ohos.multimedia.image';

/**
 * PDF 解码器 - 使用 HarmonyOS 原生 PDFKit
 */
export class PDFDecoder implements IDocumentDecoder {
  private pdfDocument: pdf.PdfDocument | null = null;
  private totalPages: number = 0;
  private documentPath: string = '';
  
  /**
   * 打开 PDF 文档
   */
  async openDocument(path: string): Promise<DocumentInfo> {
    try {
      // 加载 PDF 文档
      this.pdfDocument = await pdf.PdfDocument.loadDocument(path, {
        password: ''
      });
      
      this.totalPages = this.pdfDocument.getPageCount();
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
   * 关闭文档
   */
  async closeDocument(): Promise<void> {
    if (this.pdfDocument) {
      this.pdfDocument.close();
      this.pdfDocument = null;
    }
    this.totalPages = 0;
    this.documentPath = '';
  }
  
  /**
   * 获取页面信息
   */
  async getPageInfo(pageNumber: number): Promise<PageInfo> {
    if (!this.pdfDocument) {
      throw new Error('文档未打开');
    }
    
    try {
      const page = this.pdfDocument.getPageByIndex(pageNumber - 1);
      if (!page) {
        throw new Error(`无法获取第 ${pageNumber} 页`);
      }
      
      const size = page.getSize();
      
      const pageInfo = new PageInfo();
      pageInfo.pageNumber = pageNumber;
      pageInfo.width = size.width;
      pageInfo.height = size.height;
      pageInfo.dpi = 72;
      
      return pageInfo;
    } catch (error) {
      const errMsg = error instanceof Error ? error.message : String(error);
      console.error('[PDFDecoder] 获取页面信息失败:', errMsg);
      throw error;
    }
  }
  
  /**
   * 渲染页面为图片
   * 返回 PixelMap 格式的图片数据
   */
  async renderPage(pageNumber: number, width: number, height: number): Promise<image.PixelMap> {
    if (!this.pdfDocument) {
      throw new Error('文档未打开');
    }
    
    try {
      // 获取页面
      const page = this.pdfDocument.getPageByIndex(pageNumber - 1);
      if (!page) {
        throw new Error(`无法获取第 ${pageNumber} 页`);
      }
      
      // 渲染页面为图片
      const pixelMap = await page.render({
        scale: width / page.getSize().width,
        backgroundColor: '#FFFFFF'
      });
      
      return pixelMap;
    } catch (error) {
      const errMsg = error instanceof Error ? error.message : String(error);
      console.error('[PDFDecoder] 渲染页面失败:', errMsg);
      throw new Error(`渲染页面失败: ${errMsg}`);
    }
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