import { J } from '../core/Json';
import { RpcClient, RpcResponse } from '../transport/RpcClient';
import {
  BridgeCapExceededError,
  BridgeClientMessage,
  BridgeHostDisposedError,
  BridgeInitArgs,
  BridgeNativeVerbRefusedError,
  BridgeReplyUndeliverableError,
  BridgeSafeAreaInsets,
  buildBridgeInitFrame,
  connectionSnapshotToJ,
  readBridgeClientMessage,
  splitBridgeReply
} from './BridgeTypes';
import {
  BridgeAppFrame,
  BridgeConnectorLink,
  BridgeHostOptions,
  BridgeSessionBack
} from './BridgeHostContract';
import {
  BridgeHostBackState,
  BridgeHostConnectorReturnState,
  BridgeHostFramesState,
  BridgeHostRequestDeps,
  BridgeHostRequestsState,
  BridgeHostRouteSeed,
  BridgeHostRouteState,
  BridgeHostStreamFramesDeps,
  BridgeHostStreamFramesState,
  BridgeHostTerminalKeyRailState,
  BridgeNotifyDeps,
  BridgeNotifyForwarderState,
  BridgePageReaderState,
  BridgeVerdictHoldState
} from './BridgeHostParts';
import {
  BridgeHostSubscriptions,
  BridgeSubscriptionOptions
} from './BridgeHostSubscriptions';
import {
  BridgeNativeVerbServer
} from './BridgeNative';
import {
  bridgeDiagBinaryFrameDropped,
  bridgeDiagKind,
  bridgeDiagNotifyRefused,
  bridgeDiagRefused,
  bridgeDiagRouteRefused,
  bridgeDiagRouteUpdateRefused,
  bridgeDiagTerminalBacklog,
  bridgeShellGrantsFor,
  BridgePageRouteGrantsParse,
  parseBridgePageRouteGrants
} from './BridgeHostSupport';
import {
  PageStorageHeld,
  pageStorageForReader,
  RouteInfo
} from './BridgeRouting';
import {
  BRIDGE_APP_RESUMED_FRAME
} from './BridgeHostSupport';

function rpcReplyPayloadJ(payload: RpcResponse): J {
  const map = new Map<string, J>();
  map.set('id', J.vStr(payload.id));
  if (payload.ok) {
    map.set('ok', J.vBool(true));
    map.set('result', payload.result);
    if (payload.streaming) {
      map.set('streaming', J.vBool(true));
    }
    return J.vObj(map);
  }
  map.set('ok', J.vBool(false));
  const error = new Map<string, J>();
  error.set('code', J.vStr(payload.errorCode));
  error.set('message', J.vStr(payload.errorMessage));
  if (payload.errorData !== null) {
    error.set('data', payload.errorData);
  }
  map.set('error', J.vObj(error));
  return J.vObj(map);
}

export class BridgeHost {
  private readonly options: BridgeHostOptions;
  private readonly client: RpcClient;
  private readonly granted: string[];
  private readonly parsedRouteGrants: BridgePageRouteGrantsParse | null;
  private readonly routeGrantsIssue: string | null;
  private closed: boolean = false;
  private serving: boolean = true;
  private initSent: boolean = false;
  private readonly frames: BridgeHostFramesState;
  private readonly verdict: BridgeVerdictHoldState;
  private readonly routes: BridgeHostRouteState;
  private readonly pageReaders: BridgePageReaderState;
  private readonly subscriptions: BridgeHostSubscriptions;
  private readonly requests: BridgeHostRequestsState;
  private readonly streamFrames: BridgeHostStreamFramesState;
  private readonly back: BridgeHostBackState;
  private readonly connectorReturn: BridgeHostConnectorReturnState;
  private readonly terminalKeyRail: BridgeHostTerminalKeyRailState;
  private readonly forwardNotify: BridgeNotifyForwarderState;
  private readonly unsubscribeState: () => void;

