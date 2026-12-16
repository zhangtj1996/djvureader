import { DocumentInfo } from '../models/DocumentInfo';
import { FileService } from '../services/FileService';
import { DocumentCard } from '../components/DocumentCard';
import common from '@ohos.app.ability.common';
import router from '@ohos.router';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { fileUri } from '@kit.CoreFileKit';
import { uniformTypeDescriptor } from '@kit.ArkData';

const DOMAIN = 0x0000;

@Entry
@Component
struct FileListPage {
  @State documents: DocumentInfo[] = [];
  @State isLoading: boolean = true;
  @State searchText: string = '';
  @State selectionMode: boolean = false;
  @State selectedIds: string[] = [];
  @StorageLink('refreshCounter') @Watch('onRefreshCounter') refreshCounter: number = 0;
  @StorageLink('openFilePath') @Watch('onOpenFilePathChanged') openFilePath: string = '';

  private fileService: FileService | null = null;
  private isOpeningFile: boolean = false; // 防止重复打开

  aboutToAppear() {
    hilog.info(DOMAIN, 'testTag', 'FileListPage aboutToAppear, openFilePath: %{public}s', this.openFilePath);
    this.initAndLoad();
    // 检查是否有待打开的文件
    this.checkAndOpenFile();
  }

  onRefreshCounter() {
    hilog.info(DOMAIN, 'testTag', 'FileListPage refreshCounter changed: %{public}d', this.refreshCounter);
    this.updateProgressFromStorage();
  }

  onOpenFilePathChanged() {
    hilog.info(DOMAIN, 'testTag', 'FileListPage openFilePath changed: %{public}s', this.openFilePath);
    this.checkAndOpenFile();
  }

  private checkAndOpenFile(): void {
    hilog.info(DOMAIN, 'testTag', 'FileListPage checkAndOpenFile, openFilePath: %{public}s, isOpeningFile: %{public}s', 
      this.openFilePath, this.isOpeningFile ? 'true' : 'false');
    if (this.openFilePath && this.openFilePath.length > 0 && !this.isOpeningFile) {
      this.isOpeningFile = true;
      const filePath = this.openFilePath;
      // 清除标志，防止其他地方再次触发
      AppStorage.set('openFilePath', '');
      hilog.info(DOMAIN, 'testTag', 'FileListPage Auto opening file: %{public}s', filePath);

      setTimeout(() => {
        const doc = new DocumentInfo();
        doc.id = `doc_${Date.now()}`;
        doc.name = filePath.substring(filePath.lastIndexOf('/') + 1);
        doc.path = filePath;
        hilog.info(DOMAIN, 'testTag', 'FileListPage Opening document: %{public}s, path: %{public}s', doc.name, doc.path);
        this.openDocument(doc);
        this.isOpeningFile = false;
      }, 100);
    }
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
    this.updateProgressFromStorage();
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
        if (this.selectionMode) {
          Text($r('app.string.cancel'))
            .fontSize(15)
            .fontColor($r('app.color.text_secondary'))
            .onClick(() => {
              this.exitSelection();
            })

          Blank()

          Text($r('app.string.selected_count', this.selectedIds.length))
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.text_primary'))

          Blank()

          Text(this.isAllSelected() ? $r('app.string.deselect_all') : $r('app.string.select_all'))
            .fontSize(15)
            .fontColor($r('app.color.brand_blue'))
            .onClick(() => {
              this.toggleSelectAll();
            })
        } else {
          Text($r('app.string.index_app_name'))
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.text_primary'))

          Blank()

          Button() {
            Row() {
              SymbolGlyph($r('sys.symbol.plus'))
                .fontSize(16)
                .fontColor([Color.White])
              Text($r('app.string.select_file'))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .margin({ left: 4 })
            }
          }
          .height(38)
          .padding({ left: 14, right: 16 })
          .backgroundColor($r('app.color.brand_button_bg'))
          .borderRadius(19)
          .onClick(() => {
            this.selectFile();
          })
        }
      }
      .width('100%')
      .height(64)
      .padding({ left: 16, right: 16 })
      .backgroundColor($r('app.color.card_background'))

