import { common } from '@kit.AbilityKit';
import { J } from '../core/Json';
import { base64UrlEncode, randomBytes } from '../core/Bytes';
import {
  HostProfile,
  getHost,
  isHostStorageReady,
  markHostLastConnected,
  persistentLatchStore,
  readHostPageStorage,
  recordHostDescriptorFromStatus,
  writeHostPageStorage
} from '../storage/HostStore';
import { HostStatus, parseHostStatus } from '../pairing/HostStatus';
import { PageCrashInput, recordPageCrash } from '../diagnostics/CrashReporting';
import { matchesRoutePattern } from './BridgeRouting';
import {
  FOREGROUND_APP_RESUME,
  FOREGROUND_FOCUS,
  RpcClient,
  RpcConnectOptions,
  RpcResponse,
  STATE_AUTH_FAILED,
  STATE_CONNECTED,
  STATE_CONNECTING,
  STATE_DISCONNECTED,
  STATE_HANDSHAKING,
  STATE_RECONNECTING
} from '../transport/RpcClient';
import {
  BUNDLE_CHUNK_BYTES,
  BundleFetchProgress,
  BundleGeneration,
  BundleManifest,
  BundleManifestReply,
  BundleStore
} from './BundleStore';
import { BundleFetcher, readBundleManifest } from './BundleFetch';
import {
  BridgeAppFrame,
  BridgeConnectorLink,
  BridgeHostOptions,
  BridgeSessionBack
} from './BridgeHostContract';
import {
  BridgeHost,
  createBridgeHost
} from './BridgeHost';
import {
  BridgeInitHost,
  BridgeSafeAreaInsets,
  BridgeClientRead,
  pairedPeerFingerprint,
  readBridgeClientMessage
} from './BridgeTypes';
import {
  BridgePageRouteGrantInput,
  BRIDGE_APP_INACTIVE_FRAME,
  BRIDGE_APP_RESUMED_FRAME
} from './BridgeHostSupport';
import {
  PageStorageHeld,
  RouteInfo,
  cloneRoute,
  isHostRouteOf,
  isHostWorkspaceStorageKey,
  isPageStorageKeyForRoute,
  pageStorageEntriesForInit,
  pageStorageKeysForRoute
} from './BridgeRouting';
import {
  ShellWebCallbacks,
  ShellWebViewHandle
} from './ShellWebView';
import {
  WebShellDocumentServer
} from './WebShellServer';
import {
  HarmonyNativeVerbs
} from './NativeVerbs';
import {
  ShellActivatedEvent,
  ShellCachedGeneration,
  ShellEffect,
  ShellEvent,
  ShellFailureCause,
  ShellGates,
  ShellSession,
  ShellState,
  ShellStep,
  cloneSession,
  compatOfManifest,
  createMobileWebShellSession,
  documentMayTalk,
  manifestFactsOf,
  reduceActivated,
  reduceCacheRead,
  reduceDocumentLoadDeadline,
  reduceDocumentLoaded,
  reduceDocumentStarted,
  reduceDownloadDeferred,
  reduceDownloadFailed,
  reduceDownloadStaged,
  reduceFetchProgress,
  reduceGatesChanged,
  reduceLayoutChanged,
  reduceManifestRead,
  reducePageBackClaim,
  reducePagePainted,
  reducePageReady,
  reducePageReadyDeadline,
  reduceRemounted,
  reduceResumeEvent,
  reduceRetryPressed,
  reduceRouteUnsupported,
  reduceShellFailure
} from './WebShellModel';
import {
  BRIDGE_OPEN_INTENT_ROUTE_PARAM,
  BRIDGE_OPEN_ROUTE_PARAM,
  OpenTargetResult,
  RouteParamClearAction,
  ShellOpenTarget,
  ShellScreen,
  cancelledShellNavigationTarget,
  eraseSessionRequestParam,
  isStandaloneSessionHref,
  keepPairConfirmServerName,
  maskUserText,
  nativeSessionReturn,
  nativeStackReturn,
  pageFaultSummary,
  peerBoundPageRoute,
  routeFromHref,
  shellStatusHeadline,
  updateFailureCauseOf
} from './WebShellSupport';

const UPDATE_NOTICE_MESSAGE: string = 'Couldn\'t download the latest app from this host. Showing the last version that worked.';
const PAGE_READY_DEADLINE_MS: number = 10_000;
const DOCUMENT_LOAD_DEADLINE_MS: number = 20_000;
const WARNING_ATTEMPTS: number = 3;
const MAX_BUNDLE_WINDOW_BYTES: number = 48 * 1024;

function noConnectionCause(): ShellFailureCause {
  const cause = new ShellFailureCause();
  cause.reason = 'no-connection';
  cause.hostCode = null;
  return cause;
}

function cacheWriteFailedCause(): ShellFailureCause {
  const cause = new ShellFailureCause();
  cause.reason = 'cache-write-failed';
  cause.hostCode = null;
  return cause;
}

function unrecognisedCause(): ShellFailureCause {
  const cause = new ShellFailureCause();
  cause.reason = 'unrecognised-error';
  cause.hostCode = null;
  return cause;
}

function makeEvent(type: string, flow: number = -1): ShellEvent {
  const ev = new ShellEvent();
  ev.type = type;
  ev.flow = flow;
  return ev;
}

function sameStringMaps(left: Map<string, string> | null, right: Map<string, string> | null): boolean {
  if (left === null || right === null) {
    return left === right;
  }
  if (left.size !== right.size) {
    return false;
  }
  let same = true;
  left.forEach((value: string, key: string): void => {
    const other = right.get(key);
    if (other === undefined || other !== value) {
      same = false;
    }
  });
  return same;
}

function sameStringArrays(left: string[] | null, right: string[] | null): boolean {
  if (left === null || right === null) {
    return left === right;
  }
  if (left.length !== right.length) {
    return false;
  }
  for (let i = 0; i < left.length; i++) {
    if (left[i] !== right[i]) {
      return false;
    }
  }
  return true;
}

function sameRouteInfo(left: RouteInfo, right: RouteInfo): boolean {
  return left.pathname === right.pathname && sameStringMaps(left.params, right.params) &&
    sameStringArrays(left.trail, right.trail);
}

function sameIdentities(left: string[] | null, right: string[] | null): boolean {
  return sameStringArrays(left, right);
}

function copyStringMap(params: Map<string, string> | null): Map<string, string> | null {
  if (params === null) {
    return null;
  }
  const out = new Map<string, string>();
  params.forEach((value: string, key: string): void => {
    out.set(key, value);
  });
  return out;
}

function mintSessionId(): string {
  return base64UrlEncode(randomBytes(24));
}

function buildBridgeInitHost(host: HostProfile): BridgeInitHost {
  const out = new BridgeInitHost();
  out.pairedPeerFingerprint = pairedPeerFingerprint(host.publicKeyB64);
  out.id = host.id;
  out.name = host.name;
  out.personalName = host.personalName;
  out.lastKnownMachineName = host.lastKnownMachineName;
  out.lastKnownHostPlatform = host.lastKnownHostPlatform;
  out.endpoint = host.endpoint;
  out.lastConnected = host.lastConnected;
  return out;
}

function copySafeArea(insets: BridgeSafeAreaInsets): BridgeSafeAreaInsets {
  const out = new BridgeSafeAreaInsets();
  out.top = insets.top;
  out.left = insets.left;
  out.right = insets.right;
  out.bottom = insets.bottom;
  return out;
}

function bridgePageRouteGrantsOf(session: ShellSession): BridgePageRouteGrantInput[] {
  const out: BridgePageRouteGrantInput[] = [];
  for (const entry of session.pageRouteGrants) {
    const input = new BridgePageRouteGrantInput();
    input.pathname = entry.pathname;
    input.grants = entry.grants.slice();
    out.push(input);
  }
  return out;
}

export class ShellDownloadTask {
  fetcher: BundleFetcher | null = null;
  cancelled: boolean = false;
}

class ManifestCurrentEntry {
  flow: number = 0;
  opened: BundleManifestReply = new BundleManifestReply();

  constructor(flow: number, opened: BundleManifestReply) {
    this.flow = flow;
    this.opened = opened;
  }
}

class EstablishedBackEntry {
  sessionId: string = '';
  back: BridgeSessionBack = new BridgeSessionBack();

  constructor(sessionId: string, back: BridgeSessionBack) {
    this.sessionId = sessionId;
    this.back = back;
  }
}

class PendingReadyEntry {
  sessionId: string = '';
  json: string = '';

  constructor(sessionId: string, json: string) {
    this.sessionId = sessionId;
    this.json = json;
  }
}

class PendingParamClear {
  param: string = '';
  value: string = '';

  constructor(param: string, value: string) {
    this.param = param;
    this.value = value;
  }
}

export class ShellUpdateEpisode {
  notice: string = '';
  dismissed: boolean = false;
  token: number = 0;
}

export class ShellBanner {
  message: string = '';
  tone: string = 'failure';
}

export class ShellBinding {
  id: number = 0;
  sessionId: string = '';
  buildId: string = '';
  token: string = '';
  proxyName: string = 'orcaNativeBridge';
  originHost: string = '';
  server: WebShellDocumentServer = new WebShellDocumentServer();
  callbacks: ShellWebCallbacks = new ShellWebCallbacks();
  handle: ShellWebViewHandle = new ShellWebViewHandle();
  viewAlive: boolean = true;
  disposed: boolean = false;
}

export class ForegroundDeadline {
  private delayMs: number = 0;
  private handle: number = -1;
  private armed: boolean = false;
  private foreground: boolean = true;
  private paused: boolean = false;
  private expire: (() => void) | null = null;

  arm(delayMs: number, expire: () => void): void {
    this.cancelInternal();
    this.delayMs = delayMs;
    this.expire = expire;
    this.armed = true;
    if (this.foreground && !this.paused) {
      this.startTimer();
    }
  }

  cancel(): void {
    this.cancelInternal();
  }

  private cancelInternal(): void {
    if (this.handle !== -1) {
      clearTimeout(this.handle);
      this.handle = -1;
    }
    this.armed = false;
    this.expire = null;
  }

  private startTimer(): void {
    if (!this.armed || this.expire === null || this.handle !== -1) {
      return;
    }
    this.handle = setTimeout((): void => {
      this.handle = -1;
      if (!this.armed || this.expire === null) {
        return;
      }
      const fn = this.expire;
      this.expire = null;
      this.armed = false;
      fn();
    }, this.delayMs);
  }

  setForeground(value: boolean): void {
    if (value === false) {
      this.foreground = false;
      if (!this.paused) {
        this.paused = true;
        if (this.handle !== -1) {
          clearTimeout(this.handle);
          this.handle = -1;
        }
      }
      return;
    }
    if (!this.foreground) {
      this.foreground = true;
      this.paused = false;
      this.startTimer();
    }
  }
}

export class HostShellRuntime {
  readonly hostId: string;
  readonly context: common.UIAbilityContext | null;
  readonly filesDir: string;
  readonly store: BundleStore;
  readonly verbs: HarmonyNativeVerbs;
  readonly sessions: Set<WebShellSession> = new Set<WebShellSession>();
  readonly mirror: Map<string, string | null> = new Map<string, string | null>();
  host: HostProfile | null = null;
  hostVersion: number = 0;
  unreadable: boolean = false;
  client: RpcClient | null = null;
  connState: string = STATE_DISCONNECTED;
  disposed: boolean = false;
  onChanged: (() => void) | null = null;