  constructor(options: BridgeHostOptions) {
    const client = options.client;
    if (client === null) {
      throw new Error('BridgeHost requires an RPC client');
    }
    this.options = options;
    this.client = client;
    this.initSent = options.sessionEstablished;
    const granted: string[] = [];
    const shellGrants = bridgeShellGrantsFor(options.onChatDismissZone !== null);
    for (const grant of shellGrants) {
      granted.push(grant);
    }
    for (const grant of options.routeGrants) {
      granted.push(grant);
    }
    this.granted = granted;
    this.parsedRouteGrants = options.pageRouteGrants === null ? null :
      parseBridgePageRouteGrants(options.pageRouteGrants);
    const routeGrantsIssue = this.parsedRouteGrants !== null && !this.parsedRouteGrants.ok
      ? (this.parsedRouteGrants.issue.length > 0 ? this.parsedRouteGrants.issue : 'unknown')
      : null;
    this.routeGrantsIssue = routeGrantsIssue;

    const frames = new BridgeHostFramesState(
      options.post,
      (): boolean => !this.closed && this.serving,
      (diagnostic: J): void => {
        this.reportDiagnostic(diagnostic);
      }
    );
    this.frames = frames;

    this.verdict = new BridgeVerdictHoldState(
      options.readHostStatus,
      (id: string, error: Object | null | undefined): void => {
        this.frames.sendError(id, error);
      },
      options.bypassesVerdict
    );

    const seed = new BridgeHostRouteSeed();
    seed.opened = options.route;
    seed.refused = routeGrantsIssue !== null;
    seed.safeAreaInsets = options.safeAreaInsets;
    seed.keyboardInset = options.keyboardInset;
    seed.pageGeometry = options.pageGeometry;
    seed.foldDivision = options.foldDivision;
    seed.terminalKeyRail = options.terminalKeyRail;
    seed.colorScheme = options.colorScheme;
    seed.uiLocale = options.uiLocale;
    this.routes = new BridgeHostRouteState(
      seed,
      (): void => {
        this.sendInit(false);
      },
      (issue: string): void => {
        this.reportDiagnostic(bridgeDiagRouteUpdateRefused(issue));
      }
    );

    this.pageReaders = new BridgePageReaderState(
      options.sessionBack,
      options.sessionEstablished,
      (issue: string): void => {
        this.refuseRoute(issue);
      }
    );

    const subscriptionOptions = new BridgeSubscriptionOptions();
    subscriptionOptions.client = client;
    subscriptionOptions.post = (json: string): void => {
      this.frames.sendJson(json);
    };
    subscriptionOptions.onBinaryFrameDropped = (id: string, bytes: number,
      droppedOnStream: number): void => {
      this.reportDiagnostic(bridgeDiagBinaryFrameDropped(id, bytes, droppedOnStream));
      if (this.options.onBinaryFramesDropped !== null) {
        this.options.onBinaryFramesDropped(this.subscriptions.droppedBinaryFrames);
      }
    };
    subscriptionOptions.onTerminalBacklog = (id: string, coalescedFrames: number,
      deliveredFrames: number, peakPendingBytes: number, ended: string | null): void => {
      this.reportDiagnostic(bridgeDiagTerminalBacklog(id, coalescedFrames, deliveredFrames,
        peakPendingBytes, ended));
    };
    subscriptionOptions.terminalTimers = options.terminalTimers;
    subscriptionOptions.holdReplay = (id: string, resend: () => void): boolean => {
      return this.verdict.holdReplay(id, resend);
    };
    this.subscriptions = new BridgeHostSubscriptions(subscriptionOptions);

    const nativeServer = new BridgeNativeVerbServer(granted,
      (verb: string, params: J): Promise<J> => {
        const serve = this.options.serveNativeVerb;
        if (serve === null) {
          return Promise.reject(new BridgeNativeVerbRefusedError('native_verb_unavailable',
            verb + ' is unavailable on this device'));
        }
        return serve(verb, params);
      });
    const requestDeps = new BridgeHostRequestDeps(
      client,
      (id: string): boolean => this.subscriptions.has(id),
      (id: string, payload: RpcResponse): void => {
        this.sendReply(id, payload);
      },
      (id: string, error: Object | null | undefined): void => {
        this.frames.sendError(id, error);
      },
      (message: string): Error => new BridgeCapExceededError(message),
      nativeServer,
      (): string | null => this.clientIdentity()
    );
    this.requests = new BridgeHostRequestsState(requestDeps);

    const streamDeps = new BridgeHostStreamFramesDeps(
      this.requests,
      this.subscriptions,
      (id: string, error: Object | null | undefined): void => {
        this.frames.sendError(id, error);
      },
      granted,
      (): string | null => this.clientIdentity(),
      (diagnostic: J): void => {
        this.reportDiagnostic(diagnostic);
      }
    );
    this.streamFrames = new BridgeHostStreamFramesState(streamDeps);

    this.back = new BridgeHostBackState(
      (frame: J): void => {
        this.frames.sendJ(frame);
      },
      (): boolean => this.deliverable(),
      (claimed: boolean): void => {
        if (this.options.onPageBackClaim !== null) {
          this.options.onPageBackClaim(claimed);
        }
      },
      options.sessionBack
    );
    this.connectorReturn = new BridgeHostConnectorReturnState(
      (frame: J): void => {
        this.frames.sendJ(frame);
      },
      (): boolean => this.deliverable(),
      (): boolean => this.pageReaders.connectorReturnFrames,
      options.onConnectorReturnClaim,
      options.sessionBack === null ? null : options.sessionBack.connectorReturnSources
    );
    this.terminalKeyRail = new BridgeHostTerminalKeyRailState(
      (frame: J): void => {
        this.frames.sendJ(frame);
      },
      (): boolean => this.deliverable(),
      options.onTerminalKeyRailClaim,
      options.sessionBack
    );

    const notifyDeps = new BridgeNotifyDeps(
      client,
      options,
      granted,
      (): boolean => this.initSent,
      (): RouteInfo | null => this.routes.current(),
      (claimed: boolean): void => {
        this.back.readClaim(claimed);
      },
      (claimed: boolean, inputOwner: string | null, toolbar: J | null): void => {
        this.terminalKeyRail.readClaim(claimed, inputOwner, toolbar);
      },
      (sources: string[], reassert: boolean): void => {
        this.connectorReturn.readClaim(sources, reassert);
      }
    );
    this.forwardNotify = new BridgeNotifyForwarderState(notifyDeps);

    this.unsubscribeState = client.onStateChange((state: string): void => {
      if (this.deliverable()) {
        const map = new Map<string, J>();
        map.set('v', J.vNum(1));
        map.set('type', J.vStr('state'));
        map.set('connection', connectionSnapshotToJ(this.verdict.snapshot(this.client, state)));
        this.frames.sendJ(J.vObj(map));
      }
    });

    const settled = options.bypassesVerdictSettled;
    if (settled !== null) {
      settled.then((): void => {
        if (!this.closed) {
          this.verdict.releaseBypassing((message: BridgeClientMessage): void => {
            this.dispatch(message);
          });
        }
      }).catch((e: Error): void => {
      });
    }

    if (this.routes.current() === null) {
      const issue = routeGrantsIssue !== null && routeGrantsIssue.length > 0
        ? 'pageRouteGrants: ' + routeGrantsIssue : this.routes.openIssue();
      this.reportDiagnostic(bridgeDiagRouteRefused(issue));
      this.refuseRoute(issue);
    }
  }

