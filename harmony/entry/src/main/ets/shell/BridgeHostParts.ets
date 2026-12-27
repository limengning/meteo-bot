import { J } from '../core/Json';
import { RpcClient, RpcResponse, SendRequestOptions } from '../transport/RpcClient';
import {
  BridgeCapExceededError,
  BridgeClientMessage,
  BridgeConnectionSnapshot,
  BridgeHostDisposedError,
  BridgeNativeVerbRefusedError,
  BridgeSafeAreaInsets,
  readBridgeConnectionSnapshot
} from './BridgeTypes';
import {
  BridgeClientMessageView,
  BridgeConnectorLink,
  BridgeHostOptions,
  BridgeSessionBack
} from './BridgeHostContract';
import {
  BridgeNativeVerbServer,
  isBridgeNativeMethod,
  isPhoneOnlyNativeVerb
} from './BridgeNative';
import { BridgeHostSubscriptions } from './BridgeHostSubscriptions';
import {
  acceptsWorkspacePeerHref,
  acceptsWorkspacePeerRoute,
  BRIDGE_MAX_EXTERNAL_LINK_CHARS,
  BRIDGE_MAX_SUBSCRIPTIONS,
  bridgePendingRequestCap,
  cloneRoute,
  PageStorageHeld,
  pageMayWriteStorageKey,
  readBridgeExternalLinkUrl,
  readBridgeRouteUpdate,
  RouteInfo,
  validateRoute
} from './BridgeRouting';
import {
  bridgeDiagNavigateBackRefused,
  bridgeDiagNotifyRefused,
  bridgeDiagSimpleError,
  bridgeDiagStr,
  bridgeErrorResponseJ,
  BRIDGE_APP_INACTIVE_FRAME,
  parseMobileSessionAccessTarget,
  substituteBridgePageClientIdentity
} from './BridgeHostSupport';

export function bridgeJEquals(a: J | null, b: J | null): boolean {
  if (a === null || b === null) {
    return a === b;
  }
  if (a.kind !== b.kind) {
    return false;
  }
  if (a.kind === J.NULL) {
    return true;
  }
  if (a.kind === J.BOOL) {
    return a.b === b.b;
  }
  if (a.kind === J.NUM) {
    return a.n === b.n;
  }
  if (a.kind === J.STR) {
    return a.s === b.s;
  }
  if (a.kind === J.ARR) {
    if (a.a.length !== b.a.length) {
      return false;
    }
    for (let i = 0; i < a.a.length; i++) {
      const left = a.at(i);
      const right = b.at(i);
      if (left === null || right === null || !bridgeJEquals(left, right)) {
        return false;
      }
    }
    return true;
  }
  if (a.kind === J.OBJ) {
    if (a.o.size !== b.o.size) {
      return false;
    }
    let equal = true;
    a.o.forEach((value: J, key: string) => {
      if (!equal) {
        return;
      }
      const other = b.o.get(key);
      if (other === undefined || !bridgeJEquals(value, other)) {
        equal = false;
      }
    });
    return equal;
  }
  return false;
}

export function cloneSafeAreaInsets(insets: BridgeSafeAreaInsets): BridgeSafeAreaInsets {
  const out = new BridgeSafeAreaInsets();
  out.top = insets.top;
  out.left = insets.left;
  out.right = insets.right;
  out.bottom = insets.bottom;
  return out;
}

export function sameSafeAreaInsets(a: BridgeSafeAreaInsets, b: BridgeSafeAreaInsets): boolean {
  return a.top === b.top && a.left === b.left && a.right === b.right && a.bottom === b.bottom;
}

export function emptyPageGeometryJ(): J {
  const map = new Map<string, J>();
  map.set('occlusions', J.vArr());
  map.set('sideRail', J.vBool(false));
  return J.vObj(map);
}

export class BridgeHostRouteSeed {
  opened: RouteInfo | null = null;
  refused: boolean = false;
  safeAreaInsets: BridgeSafeAreaInsets | null = null;
  keyboardInset: number = 0;
  pageGeometry: J | null = null;
  foldDivision: J | null = null;
  terminalKeyRail: J | null = null;
  colorScheme: string = 'dark';
  uiLocale: string | null = null;
}

export class BridgeHostRouteState {
  private route: RouteInfo | null = null;
  private insets: BridgeSafeAreaInsets = new BridgeSafeAreaInsets();
  private keyboard: number = 0;
  private geometry: J = J.vObj();
  private fold: J | null = null;
  private rail: J = J.vArr();
  private scheme: string = 'dark';
  private locale: string | null = null;
  private readonly openIssueText: string;
  private readonly sendInit: () => void;
  private readonly onRefused: (issue: string) => void;