  private clientEndpoint: string = '';
  private clientToken: string = '';
  private clientPublicKey: string = '';
  private lastConnState: string = '';
  private loadedGates: boolean = false;
  private hostCapabilities: string[] = [];
  private statusReadable: boolean = false;
  private protocolVersion: number | null = null;
  private minCompatibleMobileVersion: number | null = null;
  private statusRawJ: J | null = null;
  private provenStatusJ: J | null = null;
  private statusComplete: boolean = false;
  private unverified: boolean = true;
  private everConnected: boolean = false;
  private probeTimer: number = -1;
  private probeToken: number = 0;
  private failureRetries: number = 0;
  private settledClosed: boolean = false;
  private resumeRound: number = 0;

  constructor(hostId: string, context: common.UIAbilityContext | null, filesDir: string) {
    this.hostId = hostId;
    this.context = context;
    this.filesDir = filesDir;
    this.store = new BundleStore(filesDir);
    this.verbs = new HarmonyNativeVerbs(context,
      (key: string): string | null => this.readFallbackStorageKey(key),
      (): string[] => this.readInstallations());
    this.loadHostSnapshotFromStore();
    this.refreshAllMirror();
    this.rebuildClientForHost();
  }

  setOnChanged(callback: (() => void) | null): void {
    this.onChanged = callback;
  }

  private loadHostSnapshotFromStore(): void {
    if (!isHostStorageReady()) {
      this.unreadable = true;
      this.host = null;
      return;
    }
    try {
      this.host = getHost(this.hostId);
      this.unreadable = false;
    } catch (e) {
      this.host = null;
      this.unreadable = true;
    }
  }

  private readFallbackStorageKey(key: string): string | null {
    if (this.mirror.has(key)) {
      const held = this.mirror.get(key);
      return held === undefined ? null : held;
    }
    try {
      const store = readHostPageStorage(this.hostId);
      const value = store.get(key);
      return value === undefined ? null : value;
    } catch (e) {
      return null;
    }
  }

  private readInstallations(): string[] {
    const out: string[] = [];
    const host = this.host;
    if (host !== null && host.lastKnownInstallationId !== null &&
      host.lastKnownInstallationId.length > 0) {
      out.push(host.lastKnownInstallationId);
    }
    return out;
  }

  private refreshAllMirror(): void {
    try {
      const stored = readHostPageStorage(this.hostId);
      stored.forEach((value: string, key: string): void => {
        this.mirror.set(key, value);
      });
    } catch (e) {
    }
  }

  hydrateRouteStorage(routePathname: string): void {
    let stored: Map<string, string>;
    try {
      stored = readHostPageStorage(this.hostId);
    } catch (e) {
      return;
    }
    const keys = pageStorageKeysForRoute(this.hostId, routePathname);
    for (const key of keys) {
      const value = stored.get(key);
      if (value === undefined) {
        this.mirror.set(key, null);
      } else {
        this.mirror.set(key, value);
      }
    }
  }

  readStorageForRoute(routePathname: string): PageStorageHeld {
    const raw = new PageStorageHeld();
    const keys = pageStorageKeysForRoute(this.hostId, routePathname);
    for (const key of keys) {
      if (this.mirror.has(key)) {
        const value = this.mirror.get(key);
        if (value !== undefined && value !== null) {
          raw.storage.set(key, value);
        }
      }
    }
    const trimmed = pageStorageEntriesForInit(raw);
    const out = new PageStorageHeld();
    out.storage = trimmed.entries;
    out.storageOversize = trimmed.oversize;
    return out;
  }

  writeStorageValue(routePathname: string, ownsHostArea: boolean, key: string, value: string | null): void {
    if (!isPageStorageKeyForRoute(key, this.hostId, routePathname, ownsHostArea)) {
      return;
    }
    if (value !== null && value.length > 16 * 1024) {
      return;
    }
    if (value !== null) {
      const held = this.readStorageForRoute(routePathname);
      if (held.storageOversize.includes(key)) {
        return;
      }
    }
    this.mirror.set(key, value);
    const entries = new Map<string, string>();
    this.mirror.forEach((heldValue: string | null, entryKey: string): void => {
      if (heldValue !== null) {
        entries.set(entryKey, heldValue);
      }
    });
    writeHostPageStorage(this.hostId, entries);
  }

  readWorkspaceKeyEntry(session: WebShellSession, key: string): string | null {
    if (!session.ownsHostArea() || !isHostWorkspaceStorageKey(key, this.hostId)) {
      throw new Error('this page may not read that key');
    }
    if (this.mirror.has(key)) {
      const held = this.mirror.get(key);
      return held === undefined ? null : held;
    }
    try {
      const stored = readHostPageStorage(this.hostId);
      const value = stored.get(key);
      return value === undefined ? null : value;
    } catch (e) {
      return null;
    }
  }

  async serveNativeVerb(session: WebShellSession, verb: string, params: J): Promise<J> {
    if (verb === 'native.storage.read') {
      const key = params.str('key');
      if (key === null) {
        throw new Error('native.storage.read requires a key');
      }
      const value = this.readWorkspaceKeyEntry(session, key);
      const map = new Map<string, J>();
      map.set('value', value === null ? J.vNull() : J.vStr(value));
      return J.vObj(map);
    }
    return this.verbs.serve(verb, params);
  }

  openExternalUrl(url: string): void {
    const map = new Map<string, J>();
    map.set('url', J.vStr(url));
    this.verbs.serve('native.link.open', J.vObj(map)).catch((): void => {
    });
  }

  clientIdentity(): string | null {
    const host = this.host;
    if (this.client === null || host === null) {
      return null;
    }
    const token = host.deviceToken;
    return token.startsWith('migrated:') ? token.substring(9) : token;
  }

  nextResumeRound(): number {
    this.resumeRound++;
    return this.resumeRound;
  }

  notifyClientForeground(reason: string): void {
    const client = this.client;
    if (client === null) {
      return;
    }
    try {
      client.notifyForeground(reason);
    } catch (e) {
    }
  }

  registerSession(session: WebShellSession): void {
    this.sessions.add(session);
  }

  unregisterSession(session: WebShellSession): void {
    this.sessions.delete(session);
  }

  private notifyGatesChanged(): void {
    const list: WebShellSession[] = [];
    this.sessions.forEach((session: WebShellSession): void => {
      list.push(session);
    });
    for (const session of list) {
      session.onRuntimeGatesChanged();
    }
    const callback = this.onChanged;
    if (callback !== null) {
      callback();
    }
  }

  private notifyHostChanged(): void {
    const list: WebShellSession[] = [];
    this.sessions.forEach((session: WebShellSession): void => {
      list.push(session);
    });
    for (const session of list) {
      session.onRuntimeHostChanged();
    }
    const callback = this.onChanged;
    if (callback !== null) {
      callback();
    }
  }

  liveGates(): ShellGates {
    const gates = new ShellGates();
    const state = this.connState;
    const client = this.client;
    if (state === STATE_CONNECTED) {
      gates.reachability = client === null ? 'connecting' : 'connected';
    } else if (state === STATE_CONNECTING || state === STATE_HANDSHAKING) {
      gates.reachability = 'connecting';
    } else {
      gates.reachability = 'unreachable';
    }
    gates.retrying = client !== null && state === STATE_RECONNECTING &&
      client.getReconnectAttempt() < WARNING_ATTEMPTS;
    if (!this.loadedGates) {
      gates.hostCapabilities = [];
      gates.statusReadable = false;
      gates.protocolVersion = null;
      gates.minCompatibleMobileVersion = null;
      gates.statusPending = state === STATE_CONNECTED && client !== null;
      return gates;
    }
    gates.hostCapabilities = this.hostCapabilities.slice();
    gates.statusReadable = this.statusReadable;
    gates.protocolVersion = this.protocolVersion;
    gates.minCompatibleMobileVersion = this.minCompatibleMobileVersion;
    gates.statusPending = state === STATE_CONNECTED && client !== null && this.unverified;
    return gates;
  }

  provenHostStatusJ(): J | null {
    if (this.client === null || this.connState !== STATE_CONNECTED || this.unverified ||
      !this.loadedGates || !this.statusReadable || this.provenStatusJ === null) {
      return null;
    }
    return this.provenStatusJ;
  }

  provenHostStatusComplete(): boolean {
    return this.provenHostStatusJ() !== null && this.statusComplete;
  }

  private stopProbe(): void {
    this.probeToken++;
    if (this.probeTimer !== -1) {
      clearTimeout(this.probeTimer);
      this.probeTimer = -1;
    }
  }

  private closeClient(): void {
    this.stopProbe();
    const old = this.client;
    this.client = null;
    this.lastConnState = '';
    if (old !== null) {
      try {
        old.close();
      } catch (e) {
      }
    }
    this.connState = STATE_DISCONNECTED;
    this.unverified = true;
    this.statusComplete = false;
    this.statusRawJ = null;
    this.provenStatusJ = null;
    this.clientEndpoint = '';
    this.clientToken = '';
    this.clientPublicKey = '';
  }

  private rebuildClientForHost(): void {
    const host = this.host;
    if (host === null || host.endpoint.length === 0 || host.deviceToken.length === 0 ||
      host.publicKeyB64.length === 0) {
      this.closeClient();
      return;
    }
    if (this.client !== null && this.clientEndpoint === host.endpoint &&
      this.clientToken === host.deviceToken && this.clientPublicKey === host.publicKeyB64) {
      return;
    }
    this.closeClient();
    let created: RpcClient | null = null;
    let assigned = false;
    const options = new RpcConnectOptions();
    options.latchStore = persistentLatchStore();
    options.previouslyConnected = host.lastConnected > 0;
    options.onStateChange = (state: string): void => {
      if (!assigned) {
        return;
      }
      const current = created;
      if (current !== null) {
        this.handleStateChange(current, state);
      }
    };
    const client = new RpcClient(host.endpoint, host.deviceToken, host.publicKeyB64, options);
    created = client;
    this.client = client;
    this.clientEndpoint = host.endpoint;
    this.clientToken = host.deviceToken;
    this.clientPublicKey = host.publicKeyB64;
    assigned = true;
    this.handleStateChange(client, client.getState());
  }

  private handleStateChange(client: RpcClient, state: string): void {
    if (this.disposed || this.client !== client) {
      return;
    }
    if (state === this.lastConnState) {
      return;
    }
    this.lastConnState = state;
    this.connState = state;
    if (state === STATE_CONNECTED) {
      this.everConnected = true;
      try {
        markHostLastConnected(this.hostId);
      } catch (e) {
      }
      this.failureRetries = 0;
      this.settledClosed = false;
      this.startStatusProbe(client);
      this.notifyGatesChanged();
      return;
    }
    this.stopProbe();
    this.unverified = true;
    this.statusComplete = false;
    this.statusRawJ = null;
    this.provenStatusJ = null;
    this.notifyGatesChanged();
  }

  private startStatusProbe(client: RpcClient): void {
    this.probeToken++;
    const token = this.probeToken;
    if (this.probeTimer !== -1) {
      clearTimeout(this.probeTimer);
      this.probeTimer = -1;
    }
    this.failureRetries = 0;
    this.settledClosed = false;
    this.probeAttempt(client, token);
  }

