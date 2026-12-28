import { common } from '@kit.AbilityKit';
import { url } from '@kit.ArkTS';
import { mobileT, subscribeMobileUiLocale } from '../i18n/MobileI18n';
import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { scanBarcode, scanCore } from '@kit.ScanKit';
import {
  currentEntryDarkMode,
  currentEntryWindowMetrics,
  EntryWindowMetrics,
  setEntryBackgroundListener,
  setEntryDarkModeListener,
  setEntryForegroundListener,
  setEntryLinkListener,
  setEntryMetricsListener
} from '../entryability/EntrySignals';
import {
  deleteHost,
  getHost,
  HostProfile,
  initOrcaStorage,
  isHostStorageReady,
  loadHosts,
  persistentLatchStore,
  renameHost,
  setHostUserDisconnected
} from '../storage/HostStore';
import {
  extractPairingCodeFromUrl,
  formatHostKeyFingerprint,
  PairingOffer,
  parsePairingCodeDetailed,
  RuntimeAccessLinkError
} from '../pairing/Pairing';
import {
  PairingAttempt,
  PairingCodeRejectedError,
  PairingOptions,
  PairingResult,
  resolveMobileDeviceLabel,
  startDirectPairing
} from '../pairing/PairingClient';
import {
  FOREGROUND_APP_RESUME,
  RpcClient,
  RpcConnectOptions,
  RpcResponse,
  SendRequestOptions
} from '../transport/RpcClient';
import { HostShellController, WebShellSession } from '../shell/WebShellSession';
import { BridgeConnectorLink } from '../shell/BridgeHostContract';
import { BridgeSafeAreaInsets } from '../shell/BridgeTypes';
import { emptyPageGeometryJ } from '../shell/BridgeHostParts';
import { ShellSessionPane } from '../shell/ShellSessionPane';
import { formatEndpointHost, hostEndpointLabel, HostDisplay, resolveHostDisplay } from '../ui/HostDisplay';
import { formatMegabytes } from '../ui/ShellPresentation';
import { OrcaTheme, themeFor } from '../ui/OrcaTheme';
import { AppSettingsView } from '../settings/AppSettingsView';
import { appVersionLabel, platformInfo, resolveUiLocale } from '../settings/AppInfo';
import { J } from '../core/Json';
import {
  CrashReport,
  CrashReportListener,
  dismissCrashReport,
  formatMobileCrashReportText,
  markCrashReportSent,
  pendingCrashReports,
  recordSimulatedContainedCrash,
  recordSimulatedFatalCrash,
  settleHeldCrashReports,
  subscribeCrashReports,
  submitCrashReport,
  unsubscribeCrashReportListener
} from '../diagnostics/CrashReporting';

@Entry
@Component
struct Index {
  @State view: string = 'hosts';
  @State i18nRev: number = 0;
  private unsubscribeI18n: (() => void) | null = null;
  @State dark: boolean = false;
  @State safeTop: number = 0;
  @State safeBottom: number = 0;
  @State keyboardHeight: number = 0;
  @State hosts: HostProfile[] = [];
  @State storageReady: boolean = true;
  @State homeTab: string = 'feed';
  @State homeMoreOpen: boolean = false;
  @State pairStep: string = 'input';
  @State pairInput: string = '';
  @State pairEndpointHost: string = '';
  @State pairFingerprint: string = '';
  @State pairError: string = '';
  @State pairConnected: boolean = false;
  @State settingsHostId: string = '';
  @State shellKeys: string[] = [];
  @State activeHostTitle: string = '';
  @State modal: string = '';
  @State modalHostId: string = '';
  @State renameText: string = '';
  @State alertTitle: string = '';
  @State alertBody: string = '';
  @State diagnosticsText: string = '';
  @State appSettingsPage: string = 'app-menu';
  @State appSettingsBackTick: number = 0;
  @State foregroundTick: number = 0;
  @State scanBusy: boolean = false;
  @State crashCurrentId: string = '';
  @State crashContained: boolean = false;
  @State crashNotes: string = '';
  @State crashDetailsOpen: boolean = false;
  @State crashSending: boolean = false;
  @State crashFailed: boolean = false;
  @State toastMessage: string = '';

  private lightTheme: OrcaTheme = themeFor(false);
  private darkTheme: OrcaTheme = themeFor(true);
  private shellController: HostShellController | null = null;
  private stackSessions: WebShellSession[] = [];
  private activeHostId: string = '';
  private lastWide: boolean = false;
  private safeLeft: number = 0;
  private safeRight: number = 0;
  private windowWidthVp: number = 0;
  private windowHeightVp: number = 0;
  private uiReady: boolean = false;
  private metricsTimer: number = -1;
  private pendingMetrics: EntryWindowMetrics | null = null;
  private pairOffer: PairingOffer | null = null;
  private pairAttempt: PairingAttempt | null = null;
  private pairSeq: number = 0;
  private pairHoldTimer: number = -1;
  private settingsClients: Map<string, RpcClient> = new Map();
  private settingsReturnApp: boolean = false;
  private crashCurrent: CrashReport | null = null;
  private crashAsked: Set<string> = new Set();
  private crashKeptForRetry: boolean = false;
  private crashSendInFlight: boolean = false;
  private crashClosedDuringSend: boolean = false;
  private toastTimer: number = -1;
  private crashListener: CrashReportListener = (report: CrashReport): void => {
    this.askNextCrashPrompt();
  };

  private pal(): OrcaTheme {
    return this.dark ? this.darkTheme : this.lightTheme;
  }

  t(key: string, fallback: string): string {
    return mobileT(key, fallback);
  };

  aboutToAppear(): void {
    this.unsubscribeI18n = subscribeMobileUiLocale((): void => {
      this.i18nRev++;
    });
    setEntryLinkListener((uri: string): void => {
      this.handleEntryLink(uri);
    });
    setEntryDarkModeListener((dark: boolean): void => {
      this.applyDarkMode(dark);
    });
    setEntryMetricsListener((metrics: EntryWindowMetrics): void => {
      this.pendingMetrics = metrics;
      if (this.uiReady) {
        this.applyWindowMetrics(metrics);
      }
    });
    setEntryForegroundListener((): void => {
      this.foregroundTick++;
      const controller = this.shellController;
      if (controller !== null) {
        controller.onAppForeground();
      }
    });
    setEntryBackgroundListener((): void => {
      const controller = this.shellController;
      if (controller !== null) {
        controller.onAppBackground();
      }
    });
    this.refreshHosts();
    subscribeCrashReports(this.crashListener);
    settleHeldCrashReports(false);
    this.askNextCrashPrompt();
    this.applyWindowMetrics(currentEntryWindowMetrics());
    this.metricsTimer = setTimeout((): void => {
      this.metricsTimer = -1;
      this.uiReady = true;
      const pending = this.pendingMetrics;
      this.pendingMetrics = null;
      this.applyWindowMetrics(pending !== null ? pending : currentEntryWindowMetrics());
    }, 0);
  }

  aboutToDisappear(): void {
    if (this.unsubscribeI18n !== null) {
      this.unsubscribeI18n();
      this.unsubscribeI18n = null;
    }
    setEntryLinkListener(null);
    setEntryMetricsListener(null);
    setEntryDarkModeListener(null);
    setEntryForegroundListener(null);
    setEntryBackgroundListener(null);
    unsubscribeCrashReportListener(this.crashListener);
    this.disposeSettingsClients();
    if (this.toastTimer !== -1) {
      clearTimeout(this.toastTimer);
      this.toastTimer = -1;
    }
    if (this.metricsTimer !== -1) {
      clearTimeout(this.metricsTimer);
      this.metricsTimer = -1;
    }
    this.uiReady = false;
    this.cancelPairingRun();
    this.closeShell();
  }

  onBackPress(): boolean {
    return this.handleEntryBack();
  }

  private applyDarkMode(dark: boolean): void {
    this.dark = dark;
    const controller = this.shellController;
    if (controller !== null) {
      controller.setColorScheme(dark ? 'dark' : 'light');
    }
  }

  private pxToVp(value: number): number {
    if (value <= 0) {
      return 0;
    }
    try {
      const vp = px2vp(value);
      if (!Number.isFinite(vp) || vp <= 0) {
        return 0;
      }
      return Math.round(vp);
    } catch (err) {
      return 0;
    }
  }

  private applyWindowMetrics(metrics: EntryWindowMetrics): void {
    this.safeTop = this.pxToVp(metrics.topInsetPx);
    this.safeBottom = this.pxToVp(metrics.bottomInsetPx);
    this.safeLeft = this.pxToVp(metrics.leftInsetPx);
    this.safeRight = this.pxToVp(metrics.rightInsetPx);
    this.keyboardHeight = this.pxToVp(metrics.keyboardPx);
    this.windowWidthVp = this.pxToVp(metrics.widthPx);
    this.windowHeightVp = this.pxToVp(metrics.heightPx);
    const controller = this.shellController;
    if (controller !== null) {
      this.syncWideIfNeeded();
      this.syncShellEnvironment();
    }
  }

  private isWideLayout(): boolean {
    const width = this.windowWidthVp;
    const height = this.windowHeightVp;
    if (width <= 0 || height <= 0) {
      return false;
    }
    return width >= 700 && Math.min(width, height) >= 600;
  }

  private syncWideIfNeeded(): void {
    const controller = this.shellController;
    if (controller === null) {
      return;
    }
    const next = this.isWideLayout();
    if (next === this.lastWide) {
      return;
    }
    this.lastWide = next;
    controller.setWide(next);
  }

  private syncShellEnvironment(): void {
    const controller = this.shellController;
    if (controller === null) {
      return;
    }
    let topInset = this.safeTop;
    const top = controller.topSession();
    if (top !== null && top.banner() !== null) {
      topInset = 0;
    }
    const insets = new BridgeSafeAreaInsets();
    insets.top = topInset;
    insets.left = this.safeLeft;
    insets.right = this.safeRight;
    insets.bottom = this.safeBottom;
    controller.setSafeAreaInsets(insets);
    controller.setKeyboardInset(this.keyboardHeight);
    controller.setPageGeometry(emptyPageGeometryJ());
    controller.setFoldDivision(null);
    controller.setUiLocale(resolveUiLocale());
  }

  private refreshHosts(): void {
    if (!isHostStorageReady()) {
      this.storageReady = false;
      this.hosts = [];
      return;
    }
    this.storageReady = true;
    const list = loadHosts();
    list.sort((a: HostProfile, b: HostProfile): number => {
      if (a.lastConnected !== b.lastConnected) {
        return b.lastConnected - a.lastConnected;
      }
      const left = resolveHostDisplay(a).title.toLowerCase();
      const right = resolveHostDisplay(b).title.toLowerCase();
      if (left < right) {
        return -1;
      }
      if (left > right) {
        return 1;
      }
      return 0;
    });
    this.hosts = list;
  }

  private retryStorage(): void {
    try {
      initOrcaStorage(getContext(this) as common.UIAbilityContext);
    } catch (err) {
      // Keep the storage-unavailable state.
    }
    this.refreshHosts();
  }

  private hostTitle(host: HostProfile): string {
    return resolveHostDisplay(host).title;
  }

  private hostSubtitle(host: HostProfile): string {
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
    return hostEndpointLabel(host.endpoint);
  }