  constructor(args: BridgeHostRouteSeed, sendInit: () => void, onRefused: (issue: string) => void) {
    this.sendInit = sendInit;
    this.onRefused = onRefused;
    const parsed = args.opened === null ? null : validateRoute(args.opened);
    this.openIssueText = parsed === null ? 'unreadable-route' : 'unknown';
    this.route = parsed !== null && !args.refused ? parsed : null;
    this.insets = args.safeAreaInsets !== null ? cloneSafeAreaInsets(args.safeAreaInsets) :
      new BridgeSafeAreaInsets();
    this.keyboard = args.keyboardInset;
    this.geometry = args.pageGeometry !== null ? args.pageGeometry : emptyPageGeometryJ();
    this.fold = args.foldDivision;
    if (args.terminalKeyRail !== null && args.terminalKeyRail.isArr()) {
      this.rail = args.terminalKeyRail;
    } else {
      this.rail = J.vArr();
    }
    this.scheme = args.colorScheme;
    this.locale = args.uiLocale;
  }

  current(): RouteInfo | null {
    return this.route;
  }

  openIssue(): string {
    return this.openIssueText;
  }

  publish(next: RouteInfo | null, deliverable: boolean): void {
    const update = readBridgeRouteUpdate(this.route, next, deliverable);
    if (update.kind === 'refuse') {
      this.onRefused(update.issue);
      return;
    }
    this.route = update.route;
    if (update.kind === 'send') {
      this.sendInit();
    }
  }

  safeAreaInsets(): BridgeSafeAreaInsets {
    return cloneSafeAreaInsets(this.insets);
  }

  publishSafeAreaInsets(next: BridgeSafeAreaInsets, deliverable: boolean): void {
    if (sameSafeAreaInsets(this.insets, next)) {
      return;
    }
    this.insets = cloneSafeAreaInsets(next);
    if (deliverable) {
      this.sendInit();
    }
  }

  keyboardInset(): number {
    return this.keyboard;
  }

  publishKeyboardInset(next: number, deliverable: boolean): void {
    if (this.keyboard === next) {
      return;
    }
    this.keyboard = next;
    if (deliverable) {
      this.sendInit();
    }
  }

  pageGeometry(): J {
    return this.geometry;
  }

  publishPageGeometry(next: J, deliverable: boolean): void {
    if (bridgeJEquals(this.geometry, next)) {
      return;
    }
    this.geometry = next;
    if (deliverable) {
      this.sendInit();
    }
  }

  foldDivision(): J | null {
    return this.fold;
  }

  publishFoldDivision(next: J | null, deliverable: boolean): void {
    if (bridgeJEquals(this.fold, next)) {
      return;
    }
    this.fold = next;
    if (deliverable) {
      this.sendInit();
    }
  }

  terminalKeyRail(): J {
    return this.rail;
  }

  publishTerminalKeyRail(next: J, deliverable: boolean): void {
    if (bridgeJEquals(this.rail, next)) {
      return;
    }
    this.rail = next;
    if (deliverable) {
      this.sendInit();
    }
  }

  colorScheme(): string {
    return this.scheme;
  }

  publishColorScheme(next: string, deliverable: boolean): void {
    if (this.scheme === next) {
      return;
    }
    this.scheme = next;
    if (deliverable) {
      this.sendInit();
    }
  }

  uiLocale(): string | null {
    return this.locale;
  }

  publishUiLocale(next: string | null, deliverable: boolean): void {
    if (this.locale === next) {
      return;
    }
    this.locale = next;
    if (deliverable) {
      this.sendInit();
    }
  }
}

const GROUP_ROUTE_PATHNAME: RegExp = /^\/h\/[^/]+\/group\/[^/]+\/?$/;

function isRelayedGroupRoute(route: RouteInfo): boolean {
  const executionHost: string | null = route.params === null ? null :
    (route.params.get('executionHost') ?? null);
  return GROUP_ROUTE_PATHNAME.test(route.pathname) && executionHost !== null &&
    executionHost.length > 0 && executionHost !== 'local';
}

export class BridgePageReaderState {
  storageKeys: string[] | null = null;
  private storageWriteId: number = 0;
  connectionPathFrames: boolean = false;
  appInactiveFrames: boolean = false;
  appResumedFrames: boolean = false;
  connectorReturnFrames: boolean = false;
  private itemLinks: boolean | null = null;
  private relayedGroups: boolean | null = null;
  private workspacePeers: boolean | null = null;
  private readonly refuse: (issue: string) => void;

  constructor(previous: BridgeSessionBack | null, established: boolean, refuse: (issue: string) => void) {
    this.refuse = refuse;
    if (previous !== null) {
      this.storageKeys = previous.storageKeys === null ? null : previous.storageKeys.slice();
      this.storageWriteId = previous.storageWriteId;
      this.connectionPathFrames = previous.connectionPathFrames;
      this.appInactiveFrames = previous.appInactiveFrames;
      this.appResumedFrames = previous.appResumedFrames;
      this.connectorReturnFrames = previous.connectorReturnFrames;
      if (established) {
        this.itemLinks = previous.botItemLinks;
        this.relayedGroups = previous.relayedGroupRooms;
        this.workspacePeers = previous.workspacePeerRoutes;
      }
    } else if (established) {
      this.itemLinks = false;
      this.relayedGroups = false;
      this.workspacePeers = false;
    }
  }

  ready(message: BridgeClientMessage): void {
    this.storageKeys = message.storageKeys === null ? null : message.storageKeys.slice();
    this.connectionPathFrames = message.connectionPathFrames;
    this.appInactiveFrames = message.appInactiveFrames;
    this.appResumedFrames = message.appResumedFrames;
    this.connectorReturnFrames = message.connectorReturnFrames;
    this.itemLinks = message.botItemLinks;
    this.relayedGroups = message.relayedGroupRooms;
    this.workspacePeers = message.workspacePeerRoutes;
  }