  private probeAttempt(client: RpcClient, token: number): void {
    this.probeTimer = -1;
    if (this.disposed || token !== this.probeToken || this.client !== client ||
      this.connState !== STATE_CONNECTED) {
      return;
    }
    let promise: Promise<RpcResponse>;
    try {
      promise = client.sendRequest('status.get', null);
    } catch (e) {
      this.probeRejected(client, token, e);
      return;
    }
    promise.then((response: RpcResponse): void => {
      if (this.disposed || token !== this.probeToken || this.client !== client ||
        this.connState !== STATE_CONNECTED) {
        return;
      }
      if (!response.ok) {
        this.settleClosedGatesOnce();
        this.scheduleProbeRetry(client, token, false);
        return;
      }
      const status = parseHostStatus(response.result);
      if (status === null) {
        this.settleClosedGatesOnce();
        return;
      }
      this.loadedGates = true;
      this.hostCapabilities = status.capabilities === null ? [] : status.capabilities.slice();
      this.protocolVersion = status.protocolVersion;
      this.minCompatibleMobileVersion = status.minCompatibleMobileVersion;
      this.statusReadable = true;
      this.statusRawJ = response.result;
      this.provenStatusJ = this.buildProvenStatusJ(status, response.result);
      this.statusComplete = true;
      this.unverified = false;
      this.failureRetries = 0;
      this.settledClosed = false;
      try {
        recordHostDescriptorFromStatus(this.hostId, status);
      } catch (e) {
      }
      this.notifyGatesChanged();
    }, (error: Object): void => {
      this.probeRejected(client, token, error);
    });
  }

  private buildProvenStatusJ(status: HostStatus, raw: J): J {
    const map = new Map<string, J>();
    if (status.protocolVersion !== null) {
      map.set('protocolVersion', J.vNum(status.protocolVersion));
    }
    if (status.minCompatibleMobileVersion !== null) {
      map.set('minCompatibleMobileVersion', J.vNum(status.minCompatibleMobileVersion));
    }
    const capabilities: J[] = [];
    if (status.capabilities !== null) {
      for (const capability of status.capabilities) {
        capabilities.push(J.vStr(capability));
      }
    }
    map.set('capabilities', J.vArr(capabilities));
    if (status.floatingWorkspaceEnabled !== null) {
      map.set('floatingWorkspaceEnabled', J.vBool(status.floatingWorkspaceEnabled));
    }
    if (status.appVersion !== null) {
      map.set('appVersion', J.vStr(status.appVersion));
    }
    if (status.hostPlatform !== null) {
      map.set('hostPlatform', J.vStr(status.hostPlatform));
    }
    if (status.hostDescriptor !== null && status.hostDescriptor.installationId !== null) {
      const descriptor = new Map<string, J>();
      descriptor.set('installationId', J.vStr(status.hostDescriptor.installationId));
      map.set('hostDescriptor', J.vObj(descriptor));
    }
    if (status.remoteUpdateSupport !== null) {
      const update = raw.get('remoteUpdateSupport');
      if (update !== null) {
        map.set('remoteUpdateSupport', update.clone());
      }
    }
    if (status.agentSessionsHidden === true) {
      map.set('agentSessionsHidden', J.vBool(true));
    }
    return J.vObj(map);
  }

  private probeRejected(client: RpcClient, token: number, error: Object): void {
    if (this.disposed || token !== this.probeToken || this.client !== client ||
      this.connState !== STATE_CONNECTED) {
      return;
    }
    const cutover = error instanceof Error &&
      (error as Error).message === 'RPC interrupted by connection migration';
    this.settleClosedGatesOnce();
    this.scheduleProbeRetry(client, token, cutover);
  }

  private settleClosedGatesOnce(): void {
    if (this.settledClosed) {
      return;
    }
    this.settledClosed = true;
    this.loadedGates = true;
    this.hostCapabilities = [];
    this.statusReadable = false;
    this.protocolVersion = null;
    this.minCompatibleMobileVersion = null;
    this.statusRawJ = null;
    this.provenStatusJ = null;
    this.statusComplete = false;
    this.unverified = false;
    this.notifyGatesChanged();
  }

  private scheduleProbeRetry(client: RpcClient, token: number, cutover: boolean): void {
    if (this.disposed || token !== this.probeToken || this.client !== client ||
      this.connState !== STATE_CONNECTED) {
      return;
    }
    const delay = cutover ? 250 : Math.min(1000 * Math.pow(2, this.failureRetries), 15_000);
    if (!cutover) {
      this.failureRetries++;
    }
    this.probeTimer = setTimeout((): void => {
      this.probeTimer = -1;
      this.probeAttempt(client, token);
    }, delay);
  }

  reloadHostSnapshot(): void {
    if (this.disposed) {
      return;
    }
    this.loadHostSnapshotFromStore();
    this.hostVersion++;
    this.refreshAllMirror();
    this.rebuildClientForHost();
    this.notifyHostChanged();
  }

  dispose(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.stopProbe();
    const old = this.client;
    this.client = null;
    if (old !== null) {
      try {
        old.close();
      } catch (e) {
      }
    }
    this.sessions.clear();
  }
}

export class WebShellSession {
  readonly runtime: HostShellRuntime;
  readonly controller: HostShellController;
  readonly key: string;
  route: RouteInfo = new RouteInfo();
  readonly appNamesRoute: boolean;
  wide: boolean = false;
  private focused: boolean;
  private epoch: number = 0;
  private startedAt: number = 0;
  private started: boolean = false;
  private disposed: boolean = false;

  private session: ShellSession;
  private readonly openTarget: ShellOpenTarget = new ShellOpenTarget();
  private pageRoute: RouteInfo = new RouteInfo();
  private binding: ShellBinding | null = null;
  private bridge: BridgeHost | null = null;
  private bridgeClient: RpcClient | null = null;
  private bridgeSessionId: string = '';
  private bridgeBuildId: string = '';
  private bridgeHostVersion: number = -1;
  private establishedBack: EstablishedBackEntry | null = null;
  private buildingBridge: boolean = false;
  private pendingRouteParamClears: PendingParamClear[] = [];
  private pendingRouteRefusals: string[] = [];
  private publishingRoute: boolean = false;
  private pendingPublishedRoute: RouteInfo | null = null;
  private syncingRoute: boolean = false;
  private routeSyncAgain: boolean = false;
  private downloads: Set<ShellDownloadTask> = new Set<ShellDownloadTask>();
  private readonly deadline: ForegroundDeadline = new ForegroundDeadline();
  private manifestCurrent: ManifestCurrentEntry | null = null;
  private manifestReads: number = 0;
  private updateEpisode: ShellUpdateEpisode | null = null;
  private episodeSeq: number = 0;
  private readonly updateScope: string;
  private committedBannerIdentity: string[] | null = null;
  private pendingReady: PendingReadyEntry | null = null;
  private generationFailureReportedFlow: number = -1;
  private bindingSeq: number = 0;
  private dispatching: boolean = false;
  private eventQueue: ShellEvent[] = [];
  private heldPageLocationHref: string | null = null;

  constructor(runtime: HostShellRuntime, controller: HostShellController, key: string, route: RouteInfo,
    wide: boolean, appNamesRoute: boolean, focused: boolean) {
    this.runtime = runtime;
    this.controller = controller;
    this.key = key;
    this.route = cloneRoute(route);
    this.appNamesRoute = appNamesRoute;
    this.wide = wide;
    this.focused = focused;
    this.updateScope = runtime.hostId;
    this.session = createMobileWebShellSession(route.pathname, wide, appNamesRoute);
    this.pageRoute = cloneRoute(route);
    this.openTarget.reset();
  }

  getState(): ShellState {
    return this.session.state;
  }

  getShellSession(): ShellSession {
    return this.session;
  }

  getBinding(): ShellBinding | null {
    return this.binding;
  }

  getRoute(): RouteInfo {
    return this.route;
  }

  getPageRoute(): RouteInfo {
    return this.pageRoute;
  }

  isFocused(): boolean {
    return this.focused;
  }

  ownsHostArea(): boolean {
    return this.session.ownsHostArea;
  }

  isReady(): boolean {
    return this.session.state.kind === 'ready';
  }

  isPageReady(): boolean {
    return this.session.pageReady;
  }

  isPageBackClaimed(): boolean {
    return this.session.state.kind === 'ready' && this.session.pageBackClaimed;
  }

  pageFrame(): string {
    if (this.session.state.kind !== 'ready') {
      return 'pending';
    }
    return this.session.pagePainted ? 'painted' : 'unpainted';
  }

  headline(): string {
    return shellStatusHeadline(this.session.state.kind);
  }

  downloadFraction(): number {
    const state = this.session.state;
    if (state.kind !== 'fetching') {
      return 0;
    }
    if (state.totalBytes > 0) {
      const value = state.receivedBytes / state.totalBytes;
      return value < 0 ? 0 : (value > 1 ? 1 : value);
    }
    if (state.totalAssets > 0) {
      const value = state.completedAssets / state.totalAssets;
      return value < 0 ? 0 : (value > 1 ? 1 : value);
    }
    return 0;
  }

  start(): void {
    if (this.started || this.disposed) {
      return;
    }
    this.started = true;
    this.startedAt = Date.now();
    this.runtime.registerSession(this);
    this.syncPageRoute();
    const layout = makeEvent('layout-changed', -1);
    layout.wide = this.wide;
    this.dispatchEvent(layout);
    this.dispatchGatesChanged();
    if (this.runtime.unreadable) {
      this.reportShellFailureLocal('host-profile-unreadable', false, '');
    }
  }

  private dispatchGatesChanged(): void {
    const ev = makeEvent('gates-changed', -1);
    ev.gates = this.runtime.liveGates();
    this.dispatchEvent(ev);
  }

  onRuntimeGatesChanged(): void {
    if (this.disposed) {
      return;
    }
    this.dispatchGatesChanged();
    const state = this.session.state;
    if (this.bridge !== null && state.kind === 'ready' && this.bridgeSessionId === state.sessionId) {
      try {
        this.bridge.publishHostStatus();
      } catch (e) {
      }
    }
  }

  onRuntimeHostChanged(): void {
    if (this.disposed) {
      return;
    }
    if (this.runtime.unreadable) {
      this.reportShellFailureLocal('host-profile-unreadable', false, '');
      return;
    }
    this.runtime.hydrateRouteStorage(this.session.routePathname);
    this.syncBindingsAndBridge();
    this.controller.notifyChanged();
  }

  private noopStep(): ShellStep {
    const out = new ShellStep();
    out.session = cloneSession(this.session);
    return out;
  }

