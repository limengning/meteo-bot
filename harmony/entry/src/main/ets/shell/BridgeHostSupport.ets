import { J } from '../core/Json';
import {
  BRIDGE_MAX_HOST_FIELD_CHARS,
  BRIDGE_MAX_PAGE_ROUTES,
  BRIDGE_MAX_ROUTE_PARAMS,
  BRIDGE_MAX_ROUTE_PARAM_CHARS,
  BRIDGE_MAX_ROUTE_PATHNAME_CHARS,
  BRIDGE_PROTOCOL_VERSION,
  BRIDGE_CHAT_DISMISS_ZONE_GRANT,
  BRIDGE_SHELL_GRANTS,
  RouteGrantEntry,
  RouteInfo,
  validateRoute
} from './BridgeRouting';
import {
  BridgePageClientIdentityUnavailableError,
  captureBridgeError,
  errorCaptureToJ,
  BRIDGE_MAX_ERROR_CODE_CHARS
} from './BridgeTypes';

export const BRIDGE_FRAME_READY: string = 'ready';
export const BRIDGE_FRAME_REQUEST: string = 'request';
export const BRIDGE_FRAME_SUBSCRIBE: string = 'subscribe';
export const BRIDGE_FRAME_CANCEL: string = 'cancel';
export const BRIDGE_FRAME_ACK: string = 'ack';
export const BRIDGE_FRAME_NOTIFY: string = 'notify';
export const BRIDGE_FRAME_CLOSE: string = 'close';
export const BRIDGE_FRAME_REPLY: string = 'reply';
export const BRIDGE_FRAME_EVENT: string = 'event';
export const BRIDGE_FRAME_END: string = 'end';
export const BRIDGE_FRAME_ERROR: string = 'error';
export const BRIDGE_FRAME_STATE: string = 'state';
export const BRIDGE_APP_INACTIVE_FRAME: string = 'appInactive';
export const BRIDGE_APP_RESUMED_FRAME: string = 'appResumed';
export const BRIDGE_BACK_FRAME: string = 'back';
export const BRIDGE_TERMINAL_KEY_FRAME: string = 'terminalKey';
export const BRIDGE_CONNECTOR_RETURN_FRAME: string = 'connectorReturn';
export const BRIDGE_NOTIFY_FAULT: string = 'fault';
export const BRIDGE_NOTIFY_PAINTED: string = 'painted';
export const BRIDGE_NOTIFY_LOCATION: string = 'location';
export const BRIDGE_NOTIFY_SWAP_SAFE: string = 'swapSafe';
export const BRIDGE_NOTIFY_BACK_CLAIM: string = 'back-claim';
export const BRIDGE_NOTIFY_TERMINAL_KEY_RAIL_CLAIM: string = 'terminal-key-rail-claim';
export const BRIDGE_NOTIFY_CONNECTOR_RETURN_CLAIM: string = 'connectorReturnClaim';
export const BRIDGE_NOTIFY_CHAT_DISMISS_ZONE: string = 'chatDismissZone';
export const BRIDGE_NOTIFY_NAVIGATE: string = 'navigate';
export const BRIDGE_NOTIFY_NAVIGATE_BACK: string = 'navigate-back';
export const BRIDGE_NOTIFY_EXTERNAL_LINK: string = 'externalLink';
export const BRIDGE_NOTIFY_STORAGE: string = 'storage';
export const BRIDGE_NOTIFY_LIVENESS_PROBE: string = 'liveness-probe';
export const BRIDGE_NOTIFY_HAPTICS: string = 'native.haptics.trigger';
export const BRIDGE_NOTIFY_ROUTE_PARAM_CLEAR: string = 'route-param-clear';
export const BRIDGE_NOTIFY_TERMINAL_VIEWPORT: string = 'terminalViewport';
export const BRIDGE_NOTIFY_FOREGROUND: string = 'foreground';
export const BRIDGE_NOTIFY_NAVIGATE_GRANT: string = 'navigate';
export const BRIDGE_NOTIFY_STORAGE_GRANT: string = 'storage';
export const BRIDGE_NOTIFY_HAPTICS_GRANT: string = 'haptics';
export const BRIDGE_NOTIFY_TERMINAL_KEY_RAIL_GRANT: string = 'terminalKeyRail';
export const BRIDGE_NOTIFY_CONNECTOR_RETURN_GRANT: string = 'connectorReturn';
export const BRIDGE_NOTIFY_CHAT_DISMISS_ZONE_GRANT: string = BRIDGE_CHAT_DISMISS_ZONE_GRANT;
export const BRIDGE_NOTIFY_EXTERNAL_LINK_GRANT: string = 'externalLink';
export const BRIDGE_NOTIFY_FAULT_GRANT: string = 'fault';
export const BRIDGE_PAGE_CLIENT_ID: string = 'orca-page-client';
export const BRIDGE_TERMINAL_STREAM_METHOD: string = 'terminal.subscribe';
export const BRIDGE_MAX_GRANTED_ROUTE_GRANTS: number = 32;
export const BRIDGE_GRANT_NAME_PATTERN: RegExp = /^(?:[a-zA-Z][a-zA-Z0-9]*|native(?:\.[a-z][a-z0-9]*){2,})$/;
export const BRIDGE_MAX_LONG_GRANT_CHARS: number = 64;
export const BRIDGE_END_UNSUBSCRIBED: string = 'unsubscribed';
export const BRIDGE_END_CLOSED: string = 'closed';
export const BRIDGE_END_OVERFLOW: string = 'overflow';