  private hostRowKey(host: HostProfile): string {
    const machine = host.lastKnownHostMachine;
    const machineModel = machine !== null && machine.model !== null ? machine.model : '';
    const machineKind = machine !== null ? machine.kind : '';
    const personal = host.personalName !== null ? host.personalName : '';
    const platform = host.lastKnownHostPlatform !== null ? host.lastKnownHostPlatform : '';
    const machineName = host.lastKnownMachineName !== null ? host.lastKnownMachineName : '';
    return host.id + '|' + host.name + '|' + personal + '|' + host.lastConnected + '|' +
      (host.userDisconnected ? '1' : '0') + '|' + host.endpoint + '|' + platform + '|' +
      machineName + '|' + machineKind + '|' + machineModel;
  }

  private openHostSettings(hostId: string): void {
    this.settingsReturnApp = false;
    this.settingsHostId = hostId;
    this.view = 'settings';
  }

  private openHostSettingsFromApp(hostId: string): void {
    this.settingsReturnApp = true;
    this.settingsHostId = hostId;
    this.view = 'settings';
  }

  private returnFromSettings(): void {
    if (this.settingsReturnApp) {
      this.settingsReturnApp = false;
      this.appSettingsPage = 'app-hosts';
      this.view = 'app-settings';
      this.refreshHosts();
    } else {
      this.view = 'hosts';
      this.refreshHosts();
    }
  }

  private openAppSettings(): void {
    this.disposeSettingsClients();
    this.settingsReturnApp = false;
    this.appSettingsPage = 'app-menu';
    this.view = 'app-settings';
    this.refreshHosts();
  }

  private leaveAppSettings(): void {
    this.disposeSettingsClients();
    this.settingsReturnApp = false;
    this.appSettingsPage = 'app-menu';
    this.view = 'hosts';
    this.refreshHosts();
  }

  private disposeSettingsClientFor(hostId: string): void {
    const client = this.settingsClients.get(hostId);
    if (client === undefined) {
      return;
    }
    this.settingsClients.delete(hostId);
    try {
      client.close();
    } catch (err) {
      // The client is already being discarded.
    }
  }

  private disposeSettingsClients(): void {
    this.settingsClients.forEach((client: RpcClient): void => {
      try {
        client.close();
      } catch (err) {
        // The client is already being discarded.
      }
    });
    this.settingsClients.clear();
  }

  private failedRpc(code: string, message: string): RpcResponse {
    const failed = new RpcResponse();
    failed.ok = false;
    failed.errorCode = code;
    failed.errorMessage = message;
    failed.result = J.vNull();
    return failed;
  }

  private settingsRpc(hostId: string, method: string, params: J | null): Promise<RpcResponse> {
    const host = getHost(hostId);
    if (host === null) {
      return Promise.resolve(this.failedRpc('not-found', 'Computer not found'));
    }
    let client = this.settingsClients.get(hostId);
    if (client === undefined) {
      const options = new RpcConnectOptions();
      options.latchStore = persistentLatchStore();
      options.previouslyConnected = host.lastConnected > 0;
      try {
        client = new RpcClient(host.endpoint, host.deviceToken, host.publicKeyB64, options);
      } catch (err) {
        return Promise.resolve(this.failedRpc('unavailable', 'Could not reach computer'));
      }
      this.settingsClients.set(hostId, client);
    }
    const sendOptions = new SendRequestOptions();
    sendOptions.timeoutMs = 6000;
    sendOptions.budgetSpansConnect = true;
    return client.sendRequest(method, params, sendOptions)
      .then((resp: RpcResponse): RpcResponse => resp)
      .catch((err: Error): RpcResponse => {
        this.disposeSettingsClientFor(hostId);
        const message = err !== null && err !== undefined && err.message.length > 0
          ? err.message : 'Could not reach computer';
        return this.failedRpc('unavailable', message);
      });
  }

  private settingsHost(): HostProfile | null {
    const target = this.settingsHostId;
    if (target.length === 0) {
      return null;
    }
    const list = this.hosts;
    for (const host of list) {
      if (host.id === target) {
        return host;
      }
    }
    return null;
  }

  private settingsTitle(): string {
    const host = this.settingsHost();
    return host === null ? 'Computers' : resolveHostDisplay(host).title;
  }

  private settingsPrimaryLine(): string {
    const host = this.settingsHost();
    if (host === null) {
      return '';
    }
    const display = resolveHostDisplay(host);
    if (display.machineLine !== null) {
      return display.machineLine;
    }
    if (display.descriptorLine !== null) {
      return display.descriptorLine;
    }
    return hostEndpointLabel(host.endpoint);
  }

  private settingsStatusLabel(): string {
    const host = this.settingsHost();
    if (host === null) {
      return '';
    }
    return host.userDisconnected ? this.t('connection.connectionHealth.disconnected', 'Disconnected') : this.t('connection.connectionHealth.connected', 'Connected');
  }

  private settingsMachineSymbol(): Resource {
    const host = this.settingsHost();
    if (host === null) {
      return $r('sys.symbol.desktop');
    }
    const display = resolveHostDisplay(host);
    if (display.machineKind === 'laptop') {
      return $r('sys.symbol.computer');
    }
    return $r('sys.symbol.desktop');
  }

  private settingsIsDisconnected(): boolean {
    const host = this.settingsHost();
    return host === null ? true : host.userDisconnected;
  }

  private settingsConnectLabel(): string {
    return this.settingsIsDisconnected() ? 'Connect' : 'Reconnect';
  }

  private modalHostTitle(): string {
    const target = this.modalHostId;
    const list = this.hosts;
    for (const host of list) {
      if (host.id === target) {
        return resolveHostDisplay(host).title;
      }
    }
    return 'this computer';
  }

  private modalBottomPadding(): number {
    const extra = this.modal === 'rename' || this.modal === 'crash-prompt' ? this.keyboardHeight : 0;
    return this.safeBottom + 16 + extra;
  }

  private connectionLogText(): string {
    const lines: string[] = [];
    lines.push('AICloud ' + appVersionLabel());
    const platform = platformInfo();
    lines.push('Platform: ' + platform.name + (platform.version.length > 0 ? ' ' + platform.version : ''));
    lines.push('Storage: ' + (isHostStorageReady() ? 'ready' : 'unavailable'));
    lines.push('Computers: ' + String(this.hosts.length));
    for (const host of this.hosts) {
      lines.push('- ' + resolveHostDisplay(host).title + ' — ' + hostEndpointLabel(host.endpoint) +
        ' (' + (host.userDisconnected ? 'disconnected' : 'paired') + ')');
    }
    const controller = this.shellController;
    if (controller !== null) {
      lines.push('Active host: ' + this.activeHostTitle);
      const top = controller.topSession();
      if (top === null) {
        lines.push('Session: none');
      } else {
        const state = top.getState();
        lines.push('Session state: ' + state.kind);
        if (state.reason.length > 0) {
          lines.push('Reason: ' + state.reason);
        }
        if (state.detail !== null && state.detail.length > 0) {
          lines.push('Detail: ' + state.detail);
        }
        lines.push('Route: ' + top.getRoute().pathname);
        lines.push('Page frame: ' + top.pageFrame());
      }
    }
    return lines.join('\n');
  }

  private selectHomeTab(tab: string): void {
    this.homeMoreOpen = false;
    this.homeTab = tab;
  }

  private homeTabIcon(tab: string): Resource {
    if (tab === 'bots') {
      return $r('sys.symbol.robot');
    }
    if (tab === 'agents') {
      return $r('sys.symbol.text_bubble_left_2');
    }
    if (tab === 'usage') {
      return $r('sys.symbol.battery_75percent');
    }
    if (tab === 'automations') {
      return $r('sys.symbol.bolt');
    }
    return $r('sys.symbol.bell');
  }

  private homeTabTitle(tab: string): string {
    if (tab === 'bots') {
      return this.t('home.bots.pairTitle', 'Bots on your phone');
    }
    if (tab === 'agents') {
      return this.t('homeSessions.emptyTitle', 'No sessions yet');
    }
    if (tab === 'usage') {
      return this.t('home.tabs.usage', 'Usage');
    }
    if (tab === 'automations') {
      return this.t('home.tabs.automations', 'Automations');
    }
    return this.t('activity.empty.caughtUp', 'You’re all caught up');
  }

  private homeTabMessage(tab: string): string {
    if (tab === 'bots') {
      return this.t('home.bots.pairComputer', 'Pair a computer to see its bots here.');
    }
    if (tab === 'agents') {
      return this.t('homeSessions.pairComputer', 'Pair a computer to see its sessions here.');
    }
    if (tab === 'activity') {
      return this.t('activity.empty.pairComputer', 'Pair a computer to see its activity here.');
    }
    return this.t('home.emptyState.openSettingsMobile', 'Open AICloud on your computer, then Settings → Mobile.');
  }

  private homeTabBarLabel(tab: string): string {
    if (tab === 'feed') {
      return this.t('home.tabs.feed', 'Feed');
    }
    if (tab === 'bots') {
      return this.t('home.tabs.bots', 'Bots');
    }
    if (tab === 'agents') {
      return this.t('home.tabs.sessions', 'Sessions');
    }
    if (tab === 'usage') {
      return this.t('home.tabs.usage', 'Usage');
    }
    if (tab === 'automations') {
      return this.t('home.tabs.automations', 'Automations');
    }
    return this.t('home.tabs.activity', 'Activity');
  }

  private showToast(message: string): void {
    if (this.toastTimer !== -1) {
      clearTimeout(this.toastTimer);
      this.toastTimer = -1;
    }
    this.toastMessage = message;
    this.toastTimer = setTimeout((): void => {
      this.toastTimer = -1;
      this.toastMessage = '';
    }, 2500);
  }

  private askNextCrashPrompt(): void {
    if (this.crashCurrent !== null || this.crashSendInFlight) {
      return;
    }
    const reports = pendingCrashReports();
    for (const report of reports) {
      if (this.crashAsked.has(report.id)) {
        continue;
      }
      this.crashAsked.add(report.id);
      this.crashCurrent = report;
      this.crashCurrentId = report.id;
      this.crashContained = report.reason === 'react-error-boundary' || report.reason === 'page-fault';
      this.crashNotes = '';
      this.crashDetailsOpen = false;
      this.crashSending = false;
      this.crashFailed = false;
      this.crashKeptForRetry = false;
      this.crashClosedDuringSend = false;
      this.modal = 'crash-prompt';
      return;
    }
  }

  private clearCrashPrompt(): void {
    this.crashCurrent = null;
    this.crashCurrentId = '';
    this.crashContained = false;
    this.crashNotes = '';
    this.crashDetailsOpen = false;
    this.crashSending = false;
    this.crashFailed = false;
    this.crashKeptForRetry = false;
    this.crashClosedDuringSend = false;
  }

  private closeCrashPrompt(fromDontSend: boolean): void {
    if (this.crashSendInFlight) {
      return;
    }
    if (this.crashCurrent !== null && this.crashKeptForRetry && !fromDontSend) {
      return;
    }
    const id = this.crashCurrentId;
    if (id.length > 0 && (fromDontSend || !this.crashKeptForRetry)) {
      dismissCrashReport(id);
    }
    this.clearCrashPrompt();
    if (this.modal === 'crash-prompt') {
      this.modal = '';
    }
    this.askNextCrashPrompt();
  }