  noteStorageWrite(message: BridgeClientMessage): void {
    if (message.name === 'storage' && message.data.has('writeId')) {
      const writeId = message.data.int('writeId');
      if (writeId !== null) {
        this.storageWriteId = writeId;
      }
    }
  }

  getStorageWriteId(): number {
    return this.storageWriteId;
  }

  reads(frameType: string): boolean {
    return frameType === BRIDGE_APP_INACTIVE_FRAME ? this.appInactiveFrames : this.appResumedFrames;
  }

  acceptsPeer(route: RouteInfo): boolean {
    const expected = route.params === null ? null : route.params.get('expectedPeerFingerprint');
    const open = route.params === null ? null : route.params.get('open');
    return acceptsWorkspacePeerRoute(expected === undefined ? null : expected,
      open === undefined ? null : open, this.workspacePeers === true);
  }

  forInit(routes: BridgeHostRouteState, clear: (key: string, value: string) => void): RouteInfo | null {
    const held = routes.current();
    if (held === null) {
      return null;
    }
    const route = this.forPage(held, clear);
    if (route !== held) {
      routes.publish(route, false);
    }
    return this.accepts(route) ? route : null;
  }

  forPage(route: RouteInfo, clear: (key: string, value: string) => void): RouteInfo {
    const open: string | null = route.params === null ? null :
      (route.params.get('open') ?? null);
    if (open === null || open.length === 0 || this.workspacePeers === null ||
      acceptsWorkspacePeerRoute(null, open, this.workspacePeers === true)) {
      return route;
    }
    clear('open', open);
    this.refuse(acceptsWorkspacePeerRoute(null, open, true) ? 'workspace-peer-open-unsupported' :
      'ambiguous-workspace-peer-route');
    const cloned = cloneRoute(route);
    if (cloned.params !== null) {
      cloned.params.delete('open');
    }
    return cloned;
  }

  accepts(route: RouteInfo): boolean {
    if (!this.acceptsPeer(route)) {
      if (this.workspacePeers !== null) {
        this.refuse('workspace-peer-routes-unsupported');
      }
      return false;
    }
    if (isRelayedGroupRoute(route)) {
      if (this.relayedGroups === null) {
        return false;
      }
      if (!this.relayedGroups) {
        this.refuse('relayed-group-rooms-unsupported');
        return false;
      }
    }
    const botItem: string | null = route.params === null ? null :
      (route.params.get('botItem') ?? null);
    if (botItem === null || botItem.length === 0 || parseMobileSessionAccessTarget(botItem) !== null) {
      return true;
    }
    if (this.itemLinks === null) {
      return false;
    }
    if (!this.itemLinks) {
      this.refuse('bot-item-links-unsupported');
      return false;
    }
    return true;
  }

  applyRetained(out: BridgeSessionBack): void {
    if (this.storageKeys !== null) {
      out.storageKeys = this.storageKeys.slice();
    }
    if (this.storageWriteId !== 0) {
      out.storageWriteId = this.storageWriteId;
    }
    if (this.connectionPathFrames) {
      out.connectionPathFrames = true;
    }
    if (this.appInactiveFrames) {
      out.appInactiveFrames = true;
    }
    if (this.appResumedFrames) {
      out.appResumedFrames = true;
    }
    if (this.connectorReturnFrames) {
      out.connectorReturnFrames = true;
    }
    if (this.itemLinks === true) {
      out.botItemLinks = true;
    }
    if (this.relayedGroups === true) {
      out.relayedGroupRooms = true;
    }
    if (this.workspacePeers === true) {
      out.workspacePeerRoutes = true;
    }
  }
}

export class BridgeVerdictHoldState {
  private readonly readHostStatus: (() => J | null) | null;
  private readonly sendError: (id: string, error: Object | null | undefined) => void;
  private readonly bypassesVerdict: ((message: BridgeClientMessageView) => boolean) | null;
  private openAtInit: boolean | null = null;
  private parked: BridgeClientMessage[] = [];
  private replays: Map<string, () => void> = new Map<string, () => void>();

  constructor(readHostStatus: (() => J | null) | null,
    sendError: (id: string, error: Object | null | undefined) => void,
    bypassesVerdict: ((message: BridgeClientMessageView) => boolean) | null) {
    this.readHostStatus = readHostStatus;
    this.sendError = sendError;
    this.bypassesVerdict = bypassesVerdict;
  }

  private isOpen(): boolean {
    return this.readHostStatus === null || this.readHostStatus() !== null;
  }

  private passes(): boolean {
    return this.isOpen() && this.parked.length === 0 && this.replays.size === 0;
  }

  private take(): BridgeClientMessage[] {
    const taken = this.parked;
    this.parked = [];
    return taken;
  }

  private bypasses(message: BridgeClientMessage): boolean {
    if (this.bypassesVerdict === null) {
      return false;
    }
    const view = new BridgeClientMessageView();
    view.type = message.type;
    view.id = message.id;
    view.method = message.method;
    return this.bypassesVerdict(view);
  }

