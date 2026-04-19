import { DocumentInfo } from '../models/DocumentInfo';
import { FileService } from '../services/FileService';
import { DocumentCard } from '../components/DocumentCard';
import common from '@ohos.app.ability.common';
import router from '@ohos.router';

@Entry
@Component
struct FileListPage {
  @State documents: DocumentInfo[] = [];
  @State isLoading: boolean = true;
  @State searchText: string = '';
  @StorageLink('refreshCounter') @Watch('onRefreshCounter') refreshCounter: number = 0;

  private fileService: FileService | null = null;

  aboutToAppear() {
    this.initAndLoad();
    this.checkAutoOpenFile();
  }

  onRefreshCounter() {
    console.info('[FileListPage] refreshCounter changed:', this.refreshCounter);
    this.updateProgressFromStorage();
  }

  private updateProgressFromStorage(): void {
    if (this.documents.length > 0) {
      for (let i = 0; i < this.documents.length; i++) {
        const path = this.documents[i].path;
        const progress = AppStorage.get<number>('lastReadPage_' + path);
        if (progress !== undefined && progress !== this.documents[i].lastReadPage) {
          this.documents[i].lastReadPage = progress;
        }
        const totalPages = AppStorage.get<number>('lastTotalPages_' + path);
        if (totalPages !== undefined && totalPages !== this.documents[i].pageCount) {
          this.documents[i].pageCount = totalPages;
        }
      }
    }
  }

  onPageShow() {
    this.checkAutoOpenFile();
    this.updateProgressFromStorage();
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
      Row() {
        Text($r('app.string.index_app_name'))
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor($r('app.color.text_primary'))

        Blank()

        Button($r('app.string.select_file'))
          .fontSize(14)
          .backgroundColor($r('app.color.accent_green'))
          .onClick(() => {
            this.selectFile();
          })
      }
      .width('100%')
      .height(56)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.title_bar_background'))

      Row() {
        Text('🔍')
          .fontSize(18)
          .margin({ right: 8 })

        TextInput({ placeholder: $r('app.string.search_document'), text: this.searchText })
          .layoutWeight(1)
          .backgroundColor(Color.Transparent)
          .onChange((value: string) => {
            this.searchText = value;
          })

        if (this.searchText) {
          Text('×')
            .fontSize(18)
            .fontColor($r('app.color.text_hint'))
            .onClick(() => {
              this.searchText = '';
            })
        }
      }
      .width('100%')
      .height(48)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.search_bar_background'))
      .margin({ top: 8, bottom: 8 })

      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(48)
            .height(48)
            .color($r('app.color.loading_color'))

          Text($r('app.string.loading'))
            .fontSize(14)
            .fontColor($r('app.color.text_hint'))
            .margin({ top: 16 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (!this.documents || this.documents.length === 0) {
        Column() {
          Text('📄')
            .fontSize(60)

          Text($r('app.string.no_document'))
            .fontSize(16)
            .fontColor($r('app.color.text_hint'))
            .margin({ top: 16 })

          Text($r('app.string.add_document_hint'))
            .fontSize(14)
            .fontColor($r('app.color.text_tertiary'))
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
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
    .backgroundColor($r('app.color.page_background'))
  }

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
      this.updateProgressFromStorage();
    } catch (error) {
      console.error('[FileListPage] 加载文档列表失败:', error);
    } finally {
      this.isLoading = false;
    }
  }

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

  private openDocument(doc: DocumentInfo): void {
    router.pushUrl({
      url: 'pages/ReaderPage',
      params: {
        documentPath: doc.path,
        documentName: doc.name
      }
    });
  }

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