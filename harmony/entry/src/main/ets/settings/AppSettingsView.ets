import { common } from '@kit.AbilityKit';
import { J } from '../core/Json';
import { HostProfile, loadHosts } from '../storage/HostStore';
import {
  APPEARANCE_DARK,
  APPEARANCE_LIGHT,
  APPEARANCE_SYSTEM,
  CHAT_FONT_NAMES,
  CHAT_FONTS,
  CHAT_LINE_SPACING_NAMES,
  CHAT_LINE_SPACINGS,
  CHAT_SIZE_MAX,
  CHAT_SIZE_MIN,
  LINK_OPEN_ASK,
  LINK_OPEN_ORCA_BROWSER,
  LINK_OPEN_PHONE_BROWSER,
  PREDICTIVE_ECHO_MODE_NAMES,
  PREDICTIVE_ECHO_MODES,
  PREDICTIVE_ECHO_STYLE_NAMES,
  PREDICTIVE_ECHO_STYLES,
  TERMINAL_FONT_NAMES,
  TERMINAL_FONTS,
  TERMINAL_LINE_HEIGHT_NAMES,
  TERMINAL_LINE_HEIGHTS,
  TERMINAL_WEIGHT_NAMES,
  TERMINAL_WEIGHTS,
  UI_LANGUAGE_NAMES,
  UI_LANGUAGES,
  USAGE_DISPLAY_REMAINING,
  USAGE_DISPLAY_USED,
  appearanceLabel,
  appearancePreference,
  appUpdateLastCheckedAt,
  chatFontPreference,
  chatLineSpacingPreference,
  chatSizePreference,
  chatStoredPreference,
  clampChatSize,
  clampTerminalTextPx,
  compactFoldersPreference,
  customAccessoryKeysPreference,
  defaultSessionViewPreference,
  linkOpenModePreference,
  notificationsEnabledPreference,
  predictiveEchoModePreference,
  predictiveEchoStylePreference,
  resetChatTextPreference,
  saveAppUpdateLastCheckedAt,
  saveAppearancePreference,
  saveChatTextPreference,
  saveCompactFoldersPreference,
  saveDefaultSessionViewPreference,
  saveLinkOpenModePreference,
  saveNotificationsEnabledPreference,
  savePredictiveEchoModePreference,
  savePredictiveEchoStylePreference,
  saveTerminalAccessoryLayoutPreference,
  saveTerminalFontPreference,
  saveTerminalLineHeightPreference,
  saveTerminalTextPxPreference,
  saveTerminalWeightPreference,
  saveUiLanguagePreference,
  saveUsageDisplayPreference,
  saveCustomAccessoryKeysPreference,
  terminalAccessoryLayoutPreference,
  terminalFontPreference,
  terminalLineHeightPreference,
  terminalTextPxPreference,
  terminalWeightPreference,
  uiLanguagePreference,
  usageDisplayPreference
} from '../storage/AppPreferences';
import {
  CommonIssue,
  CustomKeyModel,
  PickerOption,
  SPECIAL_KEY_IDS,
  SpeechModel,
  SpeechSetup,
  TerminalAccessoryLayoutState,
  TerminalKeyDef,
  TroubleshootCheck,
  addableToolbarIds,
  appUpdateCheckedLabel,
  autoRestorePickerOptions,
  autoRestoreSummary,
  autoRestoreValueFromMs,
  buildTerminalShortcutKey,
  cloneTerminalLayout,
  commonIssues,
  customKeyDisplayBytes,
  defaultTerminalAccessoryLayout,
  effectiveToolbarIds,
  moveToolbarItem,
  moveVisibleBuiltIn,
  normalizeShortcutKeyInput,
  parseCustomKeys,
  parseSpeechSetup,
  parseTerminalAccessoryLayout,
  serializeCustomKeys,
  serializeTerminalAccessoryLayout,
  setBuiltInVisible,
  setToolbarIds,
  specialKeyLabel,
  speechCurrentMode,
  speechErrorMessage,
  speechModeOptions,
  speechModeSettings,
  speechModelInFlight,
  speechModelLabel,
  speechModelRowAction,
  speechModelSubtitle,
  speechSetupParams,
  terminalKeyDef,
  terminalKeyRowGlyph,
  toolbarItemDetail,
  toolbarItemTitle,
  unreachableHostDetail
} from './SettingsModels';
import {
  appVersionLabel,
  checkAppUpdate,
  checkInternetReachable,
  deviceLocaleTag,
  deviceUiLocale,
  formatEndpointHost,
  notificationPermissionGranted,
  openExternalUrl,
  openNotificationSettingsPage,
  platformInfo,
  requestNotificationPermission,
  showAppUpdateDialog,
  testHostReachability,
} from './AppInfo';
import { setEntryAppearance } from '../entryability/EntryAppearance';
import { resolveHostDisplay } from '../ui/HostDisplay';
import {
  activateMobileUiLocale,
  mobileT,
  subscribeMobileUiLocale
} from '../i18n/MobileI18n';
import { OrcaTheme, themeFor } from '../ui/OrcaTheme';
import { RpcResponse } from '../transport/RpcClient';

interface RadioRowParams {
  title: string;
  subtitle: string;
  selected: boolean;
  onTap: () => void;
}

interface SwitchRowParams {
  title: string;
  subtitle: string;
  isOn: boolean;
  disabled: boolean;
  onChange: (value: boolean) => void;
}

interface NavTextRowParams {
  title: string;
  value: string;
  onTap: () => void;
}

interface SymbolNavRowParams {
  symbol: Resource;
  title: string;
  value: string;
  onTap: () => void;
}

interface SegmentedRowParams {
  labels: string[];
  values: string[];
  selected: string;
  onPick: (value: string) => void;
}

interface StackedHeaderParams {
  title: string;
  value: string;
}

interface TextActionButtonParams {
  label: string;
  color: string;
  disabled: boolean;
  onTap: () => void;
}

interface EditArrowsParams {
  upDisabled: boolean;
  downDisabled: boolean;
  onUp: () => void;
  onDown: () => void;
}

class PickerDisplayRow {
  header: string = '';
  option: PickerOption = new PickerOption('', '');
  selected: boolean = false;

  constructor(header: string, option: PickerOption, selected: boolean) {
    this.header = header;
    this.option = option;
    this.selected = selected;
  }
}

class AutoRestoreHostView {
  hostId: string = '';
  hostName: string = '';
  machineKind: string = 'desktop';
  ms: number | null = null;
  loaded: boolean = false;
  offline: boolean = false;

  constructor(hostId: string, hostName: string, machineKind: string) {
    this.hostId = hostId;
    this.hostName = hostName;
    this.machineKind = machineKind;
  }
}

function cloneSpeechSetup(src: SpeechSetup): SpeechSetup {
  const out = new SpeechSetup();
  out.enabled = src.enabled;
  out.selectedModelId = src.selectedModelId;
  out.dictationMode = src.dictationMode;
  out.hasHoldToRecord = src.hasHoldToRecord;
  out.dictationHoldToRecord = src.dictationHoldToRecord;
  out.models = src.models.slice();
  return out;
}

function containsString(list: string[], value: string): boolean {
  for (const item of list) {
    if (item === value) {
      return true;
    }
  }
  return false;
}

function indexOfString(list: string[], value: string): number {
  for (let i = 0; i < list.length; i++) {
    if (list[i] === value) {
      return i;
    }
  }
  return -1;
}

function indexOfNumber(list: number[], value: number): number {
  for (let i = 0; i < list.length; i++) {
    if (list[i] === value) {
      return i;
    }
  }
  return -1;
}

@Component
export struct AppSettingsView {
  @Prop dark: boolean = false;
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  @Prop @Watch('onPagePropChanged') page: string = 'app-menu';
  @Prop hosts: HostProfile[] = [];
  @Prop @Watch('onForegroundTickChanged') foregroundTick: number = 0;
  @Prop @Watch('onBackTickChanged') backTick: number = 0;
  @Prop connectionLogText: string = '';

  @State i18nRev: number = 0;
  private unsubscribeI18n: (() => void) | null = null;

  t(key: string, fallback: string, params?: Map<string, string>): string {
    return mobileT(key, fallback, params);
  };

  private appearanceValueLabel(value: string): string {
    if (value === 'light') {
      return this.t('settings.appearance.theme.light', 'Light');
    }
    if (value === 'dark') {
      return this.t('settings.appearance.theme.dark', 'Dark');
    }
    return this.t('settings.appearance.theme.system', 'System');
  }

  private uiLanguageLabel(value: string): string {
    if (value === 'system') {
      const params = new Map<string, string>();
      params.set('language', this.languageNameFor(deviceUiLocale()));
      return this.t('settings.appearance.language.systemWithCurrent', 'System ({{language}})', params);
    }
    return this.languageNameFor(value);
  }

  private languageNameFor(locale: string): string {
    for (let i = 0; i < UI_LANGUAGES.length; i++) {
      if (UI_LANGUAGES[i] === locale) {
        return UI_LANGUAGE_NAMES[i];
      }
    }
    return 'English';
  }

  onBack: () => void = (): void => {
  };
  onNavigate: (page: string) => void = (page: string): void => {
  };
  onOpenHostSettings: (hostId: string) => void = (hostId: string): void => {
  };
  onPairComputer: () => void = (): void => {
  };
  onRefreshPages: () => void = (): void => {
  };
  onLocaleChanged: () => void = (): void => {
  };
  onAlert: (title: string, body: string) => void = (title: string, body: string): void => {
  };
  onRpc: (hostId: string, method: string, params: J | null) => Promise<RpcResponse> =
    (hostId: string, method: string, params: J | null): Promise<RpcResponse> => {
      const failed = new RpcResponse();
      failed.ok = false;
      failed.errorCode = 'unavailable';
      failed.errorMessage = 'Could not reach computer';
      failed.result = J.vNull();
      return Promise.resolve(failed);
    };
  onOpenCrashTest: () => void = (): void => {
  };
  onRefreshHosts: () => void = (): void => {
  };

  @State sheet: string = '';
  @State menuAppearance: string = APPEARANCE_SYSTEM;
  @State menuDefaultView: string = 'terminal';
  @State updateAvailableVersion: string = '';

  @State appAppearanceValue: string = APPEARANCE_SYSTEM;
  @State usageDisplayValue: string = USAGE_DISPLAY_USED;
  @State compactFoldersValue: boolean = false;
  @State languageValue: string = 'system';

  @State notifStored: boolean = false;
  @State notifGranted: boolean = false;
  @State notifBlocked: boolean = false;
  @State notifBusy: boolean = false;
  @State notifError: string = '';

  @State voicePhase: string = 'connecting';
  @State voiceError: string = '';
  @State voiceLoadError: string = '';
  @State voiceHostId: string = '';
  @State voiceHostName: string = '';
  @State voiceSetup: SpeechSetup | null = null;
  @State voiceBusyModelId: string = '';
  @State voiceBusyType: string = '';
  @State voiceConfiguring: boolean = false;

  @State termEchoMode: string = 'off';
  @State termEchoStyle: string = 'underline';
  @State termFont: string = 'system';
  @State termTextPx: number = 13;
  @State termHostStates: AutoRestoreHostView[] = [];
  @State autoRestoreHostId: string = '';
  @State autoRestoreHostName: string = '';

  @State terFont: string = 'system';
  @State terLineHeight: number = 1;
  @State terWeight: number = 300;
  @State terTextPx: number = 13;

  @State keysLayout: TerminalAccessoryLayoutState = defaultTerminalAccessoryLayout();
  @State keysCustom: CustomKeyModel[] = [];
  @State keysEditing: boolean = false;
  @State customEditorForToolbar: boolean = false;
  @State customKind: string = 'combo';
  @State customComboKey: string = 'c';
  @State customCtrl: boolean = true;
  @State customAlt: boolean = false;
  @State customShift: boolean = false;
  @State customLabel: string = '';
  @State customText: string = '';
  @State customEnter: boolean = true;
  @State customPickingKey: boolean = false;

  @State chatSize: number = 14;
  @State chatFont: string = 'system';
  @State chatSpacing: string = 'default';
  @State chatStored: boolean = false;

  @State linkOpenMode: string = LINK_OPEN_ASK;
  @State browserError: string = '';

  @State diagStatus: string = 'idle';
  @State diagChecks: TroubleshootCheck[] = [];
  @State issueTitle: string = '';
  @State issueSteps: string[] = [];

  @State updateCheckStatus: string = 'idle';
  @State updateLastCheckedAt: number = 0;
  @State aboutNow: number = 0;
  @State aboutLinkError: boolean = false;

  private lightTheme: OrcaTheme = themeFor(false);
  private darkTheme: OrcaTheme = themeFor(true);
  private lastPage: string = '';
  private voiceEpoch: number = 0;
  private voicePollTimer: number = -1;
  private termHostSeq: number = 0;
  private termSaveSeq: number = 0;
  private diagSeq: number = 0;
  private aboutClockTimer: number = -1;
  private aboutResultTimer: number = -1;
  private aboutTapCount: number = 0;
  private aboutTapTimer: number = -1;

  private pal(): OrcaTheme {
    return this.dark ? this.darkTheme : this.lightTheme;
  }

  private ctx(): common.UIAbilityContext {
    return getContext(this) as common.UIAbilityContext;
  }

  aboutToAppear(): void {
    this.unsubscribeI18n = subscribeMobileUiLocale((): void => {
      this.i18nRev++;
    });
    this.handlePageEntered();
  }

  aboutToDisappear(): void {
    if (this.unsubscribeI18n !== null) {
      this.unsubscribeI18n();
      this.unsubscribeI18n = null;
    }
    this.voiceEpoch++;
    this.stopVoicePolling();
    this.termHostSeq++;
    this.termSaveSeq++;
    this.diagSeq++;
    this.stopAboutTimers();
  }

  onPagePropChanged(): void {
    this.handlePageEntered();
  }

  onBackTickChanged(): void {
    this.handleBack();
  }

  onForegroundTickChanged(): void {
    if (this.page === 'notifications') {
      if (!this.notifBusy) {
        this.refreshNotificationState(false);
      }
    } else if (this.page === 'voice') {
      if (this.voicePhase === 'ready' && !this.voiceConfiguring &&
        this.voiceBusyModelId.length === 0) {
        this.voiceRefreshQuiet(this.voiceHostId, this.voiceEpoch);
      }
    } else if (this.page === 'terminal') {
      this.reloadTerminal();
    } else if (this.page === 'terminal-keys') {
      this.reloadTerminalKeys();
    } else if (this.page === 'about') {
      this.aboutNow = Date.now();
      if (this.updateCheckStatus === 'idle') {
        this.runUpdateCheck();
      }
    }
  }

  private handlePageEntered(): void {
    const previous = this.lastPage;
    const next = this.page;
    this.lastPage = next;
    this.sheet = '';
    this.customPickingKey = false;
    if (previous === 'voice' && next !== 'voice') {
      this.voiceEpoch++;
      this.stopVoicePolling();
      this.voiceConfiguring = false;
      this.voiceBusyModelId = '';
      this.voiceBusyType = '';
    }
    if (previous === 'about' && next !== 'about') {
      this.stopAboutTimers();
      this.aboutLinkError = false;
      if (this.updateCheckStatus !== 'checking') {
        this.updateCheckStatus = 'idle';
      }
    }
    if (previous === 'terminal' && next !== 'terminal') {
      this.termHostSeq++;
      this.termSaveSeq++;
    }
    if (previous === 'terminal-keys' && next !== 'terminal-keys') {
      this.keysEditing = false;
    }
    if (this.isTroubleshootPage(previous) && !this.isTroubleshootPage(next)) {
      this.diagSeq++;
      this.diagStatus = 'idle';
      this.diagChecks = [];
    }
    if (next === 'app-menu') {
      this.reloadMenu();
    } else if (next === 'app-hosts') {
      this.onRefreshHosts();
    } else if (next === 'appearance') {
      this.reloadAppearance();
    } else if (next === 'notifications') {
      this.refreshNotificationState(true);
    } else if (next === 'voice') {
      this.reloadVoice();
    } else if (next === 'terminal') {
      this.reloadTerminal();
    } else if (next === 'terminal-font') {
      this.reloadTerminalFont();
    } else if (next === 'terminal-keys') {
      this.reloadTerminalKeys();
    } else if (next === 'chat') {
      this.reloadChat();
    } else if (next === 'browser') {
      this.reloadBrowser();
    } else if (next === 'troubleshoot-issue') {
      this.loadIssue();
    } else if (next.startsWith('troubleshoot-issue:')) {
      this.loadIssue();
    } else if (next === 'about') {
      this.reloadAbout();
    }
  }

  private isTroubleshootPage(page: string): boolean {
    return page === 'troubleshoot' || page === 'troubleshoot-log' ||
      page.startsWith('troubleshoot-issue');
  }

  private parentPageOf(page: string): string {
    if (page === 'app-menu') {
      return '';
    }
    if (page === 'terminal-font' || page === 'terminal-keys') {
      return 'terminal';
    }
    if (page === 'troubleshoot-log' || page.startsWith('troubleshoot-issue')) {
      return 'troubleshoot';
    }
    return 'app-menu';
  }