  private clientIdentity(): string | null {
    const read = this.options.readClientIdentity;
    return read === null ? null : read();
  }

  private deliverable(): boolean {
    return !this.closed && this.serving && this.initSent;
  }

  private reportDiagnostic(diagnostic: J): void {
    const callback = this.options.onDiagnostic;
    if (callback !== null) {
      callback(diagnostic);
    }
  }

  private refuseRoute(issue: string): void {
    const callback = this.options.onRouteRefused;
    if (callback !== null) {
      callback(issue);
    }
  }

  private clearRouteParam(key: string, value: string): void {
    const callback = this.options.onRouteParamClear;
    if (callback !== null) {
      callback(key, value);
    }
  }

  private sendReply(id: string, payload: RpcResponse): void {
    const split = splitBridgeReply(id, rpcReplyPayloadJ(payload));
    if (!split.ok) {
      this.frames.sendError(id, new BridgeReplyUndeliverableError(split.refusal));
      return;
    }
    for (const frame of split.frames) {
      this.frames.sendJson(frame);
    }
  }

  private sendInit(refreshTerminalShortcuts: boolean = false): void {
    let route: RouteInfo | null = null;
    if (refreshTerminalShortcuts && !this.deliverable()) {
      route = null;
    } else {
      route = this.pageReaders.forInit(this.routes, (key: string, value: string): void => {
        this.clearRouteParam(key, value);
      });
    }
    if (route === null) {
      return;
    }
    this.initSent = true;
    this.verdict.noteInit();
    const args = new BridgeInitArgs();
    args.sessionId = this.options.sessionId;
    args.buildId = this.options.buildId;
    args.connection = connectionSnapshotToJ(this.verdict.snapshot(this.client, null));
    args.route = route;
    args.safeAreaInsets = this.routes.safeAreaInsets();
    args.keyboardInset = this.routes.keyboardInset();
    args.pageGeometry = this.routes.pageGeometry();
    args.foldDivision = this.routes.foldDivision();
    args.terminalKeyRail = this.routes.terminalKeyRail();
    args.colorScheme = this.routes.colorScheme();
    args.uiLocale = this.routes.uiLocale();
    args.pageRoutes = this.options.pageRoutes.slice();
    if (this.parsedRouteGrants !== null && this.parsedRouteGrants.ok) {
      args.pageRouteGrants = this.parsedRouteGrants.entries;
    }
    args.granted = this.granted.slice();
    args.host = this.options.host;
    args.ownsHostArea = this.options.ownsHostArea;
    const hostStatus = this.options.readHostStatus !== null ? this.options.readHostStatus() : null;
    args.hostStatus = hostStatus;
    args.hostStatusComplete = hostStatus !== null &&
      this.options.readHostStatusComplete !== null && this.options.readHostStatusComplete();
    const held = this.options.readStorage !== null ? this.options.readStorage() :
      new PageStorageHeld();
    const filtered = pageStorageForReader(held, this.pageReaders.storageKeys);
    args.storage = filtered.storage;
    args.storageOversize = filtered.storageOversize;
    const writeId = this.pageReaders.getStorageWriteId();
    if (refreshTerminalShortcuts || writeId !== 0) {
      args.storageWriteId = writeId;
    }
    args.refreshTerminalShortcuts = refreshTerminalShortcuts;
    this.frames.sendJ(buildBridgeInitFrame(args));
  }