  private sendCrashPrompt(): void {
    if (this.crashSendInFlight) {
      return;
    }
    const snapshot = this.crashCurrent;
    if (snapshot === null) {
      return;
    }
    const id = this.crashCurrentId;
    this.crashSendInFlight = true;
    this.crashSending = true;
    this.crashFailed = false;
    this.crashClosedDuringSend = false;
    submitCrashReport(snapshot, this.crashNotes).then((ok: boolean): void => {
      this.finishCrashSend(ok, id);
    }).catch((): void => {
      this.finishCrashSend(false, id);
    });
  }

  private finishCrashSend(ok: boolean, id: string): void {
    this.crashSendInFlight = false;
    this.crashSending = false;
    if (ok) {
      markCrashReportSent(id);
    }
    if (ok) {
      this.clearCrashPrompt();
      if (this.modal === 'crash-prompt') {
        this.modal = '';
      }
      this.showToast('Crash report sent.');
      this.askNextCrashPrompt();
      return;
    }
    this.crashKeptForRetry = true;
    if (this.crashCurrentId === id) {
      this.crashFailed = true;
    }
  }

  private crashReportText(): string {
    const report = this.crashCurrent;
    return report === null ? '' : formatMobileCrashReportText(report, this.crashNotes);
  }

  private breakScreenForCrashTest(): void {
    this.closeModal();
    const run = Math.random().toString(36).slice(2, 6);
    recordSimulatedContainedCrash(run);
    this.askNextCrashPrompt();
  }

  private crashAppForCrashTest(): void {
    const run = Math.random().toString(36).slice(2, 6);
    this.closeModal();
    recordSimulatedFatalCrash(run);
  }

  private openHost(hostId: string): void {
    this.disposeSettingsClients();
    if (this.shellController !== null) {
      this.closeShell();
    }
    const host = getHost(hostId);
    if (host === null) {
      this.refreshHosts();
      this.showAlert('Couldn’t open computer', 'This computer is no longer paired.');
      return;
    }
    if (host.userDisconnected) {
      try {
        setHostUserDisconnected(hostId, false);
      } catch (err) {
        // Proceeding with the connect attempt is still safe.
      }
      this.refreshHosts();
    }
    let abilityContext: common.UIAbilityContext;
    try {
      abilityContext = getContext(this) as common.UIAbilityContext;
    } catch (err) {
      this.showAlert('Couldn’t open computer', 'Please try again.');
      return;
    }
    const wide = this.isWideLayout();
    const controller = new HostShellController(hostId, abilityContext, abilityContext.filesDir,
      (): void => {
        this.handleShellChanged();
      }, (title: string, body: string): void => {
        this.showAlert(title, body);
      });
    controller.setWide(wide);
    controller.setColorScheme(this.dark ? 'dark' : 'light');
    this.lastWide = wide;
    this.shellController = controller;
    this.activeHostId = hostId;
    this.activeHostTitle = resolveHostDisplay(host).title;
    this.syncShellEnvironment();
    controller.pushHref('/h/' + encodeURIComponent(hostId), true);
    this.stackSessions = controller.getStack();
    this.syncShellKeys();
    this.view = 'shell';
  }

  private syncShellKeys(): void {
    const keys: string[] = [];
    for (const session of this.stackSessions) {
      keys.push(session.key);
    }
    this.shellKeys = keys;
  }

  private handleShellChanged(): void {
    const controller = this.shellController;
    if (controller === null) {
      return;
    }
    this.stackSessions = controller.getStack();
    this.syncShellKeys();
    this.syncWideIfNeeded();
    this.syncShellEnvironment();
    const top = controller.topSession();
    if (top !== null) {
      const state = top.getState();
      if (state.kind === 'failed' && state.reason === 'page-fault') {
        settleHeldCrashReports(true);
        this.askNextCrashPrompt();
      }
    }
  }

  private closeShell(): void {
    const controller = this.shellController;
    if (controller === null) {
      return;
    }
    this.shellController = null;
    this.stackSessions = [];
    this.shellKeys = [];
    this.activeHostId = '';
    this.activeHostTitle = '';
    controller.dispose();
  }

  private sessionByKey(key: string): WebShellSession | null {
    for (const session of this.stackSessions) {
      if (session.key === key) {
        return session;
      }
    }
    return null;
  }

  private handleShellPaneBack(): void {
    const controller = this.shellController;
    if (controller !== null && controller.handleSystemBack()) {
      return;
    }
    this.closeShell();
    this.view = 'hosts';
    this.refreshHosts();
  }

  private retryShellTop(): void {
    const controller = this.shellController;
    if (controller === null) {
      return;
    }
    const top = controller.topSession();
    if (top !== null && top.getState().kind === 'offline') {
      controller.runtime.notifyClientForeground(FOREGROUND_APP_RESUME);
    }
    controller.retryCurrent();
  }

  private showShellDiagnostics(): void {
    const lines: string[] = [];
    lines.push('Computer: ' + this.activeHostTitle);
    lines.push('Host id: ' + this.activeHostId);
    const controller = this.shellController;
    if (controller !== null) {
      const top = controller.topSession();
      if (top === null) {
        lines.push('Session: none');
      } else {
        const state = top.getState();
        lines.push('State: ' + state.kind);
        if (state.reason.length > 0) {
          lines.push('Reason: ' + state.reason);
        }
        if (state.detailKind !== null) {
          lines.push('Detail kind: ' + state.detailKind);
        }
        if (state.detail !== null && state.detail.length > 0) {
          lines.push('Detail: ' + state.detail);
        }
        if (state.source.length > 0) {
          lines.push('Source: ' + state.source);
        }
        if (state.buildId.length > 0) {
          lines.push('Build: ' + state.buildId);
        }
        if (state.sessionId.length > 0) {
          lines.push('Session id: ' + state.sessionId);
        }
        if (state.generationDirectory.length > 0) {
          lines.push('Generation: ' + state.generationDirectory);
        }
        if (state.totalBytes > 0) {
          lines.push('Size: ' + formatMegabytes(state.receivedBytes) + ' of ' +
            formatMegabytes(state.totalBytes) + ' MB');
        }
        lines.push('Elapsed: ' + state.elapsedMs + ' ms');
        lines.push('Same build failed: ' + (state.sameBuildFailed ? 'yes' : 'no'));
        const verdict = state.verdict;
        if (verdict !== null) {
          const reasonPart = verdict.reason.length > 0 ? ' (' + verdict.reason + ')' : '';
          lines.push('Verdict: ' + verdict.kind + reasonPart);
          lines.push('Protocol: host ' + verdict.hostProtocolVersion + ', page ' + verdict.pageVersion +
            ', bundle ' + verdict.bundleRuntimeProtocolVersion);
        }
        lines.push('Route: ' + top.getRoute().pathname);
        lines.push('Page frame: ' + top.pageFrame());
      }
    }
    this.diagnosticsText = lines.join('\n');
    this.modal = 'diagnostics';
  }

  private handleEntryBack(): boolean {
    if (this.modal === 'crash-prompt') {
      this.closeCrashPrompt(false);
      return true;
    }
    if (this.modal !== '') {
      this.closeModal();
      return true;
    }
    if (this.view === 'app-settings') {
      this.appSettingsBackTick++;
      return true;
    }
    if (this.view === 'shell') {
      this.handleShellPaneBack();
      return true;
    }
    if (this.view === 'pair') {
      this.leavePair();
      return true;
    }
    if (this.view === 'settings') {
      this.returnFromSettings();
      return true;
    }
    return false;
  }

  private handleEntryLink(uri: string): void {
    if (uri.length === 0) {
      return;
    }
    if (this.handleConnectorReturn(uri)) {
      return;
    }
    const code = extractPairingCodeFromUrl(uri);
    if (code === null) {
      if (this.isPairLinkWithoutCode(uri)) {
        this.cancelPairingRun();
        this.resetPairState();
        this.closeModal();
        this.disposeSettingsClients();
        this.settingsReturnApp = false;
        if (this.shellController !== null) {
          this.closeShell();
        }
        this.pairError = 'Missing pairing code';
        this.pairStep = 'error';
        this.view = 'pair';
      }
      return;
    }
    this.cancelPairingRun();
    this.resetPairState();
    this.closeModal();
    this.disposeSettingsClients();
    this.settingsReturnApp = false;
    if (this.shellController !== null) {
      this.closeShell();
    }
    const parsed = parsePairingCodeDetailed(code);
    if (parsed.ok && parsed.offer !== null) {
      const offer = parsed.offer;
      this.pairOffer = offer;
      const endpointHost = formatEndpointHost(offer.endpoint);
      this.pairEndpointHost = endpointHost === null ? '' : endpointHost;
      const fingerprint = formatHostKeyFingerprint(offer.publicKeyB64);
      this.pairFingerprint = fingerprint === null ? '' : fingerprint;
      this.pairStep = 'confirm';
    } else {
      this.pairError = parsed.reason === 'empty' ? 'Missing pairing code' : 'Not a valid pairing code';
      this.pairStep = 'error';
    }
    this.view = 'pair';
  }