export function bridgeShellGrantsFor(onChatDismissZone: boolean): string[] {
  const out: string[] = [];
  for (const grant of BRIDGE_SHELL_GRANTS) {
    out.push(grant);
  }
  if (onChatDismissZone) {
    out.push(BRIDGE_CHAT_DISMISS_ZONE_GRANT);
  }
  return out;
}

export function bridgeFrameBaseV(map: Map<string, J>): Map<string, J> {
  map.set('v', J.vNum(BRIDGE_PROTOCOL_VERSION));
  return map;
}

export function bridgeDiagRefused(refusal: string): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr('refused'));
  map.set('refusal', J.vStr(refusal));
  return J.vObj(map);
}

export function bridgeDiagKind(kind: string): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr(kind));
  return J.vObj(map);
}

export function bridgeDiagSimpleError(kind: string, error: Object | null | undefined): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr(kind));
  map.set('error', errorCaptureToJ(captureBridgeError(error)));
  return J.vObj(map);
}

export function bridgeDiagStr(kind: string, key: string, value: string): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr(kind));
  map.set(key, J.vStr(value));
  return J.vObj(map);
}

export function bridgeDiagNotifyRefused(name: string, why: string): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr('notify-refused'));
  map.set('name', J.vStr(name));
  map.set('why', J.vStr(why));
  return J.vObj(map);
}

export function bridgeDiagNavigateBackRefused(why: string): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr('navigate-back-refused'));
  map.set('why', J.vStr(why));
  return J.vObj(map);
}

export function bridgeDiagRouteRefused(issue: string): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr('route-refused'));
  map.set('issue', J.vStr(issue));
  return J.vObj(map);
}

export function bridgeDiagRouteUpdateRefused(issue: string): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr('route-update-refused'));
  map.set('issue', J.vStr(issue));
  return J.vObj(map);
}

export function bridgeDiagBinaryFrameDropped(id: string, bytes: number, dropped: number): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr('binary-frame-dropped'));
  map.set('id', J.vStr(id));
  map.set('bytes', J.vNum(bytes));
  map.set('dropped', J.vNum(dropped));
  return J.vObj(map);
}

export function bridgeDiagTerminalBacklog(id: string, coalescedFrames: number, deliveredFrames: number,
  peakPendingBytes: number, ended: string | null): J {
  const map = new Map<string, J>();
  map.set('kind', J.vStr('terminal-backlog'));
  map.set('id', J.vStr(id));
  map.set('coalescedFrames', J.vNum(coalescedFrames));
  map.set('deliveredFrames', J.vNum(deliveredFrames));
  map.set('peakPendingBytes', J.vNum(peakPendingBytes));
  map.set('ended', ended === null ? J.vNull() : J.vStr(ended));
  return J.vObj(map);
}

/* Page route grants validation. */

export class BridgePageRouteGrantInput {
  pathname: string = '';
  grants: string[] = [];
}

export class BridgePageRouteGrantsParse {
  ok: boolean = true;
  entries: RouteGrantEntry[] = [];
  issue: string = '';
}

export function parseBridgePageRouteGrants(input: BridgePageRouteGrantInput[] | null):
  BridgePageRouteGrantsParse {
  const result = new BridgePageRouteGrantsParse();
  if (input === null) {
    result.issue = 'page route grants are absent';
    return result;
  }
  if (input.length > BRIDGE_MAX_PAGE_ROUTES) {
    result.ok = false;
    result.issue = 'page route grants exceed ' + BRIDGE_MAX_PAGE_ROUTES + ' entries';
    return result;
  }
  for (const entry of input) {
    if (entry.pathname.length < 1 || entry.pathname.length > BRIDGE_MAX_ROUTE_PATHNAME_CHARS) {
      result.ok = false;
      result.issue = 'page route pathname length is out of range';
      return result;
    }
    if (entry.grants.length > BRIDGE_MAX_GRANTED_ROUTE_GRANTS) {
      result.ok = false;
      result.issue = 'page route grants exceed ' + BRIDGE_MAX_GRANTED_ROUTE_GRANTS + ' entries';
      return result;
    }
    const grants: string[] = [];
    for (const grant of entry.grants) {
      if (grant.length < 1 || grant.length > BRIDGE_MAX_LONG_GRANT_CHARS ||
        !BRIDGE_GRANT_NAME_PATTERN.test(grant)) {
        result.ok = false;
        result.issue = 'page route grant name is invalid';
        return result;
      }
      grants.push(grant);
    }
    const parsed = new RouteGrantEntry();
    parsed.pathname = entry.pathname;
    parsed.grants = grants;
    result.entries.push(parsed);
  }
  return result;
}