  private pageTitle(): string {
    const page = this.page;
    if (page === 'app-menu') {
      return this.t('common.settings', 'Settings');
    }
    if (page === 'app-hosts') {
      return 'Hosts';
    }
    if (page === 'appearance') {
      return 'Appearance';
    }
    if (page === 'notifications') {
      return 'Notifications';
    }
    if (page === 'voice') {
      return 'Voice';
    }
    if (page === 'terminal') {
      return this.t('settings.menuItems.terminal', 'Terminal');
    }
    if (page === 'terminal-font') {
      return this.t('app.terminalSettings.fontAndSize', 'Font and size');
    }
    if (page === 'terminal-keys') {
      return 'Key row';
    }
    if (page === 'chat') {
      return 'Chat';
    }
    if (page === 'browser') {
      return 'Browser';
    }
    if (page === 'troubleshoot') {
      return this.t('diagnostics.troubleshootView.title', 'Troubleshooting');
    }
    if (page === 'troubleshoot-log') {
      return 'Connection log';
    }
    if (page.startsWith('troubleshoot-issue')) {
      return this.issueTitle.length > 0 ? this.issueTitle : this.t('diagnostics.troubleshootView.commonIssues', 'Common issues');
    }
    if (page === 'about') {
      return this.t('settings.aboutScreen.title', 'About');
    }
    return 'Settings';
  }

  private handleBack(): void {
    if (this.sheet === 'custom-editor') {
      if (this.customPickingKey) {
        this.customPickingKey = false;
      } else {
        this.sheet = '';
      }
      return;
    }
    if (this.sheet.length > 0) {
      this.sheet = '';
      return;
    }
    if (this.page === 'app-menu') {
      this.onBack();
      return;
    }
    const parent = this.parentPageOf(this.page);
    if (parent.length === 0) {
      this.onBack();
      return;
    }
    this.onNavigate(parent);
  }

  private reloadMenu(): void {
    this.menuAppearance = appearancePreference();
    this.menuDefaultView = defaultSessionViewPreference();
    this.onRefreshHosts();
  }

  private reloadAppearance(): void {
    this.appAppearanceValue = appearancePreference();
    this.usageDisplayValue = usageDisplayPreference();
    this.compactFoldersValue = compactFoldersPreference();
    this.languageValue = uiLanguagePreference();
  }

  private refreshNotificationState(clearError: boolean): void {
    if (this.notifBusy) {
      return;
    }
    if (clearError) {
      this.notifError = '';
    }
    const granted = notificationPermissionGranted();
    const stored = notificationsEnabledPreference();
    this.notifGranted = granted;
    this.notifStored = stored;
    this.notifBlocked = stored && !granted;
  }

  private reloadTerminal(): void {
    this.termEchoMode = predictiveEchoModePreference();
    this.termEchoStyle = predictiveEchoStylePreference();
    this.termFont = terminalFontPreference();
    this.termTextPx = terminalTextPxPreference();
    this.termHostSeq++;
    const seq = this.termHostSeq;
    const views: AutoRestoreHostView[] = [];
    for (const host of this.hosts) {
      if (host.userDisconnected) {
        continue;
      }
      const display = resolveHostDisplay(host);
      const kind = display.machineKind === null ? 'desktop' : display.machineKind;
      views.push(new AutoRestoreHostView(host.id, display.title, kind));
    }
    this.termHostStates = views;
    for (const view of views) {
      this.loadAutoRestore(view.hostId, seq);
    }
  }

  private loadAutoRestore(hostId: string, seq: number): void {
    this.onRpc(hostId, 'terminal.getAutoRestoreFit', null).then((resp: RpcResponse): void => {
      if (seq !== this.termHostSeq || this.page !== 'terminal') {
        return;
      }
      if (!resp.ok) {
        this.updateAutoRestoreHost(hostId, null, true, true);
        return;
      }
      let ms: number | null = null;
      if (resp.result.isNull()) {
        ms = null;
      } else if (resp.result.isObj()) {
        const node = resp.result.get('ms');
        if (node !== null && node.isNum()) {
          ms = node.n;
        } else if (node !== null && node.isNull()) {
          ms = null;
        }
      }
      this.updateAutoRestoreHost(hostId, ms, true, false);
    }).catch((): void => {
      if (seq !== this.termHostSeq || this.page !== 'terminal') {
        return;
      }
      this.updateAutoRestoreHost(hostId, null, true, true);
    });
  }

  private updateAutoRestoreHost(hostId: string, ms: number | null, loaded: boolean,
    offline: boolean): void {
    const next: AutoRestoreHostView[] = [];
    for (const view of this.termHostStates) {
      if (view.hostId === hostId) {
        const copy = new AutoRestoreHostView(view.hostId, view.hostName, view.machineKind);
        copy.ms = ms;
        copy.loaded = loaded;
        copy.offline = offline;
        next.push(copy);
      } else {
        next.push(view);
      }
    }
    this.termHostStates = next;
  }

  private autoRestoreHost(): AutoRestoreHostView | null {
    for (const view of this.termHostStates) {
      if (view.hostId === this.autoRestoreHostId) {
        return view;
      }
    }
    return null;
  }

  private saveAutoRestore(hostId: string, ms: number | null): void {
    this.updateAutoRestoreHost(hostId, ms, true, false);
    this.termSaveSeq++;
    const seq = this.termSaveSeq;
    const map = new Map<string, J>();
    map.set('ms', ms === null ? J.vNull() : J.vNum(ms));
    const params = J.vObj(map);
    this.onRpc(hostId, 'terminal.setAutoRestoreFit', params).then((resp: RpcResponse): void => {
      if (seq !== this.termSaveSeq || this.page !== 'terminal') {
        return;
      }
      if (!resp.ok) {
        this.reloadAutoRestoreHost(hostId);
        return;
      }
      let saved = ms;
      if (resp.result.isObj()) {
        const node = resp.result.get('ms');
        if (node !== null && node.isNum()) {
          saved = node.n;
        } else if (node !== null && node.isNull()) {
          saved = null;
        }
      } else if (resp.result.isNull()) {
        saved = null;
      }
      this.updateAutoRestoreHost(hostId, saved, true, false);
    }).catch((): void => {
      if (seq !== this.termSaveSeq || this.page !== 'terminal') {
        return;
      }
      this.reloadAutoRestoreHost(hostId);
    });
  }

  private reloadAutoRestoreHost(hostId: string): void {
    this.loadAutoRestore(hostId, this.termHostSeq);
  }

  private reloadTerminalFont(): void {
    this.terFont = terminalFontPreference();
    this.terLineHeight = terminalLineHeightPreference();
    this.terWeight = terminalWeightPreference();
    this.terTextPx = terminalTextPxPreference();
  }

  private reloadTerminalKeys(): void {
    this.keysLayout = parseTerminalAccessoryLayout(terminalAccessoryLayoutPreference());
    this.keysCustom = parseCustomKeys(customAccessoryKeysPreference());
    this.keysEditing = false;
  }

  private reloadChat(): void {
    this.chatSize = chatSizePreference();
    this.chatFont = chatFontPreference();
    this.chatSpacing = chatLineSpacingPreference();
    this.chatStored = chatStoredPreference();
  }

  private reloadBrowser(): void {
    this.browserError = '';
    try {
      this.linkOpenMode = linkOpenModePreference();
    } catch (e) {
      this.browserError = 'Could not load browser preferences. Try again.';
    }
  }

  private loadIssue(): void {
    const prefix = 'troubleshoot-issue:';
    let id = '';
    if (this.page.startsWith(prefix)) {
      id = this.page.slice(prefix.length);
    } else if (this.page === 'troubleshoot-issue') {
      id = '';
    }
    const endpoints: string[] = [];
    for (const host of this.hosts) {
      endpoints.push(host.endpoint);
    }
    const issues = commonIssues(endpoints);
    for (const issue of issues) {
      if (issue.id === id) {
        this.issueTitle = issue.title;
        this.issueSteps = issue.steps;
        return;
      }
    }
    this.issueTitle = '';
    this.issueSteps = [];
  }

  private reloadAbout(): void {
    this.aboutLinkError = false;
    this.aboutNow = Date.now();
    const last = appUpdateLastCheckedAt();
    this.updateLastCheckedAt = last === null ? 0 : last;
    this.startAboutClock();
    if (this.updateCheckStatus !== 'checking') {
      this.runUpdateCheck();
    }
  }

  private startAboutClock(): void {
    if (this.aboutClockTimer !== -1) {
      clearInterval(this.aboutClockTimer);
      this.aboutClockTimer = -1;
    }
    this.aboutClockTimer = setInterval((): void => {
      if (this.page === 'about') {
        this.aboutNow = Date.now();
      }
    }, 30000);
  }

  private stopAboutTimers(): void {
    if (this.aboutClockTimer !== -1) {
      clearInterval(this.aboutClockTimer);
      this.aboutClockTimer = -1;
    }
    if (this.aboutResultTimer !== -1) {
      clearTimeout(this.aboutResultTimer);
      this.aboutResultTimer = -1;
    }
    if (this.aboutTapTimer !== -1) {
      clearTimeout(this.aboutTapTimer);
      this.aboutTapTimer = -1;
    }
    this.aboutTapCount = 0;
  }

  private runUpdateCheck(): void {
    if (this.updateCheckStatus === 'checking') {
      return;
    }
    this.updateCheckStatus = 'checking';
    if (this.aboutResultTimer !== -1) {
      clearTimeout(this.aboutResultTimer);
      this.aboutResultTimer = -1;
    }
    const context = this.ctx();
    checkAppUpdate(context).then((result): void => {
      const at = Date.now();
      this.aboutNow = at;
      this.updateLastCheckedAt = at;
      saveAppUpdateLastCheckedAt(at);
      if (result.status === 'available') {
        this.updateAvailableVersion = result.version.length > 0 ? result.version : 'latest';
      }
      if (this.page !== 'about') {
        if (this.updateCheckStatus === 'checking') {
          this.updateCheckStatus = 'idle';
        }
        return;
      }
      if (result.status === 'available') {
        this.updateCheckStatus = 'idle';
      } else {
        this.updateCheckStatus = result.status === 'up-to-date' ? 'up-to-date' : 'failed';
        this.aboutResultTimer = setTimeout((): void => {
          this.aboutResultTimer = -1;
          if (this.updateCheckStatus === 'up-to-date' || this.updateCheckStatus === 'failed') {
            this.updateCheckStatus = 'idle';
          }
        }, 3000);
      }
    }).catch((): void => {
      if (this.page !== 'about') {
        if (this.updateCheckStatus === 'checking') {
          this.updateCheckStatus = 'idle';
        }
        return;
      }
      this.updateCheckStatus = 'failed';
      this.aboutResultTimer = setTimeout((): void => {
        this.aboutResultTimer = -1;
        if (this.updateCheckStatus === 'failed') {
          this.updateCheckStatus = 'idle';
        }
      }, 3000);
    });
  }

  private updateCheckLabel(): string {
    if (this.updateCheckStatus === 'checking') {
      return this.t('settings.appUpdateSettingsRows.checking', 'Checking…');
    }
    if (this.updateCheckStatus === 'up-to-date') {
      return this.t('settings.appUpdateSettingsRows.upToDate', 'Up to date');
    }
    if (this.updateCheckStatus === 'failed') {
      return this.t('settings.appUpdateSettingsRows.checkFailed', 'Couldn\'t check');
    }
    return appUpdateCheckedLabel(this.updateLastCheckedAt > 0 ? this.updateLastCheckedAt : null,
      this.aboutNow);
  }

  private handleVersionTap(): void {
    this.aboutTapCount++;
    if (this.aboutTapTimer !== -1) {
      clearTimeout(this.aboutTapTimer);
      this.aboutTapTimer = -1;
    }
    if (this.aboutTapCount >= 7) {
      this.aboutTapCount = 0;
      this.onOpenCrashTest();
      return;
    }
    this.aboutTapTimer = setTimeout((): void => {
      this.aboutTapTimer = -1;
      this.aboutTapCount = 0;
    }, 1500);
  }

  private openLink(url: string): void {
    openExternalUrl(this.ctx(), url).catch((): void => {
      this.onAlert('Couldn’t open the link', 'Try again.');
    });
  }

  private openAboutLink(url: string): void {
    this.aboutLinkError = false;
    openExternalUrl(this.ctx(), url).catch((): void => {
      this.aboutLinkError = true;
    });
  }

  private toggleNotifications(want: boolean): void {
    if (this.notifBusy || this.notifBlocked) {
      return;
    }
    this.notifBusy = true;
    this.notifError = '';
    let granted = notificationPermissionGranted();
    const finish = (): void => {
      this.notifBusy = false;
    };
    const continueAfterPermission = (): void => {
      this.notifGranted = granted;
      if (want && !granted) {
        saveNotificationsEnabledPreference(false);
        this.notifStored = false;
        this.notifBlocked = true;
        finish();
        return;
      }
      const next = want && granted;
      saveNotificationsEnabledPreference(next);
      this.notifStored = next;
      this.notifBlocked = false;
      finish();
    };
    try {
      if (want && !granted) {
        requestNotificationPermission(this.ctx()).then((ok: boolean): void => {
          granted = ok;
          continueAfterPermission();
        }).catch((): void => {
          continueAfterPermission();
        });
      } else {
        continueAfterPermission();
      }
    } catch (e) {
      this.notifBusy = false;
      this.notifError = 'Could not save notification settings. Try again.';
    }
  }

  private openSystemNotificationSettings(): void {
    openNotificationSettingsPage(this.ctx()).catch((): void => {
      this.notifError = 'Could not open system settings. Try again.';
    });
  }

  private stopVoicePolling(): void {
    if (this.voicePollTimer !== -1) {
      clearTimeout(this.voicePollTimer);
      this.voicePollTimer = -1;
    }
  }

  private voiceListParams(): J {
    const map = new Map<string, J>();
    map.set('locale', J.vStr(deviceLocaleTag()));
    return J.vObj(map);
  }

  private reloadVoice(): void {
    this.stopVoicePolling();
    this.voiceEpoch++;
    const epoch = this.voiceEpoch;
    this.voicePhase = 'connecting';
    this.voiceError = '';
    this.voiceLoadError = '';
    this.voiceHostId = '';
    this.voiceHostName = '';
    this.voiceSetup = null;
    this.voiceBusyModelId = '';
    this.voiceBusyType = '';
    this.voiceConfiguring = false;
    const candidates: HostProfile[] = [];
    for (const host of this.hosts) {
      if (!host.userDisconnected) {
        candidates.push(host);
      }
    }
    if (candidates.length === 0) {
      this.voicePhase = 'unavailable';
      return;
    }
    this.tryVoiceHosts(candidates, 0, epoch);
  }

  private tryVoiceHosts(candidates: HostProfile[], index: number, epoch: number): void {
    if (epoch !== this.voiceEpoch || this.page !== 'voice') {
      return;
    }
    if (index >= candidates.length) {
      this.voicePhase = 'unavailable';
      return;
    }
    const host = candidates[index];
    const display = resolveHostDisplay(host);
    this.onRpc(host.id, 'speech.models.list', this.voiceListParams())
      .then((resp: RpcResponse): void => {
        if (epoch !== this.voiceEpoch || this.page !== 'voice') {
          return;
        }
        if (resp.ok) {
          const parsed = parseSpeechSetup(resp.result);
          this.voiceHostId = host.id;
          this.voiceHostName = display.title;
          if (parsed === null) {
            this.voicePhase = 'error';
            this.voiceLoadError = 'Failed to load voice settings.';
            return;
          }
          this.voiceSetup = parsed;
          this.voicePhase = 'ready';
          this.voiceError = '';
          this.voiceLoadError = '';
          this.ensureVoicePolling();
          return;
        }
        const message = resp.errorMessage;
        if (message.indexOf('speech.models.list') !== -1 &&
          (resp.errorCode === 'method_not_found' ||
            message.indexOf('not available to mobile clients') !== -1)) {
          this.voiceHostId = host.id;
          this.voiceHostName = display.title;
          this.voicePhase = 'too-old';
          return;
        }
        if (resp.errorCode === 'unavailable' || resp.errorCode === 'timeout' ||
          resp.errorCode === 'disconnected') {
          this.tryVoiceHosts(candidates, index + 1, epoch);
          return;
        }
        this.voiceHostId = host.id;
        this.voiceHostName = display.title;
        this.voicePhase = 'error';
        this.voiceLoadError = speechErrorMessage(resp.errorCode, message,
          'Failed to load voice settings.');
      }).catch((): void => {
        if (epoch !== this.voiceEpoch || this.page !== 'voice') {
          return;
        }
        this.tryVoiceHosts(candidates, index + 1, epoch);
      });
  }

  private voiceAnyInFlight(setup: SpeechSetup): boolean {
    for (const model of setup.models) {
      if (speechModelInFlight(model)) {
        return true;
      }
    }
    return false;
  }

  private ensureVoicePolling(): void {
    const setup = this.voiceSetup;
    const should = this.page === 'voice' && this.voicePhase === 'ready' && setup !== null &&
      !this.voiceConfiguring && this.voiceBusyModelId.length === 0 &&
      this.voiceAnyInFlight(setup);
    if (!should) {
      this.stopVoicePolling();
      return;
    }
    if (this.voicePollTimer !== -1) {
      return;
    }
    this.voicePollTimer = setTimeout((): void => {
      this.voicePollTimer = -1;
      this.voicePollTick();
    }, 1500);
  }

  private voicePollTick(): void {
    if (this.page !== 'voice' || this.voicePhase !== 'ready' || this.voiceConfiguring ||
      this.voiceBusyModelId.length > 0 || this.voiceHostId.length === 0) {
      return;
    }
    const hostId = this.voiceHostId;
    const epoch = this.voiceEpoch;
    this.onRpc(hostId, 'speech.models.list', this.voiceListParams())
      .then((resp: RpcResponse): void => {
        if (epoch !== this.voiceEpoch || this.page !== 'voice') {
          return;
        }
        if (resp.ok && !this.voiceConfiguring && this.voiceBusyModelId.length === 0) {
          const parsed = parseSpeechSetup(resp.result);
          if (parsed !== null) {
            this.voiceSetup = parsed;
          }
        }
        this.ensureVoicePolling();
      }).catch((): void => {
        if (epoch === this.voiceEpoch) {
          this.ensureVoicePolling();
        }
      });
  }