      Row() {
        Row() {
          SymbolGlyph($r('sys.symbol.magnifyingglass'))
            .fontSize(18)
            .fontColor([$r('app.color.icon_secondary')])
            .margin({ right: 8 })

          TextInput({ placeholder: $r('app.string.search_document'), text: this.searchText })
            .layoutWeight(1)
            .fontColor($r('app.color.text_primary'))
            .placeholderColor($r('app.color.text_hint'))
            .backgroundColor(Color.Transparent)
            .onChange((value: string) => {
              this.searchText = value;
            })

          if (this.searchText) {
            SymbolGlyph($r('sys.symbol.xmark_circle_fill'))
              .fontSize(18)
              .fontColor([$r('app.color.icon_secondary')])
              .onClick(() => {
                this.searchText = '';
              })
          }
        }
        .width('100%')
        .height(44)
        .padding({ left: 14, right: 14 })
        .backgroundColor($r('app.color.search_bar_background'))
        .borderRadius(22)
      }
      .width('100%')
      .padding({ left: 16, right: 16 })
      .margin({ top: 4, bottom: 12 })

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
          SymbolGlyph($r('sys.symbol.doc_text'))
            .fontSize(64)
            .fontColor([$r('app.color.text_tertiary')])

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
        List({ space: 12 }) {
          ForEach(this.getDisplayedDocuments(), (doc: DocumentInfo) => {
            ListItem() {
              DocumentCard({
                document: doc,
                selectionMode: this.selectionMode,
                isSelected: this.selectedIds.includes(doc.id),
                onCardClick: (document: DocumentInfo) => {
                  this.openDocument(document);
                },
                onCardDelete: (document: DocumentInfo) => {
                  this.deleteDocument(document);
                },
                onCardLongPress: (document: DocumentInfo) => {
                  this.enterSelection(document);
                },
                onCardToggleSelect: (document: DocumentInfo) => {
                  this.toggleSelect(document);
                }
              })
            }
            .margin({ left: 16, right: 16 })
          }, (doc: DocumentInfo) => doc.id)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ top: 4, bottom: 16 })
      }

      if (this.selectionMode) {
        Row({ space: 12 }) {
          Button() {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.share'))
                .fontSize(18)
                .fontColor([Color.White])
              Text($r('app.string.share_count', this.selectedIds.length))
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(24)
          .backgroundColor($r('app.color.brand_button_bg'))
          .enabled(this.selectedIds.length > 0)
          .opacity(this.selectedIds.length > 0 ? 1 : 0.4)
          .onClick(() => {
            this.shareSelected();
          })

          Button() {
            Row({ space: 6 }) {
              SymbolGlyph($r('sys.symbol.ohos_trash'))
                .fontSize(18)
                .fontColor([Color.White])
              Text($r('app.string.delete_count', this.selectedIds.length))
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
            }
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(24)
          .backgroundColor($r('app.color.danger_button_bg'))
          .enabled(this.selectedIds.length > 0)
          .opacity(this.selectedIds.length > 0 ? 1 : 0.4)
          .onClick(() => {
            this.deleteSelected();
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 10, bottom: 10 })
        .backgroundColor($r('app.color.card_background'))
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.page_background'))
  }

  onBackPress(): boolean {
    if (this.selectionMode) {
      this.exitSelection();
      return true;
    }
    return false;
  }

  private enterSelection(doc: DocumentInfo): void {
    this.selectionMode = true;
    this.selectedIds = [doc.id];
  }

  private toggleSelect(doc: DocumentInfo): void {
    const index = this.selectedIds.indexOf(doc.id);
    if (index >= 0) {
      this.selectedIds.splice(index, 1);
    } else {
      this.selectedIds.push(doc.id);
    }
  }

  private exitSelection(): void {
    this.selectionMode = false;
    this.selectedIds = [];
  }

  private isAllSelected(): boolean {
    const displayed = this.getDisplayedDocuments();
    return displayed.length > 0 && this.selectedIds.length === displayed.length;
  }

  private toggleSelectAll(): void {
    if (this.isAllSelected()) {
      this.selectedIds = [];
    } else {
      this.selectedIds = this.getDisplayedDocuments().map((doc: DocumentInfo): string => doc.id);
    }
  }

  private async shareSelected(): Promise<void> {
    const targets = this.documents.filter((doc: DocumentInfo): boolean => this.selectedIds.includes(doc.id));
    if (targets.length === 0) {
      return;
    }
    try {
      let sharedData: systemShare.SharedData | null = null;
      for (const doc of targets) {
        const record: systemShare.SharedRecord = {
          utd: this.getShareUtd(doc),
          uri: fileUri.getUriFromPath(doc.path),
          title: doc.name
        };
        if (sharedData === null) {
          sharedData = new systemShare.SharedData(record);
        } else {
          sharedData.addRecord(record);
        }
      }
      if (sharedData === null) {
        return;
      }
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const controller = new systemShare.ShareController(sharedData);
      await controller.show(context, {
        selectionMode: targets.length > 1 ? systemShare.SelectionMode.BATCH : systemShare.SelectionMode.SINGLE,
        previewMode: systemShare.SharePreviewMode.DETAIL
      });
      this.exitSelection();
    } catch (error) {
      console.error('[FileListPage] 分享失败:', error);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.share_failed') });
    }
  }

  private getShareUtd(doc: DocumentInfo): string {
    const dotIndex = doc.name.lastIndexOf('.');
    if (dotIndex >= 0) {
      const extension = doc.name.substring(dotIndex).toLowerCase();
      if (extension === '.pdf') {
        return uniformTypeDescriptor.UniformDataType.PDF;
      }
      if (extension === '.djvu' || extension === '.djv') {
        return uniformTypeDescriptor.UniformDataType.COMPOSITE_OBJECT;
      }
    }
    return uniformTypeDescriptor.UniformDataType.FILE;
  }

  private deleteSelected(): void {
    const count = this.selectedIds.length;
    if (count === 0) {
      return;
    }
    this.getUIContext().showAlertDialog({
      title: $r('app.string.delete_confirm_title'),
      message: $r('app.string.delete_confirm_message_multi', count),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {}
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: $r('app.color.danger_red'),
        action: () => {
          this.performDeleteSelected();
        }
      }
    });
  }

  private async performDeleteSelected(): Promise<void> {
    if (!this.fileService) {
      return;
    }
    const targets = this.documents.filter((doc: DocumentInfo): boolean => this.selectedIds.includes(doc.id));
    let failedCount = 0;
    for (const doc of targets) {
      try {
        await this.fileService.deleteDocument(doc.path);
      } catch (error) {
        failedCount++;
        console.error('[FileListPage] 删除文档失败:', error);
      }
    }
    this.exitSelection();
    await this.loadDocuments();
    this.getUIContext().getPromptAction().showToast({
      message: failedCount === 0 ? $r('app.string.delete_success') : $r('app.string.delete_failed')
    });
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
      const filePaths = await this.fileService.selectFiles(9);

      if (filePaths.length === 0) {
        return;
      }

      await this.loadDocuments();

      if (filePaths.length === 1) {
        const filePath = filePaths[0];
        const doc = new DocumentInfo();
        doc.id = `doc_${Date.now()}`;
        doc.name = filePath.substring(filePath.lastIndexOf('/') + 1);
        doc.path = filePath;

        this.openDocument(doc);
      } else {
        this.getUIContext().getPromptAction().showToast({
          message: $r('app.string.import_success', filePaths.length)
        });
      }
    } catch (error) {
      console.error('[FileListPage] 选择文件失败:', error);
    }
  }

  private openDocument(doc: DocumentInfo): void {
    hilog.info(DOMAIN, 'testTag', 'FileListPage openDocument: %{public}s, path: %{public}s', doc.name, doc.path);
    router.pushUrl({
      url: 'pages/ReaderPage',
      params: {
        documentPath: doc.path,
        documentName: doc.name
      }
    }).then(() => {
      hilog.info(DOMAIN, 'testTag', 'FileListPage pushUrl succeeded');
    }).catch((err: Error) => {
      hilog.error(DOMAIN, 'testTag', 'FileListPage pushUrl failed: %{public}s', JSON.stringify(err));
    });
  }

  private deleteDocument(doc: DocumentInfo): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.delete_confirm_title'),
      message: $r('app.string.delete_confirm_message', doc.name),
      autoCancel: true,
      alignment: DialogAlignment.Center,
      primaryButton: {
        value: $r('app.string.cancel'),
        action: () => {}
      },
      secondaryButton: {
        value: $r('app.string.delete'),
        fontColor: $r('app.color.danger_red'),
        action: () => {
          this.performDelete(doc);
        }
      }
    });
  }

  private async performDelete(doc: DocumentInfo): Promise<void> {
    if (!this.fileService) {
      return;
    }

    try {
      await this.fileService.deleteDocument(doc.path);
      await this.loadDocuments();
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.delete_success') });
    } catch (error) {
      console.error('[FileListPage] 删除文档失败:', error);
      this.getUIContext().getPromptAction().showToast({ message: $r('app.string.delete_failed') });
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