import { AbilityConstant, Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import fs from '@ohos.file.fs';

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
      AppStorage.setOrCreate('openFilePath', filePath);
    } else {
      AppStorage.setOrCreate('openFilePath', '');
    }
  }

  private async processIncomingUri(uri: string): Promise<string | null> {
    try {
      hilog.info(DOMAIN, 'testTag', 'Processing URI: %{public}s', uri);
      
      if (uri.startsWith('file://')) {
        const path = uri.substring(7);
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

  private async copyContentUriToAppFile(uri: string): Promise<string | null> {
    try {
      const fileName = uri.substring(uri.lastIndexOf('/') + 1) || `temp_${Date.now()}`;
      const destPath = this.context.filesDir + '/' + fileName;
      
      const srcFile = fs.openSync(uri, fs.OpenMode.READ_ONLY);
      const destFile = fs.openSync(destPath, fs.OpenMode.WRITE_ONLY | fs.OpenMode.CREATE);
      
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
      
      hilog.info(DOMAIN, 'testTag', 'Copied file to: %{public}s, size: %{public}d', destPath, totalRead);
      return destPath;
    } catch (e) {
      hilog.error(DOMAIN, 'testTag', 'Failed to copy content URI: %{public}s', JSON.stringify(e));
      return null;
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
  }

  onBackground(): void {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}