  private voiceRefreshQuiet(hostId: string, epoch: number): void {
    if (hostId.length === 0) {
      return;
    }
    this.onRpc(hostId, 'speech.models.list', this.voiceListParams())
      .then((resp: RpcResponse): void => {
        if (epoch !== this.voiceEpoch || this.page !== 'voice' || this.voiceConfiguring ||
          this.voiceBusyModelId.length > 0) {
          return;
        }
        if (resp.ok) {
          const parsed = parseSpeechSetup(resp.result);
          if (parsed !== null) {
            this.voiceSetup = parsed;
          }
        }
        this.ensureVoicePolling();
      }).catch((): void => {
      });
  }

  private async voiceFetchSetup(hostId: string, epoch: number): Promise<SpeechSetup | null> {
    try {
      const resp = await this.onRpc(hostId, 'speech.models.list', this.voiceListParams());
      if (epoch !== this.voiceEpoch || this.page !== 'voice') {
        return null;
      }
      if (!resp.ok) {
        return null;
      }
      return parseSpeechSetup(resp.result);
    } catch (e) {
      return null;
    }
  }

  private voiceConfigure(params: J, fallback: string): void {
    const setup = this.voiceSetup;
    if (setup === null || this.voicePhase !== 'ready' || this.voiceConfiguring ||
      this.voiceBusyModelId.length > 0 || this.voiceHostId.length === 0) {
      return;
    }
    const hostId = this.voiceHostId;
    this.voiceEpoch++;
    const epoch = this.voiceEpoch;
    this.voiceConfiguring = true;
    this.voiceError = '';
    this.stopVoicePolling();
    this.onRpc(hostId, 'speech.dictation.setup', params)
      .then((resp: RpcResponse): void => {
        if (epoch !== this.voiceEpoch || this.page !== 'voice') {
          return;
        }
        this.voiceConfiguring = false;
        if (resp.ok) {
          const parsed = parseSpeechSetup(resp.result);
          if (parsed !== null) {
            this.voiceSetup = parsed;
            this.voiceError = '';
          } else {
            this.voiceError = fallback;
            this.voiceRefreshQuiet(hostId, epoch);
          }
        } else {
          this.voiceError = speechErrorMessage(resp.errorCode, resp.errorMessage, fallback);
          this.voiceRefreshQuiet(hostId, epoch);
        }
        this.ensureVoicePolling();
      }).catch((): void => {
        if (epoch !== this.voiceEpoch || this.page !== 'voice') {
          return;
        }
        this.voiceConfiguring = false;
        this.voiceError = fallback;
        this.voiceRefreshQuiet(hostId, epoch);
        this.ensureVoicePolling();
      });
  }

  private setVoiceEnabled(value: boolean): void {
    const setup = this.voiceSetup;
    if (setup === null || this.voiceConfiguring || this.voiceBusyModelId.length > 0) {
      return;
    }
    const next = cloneSpeechSetup(setup);
    next.enabled = value;
    this.voiceSetup = next;
    this.voiceConfigure(speechSetupParams(deviceLocaleTag(), true, value, false, '', false, '',
      false), 'Could not update');
  }

  private setVoiceMode(mode: string): void {
    const setup = this.voiceSetup;
    if (setup === null || this.voiceConfiguring || this.voiceBusyModelId.length > 0) {
      return;
    }
    const settings = speechModeSettings(mode);
    const next = cloneSpeechSetup(setup);
    next.dictationMode = settings.dictationMode;
    if (setup.hasHoldToRecord) {
      next.dictationHoldToRecord = settings.dictationHoldToRecord;
    }
    this.voiceSetup = next;
    this.voiceConfigure(speechSetupParams(deviceLocaleTag(), false, false, false, '', true,
      settings.dictationMode, settings.dictationHoldToRecord), 'Could not update');
  }

  private async useVoiceModel(model: SpeechModel): Promise<void> {
    const setup = this.voiceSetup;
    if (setup === null || this.voicePhase !== 'ready' || this.voiceConfiguring ||
      this.voiceBusyModelId.length > 0 || this.voiceHostId.length === 0) {
      return;
    }
    const hostId = this.voiceHostId;
    this.voiceEpoch++;
    const epoch = this.voiceEpoch;
    this.stopVoicePolling();
    this.voiceBusyModelId = model.id;
    this.voiceBusyType = 'select';
    this.voiceError = '';
    const params = speechSetupParams(deviceLocaleTag(), true, true, true, model.id, false, '', false);
    try {
      const resp = await this.onRpc(hostId, 'speech.dictation.setup', params);
      if (epoch !== this.voiceEpoch || this.page !== 'voice') {
        return;
      }
      this.voiceBusyModelId = '';
      this.voiceBusyType = '';
      if (resp.ok) {
        const parsed = parseSpeechSetup(resp.result);
        if (parsed !== null) {
          this.voiceSetup = parsed;
          this.sheet = '';
        } else {
          this.voiceError = 'Could not select model';
          this.voiceRefreshQuiet(hostId, epoch);
        }
      } else {
        this.voiceError = speechErrorMessage(resp.errorCode, resp.errorMessage,
          'Could not select model');
        this.voiceRefreshQuiet(hostId, epoch);
      }
      this.ensureVoicePolling();
    } catch (e) {
      if (epoch !== this.voiceEpoch || this.page !== 'voice') {
        return;
      }
      this.voiceBusyModelId = '';
      this.voiceBusyType = '';
      this.voiceError = 'Could not select model';
      this.voiceRefreshQuiet(hostId, epoch);
      this.ensureVoicePolling();
    }
  }

  private async downloadVoiceModel(model: SpeechModel): Promise<void> {
    const setup = this.voiceSetup;
    if (setup === null || this.voicePhase !== 'ready' || this.voiceConfiguring ||
      this.voiceBusyModelId.length > 0 || this.voiceHostId.length === 0) {
      return;
    }
    const hostId = this.voiceHostId;
    this.voiceEpoch++;
    const epoch = this.voiceEpoch;
    this.stopVoicePolling();
    this.voiceBusyModelId = model.id;
    this.voiceBusyType = 'download';
    this.voiceError = '';
    const map = new Map<string, J>();
    map.set('modelId', J.vStr(model.id));
    try {
      const resp = await this.onRpc(hostId, 'speech.models.download', J.vObj(map));
      if (epoch !== this.voiceEpoch || this.page !== 'voice') {
        return;
      }
      this.voiceBusyModelId = '';
      this.voiceBusyType = '';
      if (resp.ok) {
        let parsed = parseSpeechSetup(resp.result);
        if (parsed === null) {
          parsed = await this.voiceFetchSetup(hostId, epoch);
        }
        if (epoch !== this.voiceEpoch || this.page !== 'voice') {
          return;
        }
        if (parsed !== null) {
          this.voiceSetup = parsed;
        }
      } else {
        const message = speechErrorMessage(resp.errorCode, resp.errorMessage, 'Download failed');
        const parsed = await this.voiceFetchSetup(hostId, epoch);
        if (epoch !== this.voiceEpoch || this.page !== 'voice') {
          return;
        }
        if (parsed !== null) {
          this.voiceSetup = parsed;
        }
        this.voiceError = message;
      }
      this.ensureVoicePolling();
    } catch (e) {
      if (epoch !== this.voiceEpoch || this.page !== 'voice') {
        return;
      }
      this.voiceBusyModelId = '';
      this.voiceBusyType = '';
      this.voiceError = 'Download failed';
      this.voiceRefreshQuiet(hostId, epoch);
      this.ensureVoicePolling();
    }
  }

  private async deleteVoiceModel(model: SpeechModel): Promise<void> {
    const setup = this.voiceSetup;
    if (setup === null || this.voicePhase !== 'ready' || this.voiceConfiguring ||
      this.voiceBusyModelId.length > 0 || this.voiceHostId.length === 0) {
      return;
    }
    const hostId = this.voiceHostId;
    const deletedSelected = setup.selectedModelId === model.id;
    this.voiceEpoch++;
    const epoch = this.voiceEpoch;
    this.stopVoicePolling();
    this.voiceBusyModelId = model.id;
    this.voiceBusyType = 'delete';
    this.voiceError = '';
    const map = new Map<string, J>();
    map.set('modelId', J.vStr(model.id));
    map.set('locale', J.vStr(deviceLocaleTag()));
    try {
      const resp = await this.onRpc(hostId, 'speech.models.delete', J.vObj(map));
      if (epoch !== this.voiceEpoch || this.page !== 'voice') {
        return;
      }
      this.voiceBusyModelId = '';
      this.voiceBusyType = '';
      if (resp.ok) {
        let parsed = parseSpeechSetup(resp.result);
        if (parsed === null) {
          parsed = await this.voiceFetchSetup(hostId, epoch);
        }
        if (epoch !== this.voiceEpoch || this.page !== 'voice') {
          return;
        }
        if (parsed !== null) {
          this.voiceSetup = parsed;
          if (deletedSelected) {
            this.sheet = '';
          }
        }
      } else {
        this.voiceError = speechErrorMessage(resp.errorCode, resp.errorMessage, 'Delete failed');
        this.voiceRefreshQuiet(hostId, epoch);
      }
      this.ensureVoicePolling();
    } catch (e) {
      if (epoch !== this.voiceEpoch || this.page !== 'voice') {
        return;
      }
      this.voiceBusyModelId = '';
      this.voiceBusyType = '';
      this.voiceError = 'Delete failed';
      this.voiceRefreshQuiet(hostId, epoch);
      this.ensureVoicePolling();
    }
  }

  private voiceSelectedModelLabel(): string {
    const setup = this.voiceSetup;
    if (setup === null) {
      return 'None selected';
    }
    for (const model of setup.models) {
      if (model.id === setup.selectedModelId) {
        return speechModelLabel(model);
      }
    }
    return 'None selected';
  }

  private voiceCurrentModeLabel(): string {
    const setup = this.voiceSetup;
    if (setup === null) {
      return 'Toggle';
    }
    const current = speechCurrentMode(setup);
    const options = speechModeOptions(setup);
    for (const option of options) {
      if (option.value === current) {
        return option.label;
      }
    }
    return 'Toggle';
  }

  private voiceModels(): SpeechModel[] {
    const setup = this.voiceSetup;
    return setup === null ? [] : setup.models;
  }

  private voiceRowKey(model: SpeechModel): string {
    const setup = this.voiceSetup;
    const selected = setup !== null && setup.selectedModelId === model.id ? '1' : '0';
    return model.id + '|' + model.status + '|' + String(model.progress) + '|' +
      (model.restoring ? '1' : '0') + '|' + selected + '|' + this.voiceBusyModelId + '|' +
      this.voiceBusyType + '|' + (this.voiceConfiguring ? '1' : '0');
  }

  private voiceAnyBusy(): boolean {
    return this.voiceBusyModelId.length > 0 || this.voiceConfiguring;
  }

  private voiceRowAction(model: SpeechModel): string {
    const setup = this.voiceSetup;
    return setup === null ? 'download' : speechModelRowAction(model, setup.selectedModelId);
  }

  private voiceRowNeedsKey(model: SpeechModel): boolean {
    return this.voiceRowAction(model) === 'needs-api-key';
  }

  private voiceRowSubtitle(model: SpeechModel): string {
    return speechModelSubtitle(model, this.voiceRowNeedsKey(model));
  }

  private voiceCanDelete(model: SpeechModel): boolean {
    const action = this.voiceRowAction(model);
    return model.provider !== 'openai' && (action === 'use' || action === 'in-use');
  }

  private voiceRowTap(model: SpeechModel): void {
    if (this.voiceAnyBusy()) {
      return;
    }
    const action = this.voiceRowAction(model);
    if (action === 'use') {
      this.useVoiceModel(model);
    } else if (action === 'download') {
      this.downloadVoiceModel(model);
    }
  }

  private openCustomEditor(forToolbar: boolean): void {
    this.customKind = 'combo';
    this.customComboKey = 'c';
    this.customCtrl = true;
    this.customAlt = false;
    this.customShift = false;
    this.customLabel = '';
    this.customText = '';
    this.customEnter = true;
    this.customPickingKey = false;
    this.customEditorForToolbar = forToolbar;
    this.sheet = 'custom-editor';
  }

  private comboModifiers(): string[] {
    const out: string[] = [];
    if (this.customCtrl) {
      out.push('ctrl');
    }
    if (this.customAlt) {
      out.push('alt');
    }
    if (this.customShift) {
      out.push('shift');
    }
    return out;
  }

  private shortcutKeyLabel(): string {
    if (this.customComboKey.length === 1) {
      return this.customComboKey.toUpperCase();
    }
    return specialKeyLabel(this.customComboKey);
  }

  private comboPreviewLabel(): string {
    const result = buildTerminalShortcutKey(this.customComboKey, this.comboModifiers());
    if (result !== null) {
      return result.label;
    }
    const parts: string[] = [];
    if (this.customCtrl) {
      parts.push('Ctrl');
    }
    if (this.customAlt) {
      parts.push('Alt');
    }
    if (this.customShift) {
      parts.push('Shift');
    }
    parts.push(this.shortcutKeyLabel());
    return parts.join('+');
  }

  private macroFallbackName(): string {
    const trimmed = this.customText.trim();
    return trimmed.length > 12 ? trimmed.slice(0, 12) : trimmed;
  }

  private macroName(): string {
    const label = this.customLabel.trim();
    return label.length > 0 ? label : this.macroFallbackName();
  }

  private customEditorTitle(): string {
    if (this.customPickingKey) {
      return 'Key';
    }
    return this.t('components.customKeyModal.title', 'Add a key');
  }

  private customEditorSubtitle(): string {
    if (this.customPickingKey) {
      return '';
    }
    if (this.customKind === 'combo') {
      const result = buildTerminalShortcutKey(this.customComboKey, this.comboModifiers());
      return result === null ? '' : result.label;
    }
    return this.macroName();
  }

  private customCanAdd(): boolean {
    if (this.customKind === 'combo') {
      return buildTerminalShortcutKey(this.customComboKey, this.comboModifiers()) !== null;
    }
    return this.customText.trim().length > 0;
  }

  private addCustomKey(): void {
    if (!this.customCanAdd()) {
      return;
    }
    const key = new CustomKeyModel();
    key.id = 'custom-' + String(Date.now());
    key.enter = false;
    key.visible = true;
    if (this.customKind === 'combo') {
      const result = buildTerminalShortcutKey(this.customComboKey, this.comboModifiers());
      if (result === null) {
        return;
      }
      key.label = result.label;
      key.bytes = result.bytes;
    } else {
      const macroText = this.customText;
      const name = this.macroName();
      if (name.length === 0 || macroText.length === 0) {
        return;
      }
      key.label = name;
      key.bytes = this.customEnter ? macroText + '\r' : macroText;
    }
    const nextCustom = this.keysCustom.slice();
    nextCustom.push(key);
    this.persistCustom(nextCustom);
    if (this.customEditorForToolbar) {
      const ids = effectiveToolbarIds(this.keysLayout, nextCustom).slice();
      ids.push('custom:' + key.id);
      this.persistLayout(setToolbarIds(this.keysLayout, ids));
    }
    this.sheet = '';
    this.customPickingKey = false;
  }

  private persistLayout(layout: TerminalAccessoryLayoutState): void {
    this.keysLayout = layout;
    saveTerminalAccessoryLayoutPreference(serializeTerminalAccessoryLayout(layout));
    this.onRefreshPages();
  }

  private persistCustom(keys: CustomKeyModel[]): void {
    this.keysCustom = keys;
    saveCustomAccessoryKeysPreference(serializeCustomKeys(keys));
    this.onRefreshPages();
  }

  private visibleBuiltInIds(): string[] {
    const out: string[] = [];
    for (const id of this.keysLayout.orderedBuiltInIds) {
      if (this.keysLayout.visibleBuiltInIds.indexOf(id) !== -1) {
        out.push(id);
      }
    }
    return out;
  }

  private visibleCustomKeys(): CustomKeyModel[] {
    const out: CustomKeyModel[] = [];
    for (const key of this.keysCustom) {
      if (key.visible !== false) {
        out.push(key);
      }
    }
    return out;
  }

  private hiddenBuiltInKeys(): TerminalKeyDef[] {
    const out: TerminalKeyDef[] = [];
    for (const id of this.keysLayout.orderedBuiltInIds) {
      if (this.keysLayout.visibleBuiltInIds.indexOf(id) !== -1) {
        continue;
      }
      const def = terminalKeyDef(id);
      if (def !== null) {
        out.push(def);
      }
    }
    return out;
  }

  private hiddenCustomKeys(): CustomKeyModel[] {
    const out: CustomKeyModel[] = [];
    for (const key of this.keysCustom) {
      if (key.visible === false) {
        out.push(key);
      }
    }
    return out;
  }

  private moveBuiltIn(id: string, direction: number): void {
    this.persistLayout(moveVisibleBuiltIn(this.keysLayout, id, direction));
  }

  private moveCustomKey(id: string, direction: number): void {
    const shown = this.visibleCustomKeys();
    let at = -1;
    for (let i = 0; i < shown.length; i++) {
      if (shown[i].id === id) {
        at = i;
        break;
      }
    }
    const target = at + direction;
    if (at === -1 || target < 0 || target >= shown.length) {
      return;
    }
    const leftId = shown[at].id;
    const rightId = shown[target].id;
    const next: CustomKeyModel[] = [];
    for (const key of this.keysCustom) {
      if (key.id === leftId) {
        next.push(this.customKeyWithId(rightId));
      } else if (key.id === rightId) {
        next.push(this.customKeyWithId(leftId));
      } else {
        next.push(key);
      }
    }
    this.persistCustom(next);
  }