  private applyEvent(event: ShellEvent): void {
    const previousFlow = this.session.flow;
    const previousNotice = this.session.updateNotice;
    let step: ShellStep;
    if (event.type === 'layout-changed') {
      step = reduceLayoutChanged(this.session, event.wide);
    } else if (event.type === 'gates-changed') {
      step = event.gates === null ? this.noopStep() : reduceGatesChanged(this.session, event.gates);
    } else if (event.type === 'cache-read') {
      step = reduceCacheRead(this.session, event.generation, event.refreshRequested);
    } else if (event.type === 'manifest-read') {
      step = event.manifest === null ? this.noopStep() : reduceManifestRead(this.session, event.manifest);
    } else if (event.type === 'fetch-progress') {
      step = reduceFetchProgress(this.session, event.completedAssets, event.totalAssets,
        event.receivedBytes, event.totalBytes);
    } else if (event.type === 'download-staged') {
      step = reduceDownloadStaged(this.session);
    } else if (event.type === 'download-deferred') {
      step = reduceDownloadDeferred(this.session);
    } else if (event.type === 'activated') {
      step = event.activated === null ? this.noopStep() : reduceActivated(this.session, event.activated);
    } else if (event.type === 'download-failed') {
      step = event.cause === null ? this.noopStep() : reduceDownloadFailed(this.session, event.cause);
    } else if (event.type === 'shell-failed') {
      step = reduceShellFailure(this.session, event.reason, event.reclaimed, event.detail, event.detailKind);
    } else if (event.type === 'remounted') {
      step = reduceRemounted(this.session, event.sessionId);
    } else if (event.type === 'document-started') {
      step = reduceDocumentStarted(this.session);
    } else if (event.type === 'document-loaded') {
      step = reduceDocumentLoaded(this.session);
    } else if (event.type === 'page-ready-deadline') {
      step = reducePageReadyDeadline(this.session);
    } else if (event.type === 'document-load-deadline') {
      step = reduceDocumentLoadDeadline(this.session);
    } else if (event.type === 'page-ready') {
      step = reducePageReady(this.session);
    } else if (event.type === 'page-painted') {
      step = reducePagePainted(this.session);
    } else if (event.type === 'page-back-claim') {
      step = reducePageBackClaim(this.session, event.claimed);
    } else if (event.type === 'app-resumed' || event.type === 'update-swap' ||
      event.type === 'verdicted') {
      step = reduceResumeEvent(this.session, event.type);
    } else if (event.type === 'retry-pressed') {
      step = reduceRetryPressed(this.session);
    } else if (event.type === 'route-unsupported') {
      step = reduceRouteUnsupported(this.session);
    } else {
      step = this.noopStep();
    }
    this.session = step.session;
    if (step.session.flow !== previousFlow) {
      this.cancelPending();
    }
    this.followUpdateNotice(step.session.updateNotice, previousNotice);
    this.syncPageRoute();
    this.syncBindingsAndBridge();
    this.commitBannerIdentity();
    for (const effect of step.effects) {
      this.runEffect(this.epoch, step.session.flow, effect);
    }
    this.controller.notifyChanged();
  }

  private dispatchEvent(event: ShellEvent): void {
    if (this.disposed) {
      return;
    }
    if (this.dispatching) {
      this.eventQueue.push(event);
      return;
    }
    this.dispatching = true;
    this.eventQueue.push(event);
    try {
      while (this.eventQueue.length > 0 && !this.disposed) {
        const next = this.eventQueue.shift();
        if (next === undefined) {
          break;
        }
        if (next.flow >= 0 && next.flow !== this.session.flow) {
          continue;
        }
        this.applyEvent(next);
      }
    } finally {
      this.dispatching = false;
    }
  }

  private cancelPending(): void {
    this.deadline.cancel();
    const tasks: ShellDownloadTask[] = [];
    this.downloads.forEach((task: ShellDownloadTask): void => {
      tasks.push(task);
    });
    this.downloads.clear();
    for (const task of tasks) {
      task.cancelled = true;
      if (task.fetcher !== null) {
        try {
          task.fetcher.cancel();
        } catch (e) {
        }
      }
    }
    this.manifestCurrent = null;
  }

  private invalidate(): void {
    this.epoch++;
    this.cancelPending();
  }

  private runEffect(epoch: number, flow: number, effect: ShellEffect): void {
    if (this.disposed || epoch !== this.epoch) {
      return;
    }
    const kind = effect.kind;
    if (kind === 'open-cache') {
      this.runOpenCache(epoch, flow).catch((): void => {
      });
      return;
    }
    if (kind === 'read-manifest') {
      this.runReadManifest(epoch, flow).catch((): void => {
      });
      return;
    }
    if (kind === 'download') {
      this.runDownload(epoch, flow, effect);
      return;
    }
    if (kind === 'stage-update') {
      this.runStageUpdate(flow);
      return;
    }
    if (kind === 'open-generation') {
      const ev = makeEvent('activated', flow);
      const act = new ShellActivatedEvent();
      act.generationDirectory = effect.directory;
      act.sessionId = mintSessionId();
      act.buildId = effect.buildId;
      act.totalBytes = effect.totalBytes;
      act.elapsedMs = Date.now() - this.startedAt;
      ev.activated = act;
      this.dispatchEvent(ev);
      return;
    }
    if (kind === 'remount') {
      if (effect.inForeground) {
        this.deadline.arm(0, (): void => {
          if (this.disposed || epoch !== this.epoch) {
            return;
          }
          const ev = makeEvent('remounted', flow);
          ev.sessionId = mintSessionId();
          this.dispatchEvent(ev);
        });
      } else {
        const ev = makeEvent('remounted', flow);
        ev.sessionId = mintSessionId();
        this.dispatchEvent(ev);
      }
      return;
    }
    if (kind === 'cancel-deadlines') {
      this.deadline.cancel();
      return;
    }
    if (kind === 'await-page-ready') {
      this.deadline.arm(PAGE_READY_DEADLINE_MS, (): void => {
        if (this.disposed || epoch !== this.epoch) {
          return;
        }
        this.dispatchEvent(makeEvent('page-ready-deadline', flow));
      });
      return;
    }
    if (kind === 'await-document-load') {
      this.deadline.arm(DOCUMENT_LOAD_DEADLINE_MS, (): void => {
        if (this.disposed || epoch !== this.epoch) {
          return;
        }
        this.dispatchEvent(makeEvent('document-load-deadline', flow));
      });
      return;
    }
    if (kind === 'delete-cache') {
      try {
        this.runtime.store.deleteHostCache(this.runtime.hostId);
      } catch (e) {
      }
      return;
    }
  }

  private async runOpenCache(epoch: number, flow: number): Promise<void> {
    let generation: ShellCachedGeneration | null = null;
    try {
      const gen = this.runtime.store.loadGeneration(this.runtime.hostId);
      if (gen !== null) {
        const cached = new ShellCachedGeneration();
        cached.directory = gen.directory;
        cached.buildId = gen.buildId;
        cached.totalBytes = gen.manifest.totalBytes;
        cached.routes = gen.manifest.routes;
        cached.compat = compatOfManifest(gen.manifest);
        generation = cached;
      }
    } catch (e) {
      generation = null;
    }
    if (this.disposed || epoch !== this.epoch) {
      return;
    }
    const ev = makeEvent('cache-read', flow);
    ev.generation = generation;
    ev.refreshRequested = false;
    this.dispatchEvent(ev);
  }

  private async runReadManifest(epoch: number, flow: number): Promise<void> {
    this.manifestReads++;
    const seq = this.manifestReads;
    const client = this.runtime.client;
    if (client === null) {
      if (seq === this.manifestReads && epoch === this.epoch && !this.disposed) {
        const ev = makeEvent('download-failed', flow);
        ev.cause = noConnectionCause();
        this.dispatchEvent(ev);
      }
      return;
    }
    try {
      const reply = await readBundleManifest(client);
      if (seq !== this.manifestReads || epoch !== this.epoch || this.disposed) {
        return;
      }
      this.manifestCurrent = new ManifestCurrentEntry(flow, reply);
      const ev = makeEvent('manifest-read', flow);
      ev.manifest = manifestFactsOf(reply.manifest);
      this.dispatchEvent(ev);
    } catch (e) {
      if (seq !== this.manifestReads || epoch !== this.epoch || this.disposed) {
        return;
      }
      const ev = makeEvent('download-failed', flow);
      ev.cause = updateFailureCauseOf(e);
      this.dispatchEvent(ev);
    }
  }

  private runDownload(epoch: number, flow: number, effect: ShellEffect): void {
    const opened = this.manifestCurrent !== null && this.manifestCurrent.flow === flow ?
      this.manifestCurrent.opened : null;
    this.manifestCurrent = null;
    const client = this.runtime.client;
    if (client === null) {
      const ev = makeEvent('download-failed', flow);
      ev.cause = noConnectionCause();
      this.dispatchEvent(ev);
      return;
    }
    const manifest = opened !== null ? opened.manifest : effect.manifest;
    if (manifest === null) {
      const ev = makeEvent('download-failed', flow);
      ev.cause = unrecognisedCause();
      this.dispatchEvent(ev);
      return;
    }
    const windowBytes = opened !== null ? opened.chunkBytes : BUNDLE_CHUNK_BYTES;
    this.fetchAndStage(epoch, flow, true, client, manifest,
      windowBytes > 0 ? windowBytes : BUNDLE_CHUNK_BYTES).catch((): void => {
    });
  }

  private runStageUpdate(flow: number): void {
    const opened = this.manifestCurrent !== null && this.manifestCurrent.flow === flow ?
      this.manifestCurrent.opened : null;
    this.manifestCurrent = null;
    if (this.runtime.client === null || opened === null) {
      const ev = makeEvent('download-failed', flow);
      ev.cause = noConnectionCause();
      this.dispatchEvent(ev);
    }
  }

  private async fetchAndStage(epoch: number, flow: number, foreground: boolean,
    client: RpcClient, manifest: BundleManifest, windowBytes: number): Promise<void> {
    const task = new ShellDownloadTask();
    this.downloads.add(task);
    let fetchedWhole = false;
    try {
      const fetcher = new BundleFetcher(client, manifest, windowBytes,
        (progress: BundleFetchProgress): void => {
          if (task.cancelled || !foreground || this.disposed || epoch !== this.epoch ||
            flow !== this.session.flow) {
            return;
          }
          const progressEvent = makeEvent('fetch-progress', flow);
          progressEvent.completedAssets = progress.completedAssets;
          progressEvent.totalAssets = progress.totalAssets;
          progressEvent.receivedBytes = progress.receivedBytes;
          progressEvent.totalBytes = progress.totalBytes;
          this.dispatchEvent(progressEvent);
        });
      task.fetcher = fetcher;
      if (task.cancelled) {
        fetcher.cancel();
        return;
      }
      const fetched = await fetcher.fetch(this.runtime.store, this.runtime.hostId);
      if (task.cancelled || this.disposed || epoch !== this.epoch) {
        return;
      }
      fetchedWhole = true;
      if (foreground) {
        this.dispatchEvent(makeEvent('download-staged', flow));
      }
      let generation: BundleGeneration | null = null;
      if (fetched.assets.size === 0) {
        generation = this.runtime.store.loadGeneration(this.runtime.hostId, manifest.buildId);
      } else {
        generation = this.runtime.store.activate(this.runtime.hostId, manifest, fetched.assets);
      }
      if (task.cancelled || this.disposed || epoch !== this.epoch) {
        return;
      }
      if (generation === null) {
        const failed = makeEvent('download-failed', flow);
        failed.cause = cacheWriteFailedCause();
        this.dispatchEvent(failed);
        return;
      }
      const ev = makeEvent('activated', flow);
      const act = new ShellActivatedEvent();
      act.generationDirectory = generation.directory;
      act.sessionId = mintSessionId();
      act.buildId = generation.buildId;
      act.totalBytes = generation.manifest.totalBytes;
      act.elapsedMs = Date.now() - this.startedAt;
      ev.activated = act;
      this.dispatchEvent(ev);
    } catch (e) {
      if (task.cancelled || this.disposed || epoch !== this.epoch) {
        return;
      }
      const ev = makeEvent('download-failed', flow);
      ev.cause = fetchedWhole ? cacheWriteFailedCause() : updateFailureCauseOf(e);
      this.dispatchEvent(ev);
    } finally {
      this.downloads.delete(task);
    }
  }

  private disposeBridgeAndKeepBack(): void {
    const bridge = this.bridge;
    if (bridge !== null) {
      if (this.bridgeSessionId.length > 0) {
        try {
          this.establishedBack = new EstablishedBackEntry(this.bridgeSessionId,
            bridge.readSessionBack());
        } catch (e) {
        }
      }
      try {
        bridge.dispose();
      } catch (e) {
      }
    }
    this.bridge = null;
    this.bridgeClient = null;
    this.bridgeSessionId = '';
    this.bridgeBuildId = '';
    this.bridgeHostVersion = -1;
    this.buildingBridge = false;
    this.publishingRoute = false;
    this.pendingPublishedRoute = null;
    this.pendingRouteParamClears = [];
    this.pendingRouteRefusals = [];
  }