  private settleAll(notify: boolean): void {
    this.requests.closeAll(notify);
    this.subscriptions.closeAll(notify ? 'closed' : null);
    this.verdict.settle(notify);
  }

  private dispatch(message: BridgeClientMessage): void {
    if (message.type === 'ready') {
      this.serving = true;
      this.pageReaders.ready(message);
      this.back.readReady();
      this.connectorReturn.readReady();
      this.terminalKeyRail.readClaim(false, null, null);
      if (this.options.onChatDismissZone !== null) {
        this.options.onChatDismissZone(null);
      }
      this.sendInit(false);
      if (this.options.onPageReady !== null) {
        this.options.onPageReady();
      }
      return;
    }
    if (!this.serving) {
      this.reportDiagnostic(bridgeDiagKind('frame-after-close'));
      return;
    }
    const desktopBound = message.type === 'request' || message.type === 'subscribe';
    if (desktopBound) {
      const current = this.routes.current();
      const heldRoute = current !== null ? current : this.options.route;
      if (!this.initSent || !this.pageReaders.acceptsPeer(heldRoute)) {
        this.reportDiagnostic(bridgeDiagNotifyRefused(message.method, 'before-ready'));
        this.frames.sendError(message.id, new BridgeCapExceededError('before-ready'));
        return;
      }
    }
    if (!this.verdict.admit(message)) {
      return;
    }
    if (message.type === 'request') {
      this.requests.open(message);
      return;
    }
    if (message.type === 'subscribe') {
      this.streamFrames.open(message);
      return;
    }
    if (message.type === 'cancel') {
      if (message.target === 'subscription') {
        this.streamFrames.cancel(message.id);
      } else {
        this.requests.cancel(message.id);
      }
      return;
    }
    if (message.type === 'ack') {
      this.streamFrames.ack(message.id, message.seq);
      return;
    }
    if (message.type === 'notify') {
      this.pageReaders.noteStorageWrite(message);
      this.forwardNotify.forward(message);
      return;
    }
    if (message.type === 'close') {
      this.settleAll(false);
      this.serving = false;
      this.back.drop();
      this.connectorReturn.drop();
      this.terminalKeyRail.readClaim(false, null, null);
      if (this.options.onChatDismissZone !== null) {
        this.options.onChatDismissZone(null);
      }
    }
  }

