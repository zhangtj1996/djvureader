import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import fs from '@ohos.file.fs';
import { fileUri } from '@kit.CoreFileKit';
import router from '@ohos.router';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private windowObj: window.Window | null = null;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
      AppStorage.setOrCreate<ConfigurationConstant.ColorMode>('currentColorMode', this.context.config.colorMode);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, 'testTag', 'Ability onCreate, want: %{public}s', JSON.stringify(want));
    
    this.handleIncomingWant(want);
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    const currentColorMode: ConfigurationConstant.ColorMode | undefined = AppStorage.get('currentColorMode');
    const newColorMode = newConfig.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
    if (currentColorMode !== undefined && currentColorMode !== newColorMode) {
      hilog.info(DOMAIN, 'testTag', 'ColorMode changed from %{public}s to %{public}s', 
        JSON.stringify(currentColorMode), JSON.stringify(newColorMode));
      AppStorage.setOrCreate<ConfigurationConstant.ColorMode>('currentColorMode', newColorMode);
      this.updateStatusBarColor(newColorMode);
    }
  }

  private updateStatusBarColor(colorMode: ConfigurationConstant.ColorMode): void {
    if (!this.windowObj) {
      return;
    }
    const statusBarContentColor = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT ? '#000000' : '#FFFFFF';
    this.windowObj.setWindowSystemBarProperties({
      statusBarContentColor: statusBarContentColor
    }).catch((err: Error) => {
      hilog.error(DOMAIN, 'testTag', 'Failed to set status bar color. Cause: %{public}s', JSON.stringify(err));
    });
  }

  onDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'testTag', 'Ability onNewWant, want: %{public}s', JSON.stringify(want));
    this.handleIncomingWant(want);
  }

  private async handleIncomingWant(want: Want): Promise<void> {
    hilog.info(DOMAIN, 'testTag', 'handleIncomingWant called');
    
    let filePath: string | null = null;
    
    if (want.uri) {
      hilog.info(DOMAIN, 'testTag', 'Incoming URI: %{public}s', want.uri);
      filePath = await this.processIncomingUri(want.uri);
    }
    
    if (!filePath && want.parameters) {
      hilog.info(DOMAIN, 'testTag', 'Want parameters: %{public}s', JSON.stringify(want.parameters));
      
      const openFilePath = want.parameters['ohos.ability. PARAM_LAUNCH_DATA_ENTITY'] as string;
      if (openFilePath) {
        filePath = openFilePath;
      }
    }
    
    if (filePath) {
      hilog.info(DOMAIN, 'testTag', 'File path to open: %{public}s', filePath);
      // 使用 pendingOpenFilePath，会在 onForeground 中处理
      AppStorage.setOrCreate('pendingOpenFilePath', filePath);
      // 同时设置 openFilePath 供 Index 页面使用（首次启动的情况）
      AppStorage.setOrCreate('openFilePath', filePath);
    } else {
      hilog.info(DOMAIN, 'testTag', 'No file path to open');
    }
  }

  private async processIncomingUri(uri: string): Promise<string | null> {
    try {
      hilog.info(DOMAIN, 'testTag', 'Processing URI: %{public}s', uri);
      
      if (uri.startsWith('file://')) {
        // 对于跨应用 file:// URI（如 file://com.tencent.wechat/...），
        // 需要将文件复制到应用沙箱，不能直接使用路径
        const path = uri.substring(7);
        
        // 检查是否是跨应用沙箱路径（路径包含其他应用的包名）
        if (path.includes('/data/storage/') && !path.startsWith(this.context.filesDir)) {
          hilog.info(DOMAIN, 'testTag', 'Cross-app file URI detected, copying to app sandbox: %{public}s', uri);
          return await this.copyFileUriToAppFile(uri);
        }
        
        // 本应用沙箱内的路径，直接返回
        hilog.info(DOMAIN, 'testTag', 'File URI path: %{public}s', path);
        return path;
      }
      
      if (uri.startsWith('content://')) {
        hilog.info(DOMAIN, 'testTag', 'Content URI, need to copy file');
        return await this.copyContentUriToAppFile(uri);
      }
      
      return uri;
    } catch (e) {
      hilog.error(DOMAIN, 'testTag', 'Failed to process URI: %{public}s', JSON.stringify(e));
      return null;
    }
  }
  
  /**
   * 将 file:// URI 的内容复制到应用文件目录
   * 用于处理跨应用沙箱的文件访问
   */
  private async copyFileUriToAppFile(uri: string): Promise<string | null> {
    try {
      hilog.info(DOMAIN, 'testTag', 'Copying file URI to app file: %{public}s', uri);

      // 提取文件名
      const segments = uri.split('/');
      let fileName = segments[segments.length - 1];
      // URL 解码文件名
      try {
        fileName = decodeURIComponent(fileName);
      } catch (e) {
        hilog.warn(DOMAIN, 'testTag', 'Failed to decode filename: %{public}s', fileName);
      }
      hilog.info(DOMAIN, 'testTag', 'Extracted filename: %{public}s', fileName);

      // 先复制到临时文件
      const tempFileName = `temp_${Date.now()}`;
      const tempPath = this.context.filesDir + '/' + tempFileName;
      hilog.info(DOMAIN, 'testTag', 'Temp file path: %{public}s', tempPath);

      // 尝试使用 fileUri 获取沙箱路径
      let pathToOpen: string = uri;
      try {
        const fileUriObj = new fileUri.FileUri(uri);
        pathToOpen = fileUriObj.path;
        hilog.info(DOMAIN, 'testTag', 'FileUri converted path: %{public}s', pathToOpen);
      } catch (e) {
        hilog.warn(DOMAIN, 'testTag', 'FileUri conversion failed, using original URI: %{public}s', JSON.stringify(e));
      }

      // 尝试使用 fs.copyFileSync 直接复制（更高效）
      hilog.info(DOMAIN, 'testTag', 'Attempting fs.copyFileSync from %{public}s to %{public}s', pathToOpen, tempPath);
      try {
        fs.copyFileSync(pathToOpen, tempPath);
        hilog.info(DOMAIN, 'testTag', 'fs.copyFileSync succeeded');
        // 获取复制后的文件大小
        const stat = fs.statSync(tempPath);
        hilog.info(DOMAIN, 'testTag', 'Copied %{public}d bytes to temp file', stat.size);
      } catch (copyErr) {
        hilog.error(DOMAIN, 'testTag', 'fs.copyFileSync failed: %{public}s, falling back to manual copy', JSON.stringify(copyErr));
        
        // 手动复制作为后备方案
        hilog.info(DOMAIN, 'testTag', 'Attempting to open source file: %{public}s', pathToOpen);
        let srcFile: fs.File;
        try {
          srcFile = fs.openSync(pathToOpen, fs.OpenMode.READ_ONLY);
          hilog.info(DOMAIN, 'testTag', 'Source file opened successfully, fd: %{public}d', srcFile.fd);
        } catch (openErr) {
          hilog.error(DOMAIN, 'testTag', 'Failed to open source file: %{public}s', JSON.stringify(openErr));
          hilog.info(DOMAIN, 'testTag', 'Retrying with original URI: %{public}s', uri);
          srcFile = fs.openSync(uri, fs.OpenMode.READ_ONLY);
          hilog.info(DOMAIN, 'testTag', 'Source file opened with original URI, fd: %{public}d', srcFile.fd);
        }

        const destFile = fs.openSync(tempPath, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE);
        hilog.info(DOMAIN, 'testTag', 'Destination file created, fd: %{public}d', destFile.fd);

        // 使用更大的缓冲区加速复制（64KB）
        const bufferSize = 65536;
        let totalRead = 0;

        hilog.info(DOMAIN, 'testTag', 'Starting manual file copy...');
        while (true) {
          const buffer = new ArrayBuffer(bufferSize);
          const readLen = fs.readSync(srcFile.fd, buffer, { offset: 0, length: bufferSize });
          if (readLen <= 0) break;
          fs.writeSync(destFile.fd, buffer, { offset: 0, length: readLen });
          totalRead += readLen;
          if (readLen < bufferSize) break;
        }

        fs.closeSync(srcFile);
        fs.closeSync(destFile);
        hilog.info(DOMAIN, 'testTag', 'Manual copy completed: %{public}d bytes', totalRead);
      }

      // 检查文件名是否有正确的后缀
      const lowerName = fileName.toLowerCase();
      if (!fileName.includes('.') || (!lowerName.endsWith('.pdf') && !lowerName.endsWith('.djvu') && !lowerName.endsWith('.djv'))) {
        // 读取文件头判断格式
        const format = this.detectFileFormat(tempPath);
        const extension = format === 'pdf' ? '.pdf' : (format === 'djvu' ? '.djvu' : '.pdf');

        // 使用原始文件名（如果有）或生成新文件名
        if (!fileName || fileName.includes('.') === false) {
          fileName = `document_${Date.now()}${extension}`;
        } else {
          fileName = fileName + extension;
        }

        hilog.info(DOMAIN, 'testTag', 'File format detected: %{public}s, final name: %{public}s', format, fileName);
      }

      // 重命名临时文件为最终文件名
      const finalPath = this.context.filesDir + '/' + fileName;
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
        hilog.info(DOMAIN, 'testTag', 'Renamed temp file to: %{public}s', finalPath);
      }

      // 获取最终文件大小
      const finalStat = fs.statSync(finalPath);
      hilog.info(DOMAIN, 'testTag', 'Copied file to: %{public}s, size: %{public}d', finalPath, finalStat.size);
      return finalPath;
    } catch (e) {
      hilog.error(DOMAIN, 'testTag', 'Failed to copy file URI: %{public}s', JSON.stringify(e));
      return null;
    }
  }

  private async copyContentUriToAppFile(uri: string): Promise<string | null> {
    try {
      // 提取文件名（与 FileService 保持一致）
      const segments = uri.split('/');
      let fileName = segments[segments.length - 1];
      
      // 先复制到临时文件，再根据内容确定后缀
      const tempFileName = `temp_${Date.now()}`;
      const tempPath = this.context.filesDir + '/' + tempFileName;
      
      const srcFile = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const destFile = fs.openSync(tempPath, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE);
      
      const bufferSize = 4096;
      let totalRead = 0;
      
      while (true) {
        const buffer = new ArrayBuffer(bufferSize);
        const readLen = fs.readSync(srcFile.fd, buffer, { offset: 0, length: bufferSize });
        if (readLen <= 0) break;
        fs.writeSync(destFile.fd, buffer, { offset: 0, length: readLen });
        totalRead += readLen;
        if (readLen < bufferSize) break;
      }
      
      fs.closeSync(srcFile);
      fs.closeSync(destFile);
      
      // 检查文件名是否有正确的后缀
      const lowerName = fileName.toLowerCase();
      if (!fileName.includes('.') || (!lowerName.endsWith('.pdf') && !lowerName.endsWith('.djvu') && !lowerName.endsWith('.djv'))) {
        // 读取文件头判断格式
        const format = this.detectFileFormat(tempPath);
        const extension = format === 'pdf' ? '.pdf' : (format === 'djvu' ? '.djvu' : '.pdf');
        
        // 使用原始文件名（如果有）或生成新文件名
        if (!fileName || fileName.includes('.') === false) {
          fileName = `document_${Date.now()}${extension}`;
        } else {
          fileName = fileName + extension;
        }
        
        hilog.info(DOMAIN, 'testTag', 'File format detected: %{public}s, final name: %{public}s', format, fileName);
      }
      
      // 重命名临时文件为最终文件名
      const finalPath = this.context.filesDir + '/' + fileName;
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
        hilog.info(DOMAIN, 'testTag', 'Renamed temp file to: %{public}s', finalPath);
      }
      
      hilog.info(DOMAIN, 'testTag', 'Copied file to: %{public}s, size: %{public}d', finalPath, totalRead);
      return finalPath;
    } catch (e) {
      hilog.error(DOMAIN, 'testTag', 'Failed to copy content URI: %{public}s', JSON.stringify(e));
      return null;
    }
  }
  
  /**
   * 检测文件格式（与 FileService 保持一致的逻辑）
   */
  private detectFileFormat(filePath: string): string {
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
      hilog.error(DOMAIN, 'testTag', 'Failed to detect file format: %{public}s', JSON.stringify(e));
      return 'unknown';
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');

    windowStage.getMainWindow((err: Error, win: window.Window) => {
      if (err) {
        hilog.error(DOMAIN, 'testTag', 'Failed to get main window. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      this.windowObj = win;
      const colorMode = this.context.config.colorMode ?? ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
      this.updateStatusBarColor(colorMode);
    });

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
    });
  }

  onWindowStageDestroy(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    // 检查是否有待打开的文件
    const openFilePath = AppStorage.get<string>('pendingOpenFilePath');
    if (openFilePath && openFilePath.length > 0) {
      hilog.info(DOMAIN, 'testTag', 'onForeground: Found pending file path: %{public}s', openFilePath);
      // 设置 openFilePath 供当前页面使用
      AppStorage.setOrCreate('openFilePath', openFilePath);
      
      // 直接跳转到 FileListPage（replaceUrl 替换当前页面）
      setTimeout(() => {
        router.replaceUrl({
          url: 'pages/FileListPage'
        }).then(() => {
          hilog.info(DOMAIN, 'testTag', 'onForeground: Navigate to FileListPage succeeded');
          // 清除 pending 标志
          AppStorage.set('pendingOpenFilePath', '');
        }).catch((err: Error) => {
          hilog.error(DOMAIN, 'testTag', 'onForeground: Navigate to FileListPage failed: %{public}s', JSON.stringify(err));
          AppStorage.set('pendingOpenFilePath', '');
        });
      }, 200);
    }
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}