  private disposeBinding(): void {
    const old = this.binding;
    if (old === null) {
      return;
    }
    this.binding = null;
    old.viewAlive = false;
    old.disposed = true;
    const dispose = old.handle.dispose;
    old.handle = new ShellWebViewHandle();
    old.server.clear();
    if (dispose !== null) {
      try {
        dispose();
      } catch (e) {
      }
    }
  }

  private syncBindingsAndBridge(): void {
    if (this.disposed) {
      return;
    }
    const state = this.session.state;
    if (state.kind !== 'ready') {
      this.disposeBridgeAndKeepBack();
      this.disposeBinding();
      return;
    }
    let readyState = state;
    if (this.binding === null || this.binding.sessionId !== readyState.sessionId ||
      this.binding.buildId !== readyState.buildId || this.binding.disposed) {
      let generation: BundleGeneration | null = null;
      try {
        generation = this.runtime.store.loadGenerationFromDir(readyState.generationDirectory);
        if (generation === null) {
          generation = this.runtime.store.loadGeneration(this.runtime.hostId, readyState.buildId);
        }
      } catch (e) {
        generation = null;
      }
      if (generation === null) {
        this.disposeBridgeAndKeepBack();
        this.disposeBinding();
        if (this.generationFailureReportedFlow !== this.session.flow) {
          this.generationFailureReportedFlow = this.session.flow;
          this.reportShellFailureLocal('generation-unreadable', false, '');
        }
        return;
      }
      this.disposeBridgeAndKeepBack();
      this.disposeBinding();
      const binding = new ShellBinding();
      this.bindingSeq++;
      binding.id = this.bindingSeq;
      binding.sessionId = readyState.sessionId;
      binding.buildId = readyState.buildId;
      binding.token = base64UrlEncode(randomBytes(24));
      binding.server.configure(generation, readyState.sessionId, false);
      const origin = binding.server.originHost;
      binding.originHost = origin === null ? '' : origin;
      if (binding.originHost.length === 0) {
        binding.disposed = true;
        binding.server.clear();
        this.reportShellFailureLocal('isolation-unavailable', false, '');
        return;
      }
      binding.callbacks = this.makeViewCallbacks(binding);
      this.binding = binding;
    }
    readyState = this.session.state;
    if (readyState.kind !== 'ready') {
      return;
    }
    this.ensureBridgeFor(readyState.sessionId, readyState.buildId);
  }

  private makeViewCallbacks(binding: ShellBinding): ShellWebCallbacks {
    const callbacks = new ShellWebCallbacks();
    callbacks.onLoadState = (state: string, reason: string, background: boolean,
      crashed: boolean): void => {
      this.onViewLoadState(binding, state, reason, background, crashed);
    };
    callbacks.onBridgeMessage = (json: string): void => {
      this.onViewBridgeMessage(binding, json);
    };
    callbacks.onExternalNavigation = (url: string): void => {
      this.onViewExternalNavigation(binding, url);
    };
    callbacks.onPageFirstPaint = (): void => {
      this.onViewFirstPaint(binding);
    };
    callbacks.onDisposed = (): void => {
      this.onViewDisposed(binding);
    };
    return callbacks;
  }

  private onViewLoadState(binding: ShellBinding, state: string, reason: string,
    background: boolean, crashed: boolean): void {
    if (this.disposed || this.binding !== binding) {
      return;
    }
    if (state === 'failed') {
      if (reason !== 'generation-unreadable' && reason !== 'isolation-unavailable' &&
        reason !== 'document-load-failed' && reason !== 'render-process-gone') {
        return;
      }
      const reclaimed = reason === 'render-process-gone' && (background || !crashed);
      this.openTarget.pageLost(background);
      this.reportShellFailureView(binding.sessionId, reason, reclaimed, '');
      return;
    }
    if (state === 'ready') {
      this.dispatchViewEvent(binding.sessionId, makeEvent('document-loaded', -1));
      return;
    }
    if (state === 'loading') {
      this.dispatchViewEvent(binding.sessionId, makeEvent('document-started', -1));
    }
  }

  private onViewBridgeMessage(binding: ShellBinding, json: string): void {
    if (this.disposed || this.binding !== binding) {
      return;
    }
    const state = this.session.state;
    if (state.kind !== 'ready' || state.sessionId !== binding.sessionId) {
      return;
    }
    if (this.bridge !== null && this.bridgeSessionId === binding.sessionId) {
      try {
        this.bridge.receive(json);
      } catch (e) {
      }
      return;
    }
    const read: BridgeClientRead = readBridgeClientMessage(json);
    if (!read.ok || read.message === null) {
      return;
    }
    const message = read.message;
    if (message.type === 'notify' && message.name === 'storage') {
      const writeId = message.data.int('writeId');
      if (writeId !== null && this.establishedBack !== null &&
        this.establishedBack.sessionId === binding.sessionId) {
        this.establishedBack.back.storageWriteId = writeId;
      }
      return;
    }
    if (message.type === 'ready') {
      this.pendingReady = new PendingReadyEntry(binding.sessionId, json);
      return;
    }
    if (message.type === 'close') {
      this.pendingReady = null;
    }
  }

  private onViewExternalNavigation(binding: ShellBinding, url: string): void {
    if (this.disposed || this.binding !== binding) {
      return;
    }
    const target = cancelledShellNavigationTarget(url);
    if (target !== null) {
      this.runtime.openExternalUrl(target);
    }
  }

  private onViewFirstPaint(binding: ShellBinding): void {
    if (this.disposed || this.binding !== binding) {
      return;
    }
    this.dispatchViewEvent(binding.sessionId, makeEvent('page-painted', -1));
  }

  private onViewDisposed(binding: ShellBinding): void {
    if (this.binding === binding) {
      binding.viewAlive = false;
    }
  }

  private ensureBridgeFor(sessionId: string, buildId: string): void {
    if (this.disposed) {
      return;
    }
    const state = this.session.state;
    if (state.kind !== 'ready') {
      return;
    }
    const client = this.runtime.client;
    const host = this.runtime.host;
    if (this.binding === null || client === null || host === null) {
      this.disposeBridgeAndKeepBack();
      return;
    }
    if (this.bridge !== null && this.bridgeClient === client &&
      this.bridgeSessionId === sessionId && this.bridgeBuildId === buildId &&
      this.bridgeHostVersion === this.runtime.hostVersion) {
      return;
    }
    this.disposeBridgeAndKeepBack();
    const options = new BridgeHostOptions();
    options.client = client;
    options.post = (json: string): Promise<void> => {
      const current = this.binding;
      if (current === null || current.disposed || !current.viewAlive ||
        current.sessionId !== sessionId || current.handle.postMessage === null) {
        return Promise.reject(new Error('the shell view for this session is not mounted'));
      }
      const post = current.handle.postMessage;
      return post(json);
    };
    options.buildId = buildId;
    options.sessionId = sessionId;
    options.route = cloneRoute(this.pageRoute);
    options.pageRoutes = this.session.pageRoutes.slice();
    options.pageRouteGrants = bridgePageRouteGrantsOf(this.session);
    options.routeGrants = this.session.routeGrants.slice();
    options.ownsHostArea = this.session.ownsHostArea;
    options.readHostStatus = (): J | null => this.readBridgeHostStatus();
    options.readHostStatusComplete = (): boolean => this.readBridgeHostStatusComplete();
    options.sessionEstablished = this.session.pageReady;
    if (this.establishedBack !== null && this.establishedBack.sessionId === sessionId) {
      options.sessionBack = this.establishedBack.back;
    }
    options.host = buildBridgeInitHost(host);
    options.safeAreaInsets = this.controller.copySafeAreaInsets();
    options.keyboardInset = this.controller.getKeyboardInset();
    options.pageGeometry = this.controller.getPageGeometry();
    options.foldDivision = this.controller.getFoldDivision();
    options.terminalKeyRail = this.controller.getTerminalKeyRail();
    options.colorScheme = this.controller.colorScheme;
    options.uiLocale = this.controller.uiLocale;
    options.readClientIdentity = (): string | null => this.runtime.clientIdentity();
    options.readStorage = (): PageStorageHeld =>
      this.runtime.readStorageForRoute(this.session.routePathname);
    options.onStorageWrite = (key: string, value: string | null): void => {
      this.runtime.writeStorageValue(this.session.routePathname, this.session.ownsHostArea,
        key, value);
    };
    options.onNavigate = (href: string, replace: boolean): void => {
      this.handleNavigate(sessionId, href, replace);
    };
    options.serveNativeVerb = (verb: string, params: J): Promise<J> =>
      this.runtime.serveNativeVerb(this, verb, params);
    options.onExternalLink = (url: string): void => {
      this.runtime.openExternalUrl(url);
    };
    options.onHaptic = (_kind: string): void => {
    };
    options.onNavigateBack = (): string => this.controller.navigateBackOutcome();
    options.onPageFault = (error: J, stacks: J): void => {
      this.handlePageFault(sessionId, error, stacks);
    };
    options.onPageReady = (): void => {
      this.handlePageReady(sessionId);
    };
    options.onPagePainted = (): void => {
      this.dispatchViewEvent(sessionId, makeEvent('page-painted', -1));
    };
    options.onPageBackClaim = (claimed: boolean): void => {
      const ev = makeEvent('page-back-claim', -1);
      ev.claimed = claimed;
      this.dispatchViewEvent(sessionId, ev);
    };
    options.onPageLocation = (href: string, trail: string[] | null): void => {
      this.handlePageLocation(sessionId, href, trail);
    };
    options.onPageSwapSafe = (_safe: boolean, _round: number): void => {
    };
    options.onRouteParamClear = (param: string, value: string): void => {
      this.handleRouteParamClear(sessionId, param, value);
    };
    options.onRouteRefused = (issue: string): void => {
      this.handleRouteRefused(sessionId, issue);
    };
    options.onDiagnostic = (_diagnostic: J): void => {
    };
    options.onBinaryFramesDropped = (_total: number): void => {
    };
    options.onChatDismissZone = null;
    options.terminalTimers = null;
    options.onConnectorReturnClaim = (sources: string[], reassert: boolean): void => {
      this.controller.connectorReturnClaimChanged(this, sources, reassert);
    };
    this.pendingRouteParamClears = [];
    this.pendingRouteRefusals = [];
    this.buildingBridge = true;
    let created: BridgeHost | null = null;
    try {
      created = createBridgeHost(options);
    } catch (e) {
      this.buildingBridge = false;
      this.pendingRouteParamClears = [];
      this.pendingRouteRefusals = [];
      this.reportShellFailureLocal('isolation-unavailable', false, '');
      return;
    }
    this.buildingBridge = false;
    if (created === null) {
      return;
    }
    this.bridge = created;
    this.bridgeClient = client;
    this.bridgeSessionId = sessionId;
    this.bridgeBuildId = buildId;
    this.bridgeHostVersion = this.runtime.hostVersion;
    this.flushPendingBridgeWork(sessionId);
    if (this.pendingReady !== null && this.pendingReady.sessionId === sessionId) {
      const json = this.pendingReady.json;
      this.pendingReady = null;
      try {
        created.receive(json);
      } catch (e) {
      }
    }
    try {
      created.publishHostStatus();
    } catch (e) {
    }
  }

