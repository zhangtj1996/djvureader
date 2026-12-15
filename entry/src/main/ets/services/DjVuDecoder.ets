import { IDocumentDecoder } from './DocumentService';
import { DocumentInfo, DocumentFormat, PageInfo } from '../models/DocumentInfo';
import fs from '@ohos.file.fs';

interface DjVuNativeResult {
  handle: number;
  pageCount: number;
  width: number;
  height: number;
  dpi: number;
}

interface DjVuPageInfoResult {
  width: number;
  height: number;
  dpi: number;
  pageNumber: number;
}

interface DjVuNativeModule {
  openDocument(path: string): Promise<DjVuNativeResult>;
  closeDocument(handle: number): Promise<void>;
  getPageInfo(handle: number, pageIndex: number): Promise<DjVuPageInfoResult>;
  renderPage(handle: number, pageIndex: number, width: number, height: number): Promise<ArrayBuffer>;
  getPageCount(handle: number): Promise<number>;
}

interface NativeModuleWrapper {
  openDocument?(path: string): Promise<DjVuNativeResult>;
  closeDocument?(handle: number): Promise<void>;
  getPageInfo?(handle: number, pageIndex: number): Promise<DjVuPageInfoResult>;
  renderPage?(handle: number, pageIndex: number, width: number, height: number): Promise<ArrayBuffer>;
  getPageCount?(handle: number): Promise<number>;
  default?: NativeModuleWrapper;
}

function parseDjVuPageCount(filePath: string): number {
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
    console.warn('[DjVuDecoder] Failed to parse DjVu page count:', e);
    return 1;
  }
}

export class DjVuDecoder implements IDocumentDecoder {
  private totalPages: number = 0;
  private nativeModule: DjVuNativeModule | null = null;
  private documentHandle: number = 0;

  constructor() {
    console.info('[DjVuDecoder] Initialized');
  }

  private async loadNativeModule(): Promise<DjVuNativeModule | null> {
    try {
      console.info('[DjVuDecoder] Attempting to load native module libdjvu_native.so');
      const mod: NativeModuleWrapper = await import('libdjvu_native.so') as NativeModuleWrapper;
      console.info('[DjVuDecoder] Native module imported, module type:', typeof mod);
      console.info('[DjVuDecoder] Module keys:', Object.keys(mod));
      console.info('[DjVuDecoder] mod.openDocument:', typeof mod.openDocument);
      console.info('[DjVuDecoder] mod.default:', typeof mod.default);
      if (mod.default) {
        console.info('[DjVuDecoder] mod.default.openDocument:', typeof (mod.default as NativeModuleWrapper).openDocument);
      }
      
      let nativeModule: DjVuNativeModule | null = null;
      
      if (mod && typeof mod.openDocument === 'function') {
        nativeModule = mod as DjVuNativeModule;
        console.info('[DjVuDecoder] Direct function access worked');
      } else if (mod && mod.default) {
        console.info('[DjVuDecoder] Trying mod.default');
        console.info('[DjVuDecoder] mod.default type:', typeof mod.default);
        const defaultMod = mod.default as NativeModuleWrapper;
        
        if (typeof mod.default === 'function') {
          console.info('[DjVuDecoder] mod.default is a function, attempting to call it');
          try {
            const initFunc = mod.default as (() => NativeModuleWrapper);
            const initialized: NativeModuleWrapper = initFunc();
            console.info('[DjVuDecoder] Called mod.default(), result type:', typeof initialized);
            if (initialized) {
              console.info('[DjVuDecoder] Called mod.default() has openDocument:', typeof initialized.openDocument === 'function');
            }
            if (initialized && typeof initialized.openDocument === 'function') {
              nativeModule = initialized as DjVuNativeModule;
              console.info('[DjVuDecoder] mod.default() returned valid module');
            }
          } catch (e) {
            console.error('[DjVuDecoder] Failed to call mod.default:', e);
          }
        } else {
          console.info('[DjVuDecoder] mod.default keys:', Object.keys(defaultMod));
          if (defaultMod && typeof defaultMod.openDocument === 'function') {
            nativeModule = defaultMod as DjVuNativeModule;
            console.info('[DjVuDecoder] mod.default function access worked');
          }
        }
      }
      
      if (nativeModule) {
        console.info('[DjVuDecoder] Native module loaded successfully');
        return nativeModule;
      }
      
      console.warn('[DjVuDecoder] Could not find openDocument function in module');
      return null;
    } catch (e) {
      console.error('[DjVuDecoder] Native module loading failed with error:', e);
      console.error('[DjVuDecoder] Error message:', (e as Error).message);
      console.error('[DjVuDecoder] Error stack:', (e as Error).stack);
      return null;
    }
  }