  snapshot(client: RpcClient, state: string | null): BridgeConnectionSnapshot {
    const read = readBridgeConnectionSnapshot(client, state);
    if (read.state === 'connected' && !this.isOpen()) {
      read.state = 'handshaking';
    }
    return read;
  }

  admit(message: BridgeClientMessage): boolean {
    if (message.type === 'cancel') {
      let found = false;
      for (const held of this.parked) {
        if (held.id === message.id) {
          found = true;
          break;
        }
      }
      if (found) {
        const kept: BridgeClientMessage[] = [];
        for (const held of this.parked) {
          if (held.id !== message.id) {
            kept.push(held);
          }
        }
        this.parked = kept;
        return false;
      }
    }
    const desktopBound = message.type === 'request' || message.type === 'subscribe';
    if (!desktopBound || this.passes() || message.method === 'status.get' ||
      isPhoneOnlyNativeVerb(message.method) || this.bypasses(message)) {
      return true;
    }
    const cap = bridgePendingRequestCap(false);
    if (this.parked.length >= cap) {
      this.sendError(message.id, new BridgeCapExceededError('handshaking'));
    } else {
      this.parked.push(message);
    }
    return false;
  }

  holdReplay(id: string, resend: () => void): boolean {
    if (this.passes()) {
      return false;
    }
    this.replays.set(id, resend);
    return true;
  }

  publish(resendInit: () => void, dispatch: (message: BridgeClientMessage) => void): void {
    const nowOpen = this.isOpen();
    if (this.openAtInit === null || this.openAtInit !== nowOpen) {
      resendInit();
    }
    if (nowOpen) {
      const resends: (() => void)[] = [];
      this.replays.forEach((resend: () => void) => {
        resends.push(resend);
      });
      this.replays.clear();
      for (const resend of resends) {
        resend();
      }
      const taken = this.take();
      for (const message of taken) {
        dispatch(message);
      }
    }
  }

  releaseBypassing(dispatch: (message: BridgeClientMessage) => void): void {
    const leaving: BridgeClientMessage[] = [];
    const remaining: BridgeClientMessage[] = [];
    for (const message of this.parked) {
      if (this.bypasses(message)) {
        leaving.push(message);
      } else {
        remaining.push(message);
      }
    }
    this.parked = remaining;
    for (const message of leaving) {
      dispatch(message);
    }
  }

  settle(notify: boolean): void {
    this.replays.clear();
    const taken = this.take();
    for (const message of taken) {
      if (notify) {
        this.sendError(message.id, new BridgeHostDisposedError());
      }
    }
  }

  noteInit(): void {
    this.openAtInit = this.isOpen();
  }
}

export class BridgeHostFramesState {
  private readonly post: ((json: string) => Promise<void>) | null;
  private readonly isOpen: () => boolean;
  private readonly onDiagnostic: ((diagnostic: J) => void) | null;
  private postFailureReported: boolean = false;

  constructor(post: ((json: string) => Promise<void>) | null, isOpen: () => boolean,
    onDiagnostic: ((diagnostic: J) => void) | null) {
    this.post = post;
    this.isOpen = isOpen;
    this.onDiagnostic = onDiagnostic;
  }

  postJson(json: string): Promise<boolean> {
    if (!this.isOpen()) {
      return Promise.resolve(false);
    }
    const poster = this.post;
    if (poster === null) {
      return Promise.resolve(false);
    }
    let pending: Promise<void>;
    try {
      pending = poster(json);
    } catch (e) {
      this.reportPostFailure(e);
      return Promise.resolve(false);
    }
    return pending.then((): boolean => true, (error: Error): boolean => {
      this.reportPostFailure(error);
      return false;
    });
  }

  sendJson(json: string): void {
    this.postJson(json).catch((e: Error): void => {
    });
  }

  sendJ(frame: J): void {
    this.sendJson(frame.text());
  }

  sendError(id: string, error: Object | null | undefined): void {
    this.sendJson(bridgeErrorResponseJ(id, error).text());
  }

  private reportPostFailure(error: Object | null | undefined): void {
    if (this.postFailureReported) {
      return;
    }
    this.postFailureReported = true;
    if (this.onDiagnostic !== null) {
      this.onDiagnostic(bridgeDiagSimpleError('post-failed', error));
    }
  }
}

export class BridgeHostBackState {
  private readonly sendJ: (frame: J) => void;
  private readonly deliverable: () => boolean;
  private readonly onClaim: (claimed: boolean) => void;
  private claimed: boolean = false;

  constructor(sendJ: (frame: J) => void, deliverable: () => boolean,
    onClaim: (claimed: boolean) => void, established: BridgeSessionBack | null) {
    this.sendJ = sendJ;
    this.deliverable = deliverable;
    this.onClaim = onClaim;
    this.claimed = established !== null && established.claimed;
  }

  drop(): void {
    if (!this.claimed) {
      return;
    }
    this.claimed = false;
    this.onClaim(false);
  }

  readReady(): void {
    this.drop();
  }