  private flushPendingBridgeWork(sessionId: string): void {
    let guard = 0;
    while ((this.pendingRouteParamClears.length > 0 || this.pendingRouteRefusals.length > 0) &&
      guard++ < 16 && !this.disposed) {
      const clear = this.pendingRouteParamClears.shift();
      if (clear !== undefined) {
        this.handleRouteParamClearNow(sessionId, clear.param, clear.value);
        continue;
      }
      const refusal = this.pendingRouteRefusals.shift();
      if (refusal !== undefined) {
        this.handleRouteRefusedNow(sessionId, refusal);
      }
    }
  }

  private readBridgeHostStatus(): J | null {
    const state = this.session.state;
    if (state.kind !== 'ready' || state.compat === null) {
      return null;
    }
    if (!documentMayTalk(state.compat, this.runtime.liveGates())) {
      return null;
    }
    return this.runtime.provenHostStatusJ();
  }

  private readBridgeHostStatusComplete(): boolean {
    return this.readBridgeHostStatus() !== null && this.runtime.provenHostStatusComplete();
  }

  private reportShellFailureLocal(reason: string, reclaimed: boolean, detail: string): void {
    const ev = makeEvent('shell-failed', -1);
    ev.reason = reason;
    ev.reclaimed = reclaimed;
    ev.detail = detail;
    ev.detailKind = '';
    this.dispatchEvent(ev);
  }

  private reportShellFailureView(sessionId: string, reason: string, reclaimed: boolean,
    detail: string): void {
    const ev = makeEvent('shell-failed', -1);
    ev.reason = reason;
    ev.reclaimed = reclaimed;
    ev.detail = detail;
    ev.detailKind = '';
    this.dispatchViewEvent(sessionId, ev);
  }

  private dispatchViewEvent(sessionId: string, event: ShellEvent): void {
    if (this.disposed) {
      return;
    }
    const state = this.session.state;
    if (state.kind !== 'ready' || state.sessionId !== sessionId) {
      return;
    }
    this.dispatchEvent(event);
  }

  private handlePageFault(sessionId: string, error: J, stacks: J): void {
    if (this.disposed) {
      return;
    }
    const category = error.str('category') ?? 'Error';
    const message = error.str('message') ?? '';
    const input = new PageCrashInput();
    input.category = category;
    input.message = message;
    if (stacks.isObj()) {
      input.stack = stacks.str('stack') ?? '';
      input.componentStack = stacks.str('componentStack') ?? '';
    }
    let route = 'unlisted';
    for (const pattern of this.session.pageRoutes) {
      if (matchesRoutePattern(this.session.routePathname, pattern)) {
        route = pattern;
        break;
      }
    }
    input.route = route;
    const state = this.session.state;
    if (state.kind === 'ready') {
      input.pageBuildId = state.buildId;
      input.desktopVersion = state.compat !== null && state.compat.desktopVersion !== null
        ? state.compat.desktopVersion : '';
    }
    recordPageCrash(input);
    this.openTarget.pageLost(false);
    const detail = pageFaultSummary(message, category);
    this.reportShellFailureView(sessionId, 'page-fault', false, detail);
  }

  private handlePageReady(sessionId: string): void {
    this.dispatchViewEvent(sessionId, makeEvent('page-ready', -1));
    this.runtime.hydrateRouteStorage(this.session.routePathname);
  }

  private handlePageLocation(sessionId: string, href: string, trail: string[] | null): void {
    if (this.disposed) {
      return;
    }
    const state = this.session.state;
    if (state.kind !== 'ready' || state.sessionId !== sessionId) {
      return;
    }
    const place = this.openTarget.recordLocation(sessionId, href, trail);
    this.heldPageLocationHref = this.session.ownsHostArea ? place : null;
  }

  private handleNavigate(sessionId: string, href: string, replace: boolean): void {
    if (this.disposed || this.session.state.kind !== 'ready' ||
      this.session.state.sessionId !== sessionId) {
      return;
    }
    const rewritten = keepPairConfirmServerName(href, this.pairConfirmNames);
    this.controller.openPageRoute(rewritten, replace);
  }

  private readonly pairConfirmNames: Map<string, string> = new Map<string, string>();

  private handleRouteParamClear(sessionId: string, param: string, value: string): void {
    if (this.disposed) {
      return;
    }
    if (this.buildingBridge) {
      this.pendingRouteParamClears.push(new PendingParamClear(param, value));
      return;
    }
    this.handleRouteParamClearNow(sessionId, param, value);
  }

  private handleRouteParamClearNow(_sessionId: string, param: string, value: string): void {
    if (this.disposed) {
      return;
    }
    const state = this.session.state;
    const pageVersion = state.kind === 'ready' && state.compat !== null ?
      state.compat.pageVersion : null;
    const action: RouteParamClearAction =
      this.openTarget.clearRouteParam(param, value, this.route, pageVersion);
    this.applyParamClear(action.param, action.value);
    this.syncPageRoute();
    this.controller.notifyChanged();
  }

  private handleRouteRefused(sessionId: string, issue: string): void {
    if (this.disposed) {
      return;
    }
    if (this.buildingBridge) {
      this.pendingRouteRefusals.push(issue);
      return;
    }
    this.handleRouteRefusedNow(sessionId, issue);
  }

  private handleRouteRefusedNow(sessionId: string, issue: string): void {
    if (this.disposed) {
      return;
    }
    if (issue === 'ambiguous-workspace-peer-route') {
      return;
    }
    if (issue === 'workspace-peer-open-unsupported') {
      this.showUpdateNeededAlert();
      return;
    }
    if (issue === 'relayed-group-rooms-unsupported' || issue === 'workspace-peer-routes-unsupported') {
      this.dispatchViewEvent(sessionId, makeEvent('route-unsupported', -1));
      return;
    }
    if (issue === 'bot-item-links-unsupported') {
      const params = this.route.params;
      const paneKey = params === null ? undefined : params.get('paneKey');
      const botItem = params === null ? undefined : params.get('botItem');
      if (paneKey !== undefined) {
        this.handleRouteParamClear(sessionId, 'paneKey', paneKey);
      }
      if (botItem !== undefined) {
        this.handleRouteParamClear(sessionId, 'botItem', botItem);
      }
      this.showUpdateNeededAlert();
      return;
    }
    const trimmed = issue.trim();
    const detail = trimmed.length === 0 ? '' : maskUserText(trimmed);
    this.reportShellFailureView(sessionId, 'document-load-failed', false, detail);
  }

  private showUpdateNeededAlert(): void {
    const host = this.runtime.host;
    const name = host === null ? '' : host.name.trim();
    const body = name.length > 0 ? 'Update AICloud on ' + name + ' to open this link.' :
      'Update AICloud on your computer to open this link.';
    this.controller.showAlert('Couldn’t open this link', body);
  }

  private applyParamChanges(changes: Map<string, string> | null): boolean {
    if (changes === null) {
      return false;
    }
    let changed = false;
    changes.forEach((value: string, key: string): void => {
      if (value.length === 0) {
        if (this.route.params !== null && this.route.params.has(key)) {
          this.route.params.delete(key);
          changed = true;
        }
      } else {
        if (this.route.params === null) {
          this.route.params = new Map<string, string>();
        }
        if (this.route.params.get(key) !== value) {
          this.route.params.set(key, value);
          changed = true;
        }
      }
    });
    return changed;
  }

  private applyParamClear(param: string, value: string): boolean {
    let changed = false;
    const changes = eraseSessionRequestParam(this.route, param, value);
    if (changes !== null) {
      changed = this.applyParamChanges(changes);
    } else if (param === BRIDGE_OPEN_ROUTE_PARAM || param === BRIDGE_OPEN_INTENT_ROUTE_PARAM) {
      if (this.route.params !== null && this.route.params.has(param)) {
        this.route.params.delete(param);
        changed = true;
      }
    } else if (this.route.params !== null && param.length > 0) {
      const current = this.route.params.get(param);
      if (current !== undefined && (value.length === 0 || current === value)) {
        this.route.params.delete(param);
        changed = true;
      }
    }
    return changed;
  }

  private syncPageRoute(): void {
    if (this.disposed) {
      return;
    }
    if (this.syncingRoute) {
      this.routeSyncAgain = true;
      return;
    }
    this.syncingRoute = true;
    let nativeTarget: string | null = null;
    let goNative = false;
    let outer = 0;
    try {
      do {
        this.routeSyncAgain = false;
        const state = this.session.state;
        const readySessionId = state.kind === 'ready' ? state.sessionId : null;
        const pageVersion = state.kind === 'ready' && state.compat !== null ?
          state.compat.pageVersion : null;
        let finalResult: OpenTargetResult | null = null;
        let inner = 0;
        while (inner++ < 8 && !this.disposed) {
          const result = this.openTarget.render(this.route, readySessionId, pageVersion, this.focused);
          if (result.goesNative) {
            goNative = true;
          }
          if (nativeTarget === null && result.nativeTarget !== null) {
            nativeTarget = result.nativeTarget;
          }
          let changed = false;
          if (result.clearOpen !== null) {
            if (this.applyParamClear(BRIDGE_OPEN_ROUTE_PARAM, result.clearOpen)) {
              changed = true;
            }
          }
          if (result.clearOpenIntent !== null) {
            if (this.applyParamClear(BRIDGE_OPEN_INTENT_ROUTE_PARAM, result.clearOpenIntent)) {
              changed = true;
            }
          }
          if (!changed) {
            finalResult = result;
            break;
          }
        }
        if (this.disposed) {
          break;
        }
        if (finalResult === null) {
          finalResult = this.openTarget.render(this.route, readySessionId, pageVersion, this.focused);
        }
        const params = this.route.params === null ? new Map<string, string>() : this.route.params;
        const next = peerBoundPageRoute(finalResult.route, this.runtime.hostId, params);
        if (!sameRouteInfo(this.pageRoute, next)) {
          this.pageRoute = next;
          this.publishPageRouteToBridge();
          this.controller.notifyChanged();
        }
      } while (this.routeSyncAgain && outer++ < 8 && !this.disposed);
    } finally {
      this.syncingRoute = false;
    }
    if (goNative && nativeTarget !== null && this.focused && !this.disposed) {
      this.controller.openPageRoute(nativeTarget, false);
    }
  }

  private publishPageRouteToBridge(): void {
    const bridge = this.bridge;
    if (bridge === null || this.disposed) {
      return;
    }
    if (this.publishingRoute) {
      this.pendingPublishedRoute = cloneRoute(this.pageRoute);
      return;
    }
    let next: RouteInfo | null = cloneRoute(this.pageRoute);
    let guard = 0;
    while (next !== null && this.bridge !== null && !this.disposed && guard++ < 8) {
      const target = next;
      next = null;
      this.publishingRoute = true;
      try {
        const current = this.bridge;
        if (current !== null) {
          current.publishRoute(target);
        }
      } catch (e) {
      } finally {
        this.publishingRoute = false;
      }
      const pending = this.pendingPublishedRoute;
      this.pendingPublishedRoute = null;
      if (pending !== null && !sameRouteInfo(pending, target)) {
        next = pending;
      }
    }
    this.pendingPublishedRoute = null;
  }

  onNativeRouteChanged(): void {
    this.syncPageRoute();
  }

  setFocused(value: boolean): void {
    if (this.disposed || this.focused === value) {
      return;
    }
    this.focused = value;
    if (value) {
      this.runtime.hydrateRouteStorage(this.session.routePathname);
      this.publishStorageIfBridge();
      this.syncPageRoute();
    }
  }