  async openDocument(path: string): Promise<DocumentInfo> {
    if (!this.nativeModule) {
      console.info('[DjVuDecoder] Native module not loaded, attempting to load...');
      this.nativeModule = await this.loadNativeModule();
    }
    
    this.totalPages = parseDjVuPageCount(path);

    if (this.nativeModule) {
      try {
        console.info('[DjVuDecoder] Calling native openDocument with path:', path);
        const result = await this.nativeModule.openDocument(path);
        console.info('[DjVuDecoder] Native openDocument returned:', JSON.stringify(result));
        
        this.documentHandle = Number(result.handle) || 0;
        
        if (result.pageCount !== undefined && result.pageCount !== null && Number(result.pageCount) > 0) {
          this.totalPages = Number(result.pageCount);
          console.info('[DjVuDecoder] Got pageCount from result.pageCount:', this.totalPages);
        } else if (this.documentHandle > 0) {
          this.totalPages = await this.nativeModule.getPageCount(this.documentHandle);
          console.info('[DjVuDecoder] Got pageCount from getPageCount:', this.totalPages);
        }
        
        if (this.totalPages <= 0) {
          this.totalPages = 1;
        }
        
        console.info('[DjVuDecoder] Opened with native, handle:', this.documentHandle, 'pages:', this.totalPages);
      } catch (e) {
        console.error('[DjVuDecoder] Native openDocument failed with error:', e);
        console.error('[DjVuDecoder] Error message:', (e as Error).message);
        this.nativeModule = null;
      }
    } else {
      console.warn('[DjVuDecoder] Using fallback, native module not available, estimated pages:', this.totalPages);
    }

    const info = new DocumentInfo();
    info.id = `djvu_${Date.now()}`;
    info.name = path.substring(path.lastIndexOf('/') + 1);
    info.path = path;
    info.pageCount = this.totalPages;
    info.format = DocumentFormat.DJVU;
    info.lastModified = Date.now();

    return info;
  }

  async closeDocument(): Promise<void> {
    if (this.nativeModule && this.documentHandle > 0) {
      try {
        await this.nativeModule.closeDocument(this.documentHandle);
      } catch (e) {
        console.warn('[DjVuDecoder] Native close failed:', e);
      }
    }
    this.documentHandle = 0;
    this.totalPages = 0;
    this.nativeModule = null;
  }

  async getPageInfo(pageNumber: number): Promise<PageInfo> {
    const pageInfo = new PageInfo();
    pageInfo.pageNumber = pageNumber;
    
    if (this.nativeModule && this.documentHandle > 0) {
      try {
        const info = await this.nativeModule.getPageInfo(this.documentHandle, pageNumber - 1);
        pageInfo.width = info.width;
        pageInfo.height = info.height;
        pageInfo.dpi = info.dpi;
        console.info('[DjVuDecoder] Got page info from native:', info.width, 'x', info.height);
        return pageInfo;
      } catch (e) {
        console.warn('[DjVuDecoder] Native getPageInfo failed:', e);
      }
    }
    
    pageInfo.width = 595;
    pageInfo.height = 842;
    pageInfo.dpi = 300;
    return pageInfo;
  }

