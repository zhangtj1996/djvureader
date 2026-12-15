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
      throw new Error('删除文档失败');
    }
  }

  /**
   * 选择文件（支持批量）
   */
  async selectFiles(maxCount: number): Promise<string[]> {
    const importedPaths: string[] = [];
    try {
      const documentSelectOptions = new picker.DocumentSelectOptions();
      documentSelectOptions.maxSelectNumber = maxCount;

      const documentPicker = new picker.DocumentViewPicker();
      const uris = await documentPicker.select(documentSelectOptions);

      if (uris && uris.length > 0) {
        for (const uri of uris) {
          const path = await this.importUri(uri);
          if (path) {
            importedPaths.push(path);
          }
        }
      }
    } catch (error) {
      console.error('[FileService] 选择文件失败:', error);
    }
    return importedPaths;
  }

  /**
   * 导入单个 URI 到应用文件目录
   */
  private async importUri(uri: string): Promise<string | null> {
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

  /**
   * 将 content:// URI 的内容复制到应用文件目录
   */
  private async copyContentUriToFile(uri: string): Promise<string | null> {
    try {
      // 提取文件名
      const segments = uri.split('/');
      let fileName = segments[segments.length - 1];

      // 先复制到临时文件，再根据内容确定后缀（与 EntryAbility 保持一致）
      const tempFileName = `temp_${Date.now()}`;
      const tempPath = `${this.context.filesDir}/${tempFileName}`;

      // 使用 fs.openSync 打开 content:// URI
      const srcFile = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const srcFd = srcFile.fd;

      // 创建临时文件
      const destFile = fs.openSync(tempPath, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE);
      const destFd = destFile.fd;

      // 复制文件内容
      const bufferSize = 4096;
      let totalRead: number = 0;

      while (true) {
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

      // 检查文件名是否有正确的后缀
      const lowerName = fileName.toLowerCase();
      if (!fileName || !fileName.includes('.') || (!lowerName.endsWith('.pdf') && !lowerName.endsWith('.djvu') && !lowerName.endsWith('.djv'))) {
        // 读取文件头判断格式
        const format = this.detectFileFormatByContent(tempPath);
        const extension = format === 'pdf' ? '.pdf' : (format === 'djvu' ? '.djvu' : '.pdf');

        // 使用原始文件名（如果有）或生成新文件名
        if (!fileName || fileName.includes('.') === false) {
          fileName = `document_${Date.now()}${extension}`;
        } else {
          fileName = fileName + extension;
        }

        console.info('[FileService] 检测到文件格式:', format, ', 最终文件名:', fileName);
      }

      // 重命名临时文件为最终文件名
      const finalPath = `${this.context.filesDir}/${fileName}`;
      if (tempPath !== finalPath) {
        try {
          // 如果目标文件已存在，先删除
          if (fs.accessSync(finalPath)) {
            fs.unlinkSync(finalPath);
          }
        } catch (e) {
          // 文件不存在，忽略
        }
        fs.renameSync(tempPath, finalPath);
        console.info('[FileService] 重命名临时文件为:', finalPath);
      }

      console.info('[FileService] 文件已复制到:', finalPath, '大小:', totalRead);
      return finalPath;
    } catch (error) {
      console.error('[FileService] 复制文件失败:', error);
      return null;
    }
  }

  /**
   * 通过文件内容检测文件格式
   */
  private detectFileFormatByContent(filePath: string): string {
    try {
      const file = fs.openSync(filePath, fs.OpenMode.READ_ONLY);
      const headerBuffer = new ArrayBuffer(8);
      const readCount = fs.readSync(file.fd, headerBuffer, { offset: 0, length: 8 });
      fs.closeSync(file);

      if (readCount < 4) {
        return 'unknown';
      }

      const bytes = new Uint8Array(headerBuffer);

      // PDF 文件头: %PDF
      if (bytes[0] === 0x25 && bytes[1] === 0x50 && bytes[2] === 0x44 && bytes[3] === 0x46) {
        return 'pdf';
      }

      // DjVu 文件头: AT&T (0x41 0x54 0x26 0x54)
      if (bytes[0] === 0x41 && bytes[1] === 0x54 && bytes[2] === 0x26 && bytes[3] === 0x54) {
        return 'djvu';
      }

      return 'unknown';
    } catch (e) {
      console.error('[FileService] 检测文件格式失败:', e);
      return 'unknown';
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