  private publishStorageIfBridge(): void {
    const state = this.session.state;
    if (this.bridge !== null && state.kind === 'ready' && this.bridgeSessionId === state.sessionId) {
      try {
        this.bridge.publishStorage();
      } catch (e) {
      }
    }
  }

  setWide(wide: boolean): void {
    if (this.disposed) {
      return;
    }
    const was = this.wide;
    this.wide = wide;
    const ev = makeEvent('layout-changed', -1);
    ev.wide = wide;
    this.dispatchEvent(ev);
    if (was && !wide) {
      const held = this.heldPageLocationHref;
      this.heldPageLocationHref = null;
      if (held !== null && this.focused && !this.disposed) {
        this.controller.openPageRoute(held, false);
      }
    }
  }

  retry(): void {
    if (this.disposed) {
      return;
    }
    if (this.runtime.unreadable) {
      this.runtime.reloadHostSnapshot();
    }
    this.invalidate();
    this.startedAt = Date.now();
    this.dispatchEvent(makeEvent('retry-pressed', -1));
    if (this.runtime.unreadable && !this.disposed) {
      this.reportShellFailureLocal('host-profile-unreadable', false, '');
    }
  }

  sendBackToPage(): boolean {
    const state = this.session.state;
    if (this.disposed || state.kind !== 'ready' || this.bridge === null ||
      this.bridgeSessionId !== state.sessionId) {
      return false;
    }
    try {
      return this.bridge.sendBack();
    } catch (e) {
      return false;
    }
  }

  refreshPageStorage(): void {
    if (this.disposed) {
      return;
    }
    this.runtime.hydrateRouteStorage(this.session.routePathname);
    this.publishStorageIfBridge();
  }

  sendConnectorReturn(link: BridgeConnectorLink): boolean {
    const state = this.session.state;
    if (this.disposed || state.kind !== 'ready' || this.bridge === null ||
      this.bridgeSessionId !== state.sessionId) {
      return false;
    }
    try {
      return this.bridge.sendConnectorReturn(link);
    } catch (e) {
      return false;
    }
  }

  onAppForeground(): void {
    if (this.disposed) {
      return;
    }
    this.deadline.setForeground(true);
    this.runtime.hydrateRouteStorage(this.session.routePathname);
    this.dispatchEvent(makeEvent('app-resumed', -1));
    this.publishStorageIfBridge();
    const bridge = this.bridge;
    const state = this.session.state;
    if (bridge !== null && state.kind === 'ready' && this.bridgeSessionId === state.sessionId) {
      try {
        const frame = new BridgeAppFrame();
        frame.type = BRIDGE_APP_RESUMED_FRAME;
        frame.round = this.runtime.nextResumeRound();
        frame.reloading = false;
        bridge.sendAppFrame(frame);
      } catch (e) {
      }
    }
  }

  onAppBackground(): void {
    if (this.disposed) {
      return;
    }
    this.deadline.setForeground(false);
    const bridge = this.bridge;
    const state = this.session.state;
    if (bridge !== null && state.kind === 'ready' && this.bridgeSessionId === state.sessionId) {
      try {
        const frame = new BridgeAppFrame();
        frame.type = BRIDGE_APP_INACTIVE_FRAME;
        bridge.sendAppFrame(frame);
      } catch (e) {
      }
    }
  }

  publishSafeAreaInsets(insets: BridgeSafeAreaInsets): void {
    if (this.bridge !== null) {
      try {
        this.bridge.publishSafeAreaInsets(insets);
      } catch (e) {
      }
    }
  }

  publishKeyboardInset(height: number): void {
    if (this.bridge !== null) {
      try {
        this.bridge.publishKeyboardInset(height);
      } catch (e) {
      }
    }
  }

  publishPageGeometry(geometry: J): void {
    if (this.bridge !== null) {
      try {
        this.bridge.publishPageGeometry(geometry);
      } catch (e) {
      }
    }
  }

  publishFoldDivision(division: J | null): void {
    if (this.bridge !== null) {
      try {
        this.bridge.publishFoldDivision(division);
      } catch (e) {
      }
    }
  }

  publishTerminalKeyRail(rail: J): void {
    if (this.bridge !== null) {
      try {
        this.bridge.publishTerminalKeyRail(rail);
      } catch (e) {
      }
    }
  }

  publishColorScheme(scheme: string): void {
    if (this.bridge !== null) {
      try {
        this.bridge.publishColorScheme(scheme);
      } catch (e) {
      }
    }
  }

  publishUiLocale(locale: string | null): void {
    if (this.bridge !== null) {
      try {
        this.bridge.publishUiLocale(locale);
      } catch (e) {
      }
    }
  }

  private openUpdateEpisode(notice: string): ShellUpdateEpisode {
    this.episodeSeq++;
    const episode = new ShellUpdateEpisode();
    episode.notice = notice;
    episode.dismissed = false;
    episode.token = this.episodeSeq;
    return episode;
  }

  private followUpdateNotice(notice: string | null, before: string | null): void {
    let next: ShellUpdateEpisode | null = null;
    if (notice === null) {
      next = null;
    } else if (this.updateEpisode !== null && this.updateEpisode.notice === notice) {
      next = this.updateEpisode;
    } else if (notice !== before) {
      next = this.openUpdateEpisode(notice);
    }
    this.updateEpisode = next;
  }

  banner(): ShellBanner | null {
    if (this.disposed || this.session.state.kind !== 'ready') {
      return null;
    }
    const episode = this.updateEpisode;
    if (episode === null || episode.dismissed) {
      return null;
    }
    if (episode.notice !== 'update-failed') {
      return null;
    }
    const out = new ShellBanner();
    out.message = UPDATE_NOTICE_MESSAGE;
    out.tone = 'failure';
    return out;
  }

  private bannerIdentity(): string[] | null {
    const banner = this.banner();
    if (banner === null) {
      return null;
    }
    const state = this.session.state;
    if (state.kind !== 'ready') {
      return null;
    }
    const episode = this.updateEpisode;
    const token = episode === null ? '0' : String(episode.token);
    return [this.updateScope, state.sessionId, state.generationDirectory, token, banner.message];
  }

  private commitBannerIdentity(): void {
    this.committedBannerIdentity = this.bannerIdentity();
  }

  dismissBanner(): void {
    if (this.disposed) {
      return;
    }
    const banner = this.banner();
    const identity = this.bannerIdentity();
    if (banner === null || identity === null || this.committedBannerIdentity === null) {
      return;
    }
    if (!sameIdentities(identity, this.committedBannerIdentity)) {
      return;
    }
    const episode = this.updateEpisode;
    if (episode === null) {
      return;
    }
    episode.dismissed = true;
    this.commitBannerIdentity();
    this.controller.notifyChanged();
  }

  dispose(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.epoch++;
    this.cancelPending();
    this.disposeBridgeAndKeepBack();
    this.disposeBinding();
    this.deadline.cancel();
    this.runtime.unregisterSession(this);
    this.controller.clearConnectorReturnClaim(this);
    this.controller.notifyChanged();
  }
}

class ConnectorReturnClaimEntry {
  owner: WebShellSession;
  seq: number = 0;

  constructor(owner: WebShellSession, seq: number) {
    this.owner = owner;
    this.seq = seq;
  }
}

export class HostShellController {
  readonly runtime: HostShellRuntime;
  readonly hostId: string;
  revision: number = 0;
  colorScheme: string = 'dark';
  uiLocale: string | null = null;
  private stack: WebShellSession[] = [];
  private connectorStacks: Map<string, ConnectorReturnClaimEntry[]> = new Map();
  private connectorOwnerSeqs: Map<WebShellSession, Map<string, number>> = new Map();
  private connectorNextSeq: number = 0;
  private wide: boolean = false;
  private disposed: boolean = false;
  private sessionSeq: number = 0;
  private readonly safeAreaInsets: BridgeSafeAreaInsets = new BridgeSafeAreaInsets();
  private keyboardInset: number = 0;
  private pageGeometryJ: J | null = null;
  private foldDivisionJ: J | null = null;
  private terminalKeyRailJ: J | null = null;
  private readonly onChanged: () => void;
  private readonly onAlert: ((title: string, body: string) => void) | null;
  private changeListeners: Array<() => void> = [];

  constructor(hostId: string, context: common.UIAbilityContext | null, filesDir: string,
    onChanged: () => void, onAlert: ((title: string, body: string) => void) | null = null) {
    this.hostId = hostId;
    this.onChanged = onChanged;
    this.onAlert = onAlert;
    this.runtime = new HostShellRuntime(hostId, context, filesDir);
    this.runtime.setOnChanged((): void => {
      this.notifyChanged();
    });
  }

  notifyChanged(): void {
    if (this.disposed) {
      return;
    }
    this.revision++;
    this.onChanged();
    const listeners = this.changeListeners.slice();
    for (const listener of listeners) {
      listener();
    }
  }

  addChangeListener(listener: () => void): void {
    if (this.changeListeners.indexOf(listener) < 0) {
      this.changeListeners.push(listener);
    }
  }

  removeChangeListener(listener: () => void): void {
    const index = this.changeListeners.indexOf(listener);
    if (index >= 0) {
      this.changeListeners.splice(index, 1);
    }
  }

  getStack(): WebShellSession[] {
    return this.stack.slice();
  }

  topSession(): WebShellSession | null {
    if (this.stack.length === 0) {
      return null;
    }
    return this.stack[this.stack.length - 1];
  }

  copySafeAreaInsets(): BridgeSafeAreaInsets {
    return copySafeArea(this.safeAreaInsets);
  }

  getKeyboardInset(): number {
    return this.keyboardInset;
  }

  getPageGeometry(): J | null {
    return this.pageGeometryJ;
  }

  getFoldDivision(): J | null {
    return this.foldDivisionJ;
  }

  getTerminalKeyRail(): J | null {
    return this.terminalKeyRailJ;
  }

  private nextKey(): string {
    this.sessionSeq++;
    return 's' + this.sessionSeq;
  }

  private screens(): ShellScreen[] {
    const out: ShellScreen[] = [];
    for (const session of this.stack) {
      const screen = new ShellScreen();
      screen.key = session.key;
      screen.pathname = session.route.pathname;
      screen.params = copyStringMap(session.route.params);
      screen.trail = session.route.trail === null ? null : session.route.trail.slice();
      out.push(screen);
    }
    return out;
  }

  showAlert(title: string, body: string): void {
    if (this.onAlert !== null) {
      this.onAlert(title, body);
    }
  }

  pushHref(href: string, appNamesRoute: boolean = true): WebShellSession | null {
    if (this.disposed) {
      return null;
    }
    const route = routeFromHref(href);
    if (this.stack.length > 0) {
      const top = this.stack[this.stack.length - 1];
      top.setFocused(false);
    }
    this.runtime.hydrateRouteStorage(route.pathname);
    this.runtime.notifyClientForeground(FOREGROUND_FOCUS);
    const session = new WebShellSession(this.runtime, this, this.nextKey(), route, this.wide,
      appNamesRoute, true);
    this.stack.push(session);
    session.start();
    this.notifyChanged();
    return session;
  }

  replaceHref(href: string, appNamesRoute: boolean = true): WebShellSession | null {
    if (this.disposed) {
      return null;
    }
    const route = routeFromHref(href);
    if (this.stack.length > 0) {
      const old = this.stack.pop();
      if (old !== undefined) {
        old.dispose();
      }
    }
    this.runtime.hydrateRouteStorage(route.pathname);
    this.runtime.notifyClientForeground(FOREGROUND_FOCUS);
    const session = new WebShellSession(this.runtime, this, this.nextKey(), route, this.wide,
      appNamesRoute, true);
    this.stack.push(session);
    session.start();
    this.notifyChanged();
    return session;
  }