/* Session access target on botItem params. */

export function parseMobileSessionAccessTarget(value: string): string | null {
  const parsed = J.parse(value);
  if (parsed === null || !parsed.isObj()) {
    return null;
  }
  const id = parsed.str('accessRequestId');
  if (id === null || id.length < 1 || id.length > 128) {
    return null;
  }
  return id;
}

/* Page client identity placeholder substitution. */

function claimsPageIdentity(value: J | null): boolean {
  if (value === null || !value.isObj()) {
    return false;
  }
  const id = value.str('id');
  return id === BRIDGE_PAGE_CLIENT_ID;
}

function shallowCopyObject(node: J): J {
  const out = new Map<string, J>();
  node.o.forEach((value: J, key: string) => {
    out.set(key, value);
  });
  return J.vObj(out);
}

export function substituteBridgePageClientIdentity(params: J | null,
  clientIdentity: string | null): J | null {
  if (params === null || !params.isObj()) {
    return params;
  }
  const fields: string[] = ['client', 'mobileClient'];
  const claimed: string[] = [];
  for (const field of fields) {
    if (params.has(field) && claimsPageIdentity(params.get(field))) {
      claimed.push(field);
    }
  }
  if (claimed.length === 0) {
    return params;
  }
  if (clientIdentity === null) {
    throw new BridgePageClientIdentityUnavailableError();
  }
  const next = new Map<string, J>();
  params.o.forEach((value: J, key: string) => {
    next.set(key, value);
  });
  for (const field of claimed) {
    const held = params.get(field);
    if (held === null) {
      continue;
    }
    const copy = shallowCopyObject(held);
    copy.set('id', J.vStr(clientIdentity));
    next.set(field, copy);
  }
  return J.vObj(next);
}

/* Error payload helpers. */

export function bridgeErrorResponseJ(id: string, error: Object | null | undefined): J {
  const map = new Map<string, J>();
  map.set('v', J.vNum(BRIDGE_PROTOCOL_VERSION));
  map.set('type', J.vStr(BRIDGE_FRAME_ERROR));
  map.set('id', J.vStr(id));
  map.set('error', errorCaptureToJ(captureBridgeError(error)));
  return J.vObj(map);
}

export function bridgeErrorCode(error: Object | null | undefined): string {
  const capture = captureBridgeError(error);
  const code = capture.code;
  if (code === null || code.length === 0) {
    return 'error';
  }
  if (code.length > BRIDGE_MAX_ERROR_CODE_CHARS) {
    return code.substring(0, BRIDGE_MAX_ERROR_CODE_CHARS);
  }
  return code;
}

/* Bridge storage snapshot. */

export class BridgeStorageSnapshot {
  storage: Map<string, string> = new Map<string, string>();
  storageOversize: string[] = [];
}

export function cloneRouteInfoForHost(route: RouteInfo | null): RouteInfo | null {
  return validateRoute(route);
}

function parseHostString(node: J | null, min: number, max: number): string | null {
  if (node === null || node.kind !== J.STR) {
    return null;
  }
  if (node.s.length < min || node.s.length > max) {
    return null;
  }
  return node.s;
}

export function isHostRouteValid(route: RouteInfo | null): boolean {
  return validateRoute(route) !== null;
}

export function hostRouteParamsCount(route: RouteInfo): number {
  return route.params === null ? 0 : route.params.size;
}

export function hostRouteMaxParamsOk(route: RouteInfo): boolean {
  if (route.params === null) {
    return true;
  }
  if (route.params.size > BRIDGE_MAX_ROUTE_PARAMS) {
    return false;
  }
  let ok = true;
  route.params.forEach((value: string, key: string) => {
    if (key.length < 1 || key.length > BRIDGE_MAX_ROUTE_PARAM_CHARS ||
      value.length > BRIDGE_MAX_ROUTE_PARAM_CHARS) {
      ok = false;
    }
  });
  return ok;
}

export function hostInitRouteValid(route: RouteInfo): boolean {
  return hostRouteMaxParamsOk(route) && validateRoute(route) !== null;
}

export function safeHostText(value: string, max: number): string {
  return value.length > max ? value.substring(0, max) : value;
}

export {
  BRIDGE_MAX_HOST_FIELD_CHARS
};