  readClaim(next: boolean): void {
    if (next === this.claimed) {
      return;
    }
    this.claimed = next;
    this.onClaim(next);
  }

  send(): boolean {
    if (!this.deliverable()) {
      return false;
    }
    const map = new Map<string, J>();
    map.set('v', J.vNum(1));
    map.set('type', J.vStr('back'));
    this.sendJ(J.vObj(map));
    return true;
  }

  readInto(out: BridgeSessionBack): void {
    out.claimed = this.claimed;
  }
}

export class BridgeHostConnectorReturnState {
  private readonly sendJ: (frame: J) => void;
  private readonly deliverable: () => boolean;
  private readonly reads: () => boolean;
  private readonly onClaim: ((sources: string[], reassert: boolean) => void) | null;
  private readonly claimed: Set<string> = new Set<string>();

  constructor(sendJ: (frame: J) => void, deliverable: () => boolean, reads: () => boolean,
    onClaim: ((sources: string[], reassert: boolean) => void) | null, established: string[] | null) {
    this.sendJ = sendJ;
    this.deliverable = deliverable;
    this.reads = reads;
    this.onClaim = onClaim;
    if (established !== null) {
      for (const source of established) {
        this.claimed.add(source);
      }
    }
  }

  private clear(preserveOrder: boolean): void {
    if (this.claimed.size === 0) {
      return;
    }
    this.claimed.clear();
    if (this.onClaim !== null) {
      this.onClaim([], preserveOrder);
    }
  }

  readReady(): void {
    this.clear(true);
  }

  readClaim(sources: string[], reassert: boolean): void {
    this.claimed.clear();
    for (const source of sources) {
      this.claimed.add(source);
    }
    const out: string[] = [];
    this.claimed.forEach((source: string) => {
      out.push(source);
    });
    if (this.onClaim !== null) {
      this.onClaim(out, reassert);
    }
  }

  drop(): void {
    this.clear(false);
  }

  send(link: BridgeConnectorLink): boolean {
    if (!this.reads() || !this.deliverable() || !this.claimed.has(link.source)) {
      return false;
    }
    const map = new Map<string, J>();
    map.set('v', J.vNum(1));
    map.set('type', J.vStr('connectorReturn'));
    map.set('source', J.vStr(link.source));
    map.set('token', J.vStr(link.token));
    this.sendJ(J.vObj(map));
    return true;
  }

  retainedInto(out: BridgeSessionBack): void {
    if (this.claimed.size === 0) {
      return;
    }
    const sources: string[] = [];
    this.claimed.forEach((source: string) => {
      sources.push(source);
    });
    out.connectorReturnSources = sources;
  }
}

export class BridgeHostTerminalKeyRailState {
  private readonly sendJ: (frame: J) => void;
  private readonly deliverable: () => boolean;
  private readonly onClaim: ((claimed: boolean, inputOwner: string | null, toolbar: J | null) => void) |
    null;
  private claimed: boolean = false;
  private owner: string | null = null;

  constructor(sendJ: (frame: J) => void, deliverable: () => boolean,
    onClaim: ((claimed: boolean, inputOwner: string | null, toolbar: J | null) => void) | null,
    established: BridgeSessionBack | null) {
    this.sendJ = sendJ;
    this.deliverable = deliverable;
    this.onClaim = onClaim;
    if (established !== null) {
      this.claimed = established.hasTerminalKeyRailClaim;
      this.owner = established.terminalKeyRailInputOwner;
    }
  }

  readClaim(next: boolean, inputOwner: string | null, toolbar: J | null): void {
    this.claimed = next;
    this.owner = next ? inputOwner : null;
    if (this.onClaim !== null) {
      this.onClaim(next, inputOwner, toolbar);
    }
  }

  send(key: string, inputOwner: string | null): boolean {
    if (!this.claimed || inputOwner !== this.owner || !this.deliverable()) {
      return false;
    }
    const map = new Map<string, J>();
    map.set('v', J.vNum(1));
    map.set('type', J.vStr('terminalKey'));
    map.set('key', J.vStr(key));
    if (inputOwner !== null) {
      map.set('inputOwner', J.vStr(inputOwner));
    }
    this.sendJ(J.vObj(map));
    return true;
  }

  retainedInto(out: BridgeSessionBack): void {
    if (this.claimed) {
      out.hasTerminalKeyRailClaim = true;
      out.terminalKeyRailInputOwner = this.owner;
    }
  }
}

class BridgePendingRequestState {
  live: boolean = true;
  retire: (() => void) | null = null;
}

export class BridgeHostRequestDeps {
  readonly client: RpcClient;
  readonly isIdTaken: (id: string) => boolean;
  readonly sendReply: (id: string, payload: RpcResponse) => void;
  readonly sendError: (id: string, error: Object | null | undefined) => void;
  readonly capExceeded: (message: string) => Error;
  readonly serveNative: BridgeNativeVerbServer;
  readonly readClientIdentity: () => string | null;