  popOne(): boolean {
    if (this.stack.length <= 1) {
      return false;
    }
    const top = this.stack.pop();
    if (top !== undefined) {
      top.dispose();
    }
    if (this.stack.length > 0) {
      this.stack[this.stack.length - 1].setFocused(true);
      this.runtime.notifyClientForeground(FOREGROUND_FOCUS);
    }
    this.notifyChanged();
    return true;
  }

  popCount(count: number): number {
    if (count <= 0 || this.stack.length <= 1) {
      return 0;
    }
    const limit = Math.min(count, this.stack.length - 1);
    let popped = 0;
    for (let i = 0; i < limit; i++) {
      const top = this.stack.pop();
      if (top !== undefined) {
        top.dispose();
        popped++;
      }
    }
    if (this.stack.length > 0) {
      this.stack[this.stack.length - 1].setFocused(true);
      this.runtime.notifyClientForeground(FOREGROUND_FOCUS);
    }
    this.notifyChanged();
    return popped;
  }

  private applyParamsToSession(target: WebShellSession, params: Map<string, string> | null,
    deleteBotItem: boolean): void {
    if (params !== null) {
      params.forEach((value: string, key: string): void => {
        if (value.length === 0) {
          if (target.route.params !== null) {
            target.route.params.delete(key);
          }
        } else {
          if (target.route.params === null) {
            target.route.params = new Map<string, string>();
          }
          target.route.params.set(key, value);
        }
      });
    }
    if (deleteBotItem && target.route.params !== null) {
      target.route.params.delete('botItem');
    }
    target.onNativeRouteChanged();
  }

  openPageRoute(href: string, replace: boolean = false): void {
    if (this.disposed) {
      return;
    }
    if (this.stack.length === 0) {
      this.pushHref(href, true);
      return;
    }
    const screens = this.screens();
    const focusedIndex = screens.length - 1;
    const sessionReturn = nativeSessionReturn(href, screens, focusedIndex);
    if (sessionReturn.kind === 'navigate') {
      let index = -1;
      for (let i = 0; i < this.stack.length; i++) {
        if (this.stack[i].key === sessionReturn.routeKey) {
          index = i;
          break;
        }
      }
      if (index < 0) {
        return;
      }
      while (this.stack.length - 1 > index) {
        const top = this.stack.pop();
        if (top !== undefined) {
          top.dispose();
        }
      }
      const target = this.stack[index];
      target.setFocused(true);
      this.runtime.notifyClientForeground(FOREGROUND_FOCUS);
      this.applyParamsToSession(target, sessionReturn.params, sessionReturn.deleteBotItem);
      this.notifyChanged();
      return;
    }
    const stackReturn = nativeStackReturn(href, screens, focusedIndex);
    if (stackReturn.kind === 'current') {
      return;
    }
    if (stackReturn.kind === 'navigate') {
      this.popCount(stackReturn.count);
      return;
    }
    if (isHostRouteOf(href, this.hostId)) {
      this.dismissTo(href);
      return;
    }
    if (replace || isStandaloneSessionHref(href)) {
      this.replaceHref(href, true);
    } else {
      this.pushHref(href, true);
    }
  }

  dismissTo(href: string): void {
    if (this.disposed) {
      return;
    }
    const route = routeFromHref(href);
    let index = -1;
    for (let i = this.stack.length - 1; i >= 0; i--) {
      if (this.stack[i].route.pathname === route.pathname) {
        index = i;
        break;
      }
    }
    if (index < 0) {
      this.replaceHref(href, true);
      return;
    }
    while (this.stack.length - 1 > index) {
      const top = this.stack.pop();
      if (top !== undefined) {
        top.dispose();
      }
    }
    const target = this.stack[index];
    if (route.params !== null) {
      route.params.forEach((value: string, key: string): void => {
        if (target.route.params === null) {
          target.route.params = new Map<string, string>();
        }
        target.route.params.set(key, value);
      });
    }
    target.setFocused(true);
    this.runtime.notifyClientForeground(FOREGROUND_FOCUS);
    target.onNativeRouteChanged();
    this.notifyChanged();
  }

  navigateBackOutcome(): string {
    if (this.stack.length > 1) {
      return this.popOne() ? 'popped' : 'nothing-to-pop';
    }
    return 'nothing-to-pop';
  }

  handleSystemBack(): boolean {
    if (this.disposed || this.stack.length === 0) {
      return false;
    }
    const top = this.stack[this.stack.length - 1];
    if (top.isPageBackClaimed() && top.sendBackToPage()) {
      return true;
    }
    if (this.stack.length > 1) {
      this.popOne();
      return true;
    }
    return false;
  }

  setWide(wide: boolean): void {
    if (this.disposed) {
      return;
    }
    this.wide = wide;
    const list = this.stack.slice();
    for (const session of list) {
      session.setWide(wide);
    }
    this.notifyChanged();
  }

  onAppForeground(): void {
    if (this.disposed) {
      return;
    }
    this.runtime.notifyClientForeground(FOREGROUND_APP_RESUME);
    const list = this.stack.slice();
    for (const session of list) {
      session.onAppForeground();
    }
    this.notifyChanged();
  }

  onAppBackground(): void {
    if (this.disposed) {
      return;
    }
    const list = this.stack.slice();
    for (const session of list) {
      session.onAppBackground();
    }
    this.notifyChanged();
  }

  retryCurrent(): void {
    if (this.disposed) {
      return;
    }
    const top = this.topSession();
    if (top !== null) {
      top.retry();
    }
  }

  reloadHostSnapshot(): void {
    if (this.disposed) {
      return;
    }
    this.runtime.reloadHostSnapshot();
  }

  refreshPageStorage(): void {
    if (this.disposed) {
      return;
    }
    const list = this.stack.slice();
    for (const session of list) {
      session.refreshPageStorage();
    }
  }

  connectorReturnClaimChanged(owner: WebShellSession, sources: string[], reassert: boolean): void {
    if (this.disposed) {
      return;
    }
    const wanted: string[] = [];
    for (const source of sources) {
      if (source.length > 0 && wanted.indexOf(source) < 0) {
        wanted.push(source);
      }
    }
    let seqs = this.connectorOwnerSeqs.get(owner);
    if (seqs === undefined) {
      seqs = new Map();
    }
    const stackSources: string[] = [];
    this.connectorStacks.forEach((_stack: ConnectorReturnClaimEntry[], source: string): void => {
      stackSources.push(source);
    });
    for (const source of stackSources) {
      if (wanted.indexOf(source) >= 0) {
        continue;
      }
      const stack = this.connectorStacks.get(source);
      if (stack === undefined) {
        continue;
      }
      const next: ConnectorReturnClaimEntry[] = [];
      for (const entry of stack) {
        if (entry.owner !== owner) {
          next.push(entry);
        }
      }
      if (next.length === 0) {
        this.connectorStacks.delete(source);
      } else {
        this.connectorStacks.set(source, next);
      }
      if (!reassert) {
        seqs.delete(source);
      }
    }
    if (!reassert) {
      const seqSources: string[] = [];
      seqs.forEach((_seq: number, source: string): void => {
        seqSources.push(source);
      });
      for (const source of seqSources) {
        if (wanted.indexOf(source) < 0) {
          seqs.delete(source);
        }
      }
    }
    for (const source of wanted) {
      let stack = this.connectorStacks.get(source);
      if (stack === undefined) {
        stack = [];
        this.connectorStacks.set(source, stack);
      }
      let active = false;
      for (const entry of stack) {
        if (entry.owner === owner) {
          active = true;
          break;
        }
      }
      if (active) {
        continue;
      }
      let seq = seqs.get(source);
      if (seq === undefined) {
        seq = reassert ? 0 : ++this.connectorNextSeq;
        if (!reassert) {
          seqs.set(source, seq);
        }
      }
      const entry = new ConnectorReturnClaimEntry(owner, seq);
      let index = -1;
      for (let i = 0; i < stack.length; i++) {
        if (stack[i].seq > seq) {
          index = i;
          break;
        }
      }
      if (index === -1) {
        stack.push(entry);
      } else {
        stack.splice(index, 0, entry);
      }
    }
    if (seqs.size > 0) {
      this.connectorOwnerSeqs.set(owner, seqs);
    } else {
      this.connectorOwnerSeqs.delete(owner);
    }
  }

  clearConnectorReturnClaim(owner: WebShellSession): void {
    this.connectorOwnerSeqs.delete(owner);
    const stackSources: string[] = [];
    this.connectorStacks.forEach((_stack: ConnectorReturnClaimEntry[], source: string): void => {
      stackSources.push(source);
    });
    for (const source of stackSources) {
      const stack = this.connectorStacks.get(source);
      if (stack === undefined) {
        continue;
      }
      const next: ConnectorReturnClaimEntry[] = [];
      for (const entry of stack) {
        if (entry.owner !== owner) {
          next.push(entry);
        }
      }
      if (next.length === 0) {
        this.connectorStacks.delete(source);
      } else {
        this.connectorStacks.set(source, next);
      }
    }
  }

  forwardConnectorReturn(link: BridgeConnectorLink): boolean {
    if (this.disposed) {
      return false;
    }
    const stack = this.connectorStacks.get(link.source);
    if (stack === undefined || stack.length === 0) {
      return false;
    }
    const owner = stack[stack.length - 1].owner;
    return owner.sendConnectorReturn(link);
  }

  setColorScheme(scheme: string): void {
    if (this.disposed) {
      return;
    }
    const next = scheme === 'light' ? 'light' : 'dark';
    if (this.colorScheme === next) {
      return;
    }
    this.colorScheme = next;
    const list = this.stack.slice();
    for (const session of list) {
      session.publishColorScheme(next);
    }
  }

  setUiLocale(locale: string | null): void {
    if (this.disposed) {
      return;
    }
    if (this.uiLocale === locale) {
      return;
    }
    this.uiLocale = locale;
    const list = this.stack.slice();
    for (const session of list) {
      session.publishUiLocale(locale);
    }
  }

  setSafeAreaInsets(insets: BridgeSafeAreaInsets): void {
    this.safeAreaInsets.top = insets.top;
    this.safeAreaInsets.left = insets.left;
    this.safeAreaInsets.right = insets.right;
    this.safeAreaInsets.bottom = insets.bottom;
    const copy = copySafeArea(this.safeAreaInsets);
    const list = this.stack.slice();
    for (const session of list) {
      session.publishSafeAreaInsets(copy);
    }
  }

  setKeyboardInset(height: number): void {
    this.keyboardInset = height;
    const list = this.stack.slice();
    for (const session of list) {
      session.publishKeyboardInset(height);
    }
  }

  setPageGeometry(geometry: J): void {
    this.pageGeometryJ = geometry;
    const list = this.stack.slice();
    for (const session of list) {
      session.publishPageGeometry(geometry);
    }
  }

  setFoldDivision(division: J | null): void {
    this.foldDivisionJ = division;
    const list = this.stack.slice();
    for (const session of list) {
      session.publishFoldDivision(division);
    }
  }

  setTerminalKeyRail(rail: J): void {
    this.terminalKeyRailJ = rail;
    const list = this.stack.slice();
    for (const session of list) {
      session.publishTerminalKeyRail(rail);
    }
  }

  dispose(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.changeListeners = [];
    this.connectorStacks.clear();
    this.connectorOwnerSeqs.clear();
    const list = this.stack.slice();
    this.stack = [];
    for (const session of list) {
      session.dispose();
    }
    this.runtime.dispose();
  }
}
