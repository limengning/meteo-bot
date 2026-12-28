import {
  AbilityConstant,
  Configuration,
  UIAbility,
  Want
} from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  currentEntryDarkMode,
  deliverEntryLink,
  dispatchEntryBackground,
  dispatchEntryForeground,
  EntryWindowMetrics,
  setEntryDarkMode,
  updateEntryWindowMetrics
} from './EntrySignals';
import { initOrcaStorage } from '../storage/HostStore';
import { initAppPreferences } from '../storage/AppPreferences';
import { loadEntryAppearance, resolveEntryDark } from './EntryAppearance';
import { initCrashReporting } from '../diagnostics/CrashReporting';
import { initMobileI18n } from '../i18n/MobileI18n';

const DOMAIN = 0x0000;
const BAR_CONTENT_LIGHT = '#F0F0F0';
const BAR_CONTENT_DARK = '#0A0A0A';
const BAR_TRANSPARENT = '#00000000';

export default class EntryAbility extends UIAbility {
  private mainWindow: window.Window | null = null;
  private keyboardHeightPx: number = 0;
  private windowWidthPx: number = 0;
  private windowHeightPx: number = 0;
  private topInsetPx: number = 0;
  private bottomInsetPx: number = 0;
  private leftInsetPx: number = 0;
  private rightInsetPx: number = 0;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(DOMAIN, 'Orca', '%{public}s', 'Ability onCreate');
    initCrashReporting(this.context);
    initOrcaStorage(this.context);
    initAppPreferences(this.context);
    initMobileI18n(this.context);
    loadEntryAppearance(this.context);
    this.handleWant(want);
  }

  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.handleWant(want);
  }

  private handleWant(want: Want): void {
    const uri = want.uri;
    if (typeof uri === 'string' && uri.length > 0) {
      deliverEntryLink(uri);
    }
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'Orca', 'Failed to load content: %{public}s', JSON.stringify(err));
        return;
      }
      this.setupWindow(windowStage);
    });
    this.setupWindow(windowStage);
  }

  private setupWindow(windowStage: window.WindowStage): void {
    if (this.mainWindow !== null) {
      return;
    }
    let win: window.Window | null = null;
    try {
      win = windowStage.getMainWindowSync();
    } catch (err) {
      return;
    }
    this.mainWindow = win;
    try {
      win.setWindowLayoutFullScreen(true).then((): void => {
        this.refreshInsets();
        this.applySystemBars();
        this.refreshWindowSize();
        this.publishWindowMetrics();
      }).catch((err: Object): void => {
        hilog.error(DOMAIN, 'Orca', 'setWindowLayoutFullScreen failed: %{public}s', JSON.stringify(err));
      });
      win.on('avoidAreaChange', (): void => {
        this.refreshInsets();
        this.publishWindowMetrics();
      });
      win.on('keyboardHeightChange', (height: number): void => {
        this.keyboardHeightPx = height;
        this.publishWindowMetrics();
      });
      win.on('windowSizeChange', (): void => {
        this.refreshWindowSize();
        this.refreshInsets();
        this.publishWindowMetrics();
      });
      this.refreshInsets();
      this.refreshWindowSize();
      this.applySystemBars();
      this.publishWindowMetrics();
    } catch (err) {
      hilog.error(DOMAIN, 'Orca', 'Window setup failed: %{public}s', JSON.stringify(err));
    }
  }

  private refreshWindowSize(): void {
    const win = this.mainWindow;
    if (win === null) {
      return;
    }
    try {
      const rect = win.getWindowProperties().windowRect;
      this.windowWidthPx = rect.width;
      this.windowHeightPx = rect.height;
    } catch (err) {
      // Keep the last known size.
    }
  }

  private refreshInsets(): void {
    const win = this.mainWindow;
    if (win === null) {
      return;
    }
    let top = 0;
    let bottom = 0;
    let left = 0;
    let right = 0;
    try {
      const system = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_SYSTEM);
      top = Math.max(top, system.topRect.height);
      bottom = Math.max(bottom, system.bottomRect.height);
      left = Math.max(left, system.leftRect.width);
      right = Math.max(right, system.rightRect.width);
    } catch (err) {
      // Ignore unavailable avoid areas.
    }
    try {
      const cutout = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_CUTOUT);
      top = Math.max(top, cutout.topRect.height);
      bottom = Math.max(bottom, cutout.bottomRect.height);
      left = Math.max(left, cutout.leftRect.width);
      right = Math.max(right, cutout.rightRect.width);
    } catch (err) {
      // Ignore unavailable cutout.
    }
    try {
      const indicator = win.getWindowAvoidArea(window.AvoidAreaType.TYPE_NAVIGATION_INDICATOR);
      bottom = Math.max(bottom, indicator.bottomRect.height);
    } catch (err) {
      // Ignore unavailable indicator area.
    }
    this.topInsetPx = top;
    this.bottomInsetPx = bottom;
    this.leftInsetPx = left;
    this.rightInsetPx = right;
  }

  private publishWindowMetrics(): void {
    const metrics = new EntryWindowMetrics();
    metrics.topInsetPx = this.topInsetPx;
    metrics.bottomInsetPx = this.bottomInsetPx;
    metrics.leftInsetPx = this.leftInsetPx;
    metrics.rightInsetPx = this.rightInsetPx;
    metrics.keyboardPx = this.keyboardHeightPx;
    metrics.widthPx = this.windowWidthPx;
    metrics.heightPx = this.windowHeightPx;
    updateEntryWindowMetrics(metrics);
  }

  private applySystemBars(): void {
    const win = this.mainWindow;
    if (win === null) {
      return;
    }
    const dark = currentEntryDarkMode();
    const content = dark ? BAR_CONTENT_LIGHT : BAR_CONTENT_DARK;
    const properties: window.SystemBarProperties = {
      statusBarColor: BAR_TRANSPARENT,
      navigationBarColor: BAR_TRANSPARENT,
      isStatusBarLightIcon: dark,
      isNavigationBarLightIcon: dark,
      statusBarContentColor: content,
      navigationBarContentColor: content
    };
    win.setWindowSystemBarProperties(properties).catch((): void => {
    });
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    setEntryDarkMode(resolveEntryDark(this.context, newConfig.colorMode));
    this.applySystemBars();
  }

  onForeground(): void {
    dispatchEntryForeground();
  }

  onBackground(): void {
    dispatchEntryBackground();
  }

  onBackPressed(): boolean {
    return true;
  }
}