  constructor(client: RpcClient, isIdTaken: (id: string) => boolean,
    sendReply: (id: string, payload: RpcResponse) => void,
    sendError: (id: string, error: Object | null | undefined) => void,
    capExceeded: (message: string) => Error, serveNative: BridgeNativeVerbServer,
    readClientIdentity: () => string | null) {
    this.client = client;
    this.isIdTaken = isIdTaken;
    this.sendReply = sendReply;
    this.sendError = sendError;
    this.capExceeded = capExceeded;
    this.serveNative = serveNative;
    this.readClientIdentity = readClientIdentity;
  }
}

export class BridgeHostRequestsState {
  private readonly pending: Map<string, BridgePendingRequestState> =
    new Map<string, BridgePendingRequestState>();
  private inFlight: number = 0;
  private readonly deps: BridgeHostRequestDeps;

  constructor(deps: BridgeHostRequestDeps) {
    this.deps = deps;
  }

  has(id: string): boolean {
    return this.pending.has(id);
  }

  cancel(id: string): void {
    const record = this.pending.get(id);
    if (record !== undefined) {
      this.settle(id, record);
    }
  }

  private settle(id: string, record: BridgePendingRequestState): boolean {
    if (!record.live) {
      return false;
    }
    record.live = false;
    if (record.retire !== null) {
      record.retire();
    }
    this.pending.delete(id);
    return true;
  }

  private buildSendOptions(message: BridgeClientMessage): SendRequestOptions | null {
    const raw = message.options;
    if (raw === null && message.envelope === null) {
      return null;
    }
    const options = new SendRequestOptions();
    if (raw !== null) {
      if (raw.hasTimeoutMs) {
        options.timeoutMs = raw.timeoutMs;
      }
      if (raw.hasResponseTimeoutMs) {
        options.responseTimeoutMs = raw.responseTimeoutMs;
      }
      if (raw.hasBudgetSpansConnect) {
        options.budgetSpansConnect = raw.budgetSpansConnect;
      }
      if (raw.hasFailWhenDisconnected) {
        options.failWhenDisconnected = raw.failWhenDisconnected;
      }
    }
    if (message.envelope !== null) {
      options.envelope = message.envelope;
    }
    return options;
  }

  private forward(message: BridgeClientMessage, record: BridgePendingRequestState): Promise<RpcResponse> {
    if (isBridgeNativeMethod(message.method)) {
      const rawParams = message.hasParams && message.params !== null ? message.params : J.vNull();
      return this.deps.serveNative.serve(message.id, message.method, rawParams).then(
        (answered: J): RpcResponse => {
          const parsed = RpcResponse.parse(answered);
          if (parsed === null) {
            throw new BridgeNativeVerbRefusedError('native_verb_result',
              message.method + ' answered a result it does not declare');
          }
          return parsed;
        });
    }
    const client = this.deps.client;
    const params = substituteBridgePageClientIdentity(message.params, this.deps.readClientIdentity());
    const options = this.buildSendOptions(message);
    if (options !== null) {
      return client.sendRequest(message.method, params, options);
    }
    if (params === null) {
      return client.sendRequest(message.method);
    }
    return client.sendRequest(message.method, params);
  }

  open(message: BridgeClientMessage): void {
    const id = message.id;
    if (this.pending.has(id) || this.deps.isIdTaken(id)) {
      this.deps.sendError(id, this.deps.capExceeded('that id is already in flight'));
      return;
    }
    const cap = bridgePendingRequestCap(isBridgeNativeMethod(message.method));
    if (this.inFlight >= cap) {
      this.deps.sendError(id, this.deps.capExceeded('over ' + cap + ' requests'));
      return;
    }
    const record = new BridgePendingRequestState();
    this.pending.set(id, record);
    let answer: Promise<RpcResponse> | null = null;
    try {
      answer = this.forward(message, record);
    } catch (e) {
      this.settle(id, record);
      this.deps.sendError(id, e);
      return;
    }
    if (answer === null) {
      return;
    }
    this.inFlight += 1;
    answer.then((payload: RpcResponse): void => {
      this.inFlight -= 1;
      if (this.settle(id, record)) {
        this.deps.sendReply(id, payload);
      }
    }, (error: Error): void => {
      this.inFlight -= 1;
      if (this.settle(id, record)) {
        this.deps.sendError(id, error);
      }
    });
  }

  closeAll(notify: boolean): void {
    this.pending.forEach((record: BridgePendingRequestState, id: string) => {
      record.live = false;
      if (record.retire !== null) {
        record.retire();
      }
      if (notify) {
        const error = new BridgeHostDisposedError();
        error.deliveryUnknown = true;
        this.deps.sendError(id, error);
      }
    });
    this.pending.clear();
  }
}

export class BridgeHostStreamFramesDeps {
  readonly requests: BridgeHostRequestsState;
  readonly subscriptions: BridgeHostSubscriptions;
  readonly sendError: (id: string, error: Object | null | undefined) => void;
  readonly granted: string[];
  readonly readClientIdentity: () => string | null;
  readonly report: (diagnostic: J) => void;

  constructor(requests: BridgeHostRequestsState, subscriptions: BridgeHostSubscriptions,
    sendError: (id: string, error: Object | null | undefined) => void, granted: string[],
    readClientIdentity: () => string | null, report: (diagnostic: J) => void) {
    this.requests = requests;
    this.subscriptions = subscriptions;
    this.sendError = sendError;
    this.granted = granted;
    this.readClientIdentity = readClientIdentity;
    this.report = report;
  }
}

