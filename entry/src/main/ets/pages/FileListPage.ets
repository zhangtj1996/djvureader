import { DocumentInfo } from '../models/DocumentInfo';
import { FileService } from '../services/FileService';
import { DocumentCard } from '../components/DocumentCard';
import common from '@ohos.app.ability.common';
import router from '@ohos.router';

/**
 * 文件列表页面
 */
@Entry
@Component
struct FileListPage {
  @State documents: DocumentInfo[] = [];
  @State isLoading: boolean = true;
  @State searchText: string = '';
  
  private fileService: FileService | null = null;
  
  aboutToAppear() {
    this.initAndLoad();
    this.checkAutoOpenFile();
  }
  
  onShown() {
    this.initAndLoad();
    this.checkAutoOpenFile();
  }
  
  onPageShow() {
    this.initAndLoad();
    this.checkAutoOpenFile();
  }
  
  private checkAutoOpenFile(): void {
    const openFilePath = AppStorage.get<string>('openFilePath');
    if (openFilePath && openFilePath.length > 0) {
      console.info('[FileListPage] Auto opening file:', openFilePath);
      AppStorage.set('openFilePath', '');
      
      setTimeout(() => {
        const doc = new DocumentInfo();
        doc.id = `doc_${Date.now()}`;
        doc.name = openFilePath.substring(openFilePath.lastIndexOf('/') + 1);
        doc.path = openFilePath;
        this.openDocument(doc);
      }, 100);
    }
  }
  
  private async initAndLoad(): Promise<void> {
    if (this.fileService === null) {
      try {
        const context = getContext(this) as common.UIAbilityContext;
        this.fileService = new FileService(context);
      } catch (error) {
        console.error('[FileListPage] 初始化失败:', error);
        this.isLoading = false;
        return;
      }
    }
    await this.loadDocuments();
  }
  
  build() {
    Column() {
      // 标题栏
      Row() {
        Text('DjVu 阅读器')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
        
        Blank()
        
        // 选择文件按钮
        Button('选择文件')
          .fontSize(14)
          .backgroundColor('#4CAF50')
          .onClick(() => {
            this.selectFile();
          })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor('#2196F3')
      
      // 搜索栏
      Row() {
        Text('🔍')
          .fontSize(18)
          .margin({ right: 8 })
        
        TextInput({ placeholder: '搜索文档', text: this.searchText })
          .layoutWeight(1)
          .backgroundColor(Color.Transparent)
          .onChange((value: string) => {
            this.searchText = value;
          })
          .onSubmit((enterKey: EnterKeyType) => {
            console.info('[FileListPage] Search submitted:', this.searchText);
          })
        
        if (this.searchText) {
          Text('×')
            .fontSize(18)
            .fontColor('#999999')
            .onClick(() => {
              this.searchText = '';
            })
        }
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })
      .backgroundColor('#F5F5F5')
      .margin({ top: 8, bottom: 8 })
      
      // 文档列表
      if (this.isLoading) {
        // 加载中
        Column() {
          LoadingProgress()
            .width(48)
            .height(48)
            .color('#2196F3')
          
          Text('加载中...')
            .fontSize(14)
            .fontColor('#999999')
            .margin({ top: 16 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (!this.documents || this.documents.length === 0) {
        // 空状态
        Column() {
          Text('📄')
            .fontSize(60)
          
          Text('暂无文档')
            .fontSize(16)
            .fontColor('#999999')
            .margin({ top: 16 })
          
          Text('点击右上角"选择文件"添加文档')
            .fontSize(14)
            .fontColor('#CCCCCC')
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        // 文档列表
        List() {
          ForEach(this.getDisplayedDocuments(), (doc: DocumentInfo) => {
            ListItem() {
              DocumentCard({
                document: doc,
                onCardClick: (document: DocumentInfo) => {
                  this.openDocument(document);
                },
                onCardDelete: (document: DocumentInfo) => {
                  this.deleteDocument(document);
                }
              })
            }
            .margin({ top: 8, bottom: 8, left: 16, right: 16 })
          }, (doc: DocumentInfo) => doc.id)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ top: 8, bottom: 8 })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F5F5F5')
  }
  
  /**
   * 加载文档列表
   */
  private async loadDocuments(): Promise<void> {
    if (!this.fileService) {
      try {
        const context = getContext(this) as common.UIAbilityContext;
        this.fileService = new FileService(context);
      } catch (error) {
        console.error('[FileListPage] 初始化失败:', error);
        return;
      }
    }
    
    this.isLoading = true;
    
    try {
      const docs = await this.fileService.getDocumentList();
      this.documents = docs;
    } catch (error) {
      console.error('[FileListPage] 加载文档列表失败:', error);
    } finally {
      this.isLoading = false;
    }
  }
  
  /**
   * 选择文件
   */
  private async selectFile(): Promise<void> {
    if (!this.fileService) {
      return;
    }
    
    try {
      const filePath = await this.fileService.selectFile();
      
      if (filePath) {
        await this.loadDocuments();
        
        const doc = new DocumentInfo();
        doc.id = `doc_${Date.now()}`;
        doc.name = filePath.substring(filePath.lastIndexOf('/') + 1);
        doc.path = filePath;
        
        this.openDocument(doc);
      }
    } catch (error) {
      console.error('[FileListPage] 选择文件失败:', error);
    }
  }
  
  /**
   * 打开文档
   */
  private openDocument(doc: DocumentInfo): void {
    router.pushUrl({
      url: 'pages/ReaderPage',
      params: {
        documentPath: doc.path,
        documentName: doc.name
      }
    });
  }
  
  /**
   * 删除文档
   */
  private async deleteDocument(doc: DocumentInfo): Promise<void> {
    if (!this.fileService) {
      return;
    }
    
    try {
      await this.fileService.deleteDocument(doc.path);
      await this.loadDocuments();
    } catch (error) {
      console.error('[FileListPage] 删除文档失败:', error);
    }
  }
  
  /**
   * 获取文档列表（支持搜索过滤）
   */
  private getDisplayedDocuments(): DocumentInfo[] {
    if (!this.documents) {
      return [];
    }
    if (!this.searchText) {
      return this.documents;
    }
    
    const lowerSearch = this.searchText.toLowerCase();
    return this.documents.filter(doc => 
      doc.name.toLowerCase().includes(lowerSearch)
    );
  }
}
