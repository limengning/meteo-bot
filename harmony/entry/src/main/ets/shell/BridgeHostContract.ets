import { J } from '../core/Json';
import { RpcClient } from '../transport/RpcClient';
import {
  BridgeInitHost,
  BridgeSafeAreaInsets
} from './BridgeTypes';
import {
  PageStorageHeld,
  RouteInfo
} from './BridgeRouting';
import {
  BridgePageRouteGrantInput
} from './BridgeHostSupport';

export class BridgeSessionBack {
  claimed: boolean = false;
  storageKeys: string[] | null = null;
  storageWriteId: number = 0;
  connectionPathFrames: boolean = false;
  appInactiveFrames: boolean = false;
  appResumedFrames: boolean = false;
  connectorReturnFrames: boolean = false;
  botItemLinks: boolean = false;
  relayedGroupRooms: boolean = false;
  workspacePeerRoutes: boolean = false;
  connectorReturnSources: string[] | null = null;
  hasTerminalKeyRailClaim: boolean = false;
  terminalKeyRailInputOwner: string | null = null;
}

export class TerminalBacklogTimers {
  set: (handler: () => void, ms: number) => number =
    (handler: () => void, ms: number): number => setTimeout(handler, ms);
  clear: (handle: number) => void = (handle: number): void => {
    clearTimeout(handle);
  };
}

export class BridgeConnectorLink {
  source: string = '';
  token: string = '';
}

export class BridgeAppFrame {
  type: string = '';
  round: number = 0;
  reloading: boolean = false;
}

export class BridgeHostOptions {
  client: RpcClient | null = null;
  post: ((json: string) => Promise<void>) | null = null;
  buildId: string = '';
  sessionId: string = '';
  route: RouteInfo = new RouteInfo();
  pageRoutes: string[] = [];
  pageRouteGrants: BridgePageRouteGrantInput[] | null = null;
  routeGrants: string[] = [];
  ownsHostArea: boolean = false;
  readHostStatus: (() => J | null) | null = null;
  readHostStatusComplete: (() => boolean) | null = null;
  bypassesVerdict: ((message: BridgeClientMessageView) => boolean) | null = null;
  bypassesVerdictSettled: Promise<void> | null = null;
  sessionEstablished: boolean = false;
  sessionBack: BridgeSessionBack | null = null;
  host: BridgeInitHost = new BridgeInitHost();
  safeAreaInsets: BridgeSafeAreaInsets | null = null;
  keyboardInset: number = 0;
  pageGeometry: J | null = null;
  foldDivision: J | null = null;
  terminalKeyRail: J | null = null;
  colorScheme: string = 'dark';
  uiLocale: string | null = null;
  readClientIdentity: (() => string | null) | null = null;
  readStorage: (() => PageStorageHeld) | null = null;
  onStorageWrite: ((key: string, value: string | null) => void) | null = null;
  onNavigate: ((href: string, replace: boolean) => void) | null = null;
  serveNativeVerb: ((verb: string, params: J) => Promise<J>) | null = null;
  onExternalLink: ((url: string) => void) | null = null;
  onHaptic: ((kind: string) => void) | null = null;
  onNavigateBack: (() => string) | null = null;
  onPageFault: ((error: J, stacks: J) => void) | null = null;
  onPageReady: (() => void) | null = null;
  onPagePainted: (() => void) | null = null;
  onPageBackClaim: ((claimed: boolean) => void) | null = null;
  onPageLocation: ((href: string, trail: string[] | null) => void) | null = null;
  onPageSwapSafe: ((safe: boolean, round: number) => void) | null = null;
  onTerminalKeyRailClaim: ((claimed: boolean, inputOwner: string | null, toolbar: J | null) => void) |
    null = null;
  onConnectorReturnClaim: ((sources: string[], reassert: boolean) => void) | null = null;
  onChatDismissZone: ((zone: J | null) => void) | null = null;
  onRouteParamClear: ((param: string, value: string) => void) | null = null;
  onRouteRefused: ((issue: string) => void) | null = null;
  onDiagnostic: ((diagnostic: J) => void) | null = null;
  onBinaryFramesDropped: ((total: number) => void) | null = null;
  terminalTimers: TerminalBacklogTimers | null = null;
}

export class BridgeClientMessageView {
  type: string = '';
  id: string = '';
  method: string = '';
}
