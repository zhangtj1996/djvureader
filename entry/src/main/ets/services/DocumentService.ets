import { DocumentInfo, DocumentFormat, PageInfo } from '../models/DocumentInfo';

/**
 * 文档解码服务接口
 */
export interface IDocumentDecoder {
  /**
   * 打开文档
   */
  openDocument(path: string): Promise<DocumentInfo>;
  
  /**
   * 关闭文档
   */
  closeDocument(): Promise<void>;
  
  /**
   * 获取页面信息
   */
  getPageInfo(pageNumber: number): Promise<PageInfo>;
  
  /**
   * 渲染页面为图片
   */
  renderPage(pageNumber: number, width: number, height: number): Promise<ArrayBuffer>;
  
  /**
   * 获取总页数
   */
  getTotalPages(): number;
  
  /**
   * 是否支持该格式
   */
  isSupported(format: DocumentFormat): boolean;
}

/**
 * 文档服务 - 统一管理文档解码器
 */
export class DocumentService {
  private decoders: Map<DocumentFormat, IDocumentDecoder> = new Map();
  private currentDecoder: IDocumentDecoder | null = null;
  private currentDocument: DocumentInfo | null = null;
  
  /**
   * 注册解码器
   */
  registerDecoder(decoder: IDocumentDecoder): void {
    const formats = [DocumentFormat.DJVU, DocumentFormat.PDF];
    formats.forEach(format => {
      if (decoder.isSupported(format)) {
        this.decoders.set(format, decoder);
      }
    });
  }
  
  /**
   * 打开文档
   */
  async openDocument(path: string): Promise<DocumentInfo> {
    const format = this.detectFormat(path);
    const decoder = this.decoders.get(format);
    
    if (!decoder) {
      throw new Error(`不支持的文档格式: ${format}`);
    }
    
    // 关闭当前文档
    if (this.currentDecoder) {
      await this.currentDecoder.closeDocument();
    }
    
    this.currentDecoder = decoder;
    this.currentDocument = await decoder.openDocument(path);
    
    return this.currentDocument;
  }
  
  /**
   * 关闭文档
   */
  async closeDocument(): Promise<void> {
    if (this.currentDecoder) {
      await this.currentDecoder.closeDocument();
      this.currentDecoder = null;
      this.currentDocument = null;
    }
  }
  
  /**
   * 获取当前文档
   */
  getCurrentDocument(): DocumentInfo | null {
    return this.currentDocument;
  }
  
  /**
   * 获取当前解码器
   */
  getCurrentDecoder(): IDocumentDecoder | null {
    return this.currentDecoder;
  }
  
  /**
   * 检测文档格式
   */
  private detectFormat(path: string): DocumentFormat {
    const lowerPath = path.toLowerCase();
    if (lowerPath.endsWith('.djvu') || lowerPath.endsWith('.djv')) {
      return DocumentFormat.DJVU;
    } else if (lowerPath.endsWith('.pdf')) {
      return DocumentFormat.PDF;
    }
    return DocumentFormat.UNKNOWN;
  }
  
  /**
   * 检查格式是否支持
   */
  isFormatSupported(format: DocumentFormat): boolean {
    return this.decoders.has(format);
  }
}