export class BridgeHostStreamFramesState {
  private readonly deps: BridgeHostStreamFramesDeps;

  constructor(deps: BridgeHostStreamFramesDeps) {
    this.deps = deps;
  }

  open(message: BridgeClientMessage): void {
    const id = message.id;
    if (this.deps.requests.has(id) || this.deps.subscriptions.has(id)) {
      this.deps.sendError(id, new BridgeCapExceededError('that id is already in flight'));
      return;
    }
    if (isBridgeNativeMethod(message.method)) {
      this.deps.sendError(id, new BridgeNativeVerbRefusedError('native_verb_not_a_stream',
        message.method + ' is not a stream this shell serves'));
      return;
    }
    if (this.deps.subscriptions.size >= BRIDGE_MAX_SUBSCRIPTIONS) {
      this.deps.sendError(id, new BridgeCapExceededError('over ' + BRIDGE_MAX_SUBSCRIPTIONS +
        ' subscriptions'));
      return;
    }
    let lane = 'not-asked';
    if (message.wantsBinary) {
      lane = this.deps.granted.includes('screencastBinary') ? 'serve' : 'ungranted';
    }
    if (lane === 'ungranted') {
      this.deps.report(bridgeDiagStr('binary-lane-refused', 'id', id));
    }
    try {
      const params = substituteBridgePageClientIdentity(message.params,
        this.deps.readClientIdentity());
      this.deps.subscriptions.start(id, message.method, params, lane === 'serve', message.envelope);
    } catch (e) {
      this.deps.sendError(id, e);
    }
  }

  cancel(id: string): void {
    this.deps.subscriptions.cancel(id, 'unsubscribed');
  }

  ack(id: string, seq: number): void {
    this.deps.subscriptions.ack(id, seq);
  }
}

export class BridgeNotifyDeps {
  readonly client: RpcClient;
  readonly options: BridgeHostOptions;
  readonly granted: string[];
  readonly initSent: () => boolean;
  readonly route: () => RouteInfo | null;
  readonly onBackClaim: (claimed: boolean) => void;
  readonly onTerminalKeyRailClaim: (claimed: boolean, inputOwner: string | null, toolbar: J | null) =>
    void;
  readonly onConnectorReturnClaim: (sources: string[], reassert: boolean) => void;

  constructor(client: RpcClient, options: BridgeHostOptions, granted: string[],
    initSent: () => boolean, route: () => RouteInfo | null,
    onBackClaim: (claimed: boolean) => void,
    onTerminalKeyRailClaim: (claimed: boolean, inputOwner: string | null, toolbar: J | null) => void,
    onConnectorReturnClaim: (sources: string[], reassert: boolean) => void) {
    this.client = client;
    this.options = options;
    this.granted = granted;
    this.initSent = initSent;
    this.route = route;
    this.onBackClaim = onBackClaim;
    this.onTerminalKeyRailClaim = onTerminalKeyRailClaim;
    this.onConnectorReturnClaim = onConnectorReturnClaim;
  }
}

function notifyGrant(name: string): string | null {
  if (name === 'navigate' || name === 'navigate-back') {
    return 'navigate';
  }
  if (name === 'storage') {
    return 'storage';
  }
  if (name === 'externalLink') {
    return 'externalLink';
  }
  if (name === 'fault') {
    return 'fault';
  }
  if (name === 'native.haptics.trigger') {
    return 'haptics';
  }
  if (name === 'terminal-key-rail-claim') {
    return 'terminalKeyRail';
  }
  if (name === 'connectorReturnClaim') {
    return 'connectorReturn';
  }
  if (name === 'chatDismissZone') {
    return 'chatDismissZone';
  }
  return null;
}

export class BridgeNotifyForwarderState {
  private readonly deps: BridgeNotifyDeps;
  private failureReported: boolean = false;

  constructor(deps: BridgeNotifyDeps) {
    this.deps = deps;
  }

  private report(diagnostic: J): void {
    const callback = this.deps.options.onDiagnostic;
    if (callback !== null) {
      callback(diagnostic);
    }
  }

  private refusalOf(message: BridgeClientMessage): string | null {
    if (!this.deps.initSent()) {
      return 'before-ready';
    }
    const grant = notifyGrant(message.name);
    if (grant !== null && !this.deps.granted.includes(grant)) {
      return 'ungranted';
    }
    return null;
  }

  forward(message: BridgeClientMessage): void {
    const refusal = this.refusalOf(message);
    if (refusal !== null) {
      this.report(bridgeDiagNotifyRefused(message.name, refusal));
      return;
    }
    try {
      this.act(message);
    } catch (e) {
      if (this.failureReported) {
        return;
      }
      this.failureReported = true;
      this.report(bridgeDiagSimpleError('notify-failed', e));
    }
  }

