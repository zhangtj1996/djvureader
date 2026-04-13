import { IDocumentDecoder } from './DocumentService';
import { DocumentInfo, DocumentFormat, PageInfo } from '../models/DocumentInfo';
import native from '@kit.NativeKit';

/**
 * Native 文档打开结果
 */
interface NativeOpenResult {
  handle: number;
  pageCount: number;
}

/**
 * Native 页面信息
 */
interface NativePageInfo {
  width: number;
  height: number;
  dpi: number;
}

/**
 * DjVu 解码器 - 通过 NAPI 调用 Native 层 DjVuLibre
 * 
 * Native 实现位于 entry/src/main/cpp/djvu_decoder.cpp
 * 使用 DjVuLibre 库进行 DjVu 文档解码
 */
export class DjVuDecoder implements IDocumentDecoder {
  private documentHandle: number = 0;
  private totalPages: number = 0;
  private documentPath: string = '';
  
  // Native 模块引用
  private nativeModule: Object | null = null;
  
  constructor() {
    // 尝试获取 Native 模块
    try {
      this.nativeModule = native.getContext().getComponent('djvu_native');
    } catch (e) {
      console.error('[DjVuDecoder] 无法获取 Native 模块:', e);
    }
  }
  
  /**
   * 打开 DjVu 文档
   */
  async openDocument(path: string): Promise<DocumentInfo> {
    try {
      // 调用 Native 方法打开文档
      const result = await this.nativeOpenDocument(path);
      
      this.documentHandle = result.handle;
      this.totalPages = result.pageCount;
      this.documentPath = path;
      
      const info = new DocumentInfo();
      info.id = `djvu_${Date.now()}`;
      info.name = path.substring(path.lastIndexOf('/') + 1);
      info.path = path;
      info.pageCount = result.pageCount;
      info.format = DocumentFormat.DJVU;
      info.lastModified = Date.now();
      
      return info;
    } catch (error) {
      const errMsg = error instanceof Error ? error.message : String(error);
      console.error('[DjVuDecoder] 打开文档失败:', errMsg);
      throw new Error(`打开文档失败: ${errMsg}`);
    }
  }
  
  /**
   * 关闭文档
   */
  async closeDocument(): Promise<void> {
    if (this.documentHandle !== 0) {
      try {
        await this.nativeCloseDocument(this.documentHandle);
      } catch (e) {
        console.error('[DjVuDecoder] 关闭文档失败:', e);
      }
      this.documentHandle = 0;
      this.totalPages = 0;
      this.documentPath = '';
    }
  }
  
  /**
   * 获取页面信息
   */
  async getPageInfo(pageNumber: number): Promise<PageInfo> {
    if (this.documentHandle === 0) {
      throw new Error('文档未打开');
    }
    
    const info = await this.nativeGetPageInfo(this.documentHandle, pageNumber);
    
    const pageInfo = new PageInfo();
    pageInfo.pageNumber = pageNumber;
    pageInfo.width = info.width;
    pageInfo.height = info.height;
    pageInfo.dpi = info.dpi;
    
    return pageInfo;
  }
  
  /**
   * 渲染页面为图片
   * 返回 ArrayBuffer 格式的图片数据
   */
  async renderPage(pageNumber: number, width: number, height: number): Promise<ArrayBuffer> {
    if (this.documentHandle === 0) {
      throw new Error('文档未打开');
    }
    
    try {
      const buffer = await this.nativeRenderPage(this.documentHandle, pageNumber, width, height);
      return buffer;
    } catch (error) {
      console.error('[DjVuDecoder] 渲染页面失败:', error);
      throw error;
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
    return format === DocumentFormat.DJVU;
  }
  
  // ========== Native 方法接口 ==========
  
  /**
   * Native 方法：打开文档
   */
  private async nativeOpenDocument(path: string): Promise<NativeOpenResult> {
    if (!this.nativeModule) {
      throw new Error('Native 模块未初始化');
    }
    
    try {
      // 调用 Native 模块的 openDocument 方法
      const result = await (this.nativeModule as any).openDocument(path) as NativeOpenResult;
      console.log('[DjVuDecoder] Native 打开文档成功:', result);
      return result;
    } catch (error) {
      console.error('[DjVuDecoder] Native 打开文档失败:', error);
      throw error;
    }
  }
  
  /**
   * Native 方法：关闭文档
   */
  private async nativeCloseDocument(handle: number): Promise<void> {
    if (!this.nativeModule) {
      return;
    }
    
    try {
      await (this.nativeModule as any).closeDocument(handle);
      console.log('[DjVuDecoder] Native 关闭文档成功');
    } catch (error) {
      console.error('[DjVuDecoder] Native 关闭文档失败:', error);
    }
  }
  
  /**
   * Native 方法：获取页面信息
   */
  private async nativeGetPageInfo(handle: number, pageNumber: number): Promise<NativePageInfo> {
    if (!this.nativeModule) {
      throw new Error('Native 模块未初始化');
    }
    
    try {
      const info = await (this.nativeModule as any).getPageInfo(handle, pageNumber) as NativePageInfo;
      console.log('[DjVuDecoder] Native 获取页面信息成功:', info);
      return info;
    } catch (error) {
      console.error('[DjVuDecoder] Native 获取页面信息失败:', error);
      throw error;
    }
  }
  
  /**
   * Native 方法：渲染页面
   */
  private async nativeRenderPage(
    handle: number,
    pageNumber: number,
    width: number,
    height: number
  ): Promise<ArrayBuffer> {
    if (!this.nativeModule) {
      throw new Error('Native 模块未初始化');
    }
    
    try {
      const buffer = await (this.nativeModule as any).renderPage(handle, pageNumber, width, height) as ArrayBuffer;
      console.log('[DjVuDecoder] Native 渲染页面成功, 大小:', buffer.byteLength);
      return buffer;
    } catch (error) {
      console.error('[DjVuDecoder] Native 渲染页面失败:', error);
      throw error;
    }
  }
}