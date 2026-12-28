import { J } from '../core/Json';
import {
  MOBILE_RUNTIME_CLIENT_CAPABILITIES,
  MOBILE_RUNTIME_CLIENT_CAPABILITY_UPDATE_METHOD
} from '../protocol/ClientCapabilities';
import {
  E2EE_AUTH_REJECTED,
  E2EEV2LatchStore,
  FRAMING_V2,
  FramingPolicy,
  SocketCrypto,
  SocketCryptoEvents
} from '../protocol/PairedE2EE';
import { decodeScreencastFrame, ScreencastFrame, TerminalStreamRouter } from './BinaryStreams';
import { WebSocketEvents, WebSocketHandle } from './WebSocketHandle';

export const STATE_DISCONNECTED: string = 'disconnected';
export const STATE_CONNECTING: string = 'connecting';
export const STATE_HANDSHAKING: string = 'handshaking';
export const STATE_CONNECTED: string = 'connected';
export const STATE_RECONNECTING: string = 'reconnecting';
export const STATE_AUTH_FAILED: string = 'auth-failed';

export const AUTH_REJECTED: string = E2EE_AUTH_REJECTED;
export const FOREGROUND_FOCUS: string = 'focus';
export const FOREGROUND_APP_RESUME: string = 'app-resume';
export const FOREGROUND_NETWORK_CHANGE: string = 'network-change';

const CONNECT_TIMEOUT_MS: number = 12_000;
const HANDSHAKE_DEADLINE_MS: number = 10_000;
const REQUEST_TIMEOUT_MS: number = 30_000;
const RPC_REQUEST_MIN_ACK_MS: number = 1_000;
const CAPABILITY_UPDATE_TIMEOUT_MS: number = 5_000;
const AUTH_RETRY_BUDGET: number = 3;
const UNAUTHORIZED_CLOSE_CODE: number = 4001;

const RECONNECT_DELAYS: number[] = [500, 1000, 2000, 4000, 8000, 15_000, 30_000, 60_000];
const RPC_RECONNECT_ATTEMPT_LIMIT: number = 12;
const TRICKLE_RECONNECT_DELAY_MS: number = 90_000;
const DORMANT_TAILNET_RETRY_MS: number = 5 * 60_000;
const DORMANT_TAILNET_MIN_RETRY_MS: number = 120_000;
const NETWORK_HINT_QUIET_MS: number = 30_000;
const NETWORK_FIRST_RETRY_DELAY_MS: number = 2_000;
const DIRECT_RESUME_IMMEDIATE_REDIAL_WINDOW_MS: number = 5_000;
const NETWORK_FOLLOW_UP_STALE_DIAL_AGE_MS: number = 4_000;
const STALE_DIAL_AGE_MS: number = 2_000;

const LIVENESS_IDLE_MS: number = 20_000;
const LIVENESS_PROBE_TIMEOUT_MS: number = 8_000;
const MISSED_PROBE_LIMIT: number = 3;
const LIVENESS_REQUEST_ID_PREFIX: string = 'mobile-liveness-';
const DECISIVE_PROBE_TIMEOUT_MS: number = 4_000;
const LAN_RESUME_PROBE_TIMEOUT_MS: number = 1_500;
const DIRECT_FOREGROUND_PROBE_MIN_INTERVAL_MS: number = 10_000;
const TAILNET_NETWORK_CHANGE_PROBE_LIMIT: number = 2;