  private isPairLinkWithoutCode(uri: string): boolean {
    return /^orca:\/\/pair(?:-scan)?\/?([?#].*)?$/i.test(uri.trim());
  }

  private handleConnectorReturn(uri: string): boolean {
    const trimmed = uri.trim();
    if (trimmed.length === 0) {
      return false;
    }
    let parsed: url.URL;
    try {
      parsed = url.URL.parseURL(trimmed);
    } catch (err) {
      return false;
    }
    const protocol = parsed.protocol.toLowerCase();
    const host = (parsed.hostname.length > 0 ? parsed.hostname : parsed.host).toLowerCase();
    const path = parsed.pathname;
    if ((protocol !== 'orca:' && protocol !== 'orca') || host !== 'discord' ||
      (path !== '/link' && path !== '/link/')) {
      return false;
    }
    const token = parsed.params.get('t');
    if (token === null || !/^[A-Za-z0-9_-]{1,512}$/.test(token)) {
      return true;
    }
    const controller = this.shellController;
    if (controller !== null) {
      const link = new BridgeConnectorLink();
      link.source = 'discord';
      link.token = token;
      controller.forwardConnectorReturn(link);
    }
    return true;
  }

  private isOrcaInstallUrl(raw: string): boolean {
    try {
      const parsed = url.URL.parseURL(raw.trim());
      const protocol = parsed.protocol.toLowerCase();
      if (protocol !== 'https:' && protocol !== 'https') {
        return false;
      }
      const host = (parsed.hostname.length > 0 ? parsed.hostname : parsed.host).toLowerCase();
      let path = parsed.pathname;
      if (path.length > 1 && path.endsWith('/')) {
        path = path.slice(0, path.length - 1);
      }
      if (host === 'apps.apple.com') {
        return /^\/(?:[a-z]{2}\/)?app\/(?:[^/]+\/)?id6766130217$/i.test(path);
      }
      if (host === 'orca.dev' || host === 'www.orca.dev' || host === 'www.onorca.dev' ||
        host === 'onorca.dev') {
        return path === '/download/android';
      }
      if (host === 'testflight.apple.com') {
        return path === '/join/YjeGMQBA';
      }
      if (host === 'github.com') {
        return /^\/stablyai\/orca\/releases\/download\/mobile-android-v[^/]+\/app-release\.apk$/.test(path);
      }
      return false;
    } catch (err) {
      return false;
    }
  }

  private async startScan(): Promise<void> {
    if (this.scanBusy) {
      return;
    }
    this.scanBusy = true;
    try {
      const options: scanBarcode.ScanOptions = {
        scanTypes: [scanCore.ScanType.QR_CODE],
        enableMultiMode: false,
        enableAlbum: true
      };
      const result = await scanBarcode.startScanForResult(
        getContext(this) as common.UIAbilityContext, options);
      if (this.view !== 'pair' || this.pairStep !== 'input') {
        return;
      }
      this.handleScannedValue(result.originalValue);
    } catch (err) {
      const code = (err as BusinessError).code;
      if (code !== 1000500002 && this.view === 'pair' && this.pairStep === 'input') {
        this.pairError = 'Couldn’t scan. Try again.';
      }
    } finally {
      this.scanBusy = false;
    }
  }

  private handleScannedValue(value: string): void {
    if (this.view !== 'pair' || this.pairStep !== 'input') {
      return;
    }
    const trimmed = value.trim();
    if (this.isOrcaInstallUrl(trimmed)) {
      this.pairError = 'That’s the download code. Scan the pairing code in Settings → Mobile on your computer.';
      return;
    }
    const parsed = parsePairingCodeDetailed(trimmed);
    if (!parsed.ok || parsed.offer === null) {
      this.pairError = 'Not a valid AICloud QR code';
      return;
    }
    const offer = parsed.offer;
    this.pairError = '';
    this.pairOffer = offer;
    const endpointHost = formatEndpointHost(offer.endpoint);
    this.pairEndpointHost = endpointHost === null ? '' : endpointHost;
    const fingerprint = formatHostKeyFingerprint(offer.publicKeyB64);
    this.pairFingerprint = fingerprint === null ? '' : fingerprint;
    this.pairStep = 'confirm';
  }

  private resetPairState(): void {
    this.pairInput = '';
    this.pairOffer = null;
    this.pairEndpointHost = '';
    this.pairFingerprint = '';
    this.pairError = '';
    this.pairConnected = false;
    this.pairStep = 'input';
  }

  private cancelPairingRun(): void {
    this.pairSeq++;
    if (this.pairHoldTimer !== -1) {
      clearTimeout(this.pairHoldTimer);
      this.pairHoldTimer = -1;
    }
    const attempt = this.pairAttempt;
    this.pairAttempt = null;
    if (attempt !== null) {
      attempt.dispose();
    }
  }

  private openPairInput(): void {
    this.cancelPairingRun();
    this.resetPairState();
    this.closeModal();
    this.view = 'pair';
  }

  private leavePair(): void {
    this.cancelPairingRun();
    this.resetPairState();
    this.view = 'hosts';
    this.refreshHosts();
  }

  private submitPairInput(): void {
    const parsed = parsePairingCodeDetailed(this.pairInput);
    if (!parsed.ok || parsed.offer === null) {
      this.pairError = parsed.reason === 'empty' ? 'Missing pairing code'
        : 'Not a valid pairing code — copy it from your computer and paste again';
      return;
    }
    const offer = parsed.offer;
    this.pairError = '';
    this.pairOffer = offer;
    const endpointHost = formatEndpointHost(offer.endpoint);
    this.pairEndpointHost = endpointHost === null ? '' : endpointHost;
    const fingerprint = formatHostKeyFingerprint(offer.publicKeyB64);
    this.pairFingerprint = fingerprint === null ? '' : fingerprint;
    this.pairStep = 'confirm';
  }

  private pastePairingCode(): void {
    pasteboard.getSystemPasteboard().getData().then((data: pasteboard.PasteData): void => {
      if (this.view !== 'pair' || this.pairStep !== 'input') {
        return;
      }
      const text = data.getPrimaryText();
      if (typeof text === 'string' && text.length > 0) {
        this.pairInput = text;
        this.pairError = '';
      }
    }).catch((err: Error): void => {
      // Keep the input as it is when the clipboard is unavailable.
    });
  }

  private pairingFailureMessage(err: Error | null | undefined, timedOut: boolean): string {
    if (timedOut) {
      return 'Your computer didn’t answer in 25 seconds.';
    }
    if (err instanceof PairingCodeRejectedError) {
      return 'This code expired or was already used. Show a new one on your computer.';
    }
    if (err instanceof RuntimeAccessLinkError) {
      return 'This link is for another AICloud app. Scan the code in Settings → Mobile on your computer, or run orca pair --mobile on your server.';
    }
    let message = '';
    if (err !== null && err !== undefined) {
      message = err.message;
    }
    if (message === undefined || message === null || message.length === 0) {
      return 'Pairing failed.';
    }
    return 'Pairing failed: ' + message;
  }

  private beginPairing(offer: PairingOffer): void {
    this.cancelPairingRun();
    const seq = this.pairSeq;
    this.pairConnected = false;
    this.pairError = '';
    this.pairOffer = offer;
    this.pairStep = 'connecting';
    this.view = 'pair';
    const options = new PairingOptions();
    options.timeoutMs = 25_000;
    options.deviceLabel = resolveMobileDeviceLabel();
    let attempt: PairingAttempt;
    try {
      attempt = startDirectPairing(offer, options);
    } catch (err) {
      this.pairError = this.pairingFailureMessage(err as Error, false);
      this.pairStep = 'error';
      return;
    }
    this.pairAttempt = attempt;
    attempt.result.then((result: PairingResult): void => {
      if (this.pairAttempt !== attempt || seq !== this.pairSeq) {
        attempt.dispose();
        return;
      }
      const timedOut = attempt.timedOut;
      this.pairAttempt = null;
      attempt.dispose();
      if (seq !== this.pairSeq) {
        return;
      }
      if (timedOut) {
        this.pairError = this.pairingFailureMessage(new Error('mobile pairing timed out'), true);
        this.pairStep = 'error';
        return;
      }
      this.pairConnected = true;
      this.refreshHosts();
      this.pairHoldTimer = setTimeout((): void => {
        this.pairHoldTimer = -1;
        if (seq !== this.pairSeq) {
          return;
        }
        const hostId = result.hostId;
        this.pairOffer = null;
        this.openHost(hostId);
      }, 450);
    }).catch((err: Error): void => {
      if (this.pairAttempt !== attempt || seq !== this.pairSeq) {
        attempt.dispose();
        return;
      }
      const timedOut = attempt.timedOut;
      this.pairAttempt = null;
      attempt.dispose();
      if (seq !== this.pairSeq) {
        return;
      }
      this.pairError = this.pairingFailureMessage(err, timedOut);
      this.pairStep = 'error';
    });
  }

  private openRenameModal(): void {
    const host = this.settingsHost();
    if (host === null) {
      return;
    }
    this.renameText = resolveHostDisplay(host).title;
    this.modalHostId = host.id;
    this.modal = 'rename';
  }

  private confirmRename(): void {
    const target = this.modalHostId;
    const trimmed = this.renameText.trim();
    if (trimmed.length === 0 || target.length === 0) {
      return;
    }
    try {
      renameHost(target, trimmed);
    } catch (err) {
      this.showAlert('Couldn’t save computer', 'Please try again.');
      return;
    }
    if (this.activeHostId === target) {
      this.activeHostTitle = trimmed;
    }
    this.refreshHosts();
    this.closeModal();
  }

  private connectSelectedHost(): void {
    const target = this.settingsHostId;
    if (target.length === 0) {
      return;
    }
    try {
      setHostUserDisconnected(target, false);
    } catch (err) {
      // The open attempt reports the real failure.
    }
    this.refreshHosts();
    if (this.settingsReturnApp) {
      this.settingsReturnApp = false;
      this.appSettingsPage = 'app-hosts';
      this.view = 'app-settings';
      return;
    }
    this.view = 'hosts';
    this.openHost(target);
  }

  private disconnectSelectedHost(): void {
    const target = this.settingsHostId;
    if (target.length === 0) {
      return;
    }
    try {
      setHostUserDisconnected(target, true);
    } catch (err) {
      // Keep the previous state when storage is unavailable.
    }
    this.refreshHosts();
    const controller = this.shellController;
    if (controller !== null && controller.hostId === target) {
      this.closeShell();
    }
  }

  private openHostDiagnostics(hostId: string): void {
    const lines: string[] = [];
    const host = getHost(hostId);
    if (host === null) {
      lines.push('Computer: ' + hostId);
      lines.push('State: no longer paired');
    } else {
      const display = resolveHostDisplay(host);
      lines.push('Computer: ' + display.title);
      lines.push('Address: ' + hostEndpointLabel(host.endpoint));
      if (display.descriptorLine !== null) {
        lines.push('Host: ' + display.descriptorLine);
      }
      if (display.machineLine !== null) {
        lines.push('Machine: ' + display.machineLine);
      }
      lines.push('State: ' + (host.userDisconnected ? 'disconnected' : 'paired'));
      const last = host.lastConnected > 0 ? new Date(host.lastConnected).toISOString() : 'Never';
      lines.push('Last connected: ' + last);
      if (host.lastKnownInstallationId !== null) {
        lines.push('Installation: ' + host.lastKnownInstallationId);
      }
    }
    lines.push('Storage: ' + (isHostStorageReady() ? 'ready' : 'unavailable'));
    this.diagnosticsText = lines.join('\n');
    this.modal = 'diagnostics';
  }

  private openRemoveModal(hostId: string): void {
    this.modalHostId = hostId;
    this.modal = 'remove';
  }

  private confirmRemove(): void {
    const target = this.modalHostId;
    if (target.length === 0) {
      this.closeModal();
      return;
    }
    try {
      deleteHost(target);
    } catch (err) {
      this.modalHostId = '';
      this.showAlert('Couldn’t remove computer', 'Please try again.');
      return;
    }
    if (this.activeHostId === target) {
      this.closeShell();
    }
    this.disposeSettingsClientFor(target);
    const wasSettings = this.settingsHostId === target;
    this.closeModal();
    if (wasSettings) {
      this.settingsHostId = '';
      if (this.settingsReturnApp) {
        this.settingsReturnApp = false;
        this.appSettingsPage = 'app-hosts';
        this.view = 'app-settings';
      } else {
        this.view = 'hosts';
      }
    }
    this.refreshHosts();
  }

  private closeModal(): void {
    this.modal = '';
    this.modalHostId = '';
    this.renameText = '';
    this.alertTitle = '';
    this.alertBody = '';
    this.diagnosticsText = '';
  }

  private showAlert(title: string, body: string): void {
    this.alertTitle = title;
    this.alertBody = body;
    this.modal = 'alert';
  }

  @Builder
  BackButton(onTap: () => void) {
    Stack({ alignContent: Alignment.Center }) {
      SymbolGlyph($r('sys.symbol.chevron_left'))
        .fontSize(24)
        .fontColor([this.pal().foreground])
    }
    .width(44)
    .height(44)
    .onClick(() => {
      onTap();
    })
    .accessibilityText(this.t('common.back','Back'))
  }

  @Builder
  PrimaryButton(label: string, onTap: () => void) {
    Row() {
      Text(label)
        .fontSize(16)
        .lineHeight(21)
        .fontWeight(600)
        .fontColor(this.pal().primaryForeground)
    }
    .width('100%')
    .height(48)
    .borderRadius(12)
    .backgroundColor(this.pal().primary)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      onTap();
    })
  }