  private customKeyWithId(id: string): CustomKeyModel {
    for (const key of this.keysCustom) {
      if (key.id === id) {
        const copy = new CustomKeyModel();
        copy.id = key.id;
        copy.label = key.label;
        copy.bytes = key.bytes;
        copy.enter = key.enter;
        copy.visible = key.visible;
        return copy;
      }
    }
    return new CustomKeyModel();
  }

  private removeCustomKey(id: string): void {
    const next: CustomKeyModel[] = [];
    for (const key of this.keysCustom) {
      if (key.id !== id) {
        next.push(key);
      }
    }
    this.persistCustom(next);
    if (this.keysLayout.toolbarItemIds !== null) {
      const ids: string[] = [];
      for (const item of this.keysLayout.toolbarItemIds) {
        if (item !== 'custom:' + id) {
          ids.push(item);
        }
      }
      this.persistLayout(setToolbarIds(this.keysLayout, ids));
    }
  }

  private setCustomKeyVisible(id: string, visible: boolean): void {
    const next: CustomKeyModel[] = [];
    for (const key of this.keysCustom) {
      if (key.id === id) {
        const copy = new CustomKeyModel();
        copy.id = key.id;
        copy.label = key.label;
        copy.bytes = key.bytes;
        copy.enter = key.enter;
        copy.visible = visible;
        next.push(copy);
      } else {
        next.push(key);
      }
    }
    this.persistCustom(next);
  }

  private openAddKeySheet(): void {
    let count = 0;
    for (const def of this.hiddenBuiltInKeys()) {
      if (def.id.length > 0) {
        count++;
      }
    }
    for (const key of this.hiddenCustomKeys()) {
      if (key.id.length > 0) {
        count++;
      }
    }
    if (count === 0) {
      this.openCustomEditor(false);
      return;
    }
    this.sheet = 'more-add';
  }

  private toggleKeysEditing(): void {
    this.keysEditing = !this.keysEditing;
  }

  private sheetTitle(): string {
    const sheet = this.sheet;
    if (sheet === 'language') {
      return 'Language';
    }
    if (sheet === 'echo-mode') {
      return 'Predictive local echo';
    }
    if (sheet === 'echo-style') {
      return 'Predicted text style';
    }
    if (sheet === 'auto-restore') {
      return this.t('app.terminalSettings.leaveAppHeading', 'When you leave the app');
    }
    if (sheet === 'terminal-font') {
      return 'Terminal font';
    }
    if (sheet === 'toolbar-add') {
      return 'Add to toolbar';
    }
    if (sheet === 'more-add') {
      return this.t('components.customKeyModal.title', 'Add a key');
    }
    if (sheet === 'voice-mode') {
      return 'Mode';
    }
    if (sheet === 'voice-models') {
      return 'Model';
    }
    if (sheet === 'chat-font') {
      return 'Chat font';
    }
    return '';
  }

  private sheetSubtitle(): string {
    if (this.sheet === 'auto-restore') {
      return this.autoRestoreHostName;
    }
    if (this.sheet === 'voice-mode' || this.sheet === 'voice-models') {
      return this.voiceHostName;
    }
    return '';
  }

  private rowsFromOptions(options: PickerOption[], selectedValue: string): PickerDisplayRow[] {
    const out: PickerDisplayRow[] = [];
    let lastSection = '';
    for (const option of options) {
      let header = '';
      if (option.section.length > 0 && option.section !== lastSection) {
        header = option.section;
        lastSection = option.section;
      }
      out.push(new PickerDisplayRow(header, option, option.value === selectedValue));
    }
    return out;
  }

  private languageOptions(): PickerOption[] {
    const out: PickerOption[] = [];
    for (let i = 0; i < UI_LANGUAGES.length; i++) {
      out.push(new PickerOption(this.uiLanguageLabel(UI_LANGUAGES[i]), UI_LANGUAGES[i]));
    }
    return out;
  }

  private echoModeOptions(): PickerOption[] {
    return [
      new PickerOption(this.t('app.terminalSettings.predictiveEchoOff', 'Off'), PREDICTIVE_ECHO_MODES[0],
        this.t('app.terminalSettings.predictiveEchoOffDetail', 'Wait for the host to echo every keystroke.')),
      new PickerOption(this.t('app.terminalSettings.predictiveEchoAuto', 'Auto'), PREDICTIVE_ECHO_MODES[1],
        this.t('app.terminalSettings.predictiveEchoAutoDetail', 'Predict typing automatically on high-latency links.')),
      new PickerOption(this.t('app.terminalSettings.predictiveEchoAlways', 'Always'), PREDICTIVE_ECHO_MODES[2],
        this.t('app.terminalSettings.predictiveEchoAlwaysDetail', 'Predict typing once the prompt confirms echo.'))
    ];
  }

  private echoStyleOptions(): PickerOption[] {
    const out: PickerOption[] = [];
    for (let i = 0; i < PREDICTIVE_ECHO_STYLES.length; i++) {
      const styleKeys: string[] = ['app.terminalSettings.predictiveEchoStyleUnderline', 'app.terminalSettings.predictiveEchoStyleDim', 'app.terminalSettings.predictiveEchoStyleNone'];
      const styleFallbacks: string[] = ['Underline', 'Dim', 'None'];
      out.push(new PickerOption(this.t(styleKeys[i], styleFallbacks[i]), PREDICTIVE_ECHO_STYLES[i]));
    }
    return out;
  }

  private terminalFontOptions(): PickerOption[] {
    return [
      new PickerOption(this.t('app.terminalSettings.systemMono', 'System mono'), 'system', this.t('app.terminalSettings.defaultFont', 'Default'), this.t('app.terminalSettings.fontsOnDevice', 'On this device')),
      new PickerOption('Courier New', 'courier-new', '', this.t('app.terminalSettings.fontsOnDevice', 'On this device')),
      new PickerOption('JetBrains Mono', 'jetbrains-mono', '', 'Included with AICloud'),
      new PickerOption('Fira Code', 'fira-code', '', 'Included with AICloud'),
      new PickerOption('Geist Mono', 'geist-mono', '', 'Included with AICloud')
    ];
  }

  private toolbarAddOptions(): PickerOption[] {
    const out: PickerOption[] = [];
    const ids = addableToolbarIds(this.keysLayout, this.keysCustom);
    for (const id of ids) {
      out.push(new PickerOption(toolbarItemTitle(id, this.keysCustom), id,
        toolbarItemDetail(id, this.keysCustom)));
    }
    out.push(new PickerOption('New key…', '__new__'));
    return out;
  }

  private moreAddOptions(): PickerOption[] {
    const out: PickerOption[] = [];
    for (const def of this.hiddenBuiltInKeys()) {
      out.push(new PickerOption(def.title, 'builtin:' + def.id, terminalKeyRowGlyph(def)));
    }
    for (const key of this.hiddenCustomKeys()) {
      out.push(new PickerOption(key.label, 'custom:' + key.id, customKeyDisplayBytes(key)));
    }
    out.push(new PickerOption('New key…', '__new__'));
    return out;
  }

  private chatFontOptions(): PickerOption[] {
    return [
      new PickerOption('System', 'system', 'Roboto'),
      new PickerOption('Serif', 'serif', 'Noto Serif'),
      new PickerOption('Monospace', 'mono', 'Same as code')
    ];
  }

  private sheetRows(): PickerDisplayRow[] {
    const sheet = this.sheet;
    if (sheet === 'language') {
      return this.rowsFromOptions(this.languageOptions(), this.languageValue);
    }
    if (sheet === 'echo-mode') {
      return this.rowsFromOptions(this.echoModeOptions(), this.termEchoMode);
    }
    if (sheet === 'echo-style') {
      return this.rowsFromOptions(this.echoStyleOptions(), this.termEchoStyle);
    }
    if (sheet === 'auto-restore') {
      const host = this.autoRestoreHost();
      const selected = autoRestoreValueFromMs(host === null ? null : host.ms);
      return this.rowsFromOptions(autoRestorePickerOptions(), selected);
    }
    if (sheet === 'terminal-font') {
      return this.rowsFromOptions(this.terminalFontOptions(), this.terFont);
    }
    if (sheet === 'toolbar-add') {
      return this.rowsFromOptions(this.toolbarAddOptions(), '');
    }
    if (sheet === 'more-add') {
      return this.rowsFromOptions(this.moreAddOptions(), '');
    }
    if (sheet === 'voice-mode') {
      const setup = this.voiceSetup;
      if (setup === null) {
        return [];
      }
      return this.rowsFromOptions(speechModeOptions(setup), speechCurrentMode(setup));
    }
    if (sheet === 'chat-font') {
      return this.rowsFromOptions(this.chatFontOptions(), this.chatFont);
    }
    return [];
  }

  private sheetRowKey(row: PickerDisplayRow): string {
    return this.sheet + '|' + row.option.value + '|' + row.option.label + '|' +
      (row.selected ? '1' : '0') + '|' + row.header;
  }

  private handleSheetPick(value: string): void {
    const sheet = this.sheet;
    if (sheet === 'language') {
      saveUiLanguagePreference(value);
      this.languageValue = uiLanguagePreference();
      activateMobileUiLocale(value);
      this.sheet = '';
      this.onLocaleChanged();
      this.onRefreshPages();
      return;
    }
    if (sheet === 'echo-mode') {
      savePredictiveEchoModePreference(value);
      this.termEchoMode = predictiveEchoModePreference();
      this.sheet = '';
      this.onRefreshPages();
      return;
    }
    if (sheet === 'echo-style') {
      savePredictiveEchoStylePreference(value);
      this.termEchoStyle = predictiveEchoStylePreference();
      this.sheet = '';
      this.onRefreshPages();
      return;
    }
    if (sheet === 'auto-restore') {
      const hostId = this.autoRestoreHostId;
      const ms = value === 'null' ? null : Number(value);
      this.sheet = '';
      if (hostId.length > 0) {
        this.saveAutoRestore(hostId, ms);
      }
      return;
    }
    if (sheet === 'terminal-font') {
      saveTerminalFontPreference(value);
      this.terFont = terminalFontPreference();
      this.sheet = '';
      this.onRefreshPages();
      return;
    }
    if (sheet === 'toolbar-add') {
      if (value === '__new__') {
        this.openCustomEditor(true);
        return;
      }
      const ids = effectiveToolbarIds(this.keysLayout, this.keysCustom).slice();
      if (ids.indexOf(value) === -1) {
        ids.push(value);
      }
      this.persistLayout(setToolbarIds(this.keysLayout, ids));
      this.sheet = '';
      return;
    }
    if (sheet === 'more-add') {
      if (value === '__new__') {
        this.openCustomEditor(false);
        return;
      }
      if (value.startsWith('builtin:')) {
        const id = value.slice('builtin:'.length);
        this.persistLayout(setBuiltInVisible(this.keysLayout, id, true));
      } else if (value.startsWith('custom:')) {
        const id = value.slice('custom:'.length);
        this.setCustomKeyVisible(id, true);
      }
      this.sheet = '';
      return;
    }
    if (sheet === 'voice-mode') {
      this.sheet = '';
      this.setVoiceMode(value);
      return;
    }
    if (sheet === 'chat-font') {
      saveChatTextPreference(this.chatSize, value, this.chatSpacing);
      this.chatFont = chatFontPreference();
      this.chatStored = chatStoredPreference();
      this.sheet = '';
      this.onRefreshPages();
      return;
    }
  }

  private saveAppearance(value: string): void {
    const previous = this.appAppearanceValue;
    this.appAppearanceValue = value;
    try {
      setEntryAppearance(this.ctx(), value);
      saveAppearancePreference(value);
      this.menuAppearance = appearancePreference();
      this.onRefreshPages();
    } catch (e) {
      this.appAppearanceValue = previous;
    }
  }

  private saveUsageDisplay(value: string): void {
    this.usageDisplayValue = value;
    saveUsageDisplayPreference(value);
    this.onRefreshPages();
  }

  private saveCompactFolders(value: boolean): void {
    this.compactFoldersValue = value;
    saveCompactFoldersPreference(value);
    this.onRefreshPages();
  }

  private selectDefaultView(value: string): void {
    this.menuDefaultView = value;
    saveDefaultSessionViewPreference(value);
    this.onRefreshPages();
  }

  private selectLinkOpenMode(value: string): void {
    const previous = this.linkOpenMode;
    this.linkOpenMode = value;
    this.browserError = '';
    try {
      saveLinkOpenModePreference(value);
      if (linkOpenModePreference() !== value) {
        throw new Error('link open mode not saved');
      }
      this.onRefreshPages();
    } catch (e) {
      this.linkOpenMode = previous;
      this.browserError = 'Could not save browser preferences. Try again.';
    }
  }

  private commitTerminalTextPx(px: number): void {
    saveTerminalTextPxPreference(px);
    this.terTextPx = terminalTextPxPreference();
    this.onRefreshPages();
  }

  private commitChatText(size: number): void {
    saveChatTextPreference(size, this.chatFont, this.chatSpacing);
    this.chatStored = chatStoredPreference();
    this.onRefreshPages();
  }

  private resetChatText(): void {
    resetChatTextPreference();
    this.chatSize = chatSizePreference();
    this.chatFont = chatFontPreference();
    this.chatSpacing = chatLineSpacingPreference();
    this.chatStored = chatStoredPreference();
    this.onRefreshPages();
  }

  private resetTerminalFont(): void {
    saveTerminalFontPreference('system');
    saveTerminalLineHeightPreference(1);
    saveTerminalWeightPreference(300);
    saveTerminalTextPxPreference(13);
    this.reloadTerminalFont();
    this.onRefreshPages();
  }

  private resetTerminalKeys(): void {
    const next = defaultTerminalAccessoryLayout();
    next.smartRail = this.keysLayout.smartRail;
    this.keysEditing = false;
    this.persistLayout(next);
  }

  private hostEndpoints(): string[] {
    const out: string[] = [];
    for (const host of this.hosts) {
      out.push(host.endpoint);
    }
    return out;
  }

  private troubleshootIssues(): CommonIssue[] {
    return commonIssues(this.hostEndpoints());
  }

  private addDiagCheck(seq: number, id: string, label: string, detail: string,
    status: string): void {
    if (seq !== this.diagSeq) {
      return;
    }
    const next = this.diagChecks.slice();
    next.push(new TroubleshootCheck(id, label, detail, status));
    this.diagChecks = next;
  }

  private async runDiagnostics(): Promise<void> {
    if (this.diagStatus === 'running') {
      return;
    }
    this.diagSeq++;
    const seq = this.diagSeq;
    this.diagStatus = 'running';
    this.diagChecks = [];
    let pairedHosts: HostProfile[] = [];
    try {
      this.onRefreshHosts();
      pairedHosts = loadPairedHostsSnapshot();
      this.addDiagCheck(seq, 'paired', this.t('diagnostics.useTroubleshootDiagnostics.pairedHosts', 'Paired hosts'),
        pairedHosts.length === 0 ? this.t('diagnostics.useTroubleshootDiagnostics.noPairedHosts', 'None — scan a QR to pair') : this.t('diagnostics.useTroubleshootDiagnostics.pairedCount', '{{count}} paired').replace('{{count}}', String(pairedHosts.length)),
        pairedHosts.length === 0 ? 'fail' : 'pass');
    } catch (e) {
      this.addDiagCheck(seq, 'paired', this.t('diagnostics.useTroubleshootDiagnostics.pairedHosts', 'Paired hosts'), this.t('diagnostics.useTroubleshootDiagnostics.hostDataFailed', 'Could not read host data'), 'warn');
    }
    if (seq !== this.diagSeq) {
      return;
    }
    let internet = 'fail';
    try {
      internet = await checkInternetReachable();
    } catch (e) {
      internet = 'fail';
    }
    if (seq !== this.diagSeq) {
      return;
    }
    this.addDiagCheck(seq, 'internet', this.t('diagnostics.useTroubleshootDiagnostics.internet', 'Internet'),
      internet === 'pass' ? this.t('diagnostics.useTroubleshootDiagnostics.connected', 'Connected') : (internet === 'warn' ? this.t('diagnostics.useTroubleshootDiagnostics.unexpectedResponse', 'Unexpected response') : this.t('diagnostics.useTroubleshootDiagnostics.noConnection', 'No connection')),
      internet);
    for (const host of pairedHosts) {
      if (seq !== this.diagSeq) {
        return;
      }
      const display = resolveHostDisplay(host);
      let reachable = false;
      try {
        reachable = await testHostReachability(host.endpoint);
      } catch (e) {
        reachable = false;
      }
      if (seq !== this.diagSeq) {
        return;
      }
      this.addDiagCheck(seq, 'host-' + host.id, display.title,
        reachable ? this.t('diagnostics.useTroubleshootDiagnostics.reachable', 'Reachable at {{endpoint}}').replace('{{endpoint}}', hostEndpointForDisplay(host.endpoint))
          : unreachableHostDetail(host.endpoint, display.title),
        reachable ? 'pass' : 'fail');
    }
    if (seq !== this.diagSeq) {
      return;
    }
    const info = platformInfo();
    const platformText = (info.name + (info.version.length > 0 ? ' ' + info.version : '')).trim();
    this.addDiagCheck(seq, 'platform', this.t('diagnostics.useTroubleshootDiagnostics.platform', 'Platform'), platformText, 'pass');
    if (seq !== this.diagSeq) {
      return;
    }
    this.diagStatus = 'done';
  }

  private diagSummary(): string {
    let failures = 0;
    for (const check of this.diagChecks) {
      if (check.status === 'fail') {
        failures++;
      }
    }
    if (failures === 0) {
      return this.t('diagnostics.troubleshootView.allGood', 'All good');
    }
    if (failures === 1) {
      return this.t('diagnostics.troubleshootView.problems_one', '1 problem').replace('{{count}}', '1');
    }
    return this.t('diagnostics.troubleshootView.problems_other', '{{count}} problems').replace('{{count}}', String(failures));
  }