  receive(json: string): void {
    if (this.closed) {
      this.reportDiagnostic(bridgeDiagKind('frame-after-dispose'));
      return;
    }
    const read = readBridgeClientMessage(json);
    if (!read.ok || read.message === null) {
      this.reportDiagnostic(bridgeDiagRefused(read.refusal));
      return;
    }
    this.dispatch(read.message);
  }

  publishRoute(next: RouteInfo): void {
    let route = next;
    if (this.initSent) {
      route = this.pageReaders.forPage(next, (key: string, value: string): void => {
        this.clearRouteParam(key, value);
      });
    }
    if (!this.initSent || this.pageReaders.accepts(route)) {
      this.routes.publish(route, this.serving && this.initSent);
    }
  }

  publishSafeAreaInsets(next: BridgeSafeAreaInsets): void {
    this.routes.publishSafeAreaInsets(next, this.deliverable());
  }

  publishKeyboardInset(next: number): void {
    this.routes.publishKeyboardInset(next, this.deliverable());
  }

  publishStorage(): void {
    this.sendInit(true);
  }

  publishHostStatus(): void {
    this.verdict.publish((): void => {
      if (this.deliverable()) {
        this.sendInit(false);
      }
    }, (message: BridgeClientMessage): void => {
      this.dispatch(message);
    });
  }

  publishPageGeometry(next: J): void {
    this.routes.publishPageGeometry(next, this.deliverable());
  }

  publishFoldDivision(next: J | null): void {
    this.routes.publishFoldDivision(next, this.deliverable());
  }

  publishTerminalKeyRail(next: J): void {
    this.routes.publishTerminalKeyRail(next, this.deliverable());
  }

  sendTerminalKey(key: string, inputOwner: string | null = null): boolean {
    return this.terminalKeyRail.send(key, inputOwner);
  }

  publishColorScheme(next: string): void {
    this.routes.publishColorScheme(next, this.deliverable());
  }

  publishUiLocale(next: string | null): void {
    this.routes.publishUiLocale(next, this.deliverable());
  }

  sendAppFrame(frame: BridgeAppFrame): void {
    if (!this.pageReaders.reads(frame.type) || !this.deliverable()) {
      return;
    }
    const map = new Map<string, J>();
    map.set('v', J.vNum(1));
    map.set('type', J.vStr(frame.type));
    if (frame.type === BRIDGE_APP_RESUMED_FRAME) {
      map.set('round', J.vNum(frame.round));
      if (frame.reloading) {
        map.set('reloading', J.vBool(true));
      }
    }
    this.frames.sendJ(J.vObj(map));
  }

  sendConnectorReturn(link: BridgeConnectorLink): boolean {
    return this.connectorReturn.send(link);
  }

  sendBack(): boolean {
    return this.back.send();
  }

  readSessionBack(): BridgeSessionBack {
    const out = new BridgeSessionBack();
    this.back.readInto(out);
    this.pageReaders.applyRetained(out);
    this.connectorReturn.retainedInto(out);
    this.terminalKeyRail.retainedInto(out);
    return out;
  }

  dispose(): void {
    if (this.closed) {
      return;
    }
    this.settleAll(true);
    this.closed = true;
    this.unsubscribeState();
  }
}

export function createBridgeHost(options: BridgeHostOptions): BridgeHost {
  return new BridgeHost(options);
}
