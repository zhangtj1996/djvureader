import { DocumentInfo, DocumentFormat } from '../models/DocumentInfo';
import fs from '@ohos.file.fs';
import common from '@ohos.app.ability.common';
import picker from '@ohos.file.picker';
import { fileUri } from '@kit.CoreFileKit';
import pdfService from '@hms.officeservice.pdfservice';
import preferences from '@ohos.data.preferences';

const PREFS_NAME = 'reading_progress';
const PREFS_KEY_PREFIX = 'page_';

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
      const docDir = directory || this.context.filesDir;
      const files = fs.listFileSync(docDir);
      const prefs = await preferences.getPreferences(this.context, PREFS_NAME);
      
      for (const fileName of files) {
        const filePath = `${docDir}/${fileName}`;
        const stat = fs.statSync(filePath);
        
        if (stat.isFile()) {
          const format = this.detectFormat(fileName);
          
          if (format !== DocumentFormat.UNKNOWN) {
            const info = new DocumentInfo();
            info.id = `doc_${Date.now()}_${Math.random()}`;
            info.name = fileName;
            info.path = filePath;
            info.size = stat.size;
            info.format = format;
            info.lastModified = stat.mtime;
            
            // 读取 PDF 总页数
            if (format === DocumentFormat.PDF) {
              try {
                const pdfDoc = new pdfService.PdfDocument();
                const result = pdfDoc.loadDocument(filePath);
                if (result === pdfService.ParseResult.PARSE_SUCCESS) {
                  info.pageCount = pdfDoc.getPageCount();
                }
                pdfDoc.releaseDocument();
              } catch (e) {
                console.warn('[FileService] 读取 PDF 页数失败:', e);
              }
            }
            
            // 读取 DjVu 总页数
            if (format === DocumentFormat.DJVU) {
              try {
                info.pageCount = this.parseDjVuPageCount(filePath);
              } catch (e) {
                console.warn('[FileService] 读取 DjVu 页数失败:', e);
                info.pageCount = 1;
              }
            }
            
            // 读取上次阅读进度
            const key = PREFS_KEY_PREFIX + filePath;
            info.lastReadPage = await prefs.get(key, 0) as number;
            
            documents.push(info);
          }
        }
      }
      
      documents.sort((a, b) => b.lastModified - a.lastModified);
      
    } catch (error) {
      console.error('[FileService] 获取文档列表失败:', error);
    }
    
    return documents;
  }
  
  async saveReadingProgress(filePath: string, page: number): Promise<void> {
    try {
      const prefs = await preferences.getPreferences(this.context, PREFS_NAME);
      await prefs.put(PREFS_KEY_PREFIX + filePath, page);
      await prefs.flush();
    } catch (e) {
      console.error('[FileService] 保存阅读进度失败:', e);
    }
  }
  
  async getReadingProgress(filePath: string): Promise<number> {
    try {
      const prefs = await preferences.getPreferences(this.context, PREFS_NAME);
      return await prefs.get(PREFS_KEY_PREFIX + filePath, 0) as number;
    } catch (e) {
      console.error('[FileService] 读取阅读进度失败:', e);
      return 0;
    }
  }

  /**
   * 删除文档
   */
  async deleteDocument(filePath: string): Promise<void> {
    try {
      fs.unlinkSync(filePath);
      console.info('[FileService] 删除文档成功:', filePath);
    } catch (e) {
      console.error('[FileService] 删除文档失败:', e);
    }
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
        const uri = uris[0];
        console.info('[FileService] 选择文件 URI:', uri);
        
        // 如果是 file:// 路径，使用 fileUri 转换为沙箱路径
        if (uri.startsWith('file://')) {
          try {
            const sandboxPath = new fileUri.FileUri(uri).path;
            console.info('[FileService] file:// URI 转换为沙箱路径:', sandboxPath);
            // 如果文件已在 filesDir 内，直接返回
            if (sandboxPath.startsWith(this.context.filesDir)) {
              return sandboxPath;
            }
            // 否则复制到 filesDir，使其出现在列表中
            const fileName = sandboxPath.substring(sandboxPath.lastIndexOf('/') + 1);
            const destPath = `${this.context.filesDir}/${fileName}`;
            fs.copyFileSync(sandboxPath, destPath);
            console.info('[FileService] 文件已复制到 filesDir:', destPath);
            return destPath;
          } catch (e) {
            console.warn('[FileService] URI 转换/复制失败:', e);
          }
        }
        
        // 如果是 content:// URI，尝试复制到应用目录
        if (uri.startsWith('content://')) {
          const copiedPath = await this.copyContentUriToFile(uri);
          if (copiedPath) {
            return copiedPath;
          }
        }
        
        // 返回原始 URI
        return uri;
      }
      
      return null;
    } catch (error) {
      console.error('[FileService] 选择文件失败:', error);
      return null;
    }
  }

  /**
   * 将 content:// URI 的内容复制到应用文件目录
   */
  private async copyContentUriToFile(uri: string): Promise<string | null> {
    try {
      // 提取文件名
      const segments = uri.split('/');
      let fileName = segments[segments.length - 1];
      
      // 如果文件名无效，生成一个唯一名称
      if (!fileName || !fileName.includes('.')) {
        fileName = `temp_document_${Date.now()}.pdf`;
      }
      
      const destPath = `${this.context.filesDir}/${fileName}`;
      
      // 使用 fs.openSync 打开 content:// URI
      const srcFile = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const srcFd = srcFile.fd;
      
      // 获取文件大小
      let fileSize: number = 0;
      try {
        const statInfo = fs.statSync(uri);
        fileSize = statInfo.size;
      } catch (e) {
        console.warn('[FileService] 无法获取文件大小，使用默认大小');
        fileSize = 1024 * 1024; // 默认 1MB
      }
      
      // 创建目标文件
      const destFile = fs.openSync(destPath, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE);
      const destFd = destFile.fd;
      
      // 复制文件内容
      const bufferSize = 4096;
      let totalRead: number = 0;
      
      while (totalRead < fileSize) {
        const buffer = new ArrayBuffer(bufferSize);
        const readLen = fs.readSync(srcFd, buffer);
        if (readLen > 0) {
          fs.writeSync(destFd, buffer, { offset: 0, length: readLen });
          totalRead = totalRead + readLen;
        } else {
          break;
        }
      }
      
      // 关闭文件
      fs.closeSync(srcFile);
      fs.closeSync(destFile);
      
      console.info('[FileService] 文件已复制到:', destPath, '大小:', totalRead);
      return destPath;
    } catch (error) {
      console.error('[FileService] 复制文件失败:', error);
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
   * 解析 DjVu 文件页数
   */
  private parseDjVuPageCount(filePath: string): number {
    try {
      const file = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
      const stat = fs.statSync(filePath);
      const fileSize = stat.size;

      if (fileSize < 20) {
        fs.closeSync(file);
        return 1;
      }

      const headerBuffer = new ArrayBuffer(64);
      const readCount = fs.readSync(file.fd, headerBuffer, { offset: 0, length: 64 });
      fs.closeSync(file);

      if (readCount < 12) {
        return 1;
      }

      const bytes = new Uint8Array(headerBuffer);

      // IFF format: AT&T
      if (bytes[0] === 0x41 && bytes[1] === 0x54 && bytes[2] === 0x26 && bytes[3] === 0x54) {
        let formCount = 0;
        for (let i = 4; i < readCount - 12; i++) {
          if (bytes[i] === 0x46 && bytes[i + 1] === 0x4F && bytes[i + 2] === 0x52 && bytes[i + 3] === 0x4D) {
            if (i + 8 <= readCount) {
              const formType = String.fromCharCode(bytes[i + 4], bytes[i + 5], bytes[i + 6], bytes[i + 7]);
              if (formType === 'DJVU') {
                formCount++;
              }
            }
          }
        }
        return formCount > 0 ? formCount : 1;
      }

      // Standard IFF format
      let formCount = 0;
      for (let i = 0; i < readCount - 12; i++) {
        if (bytes[i] === 0x46 && bytes[i + 1] === 0x4F && bytes[i + 2] === 0x52 && bytes[i + 3] === 0x4D) {
          if (i + 8 <= readCount) {
            const formType = String.fromCharCode(bytes[i + 4], bytes[i + 5], bytes[i + 6], bytes[i + 7]);
            if (formType === 'DJVU' || formType === 'DJVI') {
              formCount++;
            }
          }
        }
      }

      return formCount > 0 ? formCount : 1;
    } catch (e) {
      console.warn('[FileService] Failed to parse DjVu page count:', e);
      return 1;
    }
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