  private diagCheckSymbol(check: TroubleshootCheck): Resource {
    if (check.status === 'pass') {
      return $r('sys.symbol.checkmark_circle');
    }
    if (check.status === 'fail') {
      return $r('sys.symbol.xmark_circle');
    }
    return $r('sys.symbol.exclamationmark_circle');
  }

  private diagCheckColor(check: TroubleshootCheck): string {
    if (check.status === 'pass') {
      return this.pal().statusGreen;
    }
    if (check.status === 'fail') {
      return this.pal().statusRed;
    }
    return this.pal().textMuted;
  }

  private machineSymbol(kind: string): Resource {
    return kind === 'laptop' ? $r('sys.symbol.computer') : $r('sys.symbol.desktop');
  }

  private hostMachineSymbol(host: HostProfile): Resource {
    const display = resolveHostDisplay(host);
    return this.machineSymbol(display.machineKind === null ? 'desktop' : display.machineKind);
  }

  private hostDisplayLine(host: HostProfile): string {
    if (host.userDisconnected) {
      return 'Disconnected';
    }
    const display = resolveHostDisplay(host);
    if (display.machineLine !== null) {
      return display.machineLine;
    }
    if (display.descriptorLine !== null) {
      return display.descriptorLine;
    }
    return hostEndpointForDisplay(host.endpoint);
  }

  private hostRowKey(host: HostProfile): string {
    return host.id + '|' + host.name + '|' + (host.personalName === null ? '' : host.personalName) +
      '|' + String(host.lastConnected) + '|' + (host.userDisconnected ? '1' : '0') + '|' +
      host.endpoint + '|' + (host.lastKnownHostPlatform === null ? '' : host.lastKnownHostPlatform);
  }

  private terminalHostRowKey(view: AutoRestoreHostView): string {
    return view.hostId + '|' + view.hostName + '|' + String(view.ms) + '|' +
      (view.loaded ? '1' : '0') + '|' + (view.offline ? '1' : '0');
  }

  private terminalHostValue(view: AutoRestoreHostView): string {
    if (view.offline) {
      return this.t('app.terminalSettings.offline', 'Offline');
    }
    if (!view.loaded) {
      return '…';
    }
    return autoRestoreSummary(view.ms);
  }

  private terminalFontValue(): string {
    const at = indexOfString(TERMINAL_FONTS, this.termFont);
    return (at === -1 ? TERMINAL_FONT_NAMES[0] : TERMINAL_FONT_NAMES[at]) + ', ' +
      String(this.termTextPx) + ' ' + this.t('app.terminalSettings.sizePoints', '{{size}} pt').replace('{{size}}', '');
  }

  private terminalFontName(): string {
    const at = indexOfString(TERMINAL_FONTS, this.terFont);
    return at === -1 ? TERMINAL_FONT_NAMES[0] : TERMINAL_FONT_NAMES[at];
  }

  private terminalPreviewFamily(): string {
    if (this.terFont === 'courier-new') {
      return 'Courier New';
    }
    if (this.terFont === 'jetbrains-mono') {
      return 'JetBrains Mono';
    }
    if (this.terFont === 'fira-code') {
      return 'Fira Code';
    }
    if (this.terFont === 'geist-mono') {
      return 'Geist Mono';
    }
    return 'monospace';
  }

  private terminalEchoModeName(): string {
    const at = indexOfString(PREDICTIVE_ECHO_MODES, this.termEchoMode);
    return at === -1 ? this.t('app.terminalSettings.predictiveEchoOff', 'Off')
      : this.t('app.terminalSettings.predictiveEcho' + (PREDICTIVE_ECHO_MODES[at].charAt(0).toUpperCase() + PREDICTIVE_ECHO_MODES[at].slice(1)), PREDICTIVE_ECHO_MODE_NAMES[at]);
  }

  private terminalEchoStyleName(): string {
    const at = indexOfString(PREDICTIVE_ECHO_STYLES, this.termEchoStyle);
    return at === -1 ? this.t('app.terminalSettings.predictiveEchoStyleUnderline', 'Underline')
      : this.t('app.terminalSettings.predictiveEchoStyle' + PREDICTIVE_ECHO_STYLE_NAMES[at], PREDICTIVE_ECHO_STYLE_NAMES[at]);
  }

  private chatFontName(): string {
    const at = indexOfString(CHAT_FONTS, this.chatFont);
    return at === -1 ? CHAT_FONT_NAMES[0] : CHAT_FONT_NAMES[at];
  }

  private customSpecialLabel(group: string): string[] {
    if (group === 'editing') {
      return ['escape', 'tab', 'enter', 'backspace', 'delete', 'insert', 'space'];
    }
    if (group === 'navigation') {
      return ['arrowUp', 'arrowDown', 'arrowLeft', 'arrowRight', 'home', 'end', 'pageUp', 'pageDown'];
    }
    return ['f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f7', 'f8', 'f9', 'f10', 'f11', 'f12'];
  }

  private customColumnWidth(group: string): string {
    return group === 'function' ? '16.66%' : '25%';
  }

  private customKeyCellSelected(id: string): boolean {
    return this.customComboKey === id;
  }

  private pickCustomSpecial(id: string): void {
    this.customComboKey = id;
    this.customPickingKey = false;
  }

  private toolbarRowKey(id: string): string {
    return id + '|' + toolbarItemTitle(id, this.keysCustom) + '|' +
      toolbarItemDetail(id, this.keysCustom) + '|' + (this.keysEditing ? 'edit' : 'view');
  }

  private builtInRowKey(id: string): string {
    return id + '|' + (this.keysEditing ? 'edit' : 'view');
  }

  private customRowKey(key: CustomKeyModel): string {
    return key.id + '|' + key.label + '|' + key.bytes + '|' + (this.keysEditing ? 'edit' : 'view');
  }

  @Builder
  SectionTitle(title: string, first: boolean) {
    Text(title)
      .fontSize(14)
      .lineHeight(19)
      .fontWeight(500)
      .fontColor(this.pal().textSecondary)
      .width('100%')
      .padding({ left: 16, right: 16, top: first ? 4 : 16, bottom: 6 })
  }

