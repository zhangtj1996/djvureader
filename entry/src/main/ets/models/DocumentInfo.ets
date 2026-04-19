/**
 * 文档信息模型
 */
@Observed
export class DocumentInfo {
  id: string = '';
  name: string = '';
  path: string = '';
  size: number = 0;
  pageCount: number = 0;
  format: DocumentFormat = DocumentFormat.UNKNOWN;
  lastModified: number = 0;
  coverPath: string = '';
  lastReadPage: number = 0;
}

/**
 * 文档格式枚举
 */
export enum DocumentFormat {
  DJVU = 'djvu',
  PDF = 'pdf',
  UNKNOWN = 'unknown'
}

/**
 * 页面信息模型
 */
export class PageInfo {
  pageNumber: number = 0;
  width: number = 0;
  height: number = 0;
  dpi: number = 72;
}

/**
 * 阅读状态模型
 */
export class ReadingState {
  currentPage: number = 1;
  totalPages: number = 0;
  zoomLevel: number = 1.0;
  rotation: number = 0; // 0, 90, 180, 270
  offsetX: number = 0;
  offsetY: number = 0;
}
