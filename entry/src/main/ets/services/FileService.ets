import { DocumentInfo, DocumentFormat } from '../models/DocumentInfo';
import fs from '@ohos.file.fs';
import common from '@ohos.app.ability.common';
import picker from '@ohos.file.picker';

/**
 * 文件服务 - 管理文件列表和文件操作
 */
export class FileService {
  private context: common.UIAbilityContext;
  
  constructor(context: common.UIAbilityContext) {
    this.context = context;
  }
  
  /**
   * 获取文档列表
   */
  async getDocumentList(directory?: string): Promise<DocumentInfo[]> {
    const documents: DocumentInfo[] = [];
    
    try {
      // 获取文档目录
      const docDir = directory || this.context.filesDir;
      
      // 列出目录中的文件
      const files = fs.listFileSync(docDir);
      
      for (const fileName of files) {
        const filePath = `${docDir}/${fileName}`;
        const stat = fs.statSync(filePath);
        
        // 只处理文件，不处理目录
        if (stat.isFile()) {
          const format = this.detectFormat(fileName);
          
          // 只添加支持的格式
          if (format !== DocumentFormat.UNKNOWN) {
            const info = new DocumentInfo();
            info.id = `doc_${Date.now()}_${Math.random()}`;
            info.name = fileName;
            info.path = filePath;
            info.size = stat.size;
            info.format = format;
            info.lastModified = stat.mtime;
            
            documents.push(info);
          }
        }
      }
      
      // 按修改时间排序
      documents.sort((a, b) => b.lastModified - a.lastModified);
      
    } catch (error) {
      console.error('[FileService] 获取文档列表失败:', error);
    }
    
    return documents;
  }
  
  /**
   * 选择文件
   */
  async selectFile(): Promise<string | null> {
    try {
      // 使用 FilePicker 选择文件
      const documentSelectOptions = new picker.DocumentSelectOptions();
      documentSelectOptions.maxSelectNumber = 1;
      
      const documentPicker = new picker.DocumentViewPicker();
      const uris = await documentPicker.select(documentSelectOptions);
      
      if (uris && uris.length > 0) {
        return uris[0];
      }
      
      return null;
    } catch (error) {
      console.error('[FileService] 选择文件失败:', error);
      return null;
    }
  }
  
  /**
   * 检测文件格式
   */
  private detectFormat(fileName: string): DocumentFormat {
    const lowerName = fileName.toLowerCase();
    
    if (lowerName.endsWith('.djvu') || lowerName.endsWith('.djv')) {
      return DocumentFormat.DJVU;
    } else if (lowerName.endsWith('.pdf')) {
      return DocumentFormat.PDF;
    }
    
    return DocumentFormat.UNKNOWN;
  }
  
  /**
   * 格式化文件大小
   */
  formatFileSize(bytes: number): string {
    if (bytes < 1024) {
      return `${bytes} B`;
    } else if (bytes < 1024 * 1024) {
      return `${(bytes / 1024).toFixed(1)} KB`;
    } else if (bytes < 1024 * 1024 * 1024) {
      return `${(bytes / (1024 * 1024)).toFixed(1)} MB`;
    } else {
      return `${(bytes / (1024 * 1024 * 1024)).toFixed(1)} GB`;
    }
  }
  
  /**
   * 格式化日期
   */
  formatDate(timestamp: number): string {
    const date = new Date(timestamp);
    return `${date.getFullYear()}-${(date.getMonth() + 1).toString().padStart(2, '0')}-${date.getDate().toString().padStart(2, '0')}`;
  }
}