  private act(message: BridgeClientMessage): void {
    const options = this.deps.options;
    const data = message.data;
    if (message.name === 'fault') {
      const errorNode = data.get('error');
      const stacks = new Map<string, J>();
      if (data.has('stack')) {
        const stack = data.get('stack');
        if (stack !== null) {
          stacks.set('stack', stack);
        }
      }
      if (data.has('componentStack')) {
        const componentStack = data.get('componentStack');
        if (componentStack !== null) {
          stacks.set('componentStack', componentStack);
        }
      }
      if (options.onPageFault !== null) {
        options.onPageFault(errorNode === null ? J.vNull() : errorNode, J.vObj(stacks));
      }
      return;
    }
    if (message.name === 'painted') {
      if (options.onPagePainted !== null) {
        options.onPagePainted();
      }
      return;
    }
    if (message.name === 'location') {
      const href = data.str('href');
      if (href === null) {
        return;
      }
      let trail: string[] | null = null;
      const trailNode = data.get('trail');
      if (trailNode !== null) {
        const arr = trailNode.asArray();
        if (arr !== null) {
          trail = [];
          for (const item of arr) {
            if (item.kind === J.STR) {
              trail.push(item.s);
            }
          }
        }
      }
      if (options.onPageLocation !== null) {
        options.onPageLocation(href, trail);
      }
      return;
    }
    if (message.name === 'swapSafe') {
      const safe = data.bool('safe') === true;
      const round = data.int('round');
      if (options.onPageSwapSafe !== null) {
        options.onPageSwapSafe(safe, round === null ? 0 : round);
      }
      return;
    }
    if (message.name === 'back-claim') {
      this.deps.onBackClaim(data.bool('claimed') === true);
      return;
    }
    if (message.name === 'terminal-key-rail-claim') {
      const claimed = data.bool('claimed') === true;
      const inputOwner = data.str('inputOwner');
      let toolbar: J | null = null;
      if (data.has('toolbar')) {
        const toolbarNode = data.get('toolbar');
        toolbar = toolbarNode === null ? null : toolbarNode;
      }
      this.deps.onTerminalKeyRailClaim(claimed, inputOwner, toolbar);
      return;
    }
    if (message.name === 'connectorReturnClaim') {
      const sources: string[] = [];
      const raw = data.get('sources');
      if (raw !== null) {
        const arr = raw.asArray();
        if (arr !== null) {
          for (const item of arr) {
            if (item.kind === J.STR) {
              sources.push(item.s);
            }
          }
        }
      }
      this.deps.onConnectorReturnClaim(sources, data.bool('reassert') === true);
      return;
    }
    if (message.name === 'chatDismissZone') {
      const zoneNode = data.get('zone');
      const zone = zoneNode === null || zoneNode.kind === J.NULL ? null : zoneNode;
      if (options.onChatDismissZone !== null) {
        options.onChatDismissZone(zone);
      }
      return;
    }
    if (message.name === 'foreground') {
      const reason = data.str('reason');
      if (reason === null) {
        this.deps.client.notifyForeground();
      } else {
        this.deps.client.notifyForeground(reason);
      }
      return;
    }
    if (message.name === 'navigate') {
      const href = data.str('href');
      if (href !== null && acceptsWorkspacePeerHref(href, true) && options.onNavigate !== null) {
        options.onNavigate(href, data.bool('replace') === true);
      }
      return;
    }
    if (message.name === 'navigate-back') {
      const outcome = options.onNavigateBack !== null ? options.onNavigateBack() : 'nothing-to-pop';
      if (outcome !== 'popped') {
        this.report(bridgeDiagNavigateBackRefused(outcome));
      }
      return;
    }
    if (message.name === 'externalLink') {
      const url = data.str('url');
      if (url === null) {
        return;
      }
      const target = readBridgeExternalLinkUrl(url, BRIDGE_MAX_EXTERNAL_LINK_CHARS);
      if (target !== null && options.onExternalLink !== null) {
        options.onExternalLink(target);
      }
      return;
    }
    if (message.name === 'storage') {
      const key = data.str('key');
      if (key === null) {
        return;
      }
      const valueNode = data.get('value');
      const value = valueNode !== null && valueNode.kind === J.STR ? valueNode.s : null;
      const held = options.readStorage !== null ? options.readStorage() : new PageStorageHeld();
      const route = this.deps.route();
      if (!pageMayWriteStorageKey(key, options.host.id, route, held, options.ownsHostArea)) {
        this.report(bridgeDiagStr('storage-refused', 'key', key));
        return;
      }
      if (options.onStorageWrite !== null) {
        options.onStorageWrite(key, value);
      }
      return;
    }
    if (message.name === 'liveness-probe') {
      this.deps.client.probeLivenessNow();
      return;
    }
    if (message.name === 'native.haptics.trigger') {
      const kind = data.str('kind');
      if (kind !== null && options.onHaptic !== null) {
        options.onHaptic(kind);
      }
      return;
    }
    if (message.name === 'route-param-clear') {
      const param = data.str('param');
      const value = data.str('value');
      if (param !== null && value !== null && options.onRouteParamClear !== null) {
        options.onRouteParamClear(param, value);
      }
      return;
    }
    const terminal = data.str('terminal');
    const cols = data.int('cols');
    const rows = data.int('rows');
    if (terminal !== null && cols !== null && rows !== null) {
      this.deps.client.updateTerminalSubscriptionViewport(terminal, cols, rows);
    }
  }
}