  async renderPage(pageNumber: number, width: number, height: number): Promise<ArrayBuffer> {
    if (this.nativeModule && this.documentHandle > 0) {
      try {
        console.info('[DjVuDecoder] Calling native renderPage for page', pageNumber, 'handle', this.documentHandle, 'size', width, 'x', height);
        const buffer = await this.nativeModule.renderPage(
          this.documentHandle,
          pageNumber - 1,
          width,
          height
        );
        console.info('[DjVuDecoder] Native renderPage returned buffer of size', buffer.byteLength);
        if (buffer.byteLength > 54) {
          const isGrayCheck = this.checkIfGrayBuffer(buffer);
          console.info('[DjVuDecoder] Buffer appears gray:', isGrayCheck);
        }
        return buffer;
      } catch (e) {
        console.error('[DjVuDecoder] Native render failed with error:', e);
        console.error('[DjVuDecoder] Error message:', (e as Error).message);
      }
    } else {
      console.warn('[DjVuDecoder] Native module not available or invalid handle, using fallback. nativeModule:', this.nativeModule !== null, 'handle:', this.documentHandle);
    }

    // Fallback: 返回BMP格式的灰色图像以便 createImageSource 解码
    // 确保宽高至少为1
    const w = Math.max(1, width);
    const h = Math.max(1, height);
    // BMP 行必须4字节对齐
    const rowSize = Math.ceil(w * 3 / 4) * 4;
    const pixelDataSize = rowSize * h;
    const bmpSize = 54 + pixelDataSize;
    const buffer = new ArrayBuffer(bmpSize);
    const bytes = new Uint8Array(buffer);
    const view = new DataView(buffer);
    
    // BMP 文件头 (14 bytes)
    bytes[0] = 0x42; bytes[1] = 0x4D; // 'BM'
    view.setUint32(2, bmpSize, true);   // file size
    view.setUint32(6, 0, true);        // reserved
    view.setUint32(10, 54, true);      // pixel data offset
    
    // BMP 信息头 (40 bytes)
    view.setUint32(14, 40, true);       // header size
    view.setInt32(18, w, true);        // width
    view.setInt32(22, h, true);        // height (positive = bottom-up)
    view.setUint16(26, 1, true);       // planes
    view.setUint16(28, 24, true);      // bits per pixel
    view.setUint32(30, 0, true);       // compression (none)
    view.setUint32(34, pixelDataSize, true); // image size
    view.setInt32(38, 2835, true);     // x pixels per meter (72 DPI)
    view.setInt32(42, 2835, true);     // y pixels per meter (72 DPI)
    view.setUint32(46, 0, true);       // colors used
    view.setUint32(50, 0, true);       // important colors
    
    // 像素数据: 灰色 BGR (BMP是上下翻转的)
    const gray = 200;
    for (let y = 0; y < h; y++) {
      const rowStart = 54 + y * rowSize;
      for (let x = 0; x < w; x++) {
        const pixelIdx = rowStart + x * 3;
        bytes[pixelIdx] = gray;     // B
        bytes[pixelIdx + 1] = gray; // G
        bytes[pixelIdx + 2] = gray; // R
      }
    }
    
    console.warn('[DjVuDecoder] Using BMP fallback: size', w, 'x', h, 'buffer', bmpSize);
    return buffer;
  }

  private checkIfGrayBuffer(buffer: ArrayBuffer): boolean {
    const bytes = new Uint8Array(buffer);
    if (bytes.length < 54) return false;
    
    const width = new DataView(buffer).getInt32(18, true);
    const height = new DataView(buffer).getInt32(22, true);
    const rowSize = Math.ceil(width * 3 / 4) * 4;
    
    let grayCount = 0;
    let nonGrayCount = 0;
    
    for (let y = 0; y < height && y < 10; y++) {
      for (let x = 0; x < width && x < 10; x++) {
        const idx = 54 + y * rowSize + x * 3;
        if (idx + 2 < bytes.length) {
          const b = bytes[idx];
          const g = bytes[idx + 1];
          const r = bytes[idx + 2];
          if (Math.abs(b - g) < 5 && Math.abs(g - r) < 5 && Math.abs(b - r) < 5) {
            grayCount++;
          } else {
            nonGrayCount++;
          }
        }
      }
    }
    
    return grayCount > 0 && nonGrayCount === 0;
  }

  getTotalPages(): number {
    return this.totalPages;
  }

  getHandle(): number {
    return this.documentHandle;
  }

  isSupported(format: DocumentFormat): boolean {
    return format === DocumentFormat.DJVU;
  }
}