  @Builder
  FooterNote(note: string, error: boolean) {
    Text(note)
      .fontSize(13)
      .lineHeight(18)
      .fontColor(error ? this.pal().statusRed : this.pal().textSecondary)
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 })
  }

  private dynamicFooterNote(kind: string): string {
    if (kind === 'notif') {
      return this.notifError;
    }
    if (kind === 'notif-blocked') {
      return this.notifBlocked ? this.t('settings.notificationSettingsScreen.notificationsBlocked', 'Notifications are disabled in system settings.')
        : this.t('settings.notificationSettingsScreen.description', 'Get notified on this device when an agent needs your input or finishes a task.');
    }
    if (kind === 'voice-load') {
      return this.voiceLoadError.length > 0 ? this.voiceLoadError : this.t('settings.voiceSettingsScreen.loadFailed', 'Failed to load voice settings.');
    }
    if (kind === 'voice') {
      return this.voiceError;
    }
    if (kind === 'keys') {
      return this.keysEditing ? this.t('components.terminalToolbarSettings.footerEditing', 'Mic and keyboard stay at the end.')
        : this.t('components.terminalToolbarSettings.footer', 'Swipe an item left to remove it. Mic and keyboard stay at the end.');
    }
    if (kind === 'browser') {
      return this.browserError;
    }
    return '';
  }

  @Builder
  DynamicFooter(kind: string) {
    Text(this.dynamicFooterNote(kind))
      .fontSize(13)
      .lineHeight(18)
      .fontColor(kind === 'notif-blocked' || kind === 'keys' ? this.pal().textSecondary :
        this.pal().statusRed)
      .width('100%')
      .padding({ left: 16, right: 16, top: 8 })
  }

  @Builder
  Separator() {
    Row() {
      Divider()
        .strokeWidth(1)
        .color(this.pal().separator)
        .width('100%')
    }
    .width('100%')
    .padding({ left: 16 })
  }

  @Builder
  LeadingSymbol(symbol: Resource, color: string) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph(symbol)
        .fontSize(18)
        .fontColor([color])
    }
    .width(24)
    .height(21)
    .margin({ right: 12 })
  }

  @Builder
  SymbolNavRow($$: SymbolNavRowParams) {
    Row() {
      this.LeadingSymbol($$.symbol, this.pal().textSecondary)
      Text($$.title)
        .fontSize(16)
        .lineHeight(21)
        .fontWeight(400)
        .fontColor(this.pal().foreground)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if ($$.value.length > 0) {
        Text($$.value)
          .fontSize(16)
          .lineHeight(21)
          .fontColor(this.pal().textSecondary)
          .constraintSize({ maxWidth: 180 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 8 })
      }
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(15)
        .fontColor([this.pal().textMuted])
        .margin({ left: 6 })
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      $$.onTap();
    })
  }

  @Builder
  SymbolActionRow(symbol: Resource, title: string, onTap: () => void) {
    Row() {
      this.LeadingSymbol(symbol, this.pal().accentBlue)
      Text(title)
        .fontSize(16)
        .lineHeight(21)
        .fontWeight(500)
        .fontColor(this.pal().accentBlue)
        .layoutWeight(1)
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  ExternalSymbolRow(symbol: Resource, title: string, url: string) {
    Row() {
      this.LeadingSymbol(symbol, this.pal().textSecondary)
      Text(title)
        .fontSize(16)
        .lineHeight(21)
        .fontWeight(400)
        .fontColor(this.pal().foreground)
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.arrow_up_right'))
        .fontSize(15)
        .fontColor([this.pal().textMuted])
        .margin({ left: 6 })
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      if (this.page === 'about') {
        this.openAboutLink(url);
      } else {
        this.openLink(url);
      }
    })
  }

  @Builder
  NavTextRow($$: NavTextRowParams) {
    Row() {
      Text($$.title)
        .fontSize(16)
        .lineHeight(21)
        .fontWeight(400)
        .fontColor(this.pal().foreground)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
      if ($$.value.length > 0) {
        Text($$.value)
          .fontSize(16)
          .lineHeight(21)
          .fontColor(this.pal().textSecondary)
          .constraintSize({ maxWidth: 180 })
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 8 })
      }
      SymbolGlyph($r('sys.symbol.chevron_right'))
        .fontSize(15)
        .fontColor([this.pal().textMuted])
        .margin({ left: 6 })
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      $$.onTap();
    })
  }

  @Builder
  RadioRow($$: RadioRowParams) {
    Row() {
      Column() {
        Text($$.title)
          .fontSize(16)
          .lineHeight(21)
          .fontWeight(400)
          .fontColor(this.pal().foreground)
          .width('100%')
        if ($$.subtitle.length > 0) {
          Text($$.subtitle)
            .fontSize(14)
            .lineHeight(19)
            .fontColor(this.pal().textSecondary)
            .width('100%')
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if ($$.selected) {
        SymbolGlyph($r('sys.symbol.checkmark'))
          .fontSize(17)
          .fontColor([this.pal().foreground])
          .margin({ left: 8 })
      } else {
        Blank()
          .width(17)
          .margin({ left: 8 })
      }
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      $$.onTap();
    })
  }

  @Builder
  SwitchRow($$: SwitchRowParams) {
    Row() {
      Column() {
        Text($$.title)
          .fontSize(16)
          .lineHeight(21)
          .fontWeight(400)
          .fontColor(this.pal().foreground)
          .width('100%')
        if ($$.subtitle.length > 0) {
          Text($$.subtitle)
            .fontSize(14)
            .lineHeight(19)
            .fontColor(this.pal().textSecondary)
            .width('100%')
            .margin({ top: 2 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Toggle({ type: ToggleType.Switch, isOn: $$.isOn })
        .selectedColor(this.pal().accentBlue)
        .enabled(!$$.disabled)
        .margin({ left: 12 })
        .onChange((value: boolean): void => {
          $$.onChange(value);
        })
    }
    .width('100%')
    .constraintSize({ minHeight: 48 })
    .padding({ left: 16, right: 16, top: 8, bottom: 8 })
    .alignItems(VerticalAlign.Center)
    .opacity($$.disabled ? 0.5 : 1)
  }

  @Builder
  SegmentedRow($$: SegmentedRowParams) {
    Row({ space: 2 }) {
      ForEach($$.labels, (label: string, index: number) => {
        Stack({ alignContent: Alignment.Center }) {
          Text(label)
            .fontSize(13)
            .lineHeight(18)
            .fontWeight($$.values[index] === $$.selected ? 600 : 500)
            .fontColor($$.values[index] === $$.selected ? this.pal().foreground :
              this.pal().textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .layoutWeight(1)
        .height(32)
        .borderRadius(8)
        .backgroundColor($$.values[index] === $$.selected ? this.pal().group : Color.Transparent)
        .onClick(() => {
          $$.onPick($$.values[index]);
        })
      }, (label: string, index: number): string => label + '|' + $$.values[index] + '|' +
        ($$.values[index] === $$.selected ? '1' : '0'))
    }
    .width('100%')
    .padding(2)
    .borderRadius(10)
    .backgroundColor(this.pal().panel)
  }

  @Builder
  DefaultViewCard() {
    Column() {
      Text(this.t('settings.defaultAgentView.title','Default agent view'))
        .fontSize(16)
        .lineHeight(21)
        .fontWeight(600)
        .fontColor(this.pal().foreground)
      Row({ space: 2 }) {
        Row() {
          SymbolGlyph($r('sys.symbol.message'))
            .fontSize(14)
            .fontColor([this.menuDefaultView === 'chat' ? this.pal().foreground :
              this.pal().textSecondary])
          Text(this.t('settings.defaultAgentView.chat','Chat UI'))
            .fontSize(13)
            .lineHeight(18)
            .fontWeight(this.menuDefaultView === 'chat' ? 600 : 500)
            .fontColor(this.menuDefaultView === 'chat' ? this.pal().foreground :
              this.pal().textSecondary)
            .margin({ left: 4 })
        }
        .layoutWeight(1)
        .height(32)
        .borderRadius(8)
        .backgroundColor(this.menuDefaultView === 'chat' ? this.pal().group : Color.Transparent)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.selectDefaultView('chat');
        })
        Row() {
          SymbolGlyph($r('sys.symbol.keyboard'))
            .fontSize(14)
            .fontColor([this.menuDefaultView === 'terminal' ? this.pal().foreground :
              this.pal().textSecondary])
          Text(this.t('settings.defaultAgentView.tui','TUI'))
            .fontSize(13)
            .lineHeight(18)
            .fontWeight(this.menuDefaultView === 'terminal' ? 600 : 500)
            .fontColor(this.menuDefaultView === 'terminal' ? this.pal().foreground :
              this.pal().textSecondary)
            .margin({ left: 4 })
        }
        .layoutWeight(1)
        .height(32)
        .borderRadius(8)
        .backgroundColor(this.menuDefaultView === 'terminal' ? this.pal().group :
          Color.Transparent)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.selectDefaultView('terminal');
        })
      }
      .width('100%')
      .padding(2)
      .borderRadius(10)
      .backgroundColor(this.pal().panel)
      Text(this.menuDefaultView === 'chat' ? this.t('settings.defaultAgentView.chatDescription', 'Read formatted messages and code.')
        : this.t('settings.defaultAgentView.tuiDescription', 'Control the agent in the terminal.'))
        .fontSize(14)
        .lineHeight(19)
        .fontColor(this.pal().textSecondary)
        .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 12 })
    .backgroundColor(this.pal().group)
    .borderRadius(16)
    .clip(true)
  }

  @Builder
  PlainRowButton(title: string, color: string, height: number, onTap: () => void) {
    Row() {
      Text(title)
        .fontSize(16)
        .lineHeight(21)
        .fontWeight(400)
        .fontColor(color)
    }
    .width('100%')
    .height(height)
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  TextActionButton($$: TextActionButtonParams) {
    Stack({ alignContent: Alignment.Center }) {
      Text($$.label)
        .fontSize(15)
        .fontWeight(600)
        .fontColor($$.color)
    }
    .constraintSize({ minWidth: 44 })
    .height(44)
    .padding({ left: 8, right: 4 })
    .opacity($$.disabled ? 0.5 : 1)
    .onClick(() => {
      if (!$$.disabled) {
        $$.onTap();
      }
    })
  }

  @Builder
  EditArrows($$: EditArrowsParams) {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.chevron_up'))
          .fontSize(16)
          .fontColor([$$.upDisabled ? this.pal().textMuted : this.pal().foreground])
      }
      .width(44)
      .height(44)
      .opacity($$.upDisabled ? 0.4 : 1)
      .onClick(() => {
        if (!$$.upDisabled) {
          $$.onUp();
        }
      })
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.chevron_down'))
          .fontSize(16)
          .fontColor([$$.downDisabled ? this.pal().textMuted : this.pal().foreground])
      }
      .width(44)
      .height(44)
      .opacity($$.downDisabled ? 0.4 : 1)
      .onClick(() => {
        if (!$$.downDisabled) {
          $$.onDown();
        }
      })
    }
    .margin({ right: 4 })
  }

  @Builder
  StackedHeader($$: StackedHeaderParams) {
    Row() {
      Text($$.title)
        .fontSize(15)
        .lineHeight(20)
        .fontColor(this.pal().foreground)
        .layoutWeight(1)
      Text($$.value)
        .fontSize(15)
        .lineHeight(20)
        .fontColor(this.pal().textSecondary)
        .margin({ left: 8 })
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 12, bottom: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  PageHeader() {
    Column() {
      Blank()
        .height(this.safeTop)
      Row() {
        Row() {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.chevron_left'))
              .fontSize(24)
              .fontColor([this.pal().foreground])
          }
          .width(44)
          .height(44)
          .onClick(() => {
            this.handleBack();
          })
          .accessibilityText(this.t('common.back','Back'))
        }
        .width(84)
        .justifyContent(FlexAlign.Start)
        .alignItems(VerticalAlign.Center)

        Text(this.pageTitle())
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
          .layoutWeight(1)

        if (this.page === 'terminal-keys') {
          Row() {
            Row() {
              Text(this.keysEditing ? 'Done' : 'Reorder')
                .fontSize(15)
                .fontWeight(600)
                .fontColor(this.pal().accentBlue)
                .maxLines(1)
            }
            .height(44)
            .padding({ left: 8, right: 4 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.toggleKeysEditing();
            })
          }
          .width(84)
          .justifyContent(FlexAlign.End)
          .alignItems(VerticalAlign.Center)
        } else {
          Blank()
            .width(84)
            .height(44)
        }
      }
      .width('100%')
      .height(52)
      .padding({ left: 4, right: 4 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(this.pal().groupedPage)
  }

  @Builder
  MenuPage() {
    Column() {
      Column() {
        this.SymbolNavRow({
          symbol: $r('sys.symbol.computer'),
          title: this.t('diagnostics.useTroubleshootDiagnostics.hosts','Hosts'),
          value: '',
          onTap: (): void => {
            this.onNavigate('app-hosts');
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 4 })

      Column() {
        this.SymbolNavRow({
          symbol: $r('sys.symbol.sun_max'),
          title: this.t('settings.appearance.title','Appearance'),
          value: this.appearanceValueLabel(this.menuAppearance),
          onTap: (): void => {
            this.onNavigate('appearance');
          }
        })
        this.Separator()
        this.SymbolNavRow({
          symbol: $r('sys.symbol.bell'),
          title: this.t('bots.settings.notifications','Notifications'),
          value: '',
          onTap: (): void => {
            this.onNavigate('notifications');
          }
        })
        this.Separator()
        this.SymbolNavRow({
          symbol: $r('sys.symbol.mic'),
          title: this.t('settings.menuItems.voice','Voice'),
          value: '',
          onTap: (): void => {
            this.onNavigate('voice');
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 16 })

      Column() {
        this.DefaultViewCard()
      }
      .width('100%')
      .margin({ top: 16 })

      Column() {
        this.SymbolNavRow({
          symbol: $r('sys.symbol.keyboard'),
          title: this.t('navigation.hostStackScreens.terminal','Terminal'),
          value: '',
          onTap: (): void => {
            this.onNavigate('terminal');
          }
        })
        this.Separator()
        this.SymbolNavRow({
          symbol: $r('sys.symbol.message'),
          title: this.t('bots.apps.category.chat','Chat'),
          value: '',
          onTap: (): void => {
            this.onNavigate('chat');
          }
        })
        this.Separator()
        this.SymbolNavRow({
          symbol: $r('sys.symbol.link'),
          title: this.t('session.terminalTabAgent.browser','Browser'),
          value: '',
          onTap: (): void => {
            this.onNavigate('browser');
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 16 })

      Column() {
        this.SymbolNavRow({
          symbol: $r('sys.symbol.wrench_and_screwdriver'),
          title: this.t('diagnostics.troubleshootView.title','Troubleshooting'),
          value: '',
          onTap: (): void => {
            this.onNavigate('troubleshoot');
          }
        })
        this.Separator()
        this.SymbolNavRow({
          symbol: $r('sys.symbol.info_circle'),
          title: this.t('settings.aboutScreen.title','About'),
          value: this.updateAvailableVersion.length > 0 ? 'Update available' : appVersionLabel(),
          onTap: (): void => {
            this.onNavigate('about');
          }
        })
        this.Separator()
        this.ExternalSymbolRow($r('sys.symbol.lock_shield'), this.t('settings.menuScreen.privacyPolicy', 'Privacy policy'), 'https://orca.dev/privacy')
        this.Separator()
        this.ExternalSymbolRow($r('sys.symbol.questionmark_circle'), this.t('settings.menuScreen.support', 'Support'),
          'https://github.com/stablyai/orca/issues')
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 16 })
    }
    .width('100%')
  }

  @Builder
  HostsPage() {
    Column() {
      Column() {
        if (this.hosts.length === 0) {
          Text(this.t('app.terminalSettings.noComputers','No computers paired yet.'))
            .fontSize(15)
            .lineHeight(20)
            .fontColor(this.pal().textSecondary)
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          this.Separator()
        }
        ForEach(this.hosts, (host: HostProfile) => {
          Row() {
            this.LeadingSymbol(this.hostMachineSymbol(host), this.pal().textSecondary)
            Column() {
              Text(resolveHostDisplay(host).title)
                .fontSize(16)
                .lineHeight(21)
                .fontWeight(400)
                .fontColor(this.pal().foreground)
                .width('100%')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.hostDisplayLine(host))
                .fontSize(14)
                .lineHeight(19)
                .fontColor(this.pal().textSecondary)
                .width('100%')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(15)
              .fontColor([this.pal().textMuted])
              .margin({ left: 6 })
          }
          .width('100%')
          .constraintSize({ minHeight: 48 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.onOpenHostSettings(host.id);
          })
          this.Separator()
        }, (host: HostProfile): string => this.hostRowKey(host))
        this.SymbolActionRow($r('sys.symbol.plus'), 'Pair a computer', (): void => {
          this.onPairComputer();
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 4 })
    }
    .width('100%')
  }

  @Builder
  AppearancePage() {
    Column() {
      this.SectionTitle(this.t('settings.appearance.theme.heading', 'Theme'), true)
      Column() {
        this.RadioRow({
          title: this.t('settings.appearance.theme.system','System'),
          subtitle: '',
          selected: this.appAppearanceValue === APPEARANCE_SYSTEM,
          onTap: (): void => {
            this.saveAppearance(APPEARANCE_SYSTEM);
          }
        })
        this.Separator()
        this.RadioRow({
          title: this.t('settings.appearance.theme.light','Light'),
          subtitle: '',
          selected: this.appAppearanceValue === APPEARANCE_LIGHT,
          onTap: (): void => {
            this.saveAppearance(APPEARANCE_LIGHT);
          }
        })
        this.Separator()
        this.RadioRow({
          title: this.t('settings.appearance.theme.dark','Dark'),
          subtitle: '',
          selected: this.appAppearanceValue === APPEARANCE_DARK,
          onTap: (): void => {
            this.saveAppearance(APPEARANCE_DARK);
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      this.FooterNote('System follows this device’s light or dark setting.', false)

      this.SectionTitle('Usage percentages', false)
      Column() {
        this.RadioRow({
          title: this.t('settings.appearance.usage.used','Used'),
          subtitle: '',
          selected: this.usageDisplayValue === USAGE_DISPLAY_USED,
          onTap: (): void => {
            this.saveUsageDisplay(USAGE_DISPLAY_USED);
          }
        })
        this.Separator()
        this.RadioRow({
          title: this.t('settings.appearance.usage.remaining','Remaining'),
          subtitle: '',
          selected: this.usageDisplayValue === USAGE_DISPLAY_REMAINING,
          onTap: (): void => {
            this.saveUsageDisplay(USAGE_DISPLAY_REMAINING);
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      this.FooterNote('Usage bars on Home and Accounts show how much of each limit is used or left. Saved on this phone.', false)

      this.SectionTitle('Files', false)
      Column() {
        this.SwitchRow({
          title: this.t('settings.appearance.files.compactFolders','Compact folders'),
          subtitle: '',
          isOn: this.compactFoldersValue,
          disabled: false,
          onChange: (value: boolean): void => {
            this.saveCompactFolders(value);
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      this.FooterNote('Show nested folders in one row, like src/main/kotlin.', false)

      Column() {
        this.NavTextRow({
          title: this.t('settings.appearance.language.heading','Language'),
          value: this.uiLanguageLabel(this.languageValue),
          onTap: (): void => {
            this.sheet = 'language';
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 16 })
      this.FooterNote('Permission prompts use the device language.', false)
    }
    .width('100%')
  }

  @Builder
  NotificationsPage() {
    Column() {
      if (this.notifError.length > 0) {
        this.DynamicFooter('notif')
      }
      Column() {
        this.SwitchRow({
          title: this.t('onboarding.onboardingPage.enableNotifications','Enable notifications'),
          subtitle: '',
          isOn: this.notifStored && this.notifGranted,
          disabled: this.notifBlocked || this.notifBusy,
          onChange: (value: boolean): void => {
            this.toggleNotifications(value);
          }
        })
        if (this.notifBlocked) {
          this.Separator()
          Row() {
            Text(this.t('settings.notificationSettingsScreen.openSettings','Open Settings'))
              .fontSize(16)
              .lineHeight(21)
              .fontColor(this.pal().accentBlue)
              .layoutWeight(1)
          }
          .width('100%')
          .constraintSize({ minHeight: 48 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.openSystemNotificationSettings();
          })
        }
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: this.notifError.length > 0 ? 8 : 4 })
      this.DynamicFooter('notif-blocked')
    }
    .width('100%')
  }

  @Builder
  VoicePage() {
    Column() {
      if (this.voicePhase === 'connecting') {
        Column() {
          LoadingProgress()
            .width(24)
            .height(24)
            .color(this.pal().textSecondary)
          Text(this.t('settings.voiceSettingsScreen.loading','Loading voice settings…'))
            .fontSize(14)
            .lineHeight(19)
            .fontColor(this.pal().textSecondary)
            .margin({ top: 8 })
        }
        .width('100%')
        .padding({ top: 32, bottom: 32 })
        .alignItems(HorizontalAlign.Center)
      } else if (this.voicePhase === 'unavailable') {
        this.FooterNote('Connect to a desktop to manage voice settings.', false)
      } else if (this.voicePhase === 'too-old') {
        Column() {
          Row() {
            this.LeadingSymbol($r('sys.symbol.arrow_up'), this.pal().accentBlue)
            Column() {
              Text('Update AICloud on ' + this.voiceHostName)
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().foreground)
                .width('100%')
              Text(this.t('settings.voiceSettingsScreen.hostUpdateFeature','Voice settings need a newer version.'))
                .fontSize(14)
                .lineHeight(19)
                .fontColor(this.pal().textSecondary)
                .width('100%')
                .margin({ top: 2 })
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .constraintSize({ minHeight: 60 })
          .padding({ left: 16, right: 16, top: 10, bottom: 10 })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ top: 4 })
      } else if (this.voicePhase === 'error') {
        this.DynamicFooter('voice-load')
      } else if (this.voiceSetup !== null) {
        Column() {
          this.SwitchRow({
            title: this.t('settings.voiceSettingsScreen.dictation','Dictation'),
            subtitle: 'Runs on ' + this.voiceHostName,
            isOn: this.voiceSetup.enabled,
            disabled: this.voiceConfiguring,
            onChange: (value: boolean): void => {
              this.setVoiceEnabled(value);
            }
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ top: 4 })
        if (!this.voiceSetup.enabled) {
          this.FooterNote('Talk instead of typing in chats and terminals.', false)
        }
        if (!this.voiceSetup.enabled && this.voiceError.length > 0) {
          this.DynamicFooter('voice')
        }
        if (this.voiceSetup.enabled) {
          Column() {
            Row() {
              Text(this.t('settings.voiceSettingsScreen.mode','Mode'))
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().foreground)
                .layoutWeight(1)
              Text(this.voiceCurrentModeLabel())
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().textSecondary)
                .constraintSize({ maxWidth: 180 })
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ left: 8 })
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(15)
                .fontColor([this.pal().textMuted])
                .margin({ left: 6 })
            }
            .width('100%')
            .constraintSize({ minHeight: 48 })
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .opacity(this.voiceConfiguring ? 0.5 : 1)
            .onClick(() => {
              if (!this.voiceConfiguring) {
                this.sheet = 'voice-mode';
              }
            })
            this.Separator()
            Row() {
              Text(this.t('bots.settings.model','Model'))
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().foreground)
                .layoutWeight(1)
              Text(this.voiceSelectedModelLabel())
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().textSecondary)
                .constraintSize({ maxWidth: 180 })
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ left: 8 })
              SymbolGlyph($r('sys.symbol.chevron_right'))
                .fontSize(15)
                .fontColor([this.pal().textMuted])
                .margin({ left: 6 })
            }
            .width('100%')
            .constraintSize({ minHeight: 48 })
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .opacity(this.voiceConfiguring ? 0.5 : 1)
            .onClick(() => {
              if (!this.voiceConfiguring) {
                this.sheet = 'voice-models';
              }
            })
          }
          .width('100%')
          .backgroundColor(this.pal().group)
          .borderRadius(16)
          .clip(true)
          .margin({ top: 16 })
          if (this.voiceError.length > 0) {
            this.DynamicFooter('voice')
          }
        }
      }
    }
    .width('100%')
  }

  @Builder
  TerminalPage() {
    Column() {
      Column() {
        this.NavTextRow({
          title: this.t('app.terminalSettings.fontAndSize','Font and size'),
          value: this.terminalFontValue(),
          onTap: (): void => {
            this.onNavigate('terminal-font');
          }
        })
        this.Separator()
        this.NavTextRow({
          title: this.t('app.terminalSettings.keyRow','Key row'),
          value: '',
          onTap: (): void => {
            this.onNavigate('terminal-keys');
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 4 })

      this.SectionTitle(this.t('app.terminalSettings.typingHeading', 'Typing'), false)
      Column() {
        this.NavTextRow({
          title: this.t('app.terminalSettings.predictiveEcho','Predictive local echo'),
          value: this.terminalEchoModeName(),
          onTap: (): void => {
            this.sheet = 'echo-mode';
          }
        })
        this.Separator()
        this.NavTextRow({
          title: this.t('app.terminalSettings.predictiveEchoStyle','Predicted text style'),
          value: this.terminalEchoStyleName(),
          onTap: (): void => {
            this.sheet = 'echo-style';
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      this.FooterNote(this.t('app.terminalSettings.predictiveEchoFooter', 'Shows typing before the host replies.'), false)

      this.SectionTitle(this.t('app.terminalSettings.leaveAppHeading', 'When you leave the app'), false)
      if (this.termHostStates.length === 0) {
        Column() {
          Text(this.t('app.terminalSettings.noComputers','No computers paired yet.'))
            .fontSize(15)
            .lineHeight(20)
            .fontColor(this.pal().textSecondary)
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
      } else {
        Column() {
          ForEach(this.termHostStates, (view: AutoRestoreHostView, index: number) => {
            Row() {
              this.LeadingSymbol(this.machineSymbol(view.machineKind), this.pal().textSecondary)
              Text(view.hostName)
                .fontSize(16)
                .lineHeight(21)
                .fontColor(view.offline ? this.pal().textMuted : this.pal().foreground)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              Text(this.terminalHostValue(view))
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().textSecondary)
                .constraintSize({ maxWidth: 180 })
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .margin({ left: 8 })
            }
            .width('100%')
            .constraintSize({ minHeight: 48 })
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              if (!view.offline) {
                this.autoRestoreHostId = view.hostId;
                this.autoRestoreHostName = view.hostName;
                this.sheet = 'auto-restore';
              }
            })
            if (index < this.termHostStates.length - 1) {
              this.Separator()
            }
          }, (view: AutoRestoreHostView): string => this.terminalHostRowKey(view))
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
      }
      this.FooterNote(this.t('app.terminalSettings.leaveAppFooter', 'Timers restore desktop size.'), false)
    }
    .width('100%')
  }

  @Builder
  TerminalFontPage() {
    Column() {
      Column() {
        Text('$ pnpm build')
            .fontFamily(this.terminalPreviewFamily())
            .fontSize(this.terTextPx)
            .lineHeight(this.terTextPx * this.terLineHeight)
            .fontWeight(this.terWeight)
            .fontColor(this.dark ? this.pal().foreground : this.pal().background)
            .width('100%')
          Text('✓ built in 1.2s')
            .fontFamily(this.terminalPreviewFamily())
            .fontSize(this.terTextPx)
            .lineHeight(this.terTextPx * this.terLineHeight)
            .fontWeight(this.terWeight)
            .fontColor(this.dark ? this.pal().foreground : this.pal().background)
            .width('100%')
          Text('$ git status')
            .fontFamily(this.terminalPreviewFamily())
            .fontSize(this.terTextPx)
            .lineHeight(this.terTextPx * this.terLineHeight)
            .fontWeight(this.terWeight)
            .fontColor(this.dark ? this.pal().foreground : this.pal().background)
            .width('100%')
        }
        .width('100%')
        .height(180)
        .padding(16)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Start)
        .backgroundColor(this.dark ? this.pal().background : this.pal().foreground)
        .borderRadius(12)

      this.SectionTitle('Font', true)
      Column() {
        this.NavTextRow({
          title: this.t('settings.nativeChatText.font','Font'),
          value: this.terminalFontName(),
          onTap: (): void => {
            this.sheet = 'terminal-font';
          }
        })
        this.Separator()
        Row() {
          Text(this.t('app.terminalSettings.size','Size'))
            .fontSize(15)
            .lineHeight(20)
            .fontColor(this.pal().foreground)
            .layoutWeight(1)
          Text(String(this.terTextPx) + ' pt')
            .fontSize(15)
            .lineHeight(20)
            .fontColor(this.pal().textSecondary)
            .margin({ left: 8 })
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 12, bottom: 4 })
        .alignItems(VerticalAlign.Center)
        Row({ space: 8 }) {
          Text('A')
            .fontSize(12)
            .fontColor(this.pal().textSecondary)
          Slider({
            value: this.terTextPx,
            min: 8,
            max: 26,
            step: 1,
            style: SliderStyle.OutSet
          })
            .selectedColor(this.pal().accentBlue)
            .trackColor(this.pal().separator)
            .blockColor(this.pal().accentBlue)
            .layoutWeight(1)
            .onChange((value: number, mode: SliderChangeMode): void => {
              this.terTextPx = clampTerminalTextPx(value);
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.commitTerminalTextPx(this.terTextPx);
              }
            })
          Text('A')
            .fontSize(20)
            .fontColor(this.pal().textSecondary)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 12 })
        .alignItems(VerticalAlign.Center)
        this.Separator()
        this.StackedHeader({
          title: this.t('settings.nativeChatText.lineSpacing','Line spacing'),
          value: ''
        })
        Column() {
          this.SegmentedRow({
            labels: TERMINAL_LINE_HEIGHT_NAMES,
            values: ['1', '1.15', '1.3'],
            selected: String(this.terLineHeight),
            onPick: (value: string): void => {
              const next = Number(value);
              saveTerminalLineHeightPreference(next);
              this.terLineHeight = terminalLineHeightPreference();
              this.onRefreshPages();
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 })
        this.Separator()
        this.StackedHeader({
          title: this.t('app.terminalSettings.weight','Weight'),
          value: ''
        })
        Column() {
          this.SegmentedRow({
            labels: TERMINAL_WEIGHT_NAMES,
            values: ['300', '400', '500'],
            selected: String(this.terWeight),
            onPick: (value: string): void => {
              const next = Number(value);
              saveTerminalWeightPreference(next);
              this.terWeight = terminalWeightPreference();
              this.onRefreshPages();
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 })
        this.Separator()
        this.PlainRowButton('Reset font settings', this.pal().foreground, 48, (): void => {
          this.resetTerminalFont();
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      this.FooterNote('Pinch in a terminal to change the size.', false)
    }
    .width('100%')
  }

  @Builder
  TerminalKeysPage() {
    Column() {
      this.SectionTitle('Toolbar', true)
      Column() {
        ForEach(effectiveToolbarIds(this.keysLayout, this.keysCustom), (id: string) => {
          Row() {
            if (this.keysEditing) {
              this.EditArrows({
                upDisabled: effectiveToolbarIds(this.keysLayout, this.keysCustom).indexOf(id) === 0,
                downDisabled: effectiveToolbarIds(this.keysLayout, this.keysCustom).indexOf(id) ===
                  effectiveToolbarIds(this.keysLayout, this.keysCustom).length - 1,
                onUp: (): void => {
                  this.persistLayout(moveToolbarItem(this.keysLayout, this.keysCustom, id, -1));
                },
                onDown: (): void => {
                  this.persistLayout(moveToolbarItem(this.keysLayout, this.keysCustom, id, 1));
                }
              })
            }
            Column() {
              Text(toolbarItemTitle(id, this.keysCustom))
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().foreground)
                .width('100%')
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (toolbarItemDetail(id, this.keysCustom).length > 0) {
                Text(toolbarItemDetail(id, this.keysCustom))
                  .fontSize(14)
                  .lineHeight(19)
                  .fontColor(this.pal().textSecondary)
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: 2 })
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            if (!this.keysEditing) {
              this.TextActionButton({
                label: this.t('bots.settings.remove','Remove'),
                color: this.pal().statusRed,
                disabled: false,
                onTap: (): void => {
                  const ids: string[] = [];
                  for (const item of effectiveToolbarIds(this.keysLayout, this.keysCustom)) {
                    if (item !== id) {
                      ids.push(item);
                    }
                  }
                  this.persistLayout(setToolbarIds(this.keysLayout, ids));
                }
              })
            }
          }
          .width('100%')
          .constraintSize({ minHeight: 48 })
          .padding({ left: 16, right: 8, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          this.Separator()
        }, (id: string): string => this.toolbarRowKey(id))
        if (!this.keysEditing) {
          this.SymbolActionRow($r('sys.symbol.plus'), 'Add to toolbar', (): void => {
            this.sheet = 'toolbar-add';
          })
        } else {
          Blank()
            .height(8)
        }
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      this.DynamicFooter('keys')

      this.SectionTitle('More keys', false)
      Column() {
        if (this.keysEditing) {
          ForEach(this.visibleBuiltInIds(), (id: string, index: number) => {
            Row() {
              this.EditArrows({
                upDisabled: index === 0,
                downDisabled: index === this.visibleBuiltInIds().length - 1,
                onUp: (): void => {
                  this.moveBuiltIn(id, -1);
                },
                onDown: (): void => {
                  this.moveBuiltIn(id, 1);
                }
              })
              Text(terminalKeyDef(id) === null ? id : terminalKeyDef(id)!.title)
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().foreground)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (terminalKeyDef(id) !== null && terminalKeyRowGlyph(terminalKeyDef(id)!).length > 0) {
                Text(terminalKeyRowGlyph(terminalKeyDef(id)!))
                  .fontSize(14)
                  .lineHeight(19)
                  .fontColor(this.pal().textSecondary)
                  .margin({ left: 8 })
              }
            }
            .width('100%')
            .constraintSize({ minHeight: 48 })
            .padding({ left: 16, right: 16, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            this.Separator()
          }, (id: string): string => this.builtInRowKey(id))
        } else {
          ForEach(this.visibleBuiltInIds(), (id: string) => {
            Row() {
              Text(terminalKeyDef(id) === null ? id : terminalKeyDef(id)!.title)
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().foreground)
                .layoutWeight(1)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
              if (terminalKeyDef(id) !== null && terminalKeyRowGlyph(terminalKeyDef(id)!).length > 0) {
                Text(terminalKeyRowGlyph(terminalKeyDef(id)!))
                  .fontSize(14)
                  .lineHeight(19)
                  .fontColor(this.pal().textSecondary)
                  .margin({ left: 8 })
              }
              this.TextActionButton({
                label: this.t('bots.settings.remove','Remove'),
                color: this.pal().statusRed,
                disabled: false,
                onTap: (): void => {
                  this.persistLayout(setBuiltInVisible(this.keysLayout, id, false));
                }
              })
            }
            .width('100%')
            .constraintSize({ minHeight: 48 })
            .padding({ left: 16, right: 8, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            this.Separator()
          }, (id: string): string => 'v|' + this.builtInRowKey(id))
          this.SymbolActionRow($r('sys.symbol.plus'), this.t('components.customKeyModal.title', 'Add a key'), (): void => {
            this.openAddKeySheet();
          })
        }
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      if (!this.keysEditing) {
        this.FooterNote(this.t('components.terminalShortcutSettings.swipeToRemove', 'Swipe a key left to remove it.'), false)
      }

      if (this.visibleCustomKeys().length > 0) {
        this.SectionTitle('Your keys', false)
        Column() {
          ForEach(this.visibleCustomKeys(), (key: CustomKeyModel, index: number) => {
            Row() {
              if (this.keysEditing) {
                this.EditArrows({
                  upDisabled: index === 0,
                  downDisabled: index === this.visibleCustomKeys().length - 1,
                  onUp: (): void => {
                    this.moveCustomKey(key.id, -1);
                  },
                  onDown: (): void => {
                    this.moveCustomKey(key.id, 1);
                  }
                })
              }
              Column() {
                Text(key.label)
                  .fontSize(16)
                  .lineHeight(21)
                  .fontWeight(this.keysEditing ? 600 : 400)
                  .fontColor(this.pal().foreground)
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(customKeyDisplayBytes(key))
                  .fontSize(14)
                  .lineHeight(19)
                  .fontColor(this.pal().textSecondary)
                  .width('100%')
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .margin({ top: 2 })
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
              if (!this.keysEditing) {
                this.TextActionButton({
                  label: this.t('bots.settings.remove','Remove'),
                  color: this.pal().textSecondary,
                  disabled: false,
                  onTap: (): void => {
                    this.setCustomKeyVisible(key.id, false);
                  }
                })
                this.TextActionButton({
                  label: this.t('common.delete','Delete'),
                  color: this.pal().statusRed,
                  disabled: false,
                  onTap: (): void => {
                    this.removeCustomKey(key.id);
                  }
                })
              }
            }
            .width('100%')
            .constraintSize({ minHeight: 60 })
            .padding({ left: 16, right: 8, top: 8, bottom: 8 })
            .alignItems(VerticalAlign.Center)
            if (index < this.visibleCustomKeys().length - 1) {
              this.Separator()
            }
          }, (key: CustomKeyModel): string => this.customRowKey(key))
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
      }

      if (!this.keysEditing) {
        Column() {
          this.SwitchRow({
            title: this.t('components.smartRailRow.title','Smart rail'),
            subtitle: this.t('components.smartRailRow.subtitle','Shows keys for what your agent is doing'),
            isOn: this.keysLayout.smartRail,
            disabled: false,
            onChange: (value: boolean): void => {
              const next = cloneTerminalLayout(this.keysLayout);
              next.smartRail = value;
              this.persistLayout(next);
            }
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ top: 16 })

        Column() {
          this.PlainRowButton('Reset keys', this.pal().foreground, 48, (): void => {
            this.resetTerminalKeys();
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ top: 16 })
      }
    }
    .width('100%')
  }

  @Builder
  ChatPage() {
    Column() {
      this.SectionTitle('Text', true)
      Column() {
        this.StackedHeader({
          title: this.t('settings.nativeChatText.size','Text size'),
          value: this.chatSize === 14 ? this.t('settings.nativeChatText.sizeDefault', 'Default') : this.t('settings.nativeChatText.sizePoints', '{{size}} pt').replace('{{size}}', String(this.chatSize))
        })
        Row({ space: 8 }) {
          Text('A')
            .fontSize(13)
            .fontColor(this.pal().textSecondary)
          Slider({
            value: this.chatSize,
            min: CHAT_SIZE_MIN,
            max: CHAT_SIZE_MAX,
            step: 1,
            style: SliderStyle.OutSet
          })
            .selectedColor(this.pal().accentBlue)
            .trackColor(this.pal().separator)
            .blockColor(this.pal().accentBlue)
            .layoutWeight(1)
            .onChange((value: number, mode: SliderChangeMode): void => {
              this.chatSize = clampChatSize(value);
              if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.commitChatText(this.chatSize);
              }
            })
          Text('A')
            .fontSize(20)
            .fontColor(this.pal().textSecondary)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 2, bottom: 12 })
        .alignItems(VerticalAlign.Center)
        this.Separator()
        this.NavTextRow({
          title: this.t('settings.nativeChatText.font','Font'),
          value: this.chatFontName(),
          onTap: (): void => {
            this.sheet = 'chat-font';
          }
        })
        this.Separator()
        this.StackedHeader({
          title: this.t('settings.nativeChatText.lineSpacing','Line spacing'),
          value: ''
        })
        Column() {
          this.SegmentedRow({
            labels: CHAT_LINE_SPACING_NAMES,
            values: CHAT_LINE_SPACINGS,
            selected: this.chatSpacing,
            onPick: (value: string): void => {
              saveChatTextPreference(this.chatSize, this.chatFont, value);
              this.chatSpacing = chatLineSpacingPreference();
              this.chatStored = chatStoredPreference();
              this.onRefreshPages();
            }
          })
        }
        .width('100%')
        .padding({ left: 16, right: 16, bottom: 12 })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      this.FooterNote('Pinch to resize text in chat.', false)

      if (this.chatStored) {
        Column() {
          this.PlainRowButton('Reset text settings', this.pal().foreground, 48, (): void => {
            this.resetChatText();
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ top: 16 })
      }
    }
    .width('100%')
  }

  @Builder
  BrowserPage() {
    Column() {
      this.SectionTitle('Open links', true)
      Column() {
        this.RadioRow({
          title: this.t('settings.browserSettingsScreen.askEachTime','Ask each time'),
          subtitle: this.t('settings.browserSettingsScreen.askHint','Pick a browser or copy the link'),
          selected: this.linkOpenMode === LINK_OPEN_ASK,
          onTap: (): void => {
            this.selectLinkOpenMode(LINK_OPEN_ASK);
          }
        })
        this.Separator()
        this.RadioRow({
          title: this.t('settings.browserSettingsScreen.desktopBrowser','AICloud browser on desktop'),
          subtitle: this.t('settings.browserSettingsScreen.desktopHint','Streamed from your computer'),
          selected: this.linkOpenMode === LINK_OPEN_ORCA_BROWSER,
          onTap: (): void => {
            this.selectLinkOpenMode(LINK_OPEN_ORCA_BROWSER);
          }
        })
        this.Separator()
        this.RadioRow({
          title: this.t('settings.browserSettingsScreen.phoneBrowser','Phone browser'),
          subtitle: this.t('settings.browserSettingsScreen.phoneHint','Safari, Chrome or another app'),
          selected: this.linkOpenMode === LINK_OPEN_PHONE_BROWSER,
          onTap: (): void => {
            this.selectLinkOpenMode(LINK_OPEN_PHONE_BROWSER);
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      if (this.browserError.length > 0) {
        this.DynamicFooter('browser')
      }
    }
    .width('100%')
  }

  @Builder
  TroubleshootPage() {
    Column() {
      if (this.diagStatus === 'done') {
        this.SectionTitle(this.diagSummary(), true)
      }
      Column() {
        ForEach(this.diagChecks, (check: TroubleshootCheck) => {
          Row() {
            this.LeadingSymbol(this.diagCheckSymbol(check), this.diagCheckColor(check))
            Column() {
              Text(check.label)
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().foreground)
                .width('100%')
              if (check.detail.length > 0) {
                Text(check.detail)
                  .fontSize(14)
                  .lineHeight(19)
                  .fontColor(check.status === 'fail' ? this.pal().statusRed :
                    this.pal().textSecondary)
                  .width('100%')
                  .margin({ top: 2 })
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .constraintSize({ minHeight: 48 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          this.Separator()
        }, (check: TroubleshootCheck): string => check.id + '|' + check.label + '|' +
          check.detail + '|' + check.status)
        Row() {
          this.LeadingSymbol($r('sys.symbol.arrow_clockwise'), this.pal().accentBlue)
          Text(this.diagStatus === 'idle' ? this.t('diagnostics.troubleshootView.runCheck', 'Run check') : this.t('host.updates.checkAgain', 'Check again'))
            .fontSize(16)
            .lineHeight(21)
            .fontWeight(500)
            .fontColor(this.pal().accentBlue)
            .layoutWeight(1)
          if (this.diagStatus === 'running') {
            LoadingProgress()
              .width(20)
              .height(20)
              .color(this.pal().textSecondary)
          }
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.runDiagnostics();
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: this.diagStatus === 'done' ? 0 : 4 })

      Column() {
        this.NavTextRow({
          title: this.t('diagnostics.connectionDiagnosticsView.connectionLog','Connection log'),
          value: '',
          onTap: (): void => {
            this.onNavigate('troubleshoot-log');
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 16 })

      this.SectionTitle(this.t('diagnostics.troubleshootView.commonIssues', 'Common issues'), false)
      Column() {
        ForEach(this.troubleshootIssues(), (issue: CommonIssue, index: number) => {
          Row() {
            Text(issue.title)
              .fontSize(16)
              .lineHeight(21)
              .fontColor(this.pal().foreground)
              .layoutWeight(1)
            SymbolGlyph($r('sys.symbol.chevron_right'))
              .fontSize(15)
              .fontColor([this.pal().textMuted])
              .margin({ left: 6 })
          }
          .width('100%')
          .constraintSize({ minHeight: 48 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.onNavigate('troubleshoot-issue:' + issue.id);
          })
          if (index < this.troubleshootIssues().length - 1) {
            this.Separator()
          }
        }, (issue: CommonIssue): string => issue.id + '|' + issue.title)
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
    }
    .width('100%')
  }

  @Builder
  TroubleshootLogPage() {
    Column() {
      if (this.connectionLogText.trim().length > 0) {
        Text(this.connectionLogText)
          .fontSize(13)
          .lineHeight(19)
          .fontFamily('monospace')
          .fontColor(this.pal().textSecondary)
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      } else {
        Text('No connection log entries yet.')
          .fontSize(14)
          .lineHeight(19)
          .fontColor(this.pal().textSecondary)
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
      }
    }
    .width('100%')
    .backgroundColor(this.pal().group)
    .borderRadius(16)
    .clip(true)
    .margin({ top: 4 })
  }

  @Builder
  TroubleshootIssuePage() {
    Column() {
      Column() {
        ForEach(this.issueSteps, (step: string, index: number) => {
          Row() {
            Text(String(index + 1))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().textMuted)
              .width(24)
              .margin({ right: 12 })
            Text(step)
              .fontSize(16)
              .lineHeight(21)
              .fontColor(this.pal().foreground)
              .layoutWeight(1)
          }
          .width('100%')
          .padding({ left: 16, right: 16, top: 12, bottom: 12 })
          .alignItems(VerticalAlign.Top)
          if (index < this.issueSteps.length - 1) {
            this.Separator()
          }
        }, (step: string, index: number): string => String(index) + '|' + step)
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 4 })
    }
    .width('100%')
  }

  @Builder
  AboutPage() {
    Column() {
      Column() {
        Text(this.t('host.updates.orca','AICloud'))
          .fontSize(25)
          .lineHeight(30)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
        Text(this.t('settings.aboutScreen.tagline','Open-source agent IDE for 100x builders'))
          .fontSize(13)
          .lineHeight(18)
          .fontColor(this.pal().textMuted)
          .margin({ top: 4 })
      }
      .width('100%')
      .padding({ top: 24, bottom: 24 })
      .alignItems(HorizontalAlign.Center)

      Column() {
        this.ExternalSymbolRow($r('sys.symbol.link'), 'orca.dev', 'https://orca.dev')
        this.Separator()
        this.ExternalSymbolRow($r('sys.symbol.doc_plaintext'), 'stablyai/orca',
          'https://github.com/stablyai/orca')
        this.Separator()
        this.ExternalSymbolRow($r('sys.symbol.message'), '@orca_build', 'https://x.com/orca_build')
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)

      Column() {
        if (this.updateAvailableVersion.length > 0) {
          Row() {
            this.LeadingSymbol($r('sys.symbol.arrow_down_circle'), this.pal().accentBlue)
            Text('Update to AICloud ' + this.updateAvailableVersion)
              .fontSize(16)
              .lineHeight(21)
              .fontColor(this.pal().accentBlue)
              .layoutWeight(1)
          }
          .width('100%')
          .constraintSize({ minHeight: 48 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            showAppUpdateDialog(this.ctx()).catch((): void => {
            });
          })
          this.Separator()
        }
        Row() {
          Text(this.t('settings.appUpdateSettingsRows.checkUpdates','Check for updates'))
            .fontSize(16)
            .lineHeight(21)
            .fontColor(this.pal().foreground)
            .layoutWeight(1)
          Text(this.updateCheckLabel())
            .fontSize(16)
            .lineHeight(21)
            .fontColor(this.pal().textSecondary)
            .constraintSize({ maxWidth: 180 })
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ left: 8 })
        }
        .width('100%')
        .constraintSize({ minHeight: 48 })
        .padding({ left: 16, right: 16, top: 8, bottom: 8 })
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          if (this.updateCheckStatus !== 'checking') {
            this.runUpdateCheck();
          }
        })
      }
      .width('100%')
      .backgroundColor(this.pal().group)
      .borderRadius(16)
      .clip(true)
      .margin({ top: 16 })

      Text(appVersionLabel())
        .fontSize(13)
        .lineHeight(18)
        .fontColor(this.pal().textMuted)
        .textAlign(TextAlign.Center)
        .width('100%')
        .margin({ top: 16 })
        .onClick(() => {
          this.handleVersionTap();
        })

      if (this.aboutLinkError) {
        Text(this.t('settings.aboutScreen.openLinkFailed','Could not open the link. Try again.'))
          .fontSize(13)
          .lineHeight(18)
          .fontColor(this.pal().statusRed)
          .textAlign(TextAlign.Center)
          .width('100%')
          .margin({ top: 8 })
      }
    }
    .width('100%')
  }

  @Builder
  PageBody() {
    if (this.page === 'app-menu') {
      this.MenuPage()
    } else if (this.page === 'app-hosts') {
      this.HostsPage()
    } else if (this.page === 'appearance') {
      this.AppearancePage()
    } else if (this.page === 'notifications') {
      this.NotificationsPage()
    } else if (this.page === 'voice') {
      this.VoicePage()
    } else if (this.page === 'terminal') {
      this.TerminalPage()
    } else if (this.page === 'terminal-font') {
      this.TerminalFontPage()
    } else if (this.page === 'terminal-keys') {
      this.TerminalKeysPage()
    } else if (this.page === 'chat') {
      this.ChatPage()
    } else if (this.page === 'browser') {
      this.BrowserPage()
    } else if (this.page === 'troubleshoot') {
      this.TroubleshootPage()
    } else if (this.page === 'troubleshoot-log') {
      this.TroubleshootLogPage()
    } else if (this.page.startsWith('troubleshoot-issue')) {
      this.TroubleshootIssuePage()
    } else if (this.page === 'about') {
      this.AboutPage()
    }
  }

  @Builder
  SheetHeader() {
    Column() {
      if (this.sheetSubtitle().length > 0) {
        Text(this.sheetTitle())
          .fontSize(17)
          .lineHeight(22)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
          .width('100%')
          .textAlign(TextAlign.Center)
        Text(this.sheetSubtitle())
          .fontSize(13)
          .lineHeight(18)
          .fontColor(this.pal().textSecondary)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 2 })
      } else {
        Text(this.sheetTitle())
          .fontSize(17)
          .lineHeight(22)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
          .width('100%')
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
    .padding({ left: 16, right: 16, bottom: 12 })
  }

  @Builder
  PickerSheetContent() {
    Scroll() {
      Column() {
        ForEach(this.sheetRows(), (row: PickerDisplayRow) => {
          if (row.header.length > 0) {
            Text(row.header.toUpperCase())
              .fontSize(11)
              .lineHeight(15)
              .fontWeight(600)
              .letterSpacing(0.6)
              .fontColor(this.pal().textMuted)
              .width('100%')
              .padding({ left: 16, right: 16, top: 16, bottom: 6 })
          }
          Row() {
            Column() {
              Text(row.option.label)
                .fontSize(16)
                .lineHeight(21)
                .fontColor(this.pal().foreground)
                .width('100%')
              if (row.option.subtitle.length > 0) {
                Text(row.option.subtitle)
                  .fontSize(14)
                  .lineHeight(19)
                  .fontColor(this.pal().textSecondary)
                  .width('100%')
                  .margin({ top: 2 })
              }
            }
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Start)
            if (row.selected) {
              SymbolGlyph($r('sys.symbol.checkmark'))
                .fontSize(17)
                .fontColor([this.pal().foreground])
                .margin({ left: 8 })
            }
          }
          .width('100%')
          .constraintSize({ minHeight: 48 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.handleSheetPick(row.option.value);
          })
        }, (row: PickerDisplayRow): string => this.sheetRowKey(row))
      }
      .width('100%')
      .padding({ bottom: 12 })
    }
    .width('100%')
    .constraintSize({ maxHeight: 480 })
    .scrollBar(BarState.Off)
  }

  @Builder
  VoiceModelSheetRow(model: SpeechModel) {
    Row() {
      Row() {
        Column() {
          Text(speechModelLabel(model))
            .fontSize(16)
            .lineHeight(21)
            .fontColor(this.pal().foreground)
            .width('100%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.voiceRowSubtitle(model).length > 0) {
            Text(this.voiceRowSubtitle(model))
              .fontSize(14)
              .lineHeight(19)
              .fontColor(this.pal().textSecondary)
              .width('100%')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 2 })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        if (this.voiceBusyModelId === model.id ||
          this.voiceRowAction(model) === 'downloading') {
          LoadingProgress()
            .width(20)
            .height(20)
            .color(this.pal().textSecondary)
            .margin({ left: 8 })
        } else if (this.voiceRowAction(model) === 'in-use') {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(17)
            .fontColor([this.pal().accentBlue])
            .margin({ left: 8 })
        } else if (this.voiceRowAction(model) === 'download') {
          SymbolGlyph($r('sys.symbol.arrow_down_circle'))
            .fontSize(18)
            .fontColor([this.pal().textSecondary])
            .margin({ left: 8 })
        }
      }
      .layoutWeight(1)
      .constraintSize({ minHeight: 48 })
      .padding({ left: 16, top: 8, bottom: 8 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.voiceRowTap(model);
      })
      if (this.voiceCanDelete(model)) {
        this.TextActionButton({
          label: this.t('common.delete','Delete'),
          color: this.pal().statusRed,
          disabled: this.voiceAnyBusy(),
          onTap: (): void => {
            this.deleteVoiceModel(model);
          }
        })
      } else {
        Blank()
          .width(16)
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  VoiceModelsSheetContent() {
    Scroll() {
      Column() {
        if (this.voiceModels().length === 0) {
          Text('No speech models are available.')
            .fontSize(14)
            .lineHeight(19)
            .fontColor(this.pal().textSecondary)
            .width('100%')
            .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        } else {
          ForEach(this.voiceModels(), (model: SpeechModel) => {
            this.VoiceModelSheetRow(model)
            this.Separator()
          }, (model: SpeechModel): string => this.voiceRowKey(model))
        }
        this.FooterNote('Tap Delete to remove a downloaded model.', false)
        if (this.voiceError.length > 0) {
          this.DynamicFooter('voice')
        }
      }
      .width('100%')
      .padding({ bottom: 12 })
    }
    .width('100%')
    .constraintSize({ maxHeight: 500 })
    .scrollBar(BarState.Off)
  }

  @Builder
  SheetOverlay() {
    Stack({ alignContent: Alignment.Bottom }) {
      Stack()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.sheet = '';
        })
      Column() {
        this.SheetHeader()
        if (this.sheet === 'voice-models') {
          this.VoiceModelsSheetContent()
        } else {
          this.PickerSheetContent()
        }
      }
      .width('100%')
      .constraintSize({ maxHeight: '85%' })
      .backgroundColor(this.pal().panel)
      .borderRadius({ topLeft: 24, topRight: 24 })
      .padding({ top: 20, bottom: this.safeBottom + 16 })
      .clip(true)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  CustomEditorHeader() {
    Column() {
      Blank()
        .height(this.safeTop)
      Row() {
        if (this.customPickingKey) {
          Row() {
            Stack({ alignContent: Alignment.Center }) {
              SymbolGlyph($r('sys.symbol.chevron_left'))
                .fontSize(24)
                .fontColor([this.pal().foreground])
            }
            .width(44)
            .height(44)
            .onClick(() => {
              this.customPickingKey = false;
            })
            .accessibilityText(this.t('common.back','Back'))
          }
          .width(72)
          .justifyContent(FlexAlign.Start)
          .alignItems(VerticalAlign.Center)
        } else {
          Row() {
            Row() {
              Text(this.t('common.cancel','Cancel'))
                .fontSize(16)
                .fontWeight(600)
                .fontColor(this.pal().textSecondary)
            }
            .height(44)
            .padding({ left: 4, right: 4 })
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.sheet = '';
            })
          }
          .width(72)
          .justifyContent(FlexAlign.Start)
          .alignItems(VerticalAlign.Center)
        }

        Column() {
          Text(this.customEditorTitle())
            .fontSize(17)
            .lineHeight(21)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.customEditorSubtitle().length > 0) {
            Text(this.customEditorSubtitle())
              .fontSize(13)
              .lineHeight(17)
              .fontColor(this.pal().textSecondary)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 1 })
          }
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)

        if (this.customPickingKey) {
          Blank()
            .width(72)
            .height(44)
        } else {
          Row() {
            Row() {
              Text(this.t('automations.mobile.add','Add'))
                .fontSize(16)
                .fontWeight(600)
                .fontColor(this.customCanAdd() ? this.pal().accentBlue : this.pal().textMuted)
            }
            .height(44)
            .padding({ left: 4, right: 4 })
            .alignItems(VerticalAlign.Center)
            .opacity(this.customCanAdd() ? 1 : 0.5)
            .onClick(() => {
              this.addCustomKey();
            })
          }
          .width(72)
          .justifyContent(FlexAlign.End)
          .alignItems(VerticalAlign.Center)
        }
      }
      .width('100%')
      .height(52)
      .padding({ left: 4, right: 4 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
    .backgroundColor(this.pal().groupedPage)
  }

  @Builder
  CustomKeyCell(id: string) {
    Stack({ alignContent: Alignment.Center }) {
      Text(specialKeyLabel(id))
        .fontSize(13)
        .fontWeight(600)
        .fontFamily('monospace')
        .fontColor(this.customKeyCellSelected(id) ? this.pal().background : this.pal().foreground)
        .maxLines(1)
    }
    .width('100%')
    .height(44)
    .borderRadius(12)
    .backgroundColor(this.customKeyCellSelected(id) ? this.pal().foreground : this.pal().group)
    .onClick(() => {
      this.pickCustomSpecial(id);
    })
  }

  @Builder
  CustomPickingContent() {
    Column() {
      this.SectionTitle('Letter, number or symbol', true)
      TextInput({
        text: '',
        placeholder: this.shortcutKeyLabel()
      })
        .placeholderColor(this.pal().textMuted)
        .width('100%')
        .height(56)
        .fontSize(22)
        .fontWeight(600)
        .fontFamily('monospace')
        .textAlign(TextAlign.Center)
        .fontColor(this.pal().foreground)
        .backgroundColor(this.pal().inputSurface)
        .borderRadius(12)
        .border({ width: 1, color: this.pal().inputBorder })
        .padding({ left: 12, right: 12 })
        .margin({ top: 4 })
        .onChange((value: string): void => {
          const next = normalizeShortcutKeyInput(value);
          if (next !== null) {
            this.customComboKey = next;
            this.customPickingKey = false;
          }
        })

      this.SectionTitle('Editing', false)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.customSpecialLabel('editing'), (id: string) => {
          Column() {
            this.CustomKeyCell(id)
          }
          .width(this.customColumnWidth('editing'))
          .padding(2)
        }, (id: string): string => 'e|' + id + '|' + (this.customKeyCellSelected(id) ? '1' : '0'))
      }
      .width('100%')
      .padding({ left: 14, right: 14 })

      this.SectionTitle('Navigation', false)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.customSpecialLabel('navigation'), (id: string) => {
          Column() {
            this.CustomKeyCell(id)
          }
          .width(this.customColumnWidth('navigation'))
          .padding(2)
        }, (id: string): string => 'n|' + id + '|' + (this.customKeyCellSelected(id) ? '1' : '0'))
      }
      .width('100%')
      .padding({ left: 14, right: 14 })

      this.SectionTitle('Function', false)
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(this.customSpecialLabel('function'), (id: string) => {
          Column() {
            this.CustomKeyCell(id)
          }
          .width(this.customColumnWidth('function'))
          .padding(2)
        }, (id: string): string => 'f|' + id + '|' + (this.customKeyCellSelected(id) ? '1' : '0'))
      }
      .width('100%')
      .padding({ left: 14, right: 14 })
    }
    .width('100%')
  }

  @Builder
  CustomDraftContent() {
    Column() {
      Column() {
        this.SegmentedRow({
          labels: ['Key combo', 'Text'],
          values: ['combo', 'text'],
          selected: this.customKind,
          onPick: (value: string): void => {
            this.customKind = value;
          }
        })
      }
      .width('100%')
      .padding({ top: 8, bottom: 12 })

      if (this.customKind === 'combo') {
        Column() {
          this.SwitchRow({
            title: this.t('components.terminalToolbarSettings.ctrl','Ctrl'),
            subtitle: '',
            isOn: this.customCtrl,
            disabled: false,
            onChange: (value: boolean): void => {
              this.customCtrl = value;
            }
          })
          this.Separator()
          this.SwitchRow({
            title: this.t('session.accessoryKeys.alt','Alt'),
            subtitle: '',
            isOn: this.customAlt,
            disabled: false,
            onChange: (value: boolean): void => {
              this.customAlt = value;
            }
          })
          this.Separator()
          this.SwitchRow({
            title: this.t('session.accessoryKeys.shift','Shift'),
            subtitle: '',
            isOn: this.customShift,
            disabled: false,
            onChange: (value: boolean): void => {
              this.customShift = value;
            }
          })
          this.Separator()
          this.NavTextRow({
            title: this.t('components.customKeyModal.key','Key'),
            value: this.shortcutKeyLabel(),
            onTap: (): void => {
              this.customPickingKey = true;
            }
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
      } else {
        this.SectionTitle('Text', true)
        TextInput({
          text: this.customText,
          placeholder: this.t('components.customKeyModal.commandPlaceholder','e.g. pnpm build')
        })
          .placeholderColor(this.pal().textMuted)
          .width('100%')
          .height(48)
          .fontSize(17)
          .fontFamily('monospace')
          .fontColor(this.pal().foreground)
          .backgroundColor(this.pal().inputSurface)
          .borderRadius(12)
          .border({ width: 1, color: this.pal().inputBorder })
          .padding({ left: 12, right: 12 })
          .onChange((value: string): void => {
            this.customText = value;
          })
        this.SectionTitle('Name on the key', false)
        TextInput({
          text: this.customLabel,
          placeholder: this.macroFallbackName().length > 0 ? this.macroFallbackName() : 'e.g. Build'
        })
          .placeholderColor(this.pal().textMuted)
          .width('100%')
          .height(48)
          .fontSize(17)
          .fontColor(this.pal().foreground)
          .backgroundColor(this.pal().inputSurface)
          .borderRadius(12)
          .border({ width: 1, color: this.pal().inputBorder })
          .padding({ left: 12, right: 12 })
          .onChange((value: string): void => {
            this.customLabel = value;
          })
        Column() {
          this.SwitchRow({
            title: this.t('components.customKeyModal.pressEnter','Press Enter'),
            subtitle: '',
            isOn: this.customEnter,
            disabled: false,
            onChange: (value: boolean): void => {
              this.customEnter = value;
            }
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ top: 16 })
      }
    }
    .width('100%')
  }

  @Builder
  CustomEditorOverlay() {
    Column() {
      this.CustomEditorHeader()
      Scroll() {
        Row() {
          Column() {
            if (this.customPickingKey) {
              this.CustomPickingContent()
            } else {
              this.CustomDraftContent()
            }
          }
          .width('100%')
          .constraintSize({ maxWidth: 720 })
          .alignItems(HorizontalAlign.Start)
        }
        .width('100%')
        .constraintSize({ minHeight: '100%' })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Top)
      }
      .width('100%')
      .layoutWeight(1)
      .padding({ left: 16, right: 16, top: 8, bottom: this.safeBottom + 24 })
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().groupedPage)
  }

  build() {
    Stack() {
      ForEach([this.i18nRev], (rev: number) => {
        Column() {
        this.PageHeader()
        Scroll() {
          Row() {
            Column() {
              this.PageBody()
            }
            .width('100%')
            .constraintSize({ maxWidth: 720 })
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
          .constraintSize({ minHeight: '100%' })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Top)
        }
        .width('100%')
        .layoutWeight(1)
        .padding({ left: 16, right: 16, top: 8, bottom: this.safeBottom + 24 })
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        }
        .width('100%')
        .height('100%')

        if (this.sheet === 'custom-editor') {
          this.CustomEditorOverlay()
        } else if (this.sheet.length > 0) {
          this.SheetOverlay()
        }
      }, (rev: number): string => 'i18n-' + String(rev))
      Text(String(this.i18nRev))
        .fontSize(1)
        .visibility(Visibility.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().groupedPage)
  }
}

function loadPairedHostsSnapshot(): HostProfile[] {
  try {
    return loadHosts();
  } catch (e) {
    return [];
  }
}

function hostEndpointForDisplay(endpoint: string): string {
  return formatEndpointHost(endpoint);
}