const TAILSCALE_MAGIC_DNS_SUFFIX_RE: RegExp = /(?:^|\.)ts\.net$/i;
const IPV4_LITERAL_RE: RegExp =
  /^(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?:\.(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$/;
const TAILSCALE_CGNAT_RE: RegExp = /^100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./;
const TAILSCALE_IPV6_RE: RegExp = /^fd7a:115c:a1e0:/i;

function extractEndpointHost(endpoint: string): string | null {
  let rest = endpoint;
  const schemeIdx = rest.indexOf('://');
  if (schemeIdx !== -1) {
    rest = rest.substring(schemeIdx + 3);
  }
  let host = '';
  if (rest.startsWith('[')) {
    const close = rest.indexOf(']');
    if (close > 0) {
      host = rest.substring(1, close);
    }
  } else {
    let end = rest.length;
    for (let i = 0; i < rest.length; i++) {
      const ch = rest.charAt(i);
      if (ch === '/' || ch === ':' || ch === '?' || ch === '#') {
        end = i;
        break;
      }
    }
    host = rest.substring(0, end);
  }
  if (host.endsWith('.')) {
    host = host.substring(0, host.length - 1);
  }
  return host.length > 0 ? host : null;
}

function isTailscaleEndpoint(endpoint: string): boolean {
  const host = extractEndpointHost(endpoint);
  if (host === null) {
    return false;
  }
  return TAILSCALE_MAGIC_DNS_SUFFIX_RE.test(host) ||
    (IPV4_LITERAL_RE.test(host) && TAILSCALE_CGNAT_RE.test(host)) ||
    TAILSCALE_IPV6_RE.test(host);
}

function isStaleForegroundDial(state: string, dialAgeMs: number, followUp: boolean): boolean {
  if (followUp) {
    return state === STATE_CONNECTING && dialAgeMs >= NETWORK_FOLLOW_UP_STALE_DIAL_AGE_MS;
  }
  return (state === STATE_CONNECTING || state === STATE_HANDSHAKING) && dialAgeMs >= STALE_DIAL_AGE_MS;
}

function isDeliveryUnknownError(e: Object | null | undefined): boolean {
  return e instanceof RpcError && (e as RpcError).deliveryUnknown;
}

export class RpcError extends Error implements Error {
  deliveryUnknown: boolean = false;

  constructor(message: string, deliveryUnknown: boolean = false) {
    super(message);
    this.name = 'RpcError';
    this.deliveryUnknown = deliveryUnknown;
  }
}

export class RpcResponse {
  id: string = '';
  ok: boolean = false;
  result: J = J.vNull();
  streaming: boolean = false;
  errorCode: string = '';
  errorMessage: string = '';
  errorData: J | null = null;

  static parse(node: J | null): RpcResponse | null {
    if (node === null || !node.isObj()) {
      return null;
    }
    const id = node.str('id');
    if (id === null) {
      return null;
    }
    const okVal = node.get('ok');
    if (okVal === null || okVal.kind !== J.BOOL) {
      return null;
    }
    if (okVal.b) {
      if (!node.has('result')) {
        return null;
      }
      const response = new RpcResponse();
      response.id = id;
      response.ok = true;
      const result = node.get('result');
      response.result = result === null ? J.vNull() : result;
      response.streaming = node.bool('streaming') === true;
      return response;
    }
    const error = node.get('error');
    if (error === null || !error.isObj()) {
      return null;
    }
    const code = error.str('code');
    const message = error.str('message');
    if (code === null || message === null) {
      return null;
    }
    const response = new RpcResponse();
    response.id = id;
    response.ok = false;
    response.errorCode = code;
    response.errorMessage = message;
    response.errorData = error.get('data');
    return response;
  }
}

export class SendRequestOptions {
  timeoutMs: number | null = null;
  responseTimeoutMs: number | null = null;
  budgetSpansConnect: boolean = false;
  failWhenDisconnected: boolean = false;
  envelope: J | null = null;
  beforeSend: (() => void) | null = null;
  onFrameRefused: (() => void) | null = null;
}

export class StreamSubscribeOptions {
  onBinaryFrame: ((frame: ScreencastFrame) => void) | null = null;
  holdReplay: ((resend: () => void) => boolean) | null = null;
  envelope: J | null = null;
}

export class RpcConnectOptions {
  onStateChange: ((state: string) => void) | null = null;
  latchStore: E2EEV2LatchStore | null = null;
  previouslyConnected: boolean = false;
}

export class MemoryLatchStore implements E2EEV2LatchStore {
  private readonly hosts: Set<string> = new Set<string>();

  isLatched: (hostPublicKeyB64: string) => boolean | null =
    (hostPublicKeyB64: string): boolean | null => {
      return this.hosts.has(hostPublicKeyB64);
    };

  latch: (hostPublicKeyB64: string) => void = (hostPublicKeyB64: string): void => {
    if (hostPublicKeyB64.length > 0) {
      this.hosts.add(hostPublicKeyB64);
    }
  };

  hydrate: () => Promise<void> = (): Promise<void> => {
    return Promise.resolve();
  };
}

let sharedMemoryLatchStore: E2EEV2LatchStore | null = null;

function defaultLatchStore(): E2EEV2LatchStore {
  if (sharedMemoryLatchStore === null) {
    sharedMemoryLatchStore = new MemoryLatchStore();
  }
  return sharedMemoryLatchStore;
}

export class AppLifecycle {
  private static inBackground: boolean = false;
  private static outsideForeground: boolean = false;
  private static wasBackgrounded: boolean = false;

  static recordAppState(state: string): void {
    if (state === 'background') {
      AppLifecycle.inBackground = true;
      AppLifecycle.wasBackgrounded = true;
    } else if (state === 'inactive') {
      AppLifecycle.inBackground = AppLifecycle.wasBackgrounded;
    } else {
      AppLifecycle.inBackground = false;
    }
    if (state === 'background' || state === 'inactive') {
      AppLifecycle.outsideForeground = true;
    } else if (state === 'active') {
      AppLifecycle.outsideForeground = false;
      if (AppLifecycle.wasBackgrounded) {
        AppLifecycle.wasBackgrounded = false;
      }
    }
  }

  static isInBackground(): boolean {
    return AppLifecycle.inBackground;
  }

  static isOutsideForeground(): boolean {
    return AppLifecycle.outsideForeground;
  }
}

class ConnectWaiter {
  resolveFn: () => void = () => {
  };
  rejectFn: (e: Error) => void = (_e: Error) => {
  };
  timer: number = -1;
}

class PendingRequest {
  resolveFn: (reply: RpcResponse) => void = (_reply: RpcResponse) => {
  };
  rejectFn: (error: Error) => void = (_error: Error) => {
  };
}

class StreamEntry {
  id: string = '';
  method: string = '';
  params: J | null = null;
  listener: ((result: J) => void) | null = null;
  onBinaryFrame: ((frame: ScreencastFrame) => void) | null = null;
  holdReplay: ((resend: () => void) => boolean) | null = null;
  envelope: J | null = null;
  subscriptionId: string | null = null;
  cancelled: boolean = false;
  sent: boolean = false;
  receivedSnapshot: boolean = false;
}

class UnsubscribeRequest {
  method: string = '';
  params: J = J.vObj();
}

function readyReleaseMethod(method: string): string | null {
  if (method === 'browser.screencast') {
    return 'browser.screencast.unsubscribe';
  }
  if (method === 'runtime.clientEvents.subscribe') {
    return 'runtime.clientEvents.unsubscribe';
  }
  if (method === 'notifications.subscribe') {
    return 'notifications.unsubscribe';
  }
  if (method === 'accounts.subscribe') {
    return 'accounts.unsubscribe';
  }
  return null;
}

function buildStreamUnsubscribe(method: string, params: J | null, requestId: string): UnsubscribeRequest | null {
  if (params === null || !params.isObj()) {
    return null;
  }
  if (method === 'session.tabs.subscribe') {
    const worktree = params.str('worktree');
    if (worktree === null) {
      return null;
    }
    const map = new Map<string, J>();
    map.set('worktree', J.vStr(worktree));
    if (requestId.length > 0) {
      map.set('subscriptionId', J.vStr(requestId));
    }
    const out = new UnsubscribeRequest();
    out.method = 'session.tabs.unsubscribe';
    out.params = J.vObj(map);
    return out;
  }
  if (method === 'agentSession.subscribe') {
    const sessionId = params.str('sessionId');
    if (sessionId === null || requestId.length === 0) {
      return null;
    }
    const map = new Map<string, J>();
    map.set('sessionId', J.vStr(sessionId));
    map.set('subscriptionId', J.vStr(requestId));
    const out = new UnsubscribeRequest();
    out.method = 'agentSession.unsubscribe';
    out.params = J.vObj(map);
    return out;
  }
  if (method === 'orchestration.workerApprovalsSubscribe' || method === 'orchestration.workerDockSubscribe') {
    if (requestId.length === 0) {
      return null;
    }
    const map = new Map<string, J>();
    map.set('subscriptionId', J.vStr(requestId));
    const out = new UnsubscribeRequest();
    out.method = 'orchestration.workerApprovalsUnsubscribe';
    out.params = J.vObj(map);
    return out;
  }
  if (method === 'nativeChat.subscribe') {
    const subscriptionId = params.str('subscriptionId');
    let resolvedId: string | null = subscriptionId;
    if (resolvedId === null) {
      const agent = params.str('agent');
      const sessionId = params.str('sessionId');
      if (agent === null || sessionId === null) {
        return null;
      }
      resolvedId = `${agent}:${sessionId}`;
    }
    const map = new Map<string, J>();
    map.set('subscriptionId', J.vStr(resolvedId));
    const out = new UnsubscribeRequest();
    out.method = 'nativeChat.unsubscribe';
    out.params = J.vObj(map);
    return out;
  }
  return null;
}

function buildTerminalUnsubscribeParams(params: J | null): UnsubscribeRequest | null {
  if (params === null || !params.isObj()) {
    return null;
  }
  const terminal = params.str('terminal');
  if (terminal === null) {
    return null;
  }
  let clientId: string | null = null;
  const client = params.get('client');
  if (client !== null && client.isObj()) {
    clientId = client.str('id');
  }
  const map = new Map<string, J>();
  if (clientId !== null) {
    map.set('subscriptionId', J.vStr(`${terminal}:${clientId}`));
    const clientMap = new Map<string, J>();
    clientMap.set('id', J.vStr(clientId));
    map.set('client', J.vObj(clientMap));
  } else {
    map.set('subscriptionId', J.vStr(terminal));
  }
  const out = new UnsubscribeRequest();
  out.method = 'terminal.unsubscribe';
  out.params = J.vObj(map);
  return out;
}

function buildRequestStreamUnsubscribe(method: string, params: J | null, requestId: string): UnsubscribeRequest | null {
  if (method !== 'terminal.subscribe') {
    return buildStreamUnsubscribe(method, params, requestId);
  }
  const base = buildTerminalUnsubscribeParams(params);
  if (base === null) {
    return null;
  }
  const map = new Map<string, J>();
  base.params.asObject()?.forEach((v: J, k: string) => {
    map.set(k, v);
  });
  map.set('requestId', J.vStr(requestId));
  const out = new UnsubscribeRequest();
  out.method = 'terminal.unsubscribe';
  out.params = J.vObj(map);
  return out;
}

function buildWireRequestText(id: string, method: string, params: J | null, envelope: J | null,
  deviceToken: string | null): string {
  const map = new Map<string, J>();
  if (envelope !== null && envelope.isObj()) {
    const envObj = envelope.asObject();
    if (envObj !== null) {
      envObj.forEach((v: J, k: string) => {
        if (k !== 'id' && k !== 'deviceToken' && k !== 'method' && k !== 'params') {
          map.set(k, v.clone());
        }
      });
    }
  }
  map.set('id', J.vStr(id));
  if (deviceToken !== null) {
    map.set('deviceToken', J.vStr(deviceToken));
  }
  map.set('method', J.vStr(method));
  if (params !== null) {
    map.set('params', params);
  }
  return J.vObj(map).text();
}

class LivenessWatchdog {
  private identity: number = 0;
  private timer: number = -1;
  private probeId: string | null = null;
  private probeSequence: number = 0;
  private activeDecisiveTimeoutMs: number | null = null;
  private activeDecisiveMissedLimit: number = 1;
  private missedProbes: number = 0;
  private lastInboundAt: number = 0;
  private lastVoluntaryProbeAt: number | null = null;
  private lastDecisiveProbeAt: number | null = null;
  private readonly voluntaryProbeMinIntervalMs: number;
  private readonly sendProbe: (identity: number, id: string) => boolean;
  private readonly terminate: (identity: number) => void;
  private readonly isLinkBusy: ((framesArrivedDuringProbe: boolean, silentMs: number) => boolean) | null;

  constructor(voluntaryProbeMinIntervalMs: number,
    sendProbe: (identity: number, id: string) => boolean,
    terminate: (identity: number) => void,
    isLinkBusy: ((framesArrivedDuringProbe: boolean, silentMs: number) => boolean) | null) {
    this.voluntaryProbeMinIntervalMs = voluntaryProbeMinIntervalMs;
    this.sendProbe = sendProbe;
    this.terminate = terminate;
    this.isLinkBusy = isLinkBusy;
  }

  start(identity: number): void {
    this.resetSession(identity, Date.now());
    this.armIdle(identity, LIVENESS_IDLE_MS);
  }

  getLastInboundAt(): number {
    return this.lastInboundAt;
  }

  noteAuthenticatedInbound(identity: number): void {
    if (this.identity === identity) {
      this.lastInboundAt = Date.now();
    }
  }

  noteProbeReply(identity: number, id: string): void {
    if (this.identity === identity && this.probeId === id) {
      this.settleProbe(identity);
    }
  }

  probeNow(identity: number, decisiveTimeoutMs: number | null, decisiveMissedLimit: number = 1): void {
    this.requestProbe(identity, decisiveTimeoutMs, false, decisiveMissedLimit);
  }

  probeAfterBackground(identity: number, decisiveTimeoutMs: number): void {
    this.requestProbe(identity, decisiveTimeoutMs, true, 1);
  }

  probeCurrentDecisively(): void {
    const identity = this.identity;
    const decisiveRunning = this.probeId !== null && this.activeDecisiveTimeoutMs !== null;
    if (identity !== 0 && !decisiveRunning &&
      Date.now() - this.lastInboundAt >= DECISIVE_PROBE_TIMEOUT_MS) {
      this.startProbe(identity, DECISIVE_PROBE_TIMEOUT_MS, 1);
    }
  }

  stop(identity: number): void {
    if (this.identity === identity) {
      this.resetSession(0, 0);
    }
  }

  private requestProbe(identity: number, decisiveTimeoutMs: number | null, afterBackground: boolean,
    decisiveMissedLimit: number): void {
    const decisive = decisiveTimeoutMs !== null;
    if (this.identity !== identity) {
      return;
    }
    const decisiveRunning = this.activeDecisiveTimeoutMs !== null;
    if (this.probeId !== null && (!decisive || decisiveRunning)) {
      if (afterBackground && decisiveRunning) {
        this.activeDecisiveMissedLimit = Math.min(this.activeDecisiveMissedLimit, decisiveMissedLimit);
        const activeTimeout = this.activeDecisiveTimeoutMs;
        if (decisiveTimeoutMs !== null && activeTimeout !== null && decisiveTimeoutMs < activeTimeout) {
          this.startProbe(identity, decisiveTimeoutMs, this.activeDecisiveMissedLimit);
        }
      }
      return;
    }
    const now = Date.now();
    const minIntervalMs = decisive
      ? Math.min(this.voluntaryProbeMinIntervalMs, decisiveTimeoutMs === null ? 0 : decisiveTimeoutMs)
      : this.voluntaryProbeMinIntervalMs;
    const lastProbeAt = decisive ? this.lastDecisiveProbeAt : this.lastVoluntaryProbeAt;
    let recentAt: number | null = lastProbeAt;
    if (!decisive && this.lastInboundAt > 0) {
      const lastProbe = lastProbeAt === null ? 0 : lastProbeAt;
      recentAt = Math.max(this.lastInboundAt, lastProbe);
    }
    const recent = recentAt !== null && now >= recentAt && now - recentAt < minIntervalMs;
    if (!afterBackground && this.probeId === null && recent && recentAt !== null) {
      if (decisive) {
        this.clearActiveTimer();
        const delay = Math.max(1, minIntervalMs - (now - recentAt));
        this.timer = setTimeout(() => {
          this.timer = -1;
          this.requestProbe(identity, decisiveTimeoutMs, false, decisiveMissedLimit);
        }, delay);
      }
      return;
    }
    this.lastVoluntaryProbeAt = now;
    if (decisive) {
      this.lastDecisiveProbeAt = now;
      this.missedProbes = 0;
    }
    this.startProbe(identity, decisiveTimeoutMs, decisiveMissedLimit);
  }

  private resetSession(identity: number, lastInboundAt: number): void {
    this.clearActiveTimer();
    this.identity = identity;
    this.probeId = null;
    this.activeDecisiveTimeoutMs = null;
    this.missedProbes = 0;
    this.lastInboundAt = lastInboundAt;
    this.lastVoluntaryProbeAt = null;
    this.lastDecisiveProbeAt = null;
  }

  private settleProbe(identity: number): void {
    this.missedProbes = 0;
    this.probeId = null;
    this.armIdle(identity, LIVENESS_IDLE_MS);
  }

  private armIdle(identity: number, delayMs: number): void {
    this.clearActiveTimer();
    this.timer = setTimeout(() => {
      this.timer = -1;
      if (this.identity !== identity) {
        return;
      }
      const idleMs = Date.now() - this.lastInboundAt;
      if (idleMs < LIVENESS_IDLE_MS) {
        this.armIdle(identity, Math.max(1, LIVENESS_IDLE_MS - Math.max(0, idleMs)));
      } else {
        this.startProbe(identity, null, 1);
      }
    }, delayMs);
  }

  private startProbe(identity: number, decisiveTimeoutMs: number | null, decisiveMissedLimit: number): void {
    if (this.identity !== identity) {
      return;
    }
    this.clearActiveTimer();
    this.probeSequence++;
    this.probeId = `${LIVENESS_REQUEST_ID_PREFIX}${this.probeSequence}`;
    this.activeDecisiveTimeoutMs = decisiveTimeoutMs;
    this.activeDecisiveMissedLimit = decisiveMissedLimit;
    const sentAt = Date.now();
    let sent = false;
    try {
      sent = this.sendProbe(identity, this.probeId);
    } catch (e) {
      sent = false;
    }
    if (!sent) {
      this.terminateCurrent(identity, 'probe-send-failed', MISSED_PROBE_LIMIT);
      return;
    }
    const timeoutMs = decisiveTimeoutMs === null ? LIVENESS_PROBE_TIMEOUT_MS : decisiveTimeoutMs;
    this.timer = setTimeout(() => {
      this.handleProbeTimeout(identity, sentAt, decisiveTimeoutMs);
    }, timeoutMs);
  }

  private handleProbeTimeout(identity: number, sentAt: number, decisiveTimeoutMs: number | null): void {
    this.timer = -1;
    if (this.identity !== identity) {
      return;
    }
    const timeoutMs = decisiveTimeoutMs === null ? LIVENESS_PROBE_TIMEOUT_MS : decisiveTimeoutMs;
    const elapsedMs = Date.now() - sentAt;
    if (elapsedMs < 0 || elapsedMs > Math.max(timeoutMs * 1.5, timeoutMs + 2_000)) {
      this.startProbe(identity, decisiveTimeoutMs, this.activeDecisiveMissedLimit);
      return;
    }
    if (decisiveTimeoutMs !== null && this.lastInboundAt > sentAt) {
      const heardAt = this.lastInboundAt;
      this.timer = setTimeout(() => {
        this.handleProbeTimeout(identity, heardAt, decisiveTimeoutMs);
      }, Math.max(1, heardAt + decisiveTimeoutMs - Date.now()));
      return;
    }
    let busy = false;
    if (decisiveTimeoutMs === null && this.isLinkBusy !== null) {
      busy = this.isLinkBusy(this.lastInboundAt > sentAt, Date.now() - this.lastInboundAt);
    }
    if (busy) {
      this.settleProbe(identity);
      return;
    }
    this.missedProbes++;
    const missedProbeLimit = decisiveTimeoutMs === null ? MISSED_PROBE_LIMIT : this.activeDecisiveMissedLimit;
    if (this.missedProbes >= missedProbeLimit) {
      this.terminateCurrent(identity, 'probe-timeout', missedProbeLimit);
      return;
    }
    this.startProbe(identity, decisiveTimeoutMs, this.activeDecisiveMissedLimit);
  }

  private terminateCurrent(identity: number, reason: string, missedProbeLimit: number): void {
    if (this.identity !== identity) {
      return;
    }
    this.clearActiveTimer();
    this.identity = 0;
    this.probeId = null;
    this.terminate(identity);
  }

  private clearActiveTimer(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }
}

class ReconnectSchedule {
  private readonly tailnetEndpoint: boolean;
  private readonly openConnection: () => void;
  private readonly rejectConnectWaiters: (reason: string) => void;
  private attempt: number = 0;
  private connectedOnce: boolean = false;
  private timer: number = -1;
  private networkBurstStartedAt: number | null = null;
  private networkFollowUpUsed: boolean = false;
  private networkFollowUpTimer: number = -1;
  private networkTrailingTimer: number = -1;
  private expeditedDial: string | null = null;
  private lastDormantResumeAt: number | null = null;
  private lastAppResumeAt: number | null = null;

  constructor(tailnetEndpoint: boolean, previouslyConnected: boolean, openConnection: () => void,
    rejectConnectWaiters: (reason: string) => void) {
    this.tailnetEndpoint = tailnetEndpoint;
    this.connectedOnce = previouslyConnected;
    this.openConnection = openConnection;
    this.rejectConnectWaiters = rejectConnectWaiters;
  }

  getAttempt(): number {
    return this.attempt;
  }

  authenticated(): void {
    this.attempt = 0;
    this.connectedOnce = true;
    this.lastAppResumeAt = null;
    this.networkBurstStartedAt = null;
    this.networkFollowUpUsed = false;
    this.expeditedDial = null;
    this.clearNetworkTimers();
  }

  noteConnectedAppResume(): void {
    this.lastAppResumeAt = Date.now();
  }

  clearConnectedAppResume(): void {
    this.lastAppResumeAt = null;
  }

  consumeImmediateResumeRedial(): boolean {
    if (AppLifecycle.isOutsideForeground() || this.lastAppResumeAt === null || this.attempt > 0 ||
      Date.now() - this.lastAppResumeAt > DIRECT_RESUME_IMMEDIATE_REDIAL_WINDOW_MS) {
      return false;
    }
    this.lastAppResumeAt = null;
    return true;
  }

  schedule(): void {
    if (AppLifecycle.isInBackground()) {
      this.clearBackoff();
      return;
    }
    const retryDelay = RECONNECT_DELAYS[Math.min(this.attempt, RECONNECT_DELAYS.length - 1)];
    const exhausted = this.attempt >= RPC_RECONNECT_ATTEMPT_LIMIT;
    const expeditedDial = this.expeditedDial;
    this.expeditedDial = null;
    this.attempt = Math.min(this.attempt + 1, RPC_RECONNECT_ATTEMPT_LIMIT);
    const dormant = this.isDormant();
    const retrySoon = expeditedDial === 'first-network-hint' && !dormant;
    const slow = (exhausted || dormant) && !retrySoon;
    const backoffMs = dormant
      ? DORMANT_TAILNET_RETRY_MS
      : (exhausted ? TRICKLE_RECONNECT_DELAY_MS : retryDelay);
    const delayMs = retrySoon ? Math.min(NETWORK_FIRST_RETRY_DELAY_MS, backoffMs) : backoffMs;
    if (slow) {
      this.rejectConnectWaiters('Connection retry limit reached');
    }
    this.armBackoff(delayMs);
  }

  canRetryFromHint(reason: string, dialAgeMs: number): boolean {
    if (reason === FOREGROUND_FOCUS || !this.isDormant()) {
      return true;
    }
    if (AppLifecycle.isOutsideForeground()) {
      return false;
    }
    if (reason === FOREGROUND_APP_RESUME) {
      const lastResume = this.lastDormantResumeAt;
      return lastResume === null || Date.now() - lastResume >= DORMANT_TAILNET_MIN_RETRY_MS;
    }
    return dialAgeMs >= DORMANT_TAILNET_MIN_RETRY_MS;
  }

  retryAfterNetworkHint(retry: (followUp: boolean) => void, waitingInBackoff: boolean): void {
    if (AppLifecycle.isInBackground()) {
      return;
    }
    const now = Date.now();
    const burstStart = this.networkBurstStartedAt;
    if (burstStart === null || now < burstStart || now - burstStart >= NETWORK_HINT_QUIET_MS) {
      this.startNetworkBurst(now, retry);
    } else if (!this.networkFollowUpUsed && !this.isDormant()) {
      this.networkFollowUpUsed = true;
      this.armNetworkFollowUp(retry);
    } else if (waitingInBackoff && this.networkFollowUpTimer < 0 && this.networkTrailingTimer < 0 &&
      !this.isDormant()) {
      this.networkTrailingTimer = setTimeout(() => {
        this.networkTrailingTimer = -1;
        if (!AppLifecycle.isInBackground() && !this.isDormant()) {
          this.startNetworkBurst(Date.now(), retry);
        }
      }, Math.max(0, NETWORK_HINT_QUIET_MS - (now - burstStart)));
    }
  }

  noteAppResume(fromBackoff: boolean): void {
    if (this.connectedOnce || (!this.tailnetEndpoint && fromBackoff)) {
      this.attempt = 0;
    }
    if (!this.isDormant()) {
      this.networkBurstStartedAt = null;
      this.networkFollowUpUsed = false;
      this.clearNetworkTimers();
    }
  }

  redialNow(reason: string, followUp: boolean): void {
    this.clearBackoff();
    const firstNetworkHint = reason === FOREGROUND_NETWORK_CHANGE && !followUp;
    this.expeditedDial = firstNetworkHint ? 'first-network-hint' : 'other';
    if (reason === FOREGROUND_APP_RESUME && this.isDormant()) {
      this.lastDormantResumeAt = Date.now();
    }
    this.openConnection();
  }

  cancel(): void {
    this.networkBurstStartedAt = null;
    this.clearBackoff();
    this.clearNetworkTimers();
  }

  private isDormant(): boolean {
    return this.tailnetEndpoint && !this.connectedOnce && this.attempt >= RPC_RECONNECT_ATTEMPT_LIMIT;
  }

  private startNetworkBurst(now: number, retry: (followUp: boolean) => void): void {
    this.networkBurstStartedAt = now;
    this.clearNetworkTimers();
    this.networkFollowUpUsed = false;
    retry(false);
    if (this.networkBurstStartedAt === now && !AppLifecycle.isInBackground() && !this.isDormant()) {
      this.armNetworkFollowUp(retry);
    }
  }

  private armNetworkFollowUp(retry: (followUp: boolean) => void): void {
    if (this.networkFollowUpTimer >= 0) {
      clearTimeout(this.networkFollowUpTimer);
    }
    this.networkFollowUpTimer = setTimeout(() => {
      this.networkFollowUpTimer = -1;
      if (!AppLifecycle.isInBackground() && !this.isDormant()) {
        retry(true);
      }
    }, NETWORK_FOLLOW_UP_STALE_DIAL_AGE_MS);
  }

  private clearBackoff(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }

  private armBackoff(delayMs: number): void {
    this.timer = setTimeout(() => {
      this.timer = -1;
      if (AppLifecycle.isInBackground()) {
        return;
      }
      if (this.isDormant() && AppLifecycle.isOutsideForeground()) {
        this.armBackoff(delayMs);
      } else {
        this.openConnection();
      }
    }, delayMs);
  }

  private clearNetworkTimers(): void {
    if (this.networkFollowUpTimer >= 0) {
      clearTimeout(this.networkFollowUpTimer);
      this.networkFollowUpTimer = -1;
    }
    if (this.networkTrailingTimer >= 0) {
      clearTimeout(this.networkTrailingTimer);
      this.networkTrailingTimer = -1;
    }
  }
}

interface SocketSessionCallbacks {
  onHandshakeStarted: () => void;
  onAuthenticated: (session: SocketSession) => void;
  onAuthRejected: (code: string | null, deviceId: string | null) => void;
  onRpcResponse: (session: SocketSession, response: RpcResponse) => void;
  onBinary: (session: SocketSession, bytes: Uint8Array) => void;
  onAnyInbound: (session: SocketSession, at: number) => void;
  onAuthenticatedInbound: (session: SocketSession) => void;
  onClosed: (session: SocketSession, closeCode: number | null) => void;
  onForcedClose: (session: SocketSession) => void;
  isCurrent: (session: SocketSession) => boolean;
}

class SocketSession {
  readonly id: number;
  private readonly serverPublicKeyB64: string;
  private readonly deviceToken: string;
  private readonly framingPolicy: FramingPolicy;
  private readonly callbacks: SocketSessionCallbacks;
  private readonly ws: WebSocketHandle;
  private framing: SocketCrypto | null = null;
  private framingKind: string | null = null;
  private readyAccepted: boolean = false;
  private authenticated: boolean = false;
  private opened: boolean = false;
  private closed: boolean = false;
  private connectTimer: number = -1;
  private handshakeTimer: number = -1;

  constructor(id: number, endpoint: string, serverPublicKeyB64: string, deviceToken: string,
    framingPolicy: FramingPolicy, callbacks: SocketSessionCallbacks) {
    this.id = id;
    this.serverPublicKeyB64 = serverPublicKeyB64;
    this.deviceToken = deviceToken;
    this.framingPolicy = framingPolicy;
    this.callbacks = callbacks;
    const wsEvents: WebSocketEvents = {
      onOpen: () => {
        this.handleOpen();
      },
      onText: (text: string) => {
        this.handleText(text);
      },
      onBinary: (bytes: Uint8Array) => {
        this.handleBinary(bytes);
      },
      onClose: (code: number) => {
        this.handleClose(code);
      },
      onError: (message: string) => {
      }
    };
    this.ws = new WebSocketHandle(endpoint, wsEvents);
    this.armConnectTimer();
  }

  getTranscriptHashB64(): string | null {
    const framing = this.framing;
    return framing === null ? null : framing.getTranscriptHashB64();
  }

  sendEncrypted(text: string): boolean {
    if (this.closed) {
      return false;
    }
    if (this.ws.isOpen() && this.framing !== null) {
      try {
        if (this.framing.sendText(text)) {
          return true;
        }
      } catch (e) {
        if (!this.callbacks.isCurrent(this)) {
          return true;
        }
        this.callbacks.onForcedClose(this);
        return false;
      }
    }
    if (this.authenticated && this.callbacks.isCurrent(this)) {
      this.callbacks.onForcedClose(this);
    }
    return false;
  }

  clearTimers(): void {
    this.clearConnectTimer();
    this.clearHandshakeTimer();
  }

  clearKey(): void {
    if (this.framing !== null) {
      this.framing.dispose();
      this.framing = null;
    }
  }

  close(): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.clearTimers();
    this.clearKey();
    this.ws.close();
  }

  private handleOpen(): void {
    if (this.closed || !this.callbacks.isCurrent(this)) {
      return;
    }
    this.clearConnectTimer();
    this.opened = true;
    this.callbacks.onHandshakeStarted();
    this.startHandshake();
  }

  private startHandshake(): void {
    const policy = this.framingPolicy;
    this.framingKind = policy.framingForNextDial();
    const kind = this.framingKind;
    const events: SocketCryptoEvents = {
      onReadyAccepted: () => {
        this.readyAccepted = true;
      },
      onAuthenticated: () => {
        this.clearHandshakeTimer();
        this.authenticated = true;
        if (kind === FRAMING_V2) {
          policy.noteV2Authenticated();
        }
        this.callbacks.onAuthenticated(this);
      },
      onText: (plaintext: string) => {
        if (this.callbacks.isCurrent(this)) {
          this.callbacks.onAuthenticatedInbound(this);
          this.deliverRpcText(plaintext);
        }
      },
      onBinary: (plaintext: Uint8Array) => {
        if (this.callbacks.isCurrent(this)) {
          this.callbacks.onAuthenticatedInbound(this);
          this.callbacks.onBinary(this, plaintext);
        }
      },
      onAuthRejected: (code: string | null, deviceId: string | null) => {
        if (this.closed || !this.callbacks.isCurrent(this)) {
          return;
        }
        this.clearHandshakeTimer();
        this.callbacks.onAuthRejected(code, deviceId);
      },
      onProtocolError: (message: string) => {
        if (!this.closed && this.callbacks.isCurrent(this)) {
          this.callbacks.onForcedClose(this);
        }
      }
    };
    const crypto = new SocketCrypto(this.serverPublicKeyB64, this.deviceToken, kind, events,
      (text: string) => {
        this.ws.send(text);
      }, () => {
        return policy.mayUseLegacy();
      });
    this.framing = crypto;
    try {
      crypto.start();
    } catch (e) {
      this.callbacks.onForcedClose(this);
      return;
    }
    this.armHandshakeTimer();
  }

  private handleText(text: string): void {
    if (this.closed || !this.callbacks.isCurrent(this)) {
      return;
    }
    this.callbacks.onAnyInbound(this, Date.now());
    if (this.framing !== null) {
      this.framing.handleText(text);
    }
  }

  private handleBinary(bytes: Uint8Array): void {
    if (this.closed || !this.callbacks.isCurrent(this)) {
      return;
    }
    this.callbacks.onAnyInbound(this, Date.now());
    if (this.framing !== null) {
      this.framing.handleBinary(bytes);
    }
  }

  private handleClose(code: number): void {
    if (this.closed) {
      return;
    }
    this.closed = true;
    this.clearTimers();
    if (!this.callbacks.isCurrent(this)) {
      return;
    }
    const classified = this.classifyClose(code);
    this.callbacks.onClosed(this, classified);
  }

  // Before v2 ready, old hosts answer 4001 to an unsupported hello; treat it as auth failure only after prior v2 proof.
  private classifyClose(code: number): number | null {
    if (this.framingKind !== FRAMING_V2 || this.readyAccepted || code !== UNAUTHORIZED_CLOSE_CODE) {
      return code;
    }
    const policy = this.framingPolicy;
    const countsAsAuthFailure = policy.helloRefusalIsAuthFailure();
    policy.noteV2HelloRefused();
    return countsAsAuthFailure ? code : null;
  }

  private deliverRpcText(plaintext: string): void {
    const parsed = J.parse(plaintext);
    if (parsed === null) {
      return;
    }
    const response = RpcResponse.parse(parsed);
    if (response === null) {
      return;
    }
    this.callbacks.onRpcResponse(this, response);
  }

  private armConnectTimer(): void {
    this.clearConnectTimer();
    this.connectTimer = setTimeout(() => {
      this.connectTimer = -1;
      if (!this.closed && !this.opened && this.callbacks.isCurrent(this)) {
        this.callbacks.onForcedClose(this);
      }
    }, CONNECT_TIMEOUT_MS);
  }

  private armHandshakeTimer(): void {
    this.clearHandshakeTimer();
    this.handshakeTimer = setTimeout(() => {
      this.handshakeTimer = -1;
      if (!this.closed && !this.authenticated && this.callbacks.isCurrent(this)) {
        this.callbacks.onForcedClose(this);
      }
    }, HANDSHAKE_DEADLINE_MS);
  }

  private clearConnectTimer(): void {
    if (this.connectTimer >= 0) {
      clearTimeout(this.connectTimer);
      this.connectTimer = -1;
    }
  }

  private clearHandshakeTimer(): void {
    if (this.handshakeTimer >= 0) {
      clearTimeout(this.handshakeTimer);
      this.handshakeTimer = -1;
    }
  }
}

export class RpcClient {
  private readonly endpoint: string;
  private readonly deviceToken: string;
  private readonly serverPublicKeyB64: string;
  private readonly tailnetEndpoint: boolean;
  private readonly framingPolicy: FramingPolicy;
  private readonly reconnect: ReconnectSchedule;
  private readonly liveness: LivenessWatchdog;
  private readonly listeners: Array<(state: string) => void> = [];
  private readonly waiters: ConnectWaiter[] = [];
  private readonly pending = new Map<string, PendingRequest>();
  private readonly streams = new Map<string, StreamEntry>();
  private readonly terminalRouter = new TerminalStreamRouter();

  private state: string = STATE_DISCONNECTED;
  private lastConnectedAt: number | null = null;
  private lastInboundAt: number | null = null;
  private currentSession: SocketSession | null = null;
  private sessionSeq: number = 0;
  private dialStartedAt: number = 0;
  private requestCounter: number = 0;
  private authGeneration: number = 0;
  private rejectionCount: number = 0;
  private livenessSessionId: number = 0;
  private intentionallyClosed: boolean = false;
  private activeBrowserRequestId: string | null = null;
  private pendingBrowserRequestId: string | null = null;

  constructor(endpoint: string, deviceToken: string, serverPublicKeyB64: string, options?: RpcConnectOptions) {
    const opts = options === undefined ? new RpcConnectOptions() : options;
    this.endpoint = endpoint;
    this.deviceToken = deviceToken;
    this.serverPublicKeyB64 = serverPublicKeyB64;
    this.tailnetEndpoint = isTailscaleEndpoint(endpoint);
    const store: E2EEV2LatchStore = opts.latchStore === null ? defaultLatchStore() : opts.latchStore;
    this.framingPolicy = new FramingPolicy(serverPublicKeyB64, store);
    if (opts.onStateChange !== null) {
      this.listeners.push(opts.onStateChange);
    }
    this.reconnect = new ReconnectSchedule(this.tailnetEndpoint, opts.previouslyConnected,
      () => {
        this.openConnection();
      },
      (reason: string) => {
        this.rejectWaiters(reason);
      });
    this.liveness = new LivenessWatchdog(DIRECT_FOREGROUND_PROBE_MIN_INTERVAL_MS,
      (identity: number, id: string): boolean => {
        return this.sendLivenessProbe(identity, id);
      },
      (identity: number): void => {
        if (identity === this.livenessSessionId) {
          const current = this.currentSession;
          if (current !== null && current.id === identity) {
            this.forceClose(current);
          }
        }
      },
      (framesArrivedDuringProbe: boolean, silentMs: number): boolean => {
        return framesArrivedDuringProbe;
      });
    this.openConnection();
  }

  getState(): string {
    return this.state;
  }

  getReconnectAttempt(): number {
    return this.reconnect.getAttempt();
  }

  getLastConnectedAt(): number | null {
    return this.lastConnectedAt;
  }

  getLastInboundAt(): number | null {
    const at = this.liveness.getLastInboundAt();
    return at > 0 ? at : null;
  }

  getTranscriptHashB64(): string | null {
    const session = this.currentSession;
    return session === null ? null : session.getTranscriptHashB64();
  }

  onStateChange(listener: (state: string) => void): () => void {
    this.listeners.push(listener);
    return () => {
      const idx = this.listeners.indexOf(listener);
      if (idx !== -1) {
        this.listeners.splice(idx, 1);
      }
    };
  }

  probeLivenessNow(): void {
    if (this.state === STATE_CONNECTED) {
      this.liveness.probeCurrentDecisively();
    }
  }

  notifyForeground(reason: string = FOREGROUND_FOCUS): void {
    if (this.intentionallyClosed) {
      return;
    }
    const state = this.state;
    if (state === STATE_CONNECTED) {
      const identity = this.livenessSessionId;
      if (identity !== 0 && reason === FOREGROUND_APP_RESUME) {
        this.reconnect.noteConnectedAppResume();
        this.liveness.probeAfterBackground(identity,
          this.tailnetEndpoint ? DECISIVE_PROBE_TIMEOUT_MS : LAN_RESUME_PROBE_TIMEOUT_MS);
      } else if (identity !== 0) {
        const networkChange = reason === FOREGROUND_NETWORK_CHANGE;
        this.liveness.probeNow(identity, networkChange ? DECISIVE_PROBE_TIMEOUT_MS : null,
          networkChange && this.tailnetEndpoint ? TAILNET_NETWORK_CHANGE_PROBE_LIMIT : 1);
      }
      return;
    }
    if (reason === FOREGROUND_NETWORK_CHANGE) {
      this.reconnect.retryAfterNetworkHint((followUp: boolean) => {
        this.retryConnection(reason, followUp);
      }, state === STATE_RECONNECTING);
    } else {
      this.retryConnection(reason, false);
    }
  }

  close(): void {
    this.intentionallyClosed = true;
    this.reconnect.cancel();
    const session = this.currentSession;
    if (session !== null) {
      session.clearTimers();
    }
    this.stopLiveness(null);
    if (session !== null) {
      session.close();
    }
    this.currentSession = null;
    if (session !== null) {
      session.clearKey();
    }
    this.publish(STATE_DISCONNECTED);
    this.rejectAllPending('Client closed', true);
  }

  async sendRequest(method: string, params?: J | null, options?: SendRequestOptions): Promise<RpcResponse> {
    const opts = options === undefined ? new SendRequestOptions() : options;
    const requestParams = params === undefined ? null : params;
    const wasConnected = this.state === STATE_CONNECTED;
    if (opts.failWhenDisconnected && !wasConnected) {
      throw new RpcError(`Not connected: ${method}`);
    }
    const startedAt = Date.now();
    await this.waitForConnected(opts.timeoutMs);
    let responseTimeoutMs = REQUEST_TIMEOUT_MS;
    if (opts.budgetSpansConnect && opts.timeoutMs !== null) {
      const deadline = startedAt + opts.timeoutMs;
      const minAck = Math.min(RPC_REQUEST_MIN_ACK_MS, deadline - startedAt);
      responseTimeoutMs = Math.max(minAck, deadline - Date.now());
    } else if (opts.responseTimeoutMs !== null) {
      responseTimeoutMs = opts.responseTimeoutMs;
    } else if (opts.timeoutMs !== null) {
      responseTimeoutMs = opts.timeoutMs;
    }
    if (opts.beforeSend !== null) {
      opts.beforeSend();
    }
    return this.sendConnectedRequest(method, requestParams, responseTimeoutMs, opts.envelope, opts.onFrameRefused);
  }

  subscribe(method: string, params: J | null, listener: (result: J) => void,
    options?: StreamSubscribeOptions): () => void {
    const opts = options === undefined ? new StreamSubscribeOptions() : options;
    const id = this.nextId();
    const stream = new StreamEntry();
    stream.id = id;
    stream.method = method;
    stream.params = params;
    stream.listener = listener;
    stream.onBinaryFrame = opts.onBinaryFrame;
    stream.holdReplay = opts.holdReplay;
    stream.envelope = opts.envelope;
    this.streams.set(id, stream);
    if (method === 'browser.screencast') {
      this.replaceBrowserStream(id);
    }
    if (this.state === STATE_CONNECTED) {
      if (this.sendStreamFrame(id, stream)) {
        stream.sent = true;
      } else {
        this.finishStream(id, stream, this.streamError('Connection interrupted', null));
      }
    }
    return () => {
      this.disposeStream(id);
    };
  }

  updateTerminalSubscriptionViewport(terminal: string, cols: number, rows: number): void {
    const viewportMap = new Map<string, J>();
    viewportMap.set('cols', J.vNum(cols));
    viewportMap.set('rows', J.vNum(rows));
    const viewport = J.vObj(viewportMap);
    this.streams.forEach((stream: StreamEntry) => {
      if (stream.method !== 'terminal.subscribe' || stream.params === null || !stream.params.isObj()) {
        return;
      }
      if (stream.params.str('terminal') !== terminal) {
        return;
      }
      const map = new Map<string, J>();
      stream.params.asObject()?.forEach((v: J, k: string) => {
        if (k !== 'viewport') {
          map.set(k, v);
        }
      });
      map.set('viewport', viewport);
      stream.params = J.vObj(map);
    });
  }

  private publish(next: string): void {
    if (this.state === next) {
      return;
    }
    this.state = next;
    if (next === STATE_CONNECTED) {
      this.lastConnectedAt = Date.now();
      this.resolveWaiters();
    } else if (next === STATE_DISCONNECTED || next === STATE_AUTH_FAILED) {
      this.rejectWaiters(next === STATE_AUTH_FAILED ? AUTH_REJECTED : 'Connection closed');
    }
    const snapshot = this.listeners.slice();
    for (const listener of snapshot) {
      listener(next);
    }
  }

  private waitForConnected(timeoutMs: number | null): Promise<void> {
    if (this.state === STATE_CONNECTED) {
      return Promise.resolve();
    }
    if (this.intentionallyClosed) {
      return new Promise<void>((resolve: () => void, reject: (e: Error) => void) => {
        reject(new RpcError('Client closed'));
      });
    }
    if (this.state === STATE_RECONNECTING && this.reconnect.getAttempt() >= RPC_RECONNECT_ATTEMPT_LIMIT) {
      return new Promise<void>((resolve: () => void, reject: (e: Error) => void) => {
        reject(new RpcError('Connection retry limit reached'));
      });
    }
    return new Promise<void>((resolve: () => void, reject: (e: Error) => void) => {
      const waiter = new ConnectWaiter();
      waiter.resolveFn = () => {
        resolve();
      };
      waiter.rejectFn = (error: Error) => {
        reject(error);
      };
      if (timeoutMs !== null) {
        waiter.timer = setTimeout(() => {
          waiter.timer = -1;
          const idx = this.waiters.indexOf(waiter);
          if (idx !== -1) {
            this.waiters.splice(idx, 1);
          }
          reject(new RpcError('Timed out while connecting to the remote AICloud runtime.'));
        }, Math.max(0, timeoutMs));
      }
      this.waiters.push(waiter);
    });
  }

  private resolveWaiters(): void {
    const waiters = this.waiters.splice(0, this.waiters.length);
    for (const waiter of waiters) {
      if (waiter.timer >= 0) {
        clearTimeout(waiter.timer);
        waiter.timer = -1;
      }
      waiter.resolveFn();
    }
  }

  private rejectWaiters(reason: string): void {
    const waiters = this.waiters.splice(0, this.waiters.length);
    for (const waiter of waiters) {
      if (waiter.timer >= 0) {
        clearTimeout(waiter.timer);
        waiter.timer = -1;
      }
      waiter.rejectFn(new RpcError(reason));
    }
  }

  private openConnection(): void {
    if (this.intentionallyClosed) {
      return;
    }
    this.publish(STATE_CONNECTING);
    this.dialStartedAt = Date.now();
    this.sessionSeq++;
    const id = this.sessionSeq;
    const callbacks: SocketSessionCallbacks = {
      onHandshakeStarted: () => {
        this.publish(STATE_HANDSHAKING);
      },
      onAuthenticated: (session: SocketSession) => {
        this.handleAuthenticated(session);
      },
      onAuthRejected: (code: string | null, deviceId: string | null) => {
        this.rejectAuth(AUTH_REJECTED);
      },
      onRpcResponse: (session: SocketSession, response: RpcResponse) => {
        this.handleRpcResponse(session, response);
      },
      onBinary: (session: SocketSession, bytes: Uint8Array) => {
        if (this.currentSession === session) {
          this.handleBinary(bytes);
        }
      },
      onAnyInbound: (session: SocketSession, at: number) => {
        this.lastInboundAt = at;
      },
      onAuthenticatedInbound: (session: SocketSession) => {
        this.liveness.noteAuthenticatedInbound(session.id);
      },
      onClosed: (session: SocketSession, closeCode: number | null) => {
        this.handleSessionClose(session, closeCode, true);
      },
      onForcedClose: (session: SocketSession) => {
        this.forceClose(session);
      },
      isCurrent: (session: SocketSession) => {
        return this.currentSession === session;
      }
    };
    this.currentSession = new SocketSession(id, this.endpoint, this.serverPublicKeyB64,
      this.deviceToken, this.framingPolicy, callbacks);
  }

  private handleAuthenticated(session: SocketSession): void {
    this.livenessSessionId = session.id;
    this.liveness.start(session.id);
    this.authGeneration++;
    const generation = this.authGeneration;
    void this.negotiateCapabilities(session, generation);
  }

  private async negotiateCapabilities(session: SocketSession, generation: number): Promise<void> {
    try {
      await this.settleCapabilities(session, generation);
      if (!this.isAuthCurrent(session, generation)) {
        return;
      }
      this.reconnect.authenticated();
      this.rejectionCount = 0;
      this.publish(STATE_CONNECTED);
      this.replayStreamsAfterAuthentication();
    } catch (e) {
      if (!this.isAuthCurrent(session, generation)) {
        return;
      }
      this.forceClose(session);
    }
  }

  private async settleCapabilities(session: SocketSession, generation: number): Promise<void> {
    let response: RpcResponse;
    try {
      response = await this.sendCapabilityUpdate(session, generation);
    } catch (e) {
      if (isDeliveryUnknownError(e as Object)) {
        return;
      }
      throw e as Error;
    }
    if (!response.ok && response.errorCode === 'phone_pass_required') {
      throw new RpcError(response.errorCode);
    }
  }

  private sendCapabilityUpdate(session: SocketSession, generation: number): Promise<RpcResponse> {
    if (!this.isAuthCurrent(session, generation)) {
      return new Promise<RpcResponse>((resolve: (r: RpcResponse) => void, reject: (e: Error) => void) => {
        reject(new RpcError('connection replaced'));
      });
    }
    const caps: J[] = [];
    for (const capability of MOBILE_RUNTIME_CLIENT_CAPABILITIES) {
      caps.push(J.vStr(capability));
    }
    const paramsMap = new Map<string, J>();
    paramsMap.set('clientCapabilities', J.vArr(caps));
    return this.sendConnectedRequest(MOBILE_RUNTIME_CLIENT_CAPABILITY_UPDATE_METHOD, J.vObj(paramsMap),
      CAPABILITY_UPDATE_TIMEOUT_MS, null, null);
  }

  private isAuthCurrent(session: SocketSession, generation: number): boolean {
    return this.currentSession === session && this.authGeneration === generation;
  }

  private sendConnectedRequest(method: string, params: J | null, timeoutMs: number, envelope: J | null,
    onFrameRefused: (() => void) | null): Promise<RpcResponse> {
    const id = this.nextId();
    return new Promise<RpcResponse>((resolve: (reply: RpcResponse) => void, reject: (error: Error) => void) => {
      const pending = new PendingRequest();
      let timer = -1;
      pending.resolveFn = (reply: RpcResponse) => {
        if (timer >= 0) {
          clearTimeout(timer);
          timer = -1;
        }
        resolve(reply);
      };
      pending.rejectFn = (error: Error) => {
        if (timer >= 0) {
          clearTimeout(timer);
          timer = -1;
        }
        reject(error);
      };
      timer = setTimeout(() => {
        timer = -1;
        this.pending.delete(id);
        reject(new RpcError(`Request timed out: ${method}`, true));
      }, timeoutMs);
      this.pending.set(id, pending);
      if (!this.sendFrame(id, method, params, envelope)) {
        this.pending.delete(id);
        if (timer >= 0) {
          clearTimeout(timer);
          timer = -1;
        }
        if (onFrameRefused !== null) {
          onFrameRefused();
        }
        reject(new RpcError('Connection interrupted'));
      }
    });
  }

  private sendFrame(id: string, method: string, params: J | null, envelope: J | null): boolean {
    const session = this.currentSession;
    if (session === null) {
      return false;
    }
    const text = buildWireRequestText(id, method, params, envelope, this.deviceToken);
    return session.sendEncrypted(text);
  }

  private resolvePending(response: RpcResponse): boolean {
    const pending = this.pending.get(response.id);
    if (pending === undefined) {
      return false;
    }
    this.pending.delete(response.id);
    pending.resolveFn(response);
    return true;
  }

  private rejectAllPending(reason: string, deliveryUnknown: boolean): void {
    const entries: PendingRequest[] = [];
    this.pending.forEach((pending: PendingRequest) => {
      entries.push(pending);
    });
    this.pending.clear();
    const error = new RpcError(reason, deliveryUnknown);
    for (const pending of entries) {
      pending.rejectFn(error);
    }
  }

  private handleRpcResponse(session: SocketSession, response: RpcResponse): void {
    if (this.currentSession !== session) {
      return;
    }
    if (response.id.startsWith(LIVENESS_REQUEST_ID_PREFIX)) {
      this.reconnect.clearConnectedAppResume();
      this.liveness.noteProbeReply(session.id, response.id);
      return;
    }
    if (!response.ok && response.errorCode === 'unauthorized') {
      this.resolvePending(response);
      this.rejectAuth(AUTH_REJECTED);
      return;
    }
    if (!this.handleStreamResponse(response)) {
      this.resolvePending(response);
    }
  }

  private handleBinary(bytes: Uint8Array): void {
    const frame = decodeScreencastFrame(bytes);
    if (frame !== null) {
      this.handleBrowserFrame(frame);
      return;
    }
    this.terminalRouter.handle(bytes);
  }

  private handleBrowserFrame(frame: ScreencastFrame): void {
    if (this.activeBrowserRequestId === null) {
      return;
    }
    const stream = this.streams.get(this.activeBrowserRequestId);
    if (stream === undefined || stream.cancelled || stream.method !== 'browser.screencast') {
      return;
    }
    const callback = stream.onBinaryFrame;
    if (callback !== null) {
      callback(frame);
    }
  }

  private rejectAuth(reason: string): void {
    this.stopLiveness(null);
    this.rejectionCount++;
    if (this.rejectionCount < AUTH_RETRY_BUDGET) {
      this.retryAuthentication(reason);
      return;
    }
    this.latchAuthenticationFailure(reason);
  }

  private retryAuthentication(reason: string): void {
    const closing = this.currentSession;
    this.currentSession = null;
    if (closing !== null) {
      closing.clearTimers();
      closing.clearKey();
    }
    this.markStreamsForReplay();
    this.rejectAllPending(reason, true);
    if (closing !== null) {
      closing.close();
    }
    this.publish(STATE_RECONNECTING);
    this.reconnect.schedule();
  }

  private latchAuthenticationFailure(reason: string): void {
    this.intentionallyClosed = true;
    this.reconnect.cancel();
    const session = this.currentSession;
    if (session !== null) {
      session.close();
    }
    this.currentSession = null;
    this.publish(STATE_AUTH_FAILED);
    this.rejectAllPending(reason, true);
  }

  private forceClose(session: SocketSession): void {
    if (this.currentSession === session) {
      this.handleSessionClose(session, null, true);
    }
    session.close();
  }

  private forceCloseWithSchedule(session: SocketSession, scheduleReconnect: boolean): void {
    if (this.currentSession === session) {
      this.handleSessionClose(session, null, scheduleReconnect);
    }
    session.close();
  }

  private handleSessionClose(session: SocketSession, closeCode: number | null, scheduleReconnect: boolean): void {
    if (this.currentSession !== session) {
      return;
    }
    session.clearTimers();
    session.clearKey();
    this.currentSession = null;
    this.markStreamsForReplay();
    this.stopLiveness(session);
    if (this.intentionallyClosed) {
      this.publish(STATE_DISCONNECTED);
      this.rejectAllPending('Connection closed', true);
      return;
    }
    if (closeCode === UNAUTHORIZED_CLOSE_CODE) {
      this.rejectAuth(AUTH_REJECTED);
      return;
    }
    const immediateResumeRedial = scheduleReconnect && this.reconnect.consumeImmediateResumeRedial();
    this.rejectAllPending('Connection interrupted', true);
    this.publish(STATE_RECONNECTING);
    if (immediateResumeRedial) {
      this.reconnect.redialNow(FOREGROUND_APP_RESUME, false);
    } else if (scheduleReconnect) {
      this.reconnect.schedule();
    }
  }

  private stopLiveness(session: SocketSession | null): void {
    if (this.livenessSessionId !== 0 && (session === null || this.livenessSessionId === session.id)) {
      this.liveness.stop(this.livenessSessionId);
      this.livenessSessionId = 0;
    }
  }

  private sendLivenessProbe(identity: number, id: string): boolean {
    if (this.state !== STATE_CONNECTED) {
      return false;
    }
    const session = this.currentSession;
    if (session === null || session.id !== identity) {
      return false;
    }
    const params = new Map<string, J>();
    params.set('probe', J.vBool(true));
    return this.sendFrame(id, 'status.get', J.vObj(params), null);
  }

  private retryConnection(reason: string, followUp: boolean): void {
    const state = this.state;
    const dialing = this.currentSession;
    const dialAgeMs = Date.now() - this.dialStartedAt;
    if (this.intentionallyClosed || !this.reconnect.canRetryFromHint(reason, dialAgeMs)) {
      return;
    }
    if (reason !== FOREGROUND_FOCUS && dialing !== null && isStaleForegroundDial(state, dialAgeMs, followUp)) {
      this.forceCloseWithSchedule(dialing, false);
    }
    const currentState = this.state;
    if (reason === FOREGROUND_APP_RESUME) {
      this.reconnect.noteAppResume(currentState === STATE_RECONNECTING);
    }
    if (currentState === STATE_RECONNECTING) {
      this.reconnect.redialNow(reason, followUp);
    }
  }

  private nextId(): string {
    this.requestCounter++;
    return `rpc-${this.requestCounter}-${Date.now()}`;
  }

  private sendStreamFrame(id: string, stream: StreamEntry): boolean {
    const session = this.currentSession;
    const sent = this.sendFrame(id, stream.method, stream.params, stream.envelope);
    return sent && this.currentSession === session;
  }

  private sendRpc(method: string, params: J, envelope: J | null): boolean {
    return this.sendFrame(this.nextId(), method, params, envelope);
  }

  private replayStreamsAfterAuthentication(): void {
    const ids: string[] = [];
    this.streams.forEach((stream: StreamEntry, id: string) => {
      ids.push(id);
    });
    for (const id of ids) {
      const stream = this.streams.get(id);
      if (stream === undefined) {
        continue;
      }
      if (stream.cancelled) {
        this.removeStream(id);
        continue;
      }
      if (stream.sent) {
        continue;
      }
      if (stream.method === 'browser.screencast') {
        this.pendingBrowserRequestId = id;
        this.activeBrowserRequestId = null;
      }
      this.terminalRouter.reset(id);
      const hold = stream.holdReplay;
      if (hold !== null && hold(() => {
        this.resendHeld(id, stream);
      })) {
        continue;
      }
      if (!this.replayStream(id, stream)) {
        break;
      }
    }
  }

  private resendHeld(id: string, stream: StreamEntry): void {
    if (this.streams.get(id) === stream && !stream.sent && !stream.cancelled &&
      this.state === STATE_CONNECTED) {
      this.replayStream(id, stream);
    }
  }

  private replayStream(id: string, stream: StreamEntry): boolean {
    stream.sent = this.sendStreamFrame(id, stream);
    if (!stream.sent) {
      this.markStreamsForReplay();
    }
    return stream.sent;
  }

  private markStreamsForReplay(): void {
    this.activeBrowserRequestId = null;
    this.pendingBrowserRequestId = null;
    this.streams.forEach((stream: StreamEntry, id: string) => {
      stream.sent = false;
      stream.receivedSnapshot = false;
      stream.subscriptionId = null;
      this.terminalRouter.reset(id);
    });
  }

  private handleStreamResponse(response: RpcResponse): boolean {
    if (response.ok && response.streaming) {
      this.handleStreamingResponse(response);
      return true;
    }
    const stream = this.streams.get(response.id);
    if (response.ok) {
      const result = response.result;
      if (stream !== undefined && result.str('type') === 'end') {
        this.finishStream(response.id, stream, result);
        return true;
      }
      if (stream !== undefined && result.str('type') === 'scrollback') {
        const listener = stream.listener;
        if (listener !== null) {
          listener(result);
        }
        return true;
      }
    }
    if (stream === undefined) {
      return false;
    }
    if (response.ok) {
      this.finishStream(response.id, stream,
        this.streamError('Streaming request ended before it was ready.', null));
    } else {
      this.finishStream(response.id, stream, this.streamError(response.errorMessage, response));
    }
    return true;
  }

  private handleStreamingResponse(response: RpcResponse): void {
    const stream = this.streams.get(response.id);
    if (stream === undefined) {
      return;
    }
    const result = response.result;
    const resultType = result.str('type');
    if (resultType === 'end') {
      this.finishStream(response.id, stream, result);
      return;
    }
    const recordedSnapshot = stream.method === 'session.tabs.subscribe' && resultType === 'snapshot';
    if (recordedSnapshot) {
      stream.receivedSnapshot = true;
    }
    if (recordedSnapshot && stream.cancelled) {
      this.disposeStream(response.id);
      return;
    }
    const subscriptionId = result.str('subscriptionId');
    if (resultType === 'ready' && subscriptionId !== null) {
      stream.subscriptionId = subscriptionId;
      if (stream.cancelled) {
        this.sendServerSubscriptionUnsubscribe(stream);
        this.removeStream(response.id);
        return;
      }
      if (stream.method === 'browser.screencast') {
        if (this.pendingBrowserRequestId !== response.id && this.activeBrowserRequestId !== response.id) {
          const params = new Map<string, J>();
          params.set('subscriptionId', J.vStr(subscriptionId));
          this.sendRpc('browser.screencast.unsubscribe', J.vObj(params), stream.envelope);
          this.removeStream(response.id);
          return;
        }
        this.pendingBrowserRequestId = null;
        this.activeBrowserRequestId = response.id;
      }
    }
    if (resultType === 'subscribed') {
      this.stripTerminalSubscribeIntent(stream);
    }
    const streamId = result.num('streamId');
    if (resultType === 'subscribed' && streamId !== null && stream.listener !== null) {
      this.terminalRouter.register(response.id, Math.trunc(streamId), stream.listener);
    }
    if (!stream.cancelled && stream.listener !== null) {
      stream.listener(result);
    }
  }

  private stripTerminalSubscribeIntent(stream: StreamEntry): void {
    if (stream.method !== 'terminal.subscribe' || stream.params === null || !stream.params.isObj() ||
      !stream.params.has('intent')) {
      return;
    }
    const map = new Map<string, J>();
    const source = stream.params.asObject();
    if (source !== null) {
      source.forEach((v: J, k: string) => {
        if (k !== 'intent') {
          map.set(k, v);
        }
      });
    }
    stream.params = J.vObj(map);
  }

  private finishStream(id: string, stream: StreamEntry, result: J): void {
    const listener = stream.cancelled ? null : stream.listener;
    this.removeStream(id);
    if (listener !== null) {
      listener(result);
    }
  }

  private streamError(message: string, error: RpcResponse | null): J {
    const map = new Map<string, J>();
    map.set('type', J.vStr('error'));
    map.set('message', J.vStr(message));
    if (error !== null) {
      const errMap = new Map<string, J>();
      errMap.set('code', J.vStr(error.errorCode));
      errMap.set('message', J.vStr(error.errorMessage));
      if (error.errorData !== null) {
        errMap.set('data', error.errorData);
      }
      map.set('error', J.vObj(errMap));
    }
    return J.vObj(map);
  }

  private disposeStream(id: string): void {
    const stream = this.streams.get(id);
    if (stream !== undefined) {
      stream.listener = null;
      stream.onBinaryFrame = null;
    }
    if (stream !== undefined && readyReleaseMethod(stream.method) !== null) {
      if (stream.method === 'browser.screencast') {
        this.clearBrowserRequest(id);
      }
      this.disposeServerSubscription(id, stream);
      return;
    }
    if (stream !== undefined && this.holdUnsubscribe(stream)) {
      return;
    }
    if (stream !== undefined && stream.sent) {
      const unsubscribe = buildRequestStreamUnsubscribe(stream.method, stream.params, id);
      if (unsubscribe !== null) {
        this.sendRpc(unsubscribe.method, unsubscribe.params, stream.envelope);
      }
    }
    this.removeStream(id);
  }

  private disposeServerSubscription(id: string, stream: StreamEntry): void {
    stream.cancelled = true;
    if (stream.subscriptionId !== null) {
      this.sendServerSubscriptionUnsubscribe(stream);
      this.removeStream(id);
    } else if (!stream.sent) {
      this.removeStream(id);
    }
  }

  private sendServerSubscriptionUnsubscribe(stream: StreamEntry): void {
    const subscriptionId = stream.subscriptionId;
    if (subscriptionId === null) {
      return;
    }
    const releaseMethod = readyReleaseMethod(stream.method);
    if (releaseMethod === null) {
      return;
    }
    const params = new Map<string, J>();
    params.set('subscriptionId', J.vStr(subscriptionId));
    this.sendRpc(releaseMethod, J.vObj(params), stream.envelope);
  }

  private holdUnsubscribe(stream: StreamEntry): boolean {
    if (stream.method === 'session.tabs.subscribe' && stream.sent && !stream.receivedSnapshot) {
      stream.cancelled = true;
      return true;
    }
    return false;
  }

  private replaceBrowserStream(id: string): void {
    if (this.activeBrowserRequestId !== null && this.activeBrowserRequestId !== id) {
      this.disposeStream(this.activeBrowserRequestId);
    }
    if (this.pendingBrowserRequestId !== null && this.pendingBrowserRequestId !== id) {
      this.disposeStream(this.pendingBrowserRequestId);
    }
    this.pendingBrowserRequestId = id;
    this.activeBrowserRequestId = null;
  }

  private removeStream(id: string): void {
    const stream = this.streams.get(id);
    this.streams.delete(id);
    this.clearBrowserRequest(id);
    this.terminalRouter.reset(id);
    if (stream !== undefined && stream.method === 'browser.screencast') {
      stream.cancelled = true;
    }
  }

  private clearBrowserRequest(id: string): void {
    if (this.activeBrowserRequestId === id) {
      this.activeBrowserRequestId = null;
    }
    if (this.pendingBrowserRequestId === id) {
      this.pendingBrowserRequestId = null;
    }
  }
}