  @Builder
  RowDivider() {
    Row() {
      Divider()
        .strokeWidth(1)
        .color(this.pal().separator)
        .width('100%')
    }
    .width('100%')
    .padding({ left: 52 })
  }

  @Builder
  HostRow(host: HostProfile) {
    Row() {
      Row() {
        Stack({ alignContent: Alignment.Center }) {
          Stack()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor(host.userDisconnected ? this.pal().textMuted : this.pal().statusGreen)
        }
        .width(24)
        .height(21)
        .margin({ right: 12 })
        Column() {
          Text(this.hostTitle(host))
            .fontSize(16)
            .lineHeight(21)
            .fontWeight(500)
            .fontColor(this.pal().foreground)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          Text(this.hostSubtitle(host))
            .fontSize(14)
            .lineHeight(19)
            .fontColor(this.pal().textSecondary)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 2 })
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
      }
      .layoutWeight(1)
      .padding({ left: 16, top: 9, bottom: 9 })
      .alignItems(VerticalAlign.Center)
      .onClick(() => {
        this.openHost(host.id);
      })

      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.gearshape'))
          .fontSize(18)
          .fontColor([this.pal().textMuted])
      }
      .width(44)
      .height(44)
      .margin({ right: 4 })
      .onClick(() => {
        this.openHostSettings(host.id);
      })
      .accessibilityText('Computer settings')
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  PairRow() {
    Row() {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.plus'))
          .fontSize(16)
          .fontColor([this.pal().accentBlue])
      }
      .width(24)
      .height(21)
      .margin({ right: 12 })
      Text(this.t('bots.link.pairTitle','Pair a computer'))
        .fontSize(16)
        .lineHeight(21)
        .fontWeight(500)
        .fontColor(this.pal().accentBlue)
    }
    .width('100%')
    .constraintSize({ minHeight: 46 })
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.openPairInput();
    })
  }

  @Builder
  HomeFeedPane() {
    Column() {
      this.HomeFeedHeader()
      if (!this.storageReady) {
        Column() {
          SymbolGlyph($r('sys.symbol.computer'))
            .fontSize(28)
            .fontColor([this.pal().textMuted])
          Text('Couldn’t load computers')
            .fontSize(18)
            .lineHeight(23)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
            .textAlign(TextAlign.Center)
            .margin({ top: 4 })
          Text('Your paired computers could not be read on this device.')
            .fontSize(16)
            .lineHeight(21)
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .constraintSize({ maxWidth: 280 })
            .margin({ top: 6 })
          Stack() {
            Row() {
              Text(this.t('common.retry','Retry'))
                .fontSize(13)
                .fontWeight(600)
                .fontColor(this.pal().foreground)
            }
            .height(32)
            .padding({ left: 14, right: 14 })
            .borderRadius(12)
            .backgroundColor(this.pal().raised)
            .border({ width: 1, color: this.pal().borderSubtle })
            .alignItems(VerticalAlign.Center)
          }
          .height(44)
          .margin({ top: 8 })
          .onClick(() => {
            this.retryStorage();
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 24, right: 24, top: this.safeTop, bottom: this.safeBottom })
      } else if (this.hosts.length === 0) {
        Column() {
          Column() {
            SymbolGlyph($r('sys.symbol.computer'))
              .fontSize(28)
              .fontColor([this.pal().textMuted])
            Text(this.t('home.emptyState.connectComputer','Connect your computer'))
              .fontSize(18)
              .lineHeight(23)
              .fontWeight(600)
              .fontColor(this.pal().foreground)
              .textAlign(TextAlign.Center)
              .margin({ top: 4 })
            Text(this.t('home.emptyState.openSettingsMobile','Open AICloud on your computer, then Settings → Mobile.'))
              .fontSize(16)
              .lineHeight(21)
              .fontColor(this.pal().textSecondary)
              .textAlign(TextAlign.Center)
              .constraintSize({ maxWidth: 280 })
              .margin({ top: 6 })
          }
          .width('100%')
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .padding({ left: 24, right: 24, top: this.safeTop + 24, bottom: 24 })
          Column({ space: 8 }) {
            this.PrimaryButton(this.t('app.pairScan.scanCode','Scan code'), (): void => {
              this.openPairInput();
            })
            Row() {
              Text(this.t('app.pairScan.pasteCode','Paste code'))
                .fontSize(16)
                .lineHeight(21)
                .fontWeight(600)
                .fontColor(this.pal().textSecondary)
            }
            .width('100%')
            .height(44)
            .justifyContent(FlexAlign.Center)
            .alignItems(VerticalAlign.Center)
            .onClick(() => {
              this.openPairInput();
            })
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: Math.max(this.safeBottom, 16) })
        }
        .width('100%')
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Center)
      } else {
        Scroll() {
          Row() {
            Column() {
              Text(this.t('home.listHeader.computersHeading','Computers'))
                .fontSize(17)
                .lineHeight(23)
                .fontWeight(600)
                .fontColor(this.pal().foreground)
                .width('100%')
                .padding({ left: 16, right: 16, top: 4, bottom: 6 })
              Column() {
                ForEach(this.hosts, (host: HostProfile) => {
                  this.HostRow(host)
                  this.RowDivider()
                }, (host: HostProfile): string => this.hostRowKey(host))
                this.PairRow()
              }
              .width('100%')
              .backgroundColor(this.pal().group)
              .borderRadius(16)
              .clip(true)
              .margin({ left: 16, right: 16 })
              .constraintSize({ maxWidth: 720 })
            }
            .width('100%')
            .padding({ bottom: this.safeBottom + 24 })
            .alignItems(HorizontalAlign.Center)
          }
          .width('100%')
          .constraintSize({ minHeight: '100%' })
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Top)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
      }
    }
    .width('100%')
    .layoutWeight(1)
    .backgroundColor(this.pal().groupedPage)
  }

  @Builder
  HomeFeedHeader() {
    Row() {
      Text(this.t('home.tabs.feed','Feed'))
        .fontSize(32)
        .lineHeight(38)
        .fontWeight(800)
        .fontColor(this.pal().foreground)
        .layoutWeight(1)
        .padding({ left: 16 })
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($r('sys.symbol.gearshape'))
          .fontSize(20)
          .fontColor([this.pal().textSecondary])
      }
      .width(44)
      .height(44)
      .onClick(() => {
        this.openAppSettings();
      })
      .accessibilityText(this.t('common.settings','Settings'))
    }
    .width('100%')
    .height(this.safeTop + 52)
    .padding({ top: this.safeTop + 4, right: 8 })
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  HomeView() {
    Stack() {
      Column() {
        if (this.homeTab === 'feed') {
          this.HomeFeedPane()
        } else {
          this.HomeTabPane()
        }
        this.HomeTabBar()
      }
      .width('100%')
      .height('100%')
      if (this.homeMoreOpen) {
        this.HomeMoreSheet()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().groupedPage)
  }

  @Builder
  HomeTabPane() {
    Column() {
      Blank()
        .height(this.safeTop)
      Row() {
        Text(this.homeTabBarLabel(this.homeTab))
          .fontSize(32)
          .lineHeight(38)
          .fontWeight(800)
          .fontColor(this.pal().foreground)
          .layoutWeight(1)
          .padding({ left: 20 })
      }
      .width('100%')
      .height(56)
      .padding({ top: 8 })
      .alignItems(VerticalAlign.Center)
      if (this.homeTab === 'agents') {
        Row() {
          Row() {
            Text(this.t('home.tabs.sessions','Sessions'))
              .fontSize(15)
              .fontWeight(600)
              .fontColor(this.pal().foreground)
          }
          .layoutWeight(1)
          .height(44)
          .borderRadius(12)
          .backgroundColor(this.pal().background)
          .border({ width: 1, color: this.pal().borderSubtle })
          .justifyContent(FlexAlign.Center)
          Row() {
            Text(this.t('homeSessions.segments.workspaces','Workspaces'))
              .fontSize(15)
              .fontWeight(600)
              .fontColor(this.pal().textSecondary)
          }
          .layoutWeight(1)
          .height(44)
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .height(60)
        .padding({ left: 20, right: 20, top: 4 })
        .alignItems(VerticalAlign.Center)
      }
      Column() {
        SymbolGlyph(this.homeTabIcon(this.homeTab))
          .fontSize(34)
          .fontColor([this.pal().textSecondary])
        Text(this.homeTabTitle(this.homeTab))
          .fontSize(22)
          .lineHeight(27)
          .fontWeight(700)
          .fontColor(this.pal().foreground)
          .textAlign(TextAlign.Center)
          .margin({ top: 14 })
        Text(this.homeTabMessage(this.homeTab))
          .fontSize(17)
          .lineHeight(23)
          .fontColor(this.pal().textSecondary)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 320 })
          .margin({ top: 8 })
        if (this.homeTab === 'bots') {
          Row() {
            Text(this.t('bots.link.pairTitle','Pair a computer'))
              .fontSize(16)
              .fontWeight(600)
              .fontColor(this.pal().foreground)
          }
          .constraintSize({ minHeight: 44 })
          .padding({ left: 22, right: 22 })
          .backgroundColor(this.pal().background)
          .borderRadius(22)
          .border({ width: 1, color: this.pal().borderSubtle })
          .margin({ top: 20 })
          .onClick(() => {
            this.openPairInput();
          })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 24, right: 24 })
      if (this.homeTab === 'agents') {
        Row({ space: 12 }) {
          Stack({ alignContent: Alignment.Center }) {
            SymbolGlyph($r('sys.symbol.slider_horizontal_2'))
              .fontSize(18)
              .fontColor([this.pal().foreground])
          }
          .width(48)
          .height(48)
          .borderRadius(24)
          .backgroundColor(this.pal().background)
          .border({ width: 1, color: this.pal().borderSubtle })
          Row({ space: 8 }) {
            SymbolGlyph($r('sys.symbol.magnifyingglass'))
              .fontSize(17)
              .fontColor([this.pal().textMuted])
            Text(this.t('homeSessions.search','Search sessions'))
              .fontSize(16)
              .fontColor(this.pal().textMuted)
          }
          .layoutWeight(1)
          .height(48)
          .padding({ left: 14 })
          .borderRadius(24)
          .backgroundColor(this.pal().background)
          .border({ width: 1, color: this.pal().borderSubtle })
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .padding({ left: 20, right: 20, bottom: Math.max(this.safeBottom, 12) + 8 })
        .alignItems(VerticalAlign.Center)
      } else {
        Blank()
          .height(Math.max(this.safeBottom, 12))
      }
    }
    .width('100%')
    .layoutWeight(1)
  }

  @Builder
  HomeTabBar() {
    Row() {
      this.HomeTabButton({
        icon: $r('sys.symbol.inbox'),
        label: this.t('home.tabs.feed','Feed'),
        selected: this.homeTab === 'feed',
        onTap: (): void => {
          this.selectHomeTab('feed');
        }
      })
      this.HomeTabButton({
        icon: $r('sys.symbol.robot'),
        label: this.t('home.tabs.bots','Bots'),
        selected: this.homeTab === 'bots',
        onTap: (): void => {
          this.selectHomeTab('bots');
        }
      })
      this.HomeTabButton({
        icon: $r('sys.symbol.text_bubble_left_2'),
        label: this.t('home.tabs.sessions','Sessions'),
        selected: this.homeTab === 'agents',
        onTap: (): void => {
          this.selectHomeTab('agents');
        }
      })
      this.HomeTabButton({
        icon: $r('sys.symbol.bell'),
        label: this.t('home.tabs.activity','Activity'),
        selected: this.homeTab === 'activity',
        onTap: (): void => {
          this.selectHomeTab('activity');
        }
      })
      this.HomeTabButton({
        icon: $r('sys.symbol.ellipsis_circle'),
        label: this.t('home.tabs.more','More'),
        selected: this.homeMoreOpen,
        onTap: (): void => {
          this.homeMoreOpen = !this.homeMoreOpen;
        }
      })
    }
    .width('100%')
    .padding({ left: 4, right: 4, top: 8, bottom: Math.max(this.safeBottom, 10) })
    .backgroundColor(this.pal().background)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  HomeTabButton($$: HomeTabButtonParams) {
    Column({ space: 2 }) {
      Stack({ alignContent: Alignment.Center }) {
        SymbolGlyph($$.icon)
          .fontSize(24)
          .fontColor([$$.selected ? this.pal().foreground : this.pal().textMuted])
      }
      .height(26)
      Text($$.label)
        .fontSize(13)
        .lineHeight(16)
        .fontWeight($$.selected ? 600 : 400)
        .fontColor($$.selected ? this.pal().foreground : this.pal().textMuted)
        .maxLines(1)
    }
    .layoutWeight(1)
    .constraintSize({ minWidth: 48 })
    .padding({ top: 8, bottom: 6 })
    .alignItems(HorizontalAlign.Center)
    .onClick($$.onTap)
  }

  @Builder
  HomeMoreSheet() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          this.homeMoreOpen = false;
        })
      Column() {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(48)
            .height(5)
            .borderRadius(3)
            .backgroundColor(this.pal().borderSubtle)
        }
        .width('100%')
        .height(22)
        Row() {
          Blank()
          Text(this.t('common.done','Done'))
            .fontSize(17)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
            .onClick(() => {
              this.homeMoreOpen = false;
            })
        }
        .width('100%')
        .height(44)
        .padding({ left: 20, right: 20 })
        .alignItems(VerticalAlign.Center)
        Text(this.t('home.tabs.more','More'))
          .fontSize(22)
          .lineHeight(26)
          .fontWeight(800)
          .fontColor(this.pal().foreground)
          .width('100%')
          .textAlign(TextAlign.Center)
        Text(this.t('home.more.reorderExplainer','Drag to reorder. The top 3 show in your tab bar.'))
          .fontSize(15)
          .lineHeight(20)
          .fontColor(this.pal().textSecondary)
          .width('100%')
          .textAlign(TextAlign.Center)
          .margin({ top: 6, bottom: 14 })
        Column() {
          Row({ space: 12 }) {
            SymbolGlyph($r('sys.symbol.inbox'))
              .fontSize(20)
              .fontColor([this.pal().foreground])
            Text(this.t('home.tabs.feed','Feed'))
              .fontSize(17)
              .fontWeight(600)
              .fontColor(this.pal().foreground)
              .layoutWeight(1)
            Text(this.t('home.more.alwaysFirst','Always first'))
              .fontSize(16)
              .fontColor(this.pal().textSecondary)
            SymbolGlyph($r('sys.symbol.lock'))
              .fontSize(15)
              .fontColor([this.pal().textMuted])
          }
          .width('100%')
          .constraintSize({ minHeight: 52 })
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
          this.RowDivider()
          this.HomeMoreGripRow($r('sys.symbol.robot'), this.t('home.tabs.bots','Bots'), (): void => {
            this.selectHomeTab('bots');
          })
          this.RowDivider()
          this.HomeMoreGripRow($r('sys.symbol.text_bubble_left_2'), this.t('home.tabs.sessions','Sessions'), (): void => {
            this.selectHomeTab('agents');
          })
          this.RowDivider()
          this.HomeMoreGripRow($r('sys.symbol.bell'), this.t('home.tabs.activity','Activity'), (): void => {
            this.selectHomeTab('activity');
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ left: 20, right: 20 })
        .constraintSize({ maxWidth: 720 })
        Text(this.t('home.more.inMore','In More'))
          .fontSize(15)
          .fontWeight(600)
          .fontColor(this.pal().textSecondary)
          .width('100%')
          .padding({ left: 20, top: 18, bottom: 8 })
        Column() {
          this.HomeMoreGripRow($r('sys.symbol.dial'), this.t('home.tabs.usage','Usage'), (): void => {
            this.selectHomeTab('usage');
          })
          this.RowDivider()
          this.HomeMoreGripRow($r('sys.symbol.bolt'), this.t('home.tabs.automations','Automations'), (): void => {
            this.selectHomeTab('automations');
          })
          this.RowDivider()
          this.HomeMoreGripRow($r('sys.symbol.list_checkmark'), this.t('home.sections.tasks','Tasks'), (): void => {
            this.homeMoreOpen = false;
            this.showToast(this.t('home.more.tasksNeedsComputer','Connect a computer to see its tasks'));
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ left: 20, right: 20 })
        .constraintSize({ maxWidth: 720 })
        Column() {
          Row({ space: 12 }) {
            SymbolGlyph($r('sys.symbol.gearshape'))
              .fontSize(20)
              .fontColor([this.pal().foreground])
            Text(this.t('home.more.settings','Settings'))
              .fontSize(17)
              .fontWeight(600)
              .fontColor(this.pal().foreground)
              .layoutWeight(1)
          }
          .width('100%')
          .constraintSize({ minHeight: 52 })
          .padding({ left: 16, right: 16 })
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.homeMoreOpen = false;
            this.openAppSettings();
          })
        }
        .width('100%')
        .backgroundColor(this.pal().group)
        .borderRadius(16)
        .clip(true)
        .margin({ left: 20, right: 20, top: 10 })
        .constraintSize({ maxWidth: 720 })
        Blank()
          .height(Math.max(this.safeBottom, 12) + 8)
      }
      .width('100%')
      .backgroundColor(this.pal().groupedPage)
      .borderRadius({ topLeft: 24, topRight: 24 })
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  HomeMoreGripRow(icon: Resource, label: string, onTap: () => void) {
    Row({ space: 12 }) {
      SymbolGlyph(icon)
        .fontSize(20)
        .fontColor([this.pal().foreground])
      Text(label)
        .fontSize(17)
        .fontColor(this.pal().foreground)
        .layoutWeight(1)
      SymbolGlyph($r('sys.symbol.line_3_horizontal'))
        .fontSize(15)
        .fontColor([this.pal().textMuted])
    }
    .width('100%')
    .constraintSize({ minHeight: 52 })
    .padding({ left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
    .onClick(onTap)
  }


  @Builder
  PairHeader() {
    Column() {
      Blank()
        .height(this.safeTop)
      Row() {
        this.BackButton((): void => {
          this.leavePair();
        })
        if (this.pairStep === 'input') {
          Text(this.t('bots.link.pairTitle','Pair a computer'))
            .fontSize(17)
            .lineHeight(21)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
            .layoutWeight(1)
        } else {
          Blank()
            .layoutWeight(1)
        }
        Blank()
          .width(44)
          .height(44)
      }
      .width('100%')
      .height(52)
      .padding({ left: 4, right: 4 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  PairInputStep() {
    Scroll() {
      Column() {
        Text(this.t('app.pairScan.pasteCodeTitle','Paste pairing code'))
          .fontSize(19)
          .lineHeight(25)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
        Text(this.t('app.pairScan.pasteCodeMessage','Copy the code shown under the QR on your computer.'))
          .fontSize(14)
          .lineHeight(19)
          .fontColor(this.pal().textSecondary)
          .margin({ top: 6 })
        TextArea({
          text: this.pairInput,
          placeholder: this.t('app.pairScan.pasteCodePlaceholder','orca://pair?code=... or paste the code')
        })
          .placeholderColor(this.pal().textMuted)
          .width('100%')
          .height(120)
          .fontSize(13)
          .fontColor(this.pal().foreground)
          .backgroundColor(this.pal().inputSurface)
          .borderRadius(12)
          .border({ width: 1, color: this.pal().inputBorder })
          .padding(12)
          .margin({ top: 16 })
          .onChange((value: string): void => {
            this.pairInput = value;
            if (this.pairError.length > 0) {
              this.pairError = '';
            }
          })
        if (this.pairError.length > 0) {
          Text(this.pairError)
            .fontSize(14)
            .lineHeight(19)
            .fontColor(this.pal().statusRed)
            .margin({ top: 8 })
        }
        Row() {
          Text(this.scanBusy ? 'Opening camera…' : this.t('account.start.scan', 'Scan QR code'))
            .fontSize(16)
            .lineHeight(21)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
        }
        .width('100%')
        .height(48)
        .borderRadius(12)
        .backgroundColor(this.pal().raised)
        .border({ width: 1, color: this.pal().borderSubtle })
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .opacity(this.scanBusy ? 0.6 : 1)
        .margin({ top: 16 })
        .onClick(() => {
          if (!this.scanBusy) {
            this.startScan();
          }
        })
        Row({ space: 8 }) {
          Stack() {
            PasteButton({
              icon: PasteIconStyle.LINES,
              text: PasteDescription.PASTE,
              buttonType: ButtonType.Normal
            })
              .fontSize(16)
              .fontWeight(600)
              .fontColor(this.pal().foreground)
              .backgroundColor(this.pal().raised)
              .borderRadius(12)
              .borderWidth(1)
              .borderColor(this.pal().borderSubtle)
              .borderStyle(BorderStyle.Solid)
              .width('100%')
              .height(48)
              .onClick((event: ClickEvent, result: PasteButtonOnClickResult): void => {
                if (result === PasteButtonOnClickResult.SUCCESS) {
                  this.pastePairingCode();
                } else {
                  this.pairError = 'Couldn’t read the clipboard. Paste into the box instead.';
                }
              })
          }
          .layoutWeight(1)
          .height(48)
          Row() {
            Text(this.t('app.pairConfirm.pairButton','Pair'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().primaryForeground)
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().primary)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.submitPairInput();
          })
        }
        .width('100%')
        .margin({ top: 8 })
      }
      .width('100%')
      .constraintSize({ maxWidth: 480 })
      .padding({ left: 16, right: 16, top: 24, bottom: 24 + this.keyboardHeight })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .layoutWeight(1)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring)
  }

  @Builder
  PairConfirmStep() {
    Column() {
      Column() {
        SymbolGlyph($r('sys.symbol.computer'))
          .fontSize(28)
          .fontColor([this.pal().textMuted])
          .margin({ bottom: 12 })
        Text(this.t('app.pairConfirm.pairThisComputer','Pair with this computer?'))
          .fontSize(18)
          .lineHeight(23)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
          .textAlign(TextAlign.Center)
        Text(this.t('app.pairConfirm.onlyYourOwn','Only pair with a computer you trust.'))
          .fontSize(16)
          .lineHeight(21)
          .fontColor(this.pal().textSecondary)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 280 })
          .margin({ top: 6 })
        if (this.pairEndpointHost.length > 0 || this.pairFingerprint.length > 0) {
          Column() {
            if (this.pairEndpointHost.length > 0) {
              Row({ space: 12 }) {
                Text(this.t('bots.tools.address','Address'))
                  .fontSize(13)
                  .lineHeight(17)
                  .fontColor(this.pal().textSecondary)
                Text(this.pairEndpointHost)
                  .fontSize(13)
                  .lineHeight(17)
                  .fontFamily('monospace')
                  .fontColor(this.pal().foreground)
                  .layoutWeight(1)
                  .textAlign(TextAlign.End)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .alignItems(VerticalAlign.Center)
            }
            if (this.pairEndpointHost.length > 0 && this.pairFingerprint.length > 0) {
              Divider()
                .strokeWidth(1)
                .color(this.pal().separator)
            }
            if (this.pairFingerprint.length > 0) {
              Row({ space: 12 }) {
                Text(this.t('app.pairConfirm.keyFingerprintLabel','Key fingerprint'))
                  .fontSize(13)
                  .lineHeight(17)
                  .fontColor(this.pal().textSecondary)
                Text(this.pairFingerprint)
                  .fontSize(13)
                  .lineHeight(17)
                  .fontFamily('monospace')
                  .fontColor(this.pal().foreground)
                  .layoutWeight(1)
                  .textAlign(TextAlign.End)
                  .wordBreak(WordBreak.BREAK_ALL)
                  .copyOption(CopyOptions.LocalDevice)
              }
              .width('100%')
              .padding({ left: 12, right: 12, top: 8, bottom: 8 })
              .alignItems(VerticalAlign.Top)
            }
          }
          .width('100%')
          .constraintSize({ maxWidth: 420 })
          .backgroundColor(this.pal().panel)
          .borderRadius(12)
          .border({ width: 1, color: this.pal().borderSubtle })
          .clip(true)
          .margin({ top: 12 })
        }
      }
      .width('100%')
      .layoutWeight(1)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .padding({ left: 24, right: 24 })

      Column({ space: 8 }) {
        this.PrimaryButton(this.t('app.pairConfirm.pairButton', 'Pair'), (): void => {
          const offer = this.pairOffer;
          if (offer !== null) {
            this.beginPairing(offer);
          }
        })
        Row() {
          Text(this.t('common.cancel','Cancel'))
            .fontSize(16)
            .lineHeight(21)
            .fontWeight(600)
            .fontColor(this.pal().textSecondary)
        }
        .width('100%')
        .height(44)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.leavePair();
        })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: Math.max(this.safeBottom, 16) })
    }
    .width('100%')
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  PairConnectingStep() {
    Column() {
      if (this.pairConnected) {
        Stack({ alignContent: Alignment.Center }) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(22)
            .fontColor([this.pal().primaryForeground])
        }
        .width(36)
        .height(36)
        .borderRadius(18)
        .backgroundColor(this.pal().statusGreen)
      } else {
        LoadingProgress()
          .width(36)
          .height(36)
          .color(this.pal().textSecondary)
      }
      Text(this.pairConnected ? 'Connected' : 'Connecting…')
        .fontSize(15)
        .lineHeight(21)
        .fontColor(this.pal().textSecondary)
        .margin({ top: 16 })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 24, right: 24, bottom: this.safeBottom })
  }

  @Builder
  PairErrorStep() {
    Column() {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
        .fontSize(28)
        .fontColor([this.pal().textMuted])
        .margin({ bottom: 12 })
      Text(this.t('app.pairScan.couldNotPair','Couldn’t pair'))
        .fontSize(18)
        .lineHeight(23)
        .fontWeight(600)
        .fontColor(this.pal().foreground)
        .textAlign(TextAlign.Center)
      Text(this.pairError)
        .fontSize(16)
        .lineHeight(21)
        .fontColor(this.pal().textSecondary)
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 280 })
        .margin({ top: 6 })
      Stack() {
        Row() {
          Text(this.t('app.pairConfirm.backToHome','Back to home'))
            .fontSize(13)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
        }
        .height(32)
        .padding({ left: 14, right: 14 })
        .borderRadius(12)
        .backgroundColor(this.pal().raised)
        .border({ width: 1, color: this.pal().borderSubtle })
        .alignItems(VerticalAlign.Center)
      }
      .height(44)
      .margin({ top: 12 })
      .onClick(() => {
        this.leavePair();
      })
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 24, right: 24, bottom: this.safeBottom })
  }

  @Builder
  PairView() {
    Column() {
      this.PairHeader()
      if (this.pairStep === 'input') {
        this.PairInputStep()
      } else if (this.pairStep === 'confirm') {
        this.PairConfirmStep()
      } else if (this.pairStep === 'connecting') {
        this.PairConnectingStep()
      } else {
        this.PairErrorStep()
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().background)
  }

  @Builder
  SettingsHeader() {
    Column() {
      Blank()
        .height(this.safeTop)
      Row() {
        this.BackButton((): void => {
          this.returnFromSettings();
        })
        Text(this.settingsTitle())
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
        Blank()
          .width(44)
          .height(44)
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
  SettingsView() {
    Column() {
      this.SettingsHeader()
      if (this.settingsHost() === null) {
        Column() {
          SymbolGlyph($r('sys.symbol.computer'))
            .fontSize(28)
            .fontColor([this.pal().textMuted])
          Text('Computer not found')
            .fontSize(18)
            .lineHeight(23)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
            .textAlign(TextAlign.Center)
            .margin({ top: 4 })
          Text('This computer is no longer paired.')
            .fontSize(16)
            .lineHeight(21)
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .margin({ top: 6 })
          Stack() {
            Row() {
              Text(this.t('app.pairConfirm.backToHome','Back to home'))
                .fontSize(13)
                .fontWeight(600)
                .fontColor(this.pal().foreground)
            }
            .height(32)
            .padding({ left: 14, right: 14 })
            .borderRadius(12)
            .backgroundColor(this.pal().raised)
            .border({ width: 1, color: this.pal().borderSubtle })
            .alignItems(VerticalAlign.Center)
          }
          .height(44)
          .margin({ top: 8 })
          .onClick(() => {
            this.settingsHostId = '';
            this.returnFromSettings();
          })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 24, right: 24, bottom: this.safeBottom })
      } else {
        Scroll() {
          Row() {
            Column() {
              Column() {
                Row() {
                  Stack({ alignContent: Alignment.Center }) {
                    SymbolGlyph(this.settingsMachineSymbol())
                      .fontSize(20)
                      .fontColor([this.pal().textSecondary])
                  }
                  .width(24)
                  .height(21)
                  .margin({ right: 12 })
                  Column() {
                    Text(this.settingsPrimaryLine())
                      .fontSize(16)
                      .lineHeight(21)
                      .fontColor(this.pal().foreground)
                      .wordBreak(WordBreak.BREAK_ALL)
                    Text(this.settingsStatusLabel())
                      .fontSize(14)
                      .lineHeight(19)
                      .fontColor(this.pal().textSecondary)
                      .margin({ top: 2 })
                  }
                  .layoutWeight(1)
                  .alignItems(HorizontalAlign.Start)
                }
                .width('100%')
                .padding({ left: 16, right: 16, top: 9, bottom: 9 })
                .alignItems(VerticalAlign.Center)

                this.RowDivider()

                Row() {
                  Stack({ alignContent: Alignment.Center }) {
                    SymbolGlyph($r('sys.symbol.square_and_pencil'))
                      .fontSize(18)
                      .fontColor([this.pal().textSecondary])
                  }
                  .width(24)
                  .height(21)
                  .margin({ right: 12 })
                  Text(this.t('hostScreen.hostListActionSheetActions.editComputer','Edit computer'))
                    .fontSize(16)
                    .lineHeight(21)
                    .fontColor(this.pal().foreground)
                }
                .width('100%')
                .constraintSize({ minHeight: 48 })
                .padding({ left: 16, right: 16 })
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.openRenameModal();
                })
              }
              .width('100%')
              .backgroundColor(this.pal().group)
              .borderRadius(16)
              .clip(true)

              Column() {
                Row() {
                  Stack({ alignContent: Alignment.Center }) {
                    SymbolGlyph($r('sys.symbol.arrow_clockwise'))
                      .fontSize(18)
                      .fontColor([this.pal().accentBlue])
                  }
                  .width(24)
                  .height(21)
                  .margin({ right: 12 })
                  Text(this.settingsConnectLabel())
                    .fontSize(16)
                    .lineHeight(21)
                    .fontColor(this.pal().accentBlue)
                }
                .width('100%')
                .constraintSize({ minHeight: 48 })
                .padding({ left: 16, right: 16 })
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.connectSelectedHost();
                })

                if (!this.settingsIsDisconnected()) {
                  this.RowDivider()
                  Row() {
                    Stack({ alignContent: Alignment.Center }) {
                      SymbolGlyph($r('sys.symbol.power'))
                        .fontSize(18)
                        .fontColor([this.pal().textSecondary])
                    }
                    .width(24)
                    .height(21)
                    .margin({ right: 12 })
                    Text(this.t('bots.composio.disconnect','Disconnect'))
                      .fontSize(16)
                      .lineHeight(21)
                      .fontColor(this.pal().foreground)
                  }
                  .width('100%')
                  .constraintSize({ minHeight: 48 })
                  .padding({ left: 16, right: 16 })
                  .alignItems(VerticalAlign.Center)
                  .onClick(() => {
                    this.disconnectSelectedHost();
                  })
                }

                this.RowDivider()

                Row() {
                  Stack({ alignContent: Alignment.Center }) {
                    SymbolGlyph($r('sys.symbol.info_circle'))
                      .fontSize(18)
                      .fontColor([this.pal().textSecondary])
                  }
                  .width(24)
                  .height(21)
                  .margin({ right: 12 })
                  Text(this.t('hostScreen.hostListActionSheetActions.networkDiagnostics','Network diagnostics'))
                    .fontSize(16)
                    .lineHeight(21)
                    .fontColor(this.pal().foreground)
                }
                .width('100%')
                .constraintSize({ minHeight: 48 })
                .padding({ left: 16, right: 16 })
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.openHostDiagnostics(this.settingsHostId);
                })
              }
              .width('100%')
              .margin({ top: 16 })
              .backgroundColor(this.pal().group)
              .borderRadius(16)
              .clip(true)

              Column() {
                Row() {
                  Stack({ alignContent: Alignment.Center }) {
                    SymbolGlyph($r('sys.symbol.trash'))
                      .fontSize(18)
                      .fontColor([this.pal().statusRed])
                  }
                  .width(24)
                  .height(21)
                  .margin({ right: 12 })
                  Text(this.t('home.screen.removeComputerTitle','Remove computer'))
                    .fontSize(16)
                    .lineHeight(21)
                    .fontColor(this.pal().statusRed)
                }
                .width('100%')
                .constraintSize({ minHeight: 48 })
                .padding({ left: 16, right: 16 })
                .alignItems(VerticalAlign.Center)
                .onClick(() => {
                  this.openRemoveModal(this.settingsHostId);
                })
              }
              .width('100%')
              .margin({ top: 16 })
              .backgroundColor(this.pal().group)
              .borderRadius(16)
              .clip(true)
            }
            .width('100%')
            .constraintSize({ maxWidth: 720 })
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().groupedPage)
  }

  @Builder
  ShellView() {
    Stack() {
      ForEach(this.shellKeys, (key: string) => {
        Stack() {
          ShellSessionPane({
            session: this.sessionByKey(key),
            controller: this.shellController,
            dark: this.dark,
            safeTop: this.safeTop,
            safeBottom: this.safeBottom,
            hostTitle: this.activeHostTitle,
            onBack: (): void => {
              this.handleShellPaneBack();
            },
            onRetry: (): void => {
              this.retryShellTop();
            },
            onDiagnostics: (): void => {
              this.showShellDiagnostics();
            }
          })
        }
        .width('100%')
        .height('100%')
      }, (key: string): string => this.activeHostId + '|' + key)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().background)
  }

  @Builder
  ModalPanel() {
    Column() {
      if (this.modal === 'crash-test') {
        Text(this.t('crashReport.test.title','Crash test'))
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
        Text(this.t('crashReport.test.message','For checking crash reports. Each one breaks the app on purpose.'))
          .fontSize(14)
          .lineHeight(19)
          .fontColor(this.pal().textSecondary)
          .margin({ top: 4 })
        Column({ space: 8 }) {
          Row() {
            Text(this.t('crashReport.test.screen','Break this screen'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().onStatusRed)
          }
          .width('100%')
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().statusRed)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.breakScreenForCrashTest();
          })
          Row() {
            Text(this.t('crashReport.test.app','Crash the app'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().onStatusRed)
          }
          .width('100%')
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().statusRed)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.crashAppForCrashTest();
          })
          Row() {
            Text(this.t('common.cancel','Cancel'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().textSecondary)
          }
          .width('100%')
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().group)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.closeModal();
          })
        }
        .width('100%')
        .margin({ top: 16 })
      } else if (this.modal === 'crash-prompt') {
        Text(this.crashContained ? 'AICloud hit a recoverable UI error' : 'AICloud closed unexpectedly')
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
        Text(this.crashContained
          ? 'Send a privacy-safe diagnostic report to help us understand the failed UI surface.'
          : 'Send a privacy-safe report so we can fix it.')
          .fontSize(14)
          .lineHeight(19)
          .fontColor(this.pal().textSecondary)
          .margin({ top: 4 })
        TextArea({
          text: this.crashNotes,
          placeholder: this.crashContained
            ? 'Optional: what were you doing before this UI error?'
            : 'What were you doing? (optional)'
        })
          .placeholderColor(this.pal().textMuted)
          .width('100%')
          .height(88)
          .fontSize(15)
          .fontColor(this.pal().foreground)
          .backgroundColor(this.pal().inputSurface)
          .borderRadius(12)
          .border({ width: 1, color: this.pal().inputBorder })
          .padding(12)
          .margin({ top: 12 })
          .enabled(!this.crashSending)
          .onChange((value: string): void => {
            this.crashNotes = value;
          })
        Row() {
          Text(this.t('common.details','Details'))
            .fontSize(15)
            .lineHeight(21)
            .fontWeight(600)
            .fontColor(this.pal().textSecondary)
          Blank()
          SymbolGlyph(this.crashDetailsOpen ? $r('sys.symbol.chevron_up') : $r('sys.symbol.chevron_down'))
            .fontSize(14)
            .fontColor([this.pal().textMuted])
        }
        .width('100%')
        .constraintSize({ minHeight: 44 })
        .alignItems(VerticalAlign.Center)
        .margin({ top: 4 })
        .onClick(() => {
          this.crashDetailsOpen = !this.crashDetailsOpen;
        })
        if (this.crashDetailsOpen) {
          Scroll() {
            Text(this.crashReportText())
              .fontSize(13)
              .lineHeight(19)
              .fontFamily('monospace')
              .fontColor(this.pal().textSecondary)
              .copyOption(CopyOptions.LocalDevice)
              .width('100%')
          }
          .width('100%')
          .constraintSize({ maxHeight: 220 })
          .padding(12)
          .backgroundColor(this.pal().groupedPage)
          .borderRadius(12)
          .scrollBar(BarState.Off)
        }
        if (this.crashFailed) {
          Text(this.t('crashReport.notSent','Crash report wasn’t sent. Check your connection and try again.'))
            .fontSize(13)
            .lineHeight(18)
            .fontColor(this.pal().statusRed)
            .margin({ top: 8 })
        }
        Row({ space: 8 }) {
          Row({ space: 6 }) {
            if (this.crashSending) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color(this.pal().primaryForeground)
            }
            Text(this.t('crashReport.sendReport','Send report'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().primaryForeground)
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().primary)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .opacity(this.crashSending ? 0.6 : 1)
          .onClick(() => {
            this.sendCrashPrompt();
          })
          Row() {
            Text(this.t('crashReport.dontSend','Don’t send'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().textSecondary)
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().group)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .opacity(this.crashSending ? 0.5 : 1)
          .onClick(() => {
            this.closeCrashPrompt(true);
          })
        }
        .width('100%')
        .margin({ top: 16 })
      } else if (this.modal === 'remove') {
        Text(this.t('home.screen.removeComputerTitle','Remove computer'))
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
        Text('Remove “' + this.modalHostTitle() + '”? You can pair it again later.')
          .fontSize(14)
          .lineHeight(19)
          .fontColor(this.pal().textSecondary)
          .margin({ top: 4 })
        Row({ space: 8 }) {
          Row() {
            Text(this.t('common.cancel','Cancel'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().textSecondary)
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().group)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.closeModal();
          })
          Row() {
            Text(this.t('bots.settings.remove','Remove'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().onStatusRed)
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().statusRed)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.confirmRemove();
          })
        }
        .width('100%')
        .margin({ top: 16 })
      } else if (this.modal === 'rename') {
        Text(this.t('hostScreen.hostListActionSheetActions.editComputer','Edit computer'))
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
        TextInput({
          text: this.renameText,
          placeholder: 'Computer name'
        })
          .placeholderColor(this.pal().textMuted)
          .width('100%')
          .height(44)
          .fontSize(17)
          .fontColor(this.pal().foreground)
          .backgroundColor(this.pal().inputSurface)
          .borderRadius(12)
          .border({ width: 1, color: this.pal().inputBorder })
          .padding({ left: 12, right: 12 })
          .margin({ top: 12 })
          .onChange((value: string): void => {
            this.renameText = value;
          })
        Row({ space: 8 }) {
          Row() {
            Text(this.t('common.cancel','Cancel'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().textSecondary)
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().group)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.closeModal();
          })
          Row() {
            Text(this.t('common.save','Save'))
              .fontSize(16)
              .lineHeight(21)
              .fontWeight(600)
              .fontColor(this.pal().primaryForeground)
          }
          .layoutWeight(1)
          .height(48)
          .borderRadius(12)
          .backgroundColor(this.pal().primary)
          .justifyContent(FlexAlign.Center)
          .alignItems(VerticalAlign.Center)
          .onClick(() => {
            this.confirmRename();
          })
        }
        .width('100%')
        .margin({ top: 12 })
      } else if (this.modal === 'diagnostics') {
        Text(this.t('hostScreen.hostListActionSheetActions.networkDiagnostics','Network diagnostics'))
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
        Scroll() {
          Text(this.diagnosticsText)
            .fontSize(13)
            .lineHeight(19)
            .fontFamily('monospace')
            .fontColor(this.pal().textSecondary)
            .copyOption(CopyOptions.LocalDevice)
            .width('100%')
        }
        .width('100%')
        .constraintSize({ maxHeight: 240 })
        .margin({ top: 12 })
        .scrollBar(BarState.Off)
        this.PrimaryButton('Close', (): void => {
          this.closeModal();
        })
      } else {
        Text(this.alertTitle)
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
        Text(this.alertBody)
          .fontSize(14)
          .lineHeight(19)
          .fontColor(this.pal().textSecondary)
          .margin({ top: 4, bottom: 16 })
        this.PrimaryButton('OK', (): void => {
          this.closeModal();
        })
      }
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .backgroundColor(this.pal().panel)
    .borderRadius({ topLeft: 24, topRight: 24 })
    .padding({ left: 16, right: 16, top: 20, bottom: this.modalBottomPadding() })
  }

  @Builder
  ModalView() {
    Stack({ alignContent: Alignment.Bottom }) {
      Stack()
        .width('100%')
        .height('100%')
        .backgroundColor(this.pal().scrim)
        .onClick(() => {
          if (this.modal === 'crash-prompt') {
            this.closeCrashPrompt(false);
          } else {
            this.closeModal();
          }
        })
      this.ModalPanel()
    }
    .width('100%')
    .height('100%')
  }

  build() {
    Stack() {
      ForEach([this.i18nRev], (rev: number) => {
        Column() {
        if (this.view === 'shell') {
          this.ShellView()
        } else if (this.view === 'pair') {
          this.PairView()
        } else if (this.view === 'settings') {
          this.SettingsView()
        } else if (this.view === 'app-settings') {
          AppSettingsView({
          dark: this.dark,
          safeTop: this.safeTop,
          safeBottom: this.safeBottom,
          page: this.appSettingsPage,
          hosts: this.hosts,
          foregroundTick: this.foregroundTick,
          backTick: this.appSettingsBackTick,
          connectionLogText: this.connectionLogText(),
          onBack: (): void => {
            this.leaveAppSettings();
          },
          onNavigate: (page: string): void => {
            this.appSettingsPage = page;
          },
          onOpenHostSettings: (hostId: string): void => {
            this.openHostSettingsFromApp(hostId);
          },
          onPairComputer: (): void => {
            this.leaveAppSettings();
            this.openPairInput();
          },
          onRefreshPages: (): void => {
            const controller = this.shellController;
            if (controller !== null) {
              controller.refreshPageStorage();
            }
          },
          onLocaleChanged: (): void => {
            this.syncShellEnvironment();
            if (this.shellController !== null) {
              this.shellController.refreshPageStorage();
            }
          },
          onAlert: (title: string, body: string): void => {
            this.showAlert(title, body);
          },
          onRpc: (hostId: string, method: string, params: J | null): Promise<RpcResponse> => {
            return this.settingsRpc(hostId, method, params);
          },
          onOpenCrashTest: (): void => {
            this.modal = 'crash-test';
          },
          onRefreshHosts: (): void => {
            this.refreshHosts();
          }
        })
      } else {
        this.HomeView()
      }
        }
        .width('100%')
        .height('100%')
      }, (rev: number): string => 'i18n-' + String(rev))
      if (this.modal !== '') {
        this.ModalView()
      }
      if (this.toastMessage.length > 0) {
        Stack({ alignContent: Alignment.Bottom }) {
          Row() {
            Text(this.toastMessage)
              .fontSize(13)
              .lineHeight(18)
              .fontColor(this.pal().primaryForeground)
          }
          .constraintSize({ minHeight: 36 })
          .padding({ left: 16, right: 16, top: 8, bottom: 8 })
          .borderRadius(18)
          .backgroundColor(this.pal().primary)
          .margin({ bottom: this.safeBottom + 24 })
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.None)
      }
      Text(String(this.i18nRev))
        .fontSize(1)
        .visibility(Visibility.None)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().background)
  }
}

interface HomeTabButtonParams {
  icon: Resource;
  label: string;
  selected: boolean;
  onTap: () => void;
}

