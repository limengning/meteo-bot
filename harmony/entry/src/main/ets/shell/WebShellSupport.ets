import { J } from '../core/Json';
import {
  acceptsWorkspacePeerHref,
  decodeSearchParamsComponent,
  encodeSearchParamsComponent,
  isHostRouteOf,
  readBridgeExternalLinkUrl,
  RouteInfo
} from './BridgeRouting';
import { parseMobileSessionAccessTarget } from './BridgeHostSupport';
import { isRpcDeliveryUnknown } from './BridgeTypes';
import { BundleWindowError } from './BundleStore';
import { ShellFailureCause, ShellGates } from './WebShellModel';

export const SESSION_PANE_INTENT_PARAM: string = 'paneIntent';
export const SESSION_REQUEST_PARAMS: string[] = [
  'paneKey',
  'botItem',
  'homeDraft',
  'expectedBotRuntimeId',
  'expectedBotSourceId',
  'openIntent',
  'paneIntent'
];
export const BRIDGE_OPEN_ROUTE_PARAM: string = 'open';
export const BRIDGE_OPEN_INTENT_ROUTE_PARAM: string = 'openIntent';
export const OPENS_TARGETS_PAGE_VERSION: number = 3;
export const CLEARS_OPEN_INTENT_PAGE_VERSION: number = 6;
export const CLEARS_PANE_INTENT_PAGE_VERSION: number = 8;
export const SHOWS_CLIENT_HOST_ROWS_PAGE_VERSION: number = 4;
export const DECODES_ACCOUNT_USAGE_UPDATES_PAGE_VERSION: number = 5;
export const TASK_FILES_PAGE_VERSION: number = 7;
export const BRIDGE_MAX_ROUTE_PARAM_CHARS_LOCAL: number = 1024;
export const BRIDGE_MAX_ROUTE_TRAIL_ENTRIES_LOCAL: number = 12;
export const MAX_OPAQUE_ID_LENGTH: number = 128;

const SESSION_OPTIONAL_PARAMS: string[] = [
  'name',
  'created',
  'warning',
  'setup',
  'hostWarning',
  'standalone',
  'itemOnly'
];

const MOBILE_WEB_BUNDLE_ERROR_CODES: string[] = [
  'mobile_web_bundle_unavailable',
  'mobile_web_bundle_build_changed',
  'mobile_web_bundle_asset_unknown',
  'mobile_web_bundle_asset_changed',
  'mobile_web_bundle_offset_invalid',
  'mobile_web_bundle_read_limited'
];

const BUNDLE_FETCH_REFUSALS: string[] = [
  'chunk-oversize',
  'asset-overlong',
  'asset-no-progress',
  'asset-short',
  'asset-checksum-mismatch',
  'build-changed-mid-fetch',
  'chunk-misrouted',
  'asset-entry-changed',
  'range-undecodable',
  'fetch-stopped'
];

const LEADING_CODE_TOKEN: RegExp = /^[a-z][a-z0-9_]*/;
const STANDALONE_SESSION_RE: RegExp = /^\/h\/[^/]+\/session\//;
const SESSION_RETURN_HREF_RE: RegExp = /^\/h\/[^/?#]+\/session\/[^/?#]+(?:[?#]|$)/;
const FILE_URL_RE: RegExp = /file:\/\/[^\s)'"`\]]+/g;
const USER_PATH_RE: RegExp =
  /(^|[\s'"`([=:,])(?:~?\/|[A-Za-z]:[\\/]|\\\\)[^\s)'"`\]]+(?: [^\s)'"`\]]*[\\/][^\s)'"`\]]*)*/g;

let paneIntentCounter: number = 0;

export function errorText(error: Object | null | undefined): string {
  if (error === null || error === undefined) {
    return '';
  }
  if (error instanceof Error) {
    return (error as Error).message;
  }
  return error.toString();
}

export function sliceAtCodeUnitLimit(value: string, limit: number): string {
  if (limit <= 0) {
    return '';
  }
  if (value.length <= limit) {
    return value;
  }
  const code = value.charCodeAt(limit - 1);
  const end = code >= 0xD800 && code <= 0xDBFF ? limit - 1 : limit;
  return value.substring(0, end);
}

export function maskUserText(text: string): string {
  let masked = text.replace(FILE_URL_RE, '[path]');
  masked = masked.replace(USER_PATH_RE, '$1[path]');
  return masked.length > 160 ? sliceAtCodeUnitLimit(masked, 160) + '…' : masked;
}

export function pageFaultSummary(message: string, category: string): string {
  const firstLine = (message.split(/\r?\n/, 1)[0] ?? '').trim();
  const cat = category.trim();
  if (firstLine.length === 0) {
    return maskUserText(cat);
  }
  const summary = (cat.length === 0 || firstLine.startsWith(cat + ':'))
    ? firstLine : cat + ': ' + firstLine;
  return maskUserText(summary);
}

export function normalizeHostAppVersion(value: string): string | null {
  const trimmed = value.trim();
  if (trimmed.length === 0 || trimmed.length > 64 || trimmed.includes('\n') ||
    trimmed.includes('\r')) {
    return null;
  }
  return trimmed;
}

function decodeComponentOrOriginal(value: string): string {
  try {
    return decodeURIComponent(value);
  } catch (e) {
    return value;
  }
}

export class RouteParamsList {
  names: string[] = [];
  values: string[] = [];
}

export function parseHrefQuery(href: string): RouteParamsList {
  const out = new RouteParamsList();
  const hash = href.indexOf('#');
  const withoutHash = hash < 0 ? href : href.substring(0, hash);
  const start = withoutHash.indexOf('?');
  if (start < 0) {
    return out;
  }
  const query = withoutHash.substring(start + 1);
  if (query.length === 0) {
    return out;
  }
  const parts = query.split('&');
  for (const part of parts) {
    if (part.length === 0) {
      continue;
    }
    const eq = part.indexOf('=');
    const rawName = eq < 0 ? part : part.substring(0, eq);
    const rawValue = eq < 0 ? '' : part.substring(eq + 1);
    out.names.push(decodeSearchParamsComponent(rawName));
    out.values.push(decodeSearchParamsComponent(rawValue));
  }
  return out;
}

export function queryFirst(params: RouteParamsList, name: string): string | null {
  for (let i = 0; i < params.names.length; i++) {
    if (params.names[i] === name) {
      return params.values[i];
    }
  }
  return null;
}

export function routePathOfHref(href: string): string {
  const hash = href.indexOf('#');
  const withoutHash = hash < 0 ? href : href.substring(0, hash);
  const query = withoutHash.indexOf('?');
  return query < 0 ? withoutHash : withoutHash.substring(0, query);
}

export function routeFromHref(href: string): RouteInfo {
  const route = new RouteInfo();
  const path = routePathOfHref(href);
  route.pathname = path.length === 0 ? '/' : path;
  const query = parseHrefQuery(href);
  const params = new Map<string, string>();
  for (let i = 0; i < query.names.length; i++) {
    if (!params.has(query.names[i])) {
      params.set(query.names[i], query.values[i]);
    }
  }
  route.params = params.size > 0 ? params : null;
  return route;
}

export function firstRouteParam(route: RouteInfo | null, name: string): string | undefined {
  if (route === null || route.params === null) {
    return undefined;
  }
  return route.params.get(name);
}

export function asksOwnScreen(route: RouteInfo): boolean {
  if (route.params === null) {
    return false;
  }
  for (const param of SESSION_REQUEST_PARAMS) {
    if (param === SESSION_PANE_INTENT_PARAM) {
      continue;
    }
    const value = route.params.get(param);
    if (value !== undefined && value.length > 0) {
      return true;
    }
  }
  return false;
}

export function stripOpenIntentParam(href: string): string {
  const hash = href.indexOf('#');
  const withoutHash = hash < 0 ? href : href.substring(0, hash);
  const hashPart = hash < 0 ? '' : href.substring(hash);
  const queryAt = withoutHash.indexOf('?');
  if (queryAt < 0) {
    return href;
  }
  const pathname = withoutHash.substring(0, queryAt);
  const query = withoutHash.substring(queryAt + 1);
  if (!query.includes('openIntent')) {
    return href;
  }
  const parts = query.split('&');
  const kept: string[] = [];
  for (const part of parts) {
    if (part.length === 0) {
      continue;
    }
    const eq = part.indexOf('=');
    const rawName = eq < 0 ? part : part.substring(0, eq);
    const name = decodeSearchParamsComponent(rawName);
    if (name === BRIDGE_OPEN_INTENT_ROUTE_PARAM) {
      continue;
    }
    const rawValue = eq < 0 ? '' : part.substring(eq + 1);
    kept.push(encodeSearchParamsComponent(name) + '=' +
      encodeSearchParamsComponent(decodeSearchParamsComponent(rawValue)));
  }
  return pathname + (kept.length > 0 ? '?' + kept.join('&') : '') + hashPart;
}

export function isStandaloneSessionHref(href: string): boolean {
  const hash = href.indexOf('#');
  const withoutHash = hash < 0 ? href : href.substring(0, hash);
  const queryAt = withoutHash.indexOf('?');
  const path = queryAt < 0 ? withoutHash : withoutHash.substring(0, queryAt);
  if (!STANDALONE_SESSION_RE.test(path)) {
    return false;
  }
  const query = queryAt < 0 ? '' : withoutHash.substring(queryAt + 1);
  return query.split('&').includes('standalone=1');
}

export function nextPaneIntent(): string {
  paneIntentCounter++;
  return Date.now().toString(36) + '-' + paneIntentCounter;
}

export function isValidMobileSessionItemTarget(value: string): boolean {
  const parsed = J.parse(value);
  if (parsed === null || !parsed.isObj()) {
    return false;
  }
  const sessionId = parsed.str('sessionId');
  const itemId = parsed.str('itemId');
  if (sessionId === null || itemId === null) {
    return false;
  }
  return sessionId.length >= 1 && sessionId.length <= MAX_OPAQUE_ID_LENGTH &&
    itemId.length >= 1 && itemId.length <= MAX_OPAQUE_ID_LENGTH;
}

export function isValidMobileSessionTarget(value: string): boolean {
  return isValidMobileSessionItemTarget(value) ||
    parseMobileSessionAccessTarget(value) !== null;
}

export class RouteParts {
  segments: string[] = [];
  names: string[] = [];
  values: string[] = [];
}

export function partsForHref(href: string): RouteParts {
  const out = new RouteParts();
  const path = routePathOfHref(href);
  const segments = path.split('/').filter((segment: string): boolean => segment.length > 0);
  for (const segment of segments) {
    out.segments.push(decodeComponentOrOriginal(segment));
  }
  const query = parseHrefQuery(href);
  out.names = query.names;
  out.values = query.values;
  return out;
}

export function partsForRoute(route: RouteInfo): RouteParts {
  const out = new RouteParts();
  const segments = route.pathname.split('/').filter((segment: string): boolean => segment.length > 0);
  for (const segment of segments) {
    out.segments.push(decodeComponentOrOriginal(segment));
  }
  if (route.params !== null) {
    route.params.forEach((value: string, key: string): void => {
      out.names.push(key);
      out.values.push(value);
    });
  }
  return out;
}

export function partsExactKey(parts: RouteParts): string {
  const pairs: string[][] = [];
  for (let i = 0; i < parts.names.length; i++) {
    if (parts.values[i] === '') {
      continue;
    }
    pairs.push([parts.names[i], parts.values[i]]);
  }
  pairs.sort((a: string[], b: string[]): number => (a[0] < b[0] ? -1 : a[0] > b[0] ? 1 : 0));
  return JSON.stringify([parts.segments, pairs]);
}

export function partsSessionKey(parts: RouteParts): string {
  const executionHost = queryFirstParts(parts, 'executionHost') ?? '';
  const peer = queryFirstParts(parts, 'expectedPeerFingerprint') ?? '';
  return JSON.stringify([parts.segments, executionHost, peer]);
}

function queryFirstParts(parts: RouteParts, name: string): string | null {
  for (let i = 0; i < parts.names.length; i++) {
    if (parts.names[i] === name) {
      return parts.values[i];
    }
  }
  return null;
}

export class ShellScreen {
  key: string = '';
  pathname: string = '/';
  params: Map<string, string> | null = null;
  trail: string[] | null = null;
}

export function screenRoute(screen: ShellScreen): RouteInfo {
  const route = new RouteInfo();
  route.pathname = screen.pathname;
  if (screen.params !== null) {
    const copy = new Map<string, string>();
    screen.params.forEach((value: string, key: string): void => {
      copy.set(key, value);
    });
    route.params = copy;
  }
  if (screen.trail !== null) {
    route.trail = screen.trail.slice();
  }
  return route;
}

export class ScreenMatch {
  count: number = -1;
  routeKey: string = '';
  target: string = '';
  source: string = '';
  previousExpectedRuntimeId: string | null = null;
}

function matchWithin(screens: ShellScreen[], focusedIndex: number, keyOf: (parts: RouteParts) => string,
  wanted: string, trackExpected: boolean): ScreenMatch | null {
  const out = new ScreenMatch();
  if (focusedIndex < 0 || focusedIndex >= screens.length) {
    return null;
  }
  const focused = screens[focusedIndex];
  if (focused.key.length === 0) {
    return null;
  }
  if (keyOf(partsForRoute(screenRoute(focused))) === wanted) {
    out.count = 0;
    out.routeKey = focused.key;
    out.target = 'shell-stack';
    out.source = focused.key;
    if (trackExpected) {
      out.previousExpectedRuntimeId = focused.params === null ? null :
        (focused.params.get('expectedBotRuntimeId') ?? null);
    }
    return out;
  }
  for (let index = focusedIndex - 1; index >= 0; index--) {
    const candidate = screens[index];
    if (candidate.key.length === 0) {
      return null;
    }
    if (keyOf(partsForRoute(screenRoute(candidate))) === wanted) {
      out.count = focusedIndex - index;
      out.routeKey = candidate.key;
      out.target = 'shell-stack';
      out.source = focused.key;
      if (trackExpected) {
        out.previousExpectedRuntimeId = candidate.params === null ? null :
          (candidate.params.get('expectedBotRuntimeId') ?? null);
      }
      return out;
    }
  }
  return null;
}

export class NativeStackReturn {
  kind: string = 'none';
  count: number = 0;
  routeKey: string = '';
  target: string = '';
  source: string = '';
}

export function nativeStackReturn(href: string, screens: ShellScreen[],
  focusedIndex: number): NativeStackReturn {
  const out = new NativeStackReturn();
  const match = matchWithin(screens, focusedIndex, partsExactKey, partsExactKey(partsForHref(href)),
    false);
  if (match === null) {
    return out;
  }
  if (match.count === 0) {
    out.kind = 'current';
    return out;
  }
  if (match.target.length === 0 || match.source.length === 0) {
    return out;
  }
  out.kind = 'navigate';
  out.count = match.count;
  out.routeKey = match.routeKey;
  out.target = match.target;
  out.source = match.source;
  return out;
}

export class NativeSessionReturn {
  kind: string = 'none';
  count: number = 0;
  routeKey: string = '';
  target: string = '';
  source: string = '';
  params: Map<string, string> | null = null;
  deleteBotItem: boolean = false;
}

export function nativeSessionReturn(href: string, screens: ShellScreen[],
  focusedIndex: number): NativeSessionReturn {
  const out = new NativeSessionReturn();
  const target = partsForHref(href);
  const paneKey = queryFirstParts(target, 'paneKey');
  if (paneKey === null || paneKey.length === 0) {
    return out;
  }
  if (!SESSION_RETURN_HREF_RE.test(href)) {
    return out;
  }
  const params = new Map<string, string>();
  const expectedBotRuntimeId = queryFirstParts(target, 'expectedBotRuntimeId') ?? '';
  const expectedBotSourceId = queryFirstParts(target, 'expectedBotSourceId') ?? '';
  const incomingOpenIntent = queryFirstParts(target, 'openIntent') ?? '';
  const paneIntent = queryFirstParts(target, 'paneIntent');
  const effectivePaneIntent = paneIntent !== null && paneIntent.length > 0 ? paneIntent :
    nextPaneIntent();
  const botItem = queryFirstParts(target, 'botItem');
  const match = matchWithin(screens, focusedIndex, partsSessionKey, partsSessionKey(target), true);
  if (match === null || match.target.length === 0 || match.source.length === 0 ||
    match.routeKey.length === 0) {
    return out;
  }
  const previous = match.previousExpectedRuntimeId;
  const hasRequestedRuntime = expectedBotRuntimeId.length > 0;
  const hasPrevious = previous !== null && previous.length > 0;
  if (!hasPrevious && !hasRequestedRuntime) {
    // replaceBotRequest returns no extra keys.
  } else {
    const openIntent = hasRequestedRuntime && incomingOpenIntent.length > 0
      ? incomingOpenIntent : nextPaneIntent();
    params.set('expectedBotRuntimeId', hasRequestedRuntime ? expectedBotRuntimeId : '');
    params.set('expectedBotSourceId', hasRequestedRuntime ? expectedBotSourceId : '');
    params.set('paneKey', '');
    params.set('paneIntent', hasRequestedRuntime ? openIntent : '');
    params.set('openIntent', openIntent);
  }
  params.set('paneKey', paneKey);
  if (botItem !== null && isValidMobileSessionTarget(botItem)) {
    params.set('botItem', botItem);
  } else {
    out.deleteBotItem = true;
  }
  params.set('paneIntent', effectivePaneIntent);
  out.kind = 'navigate';
  out.count = match.count;
  out.routeKey = match.routeKey;
  out.target = match.target;
  out.source = match.source;
  out.params = params;
  return out;
}

export class OpenTargetResult {
  route: RouteInfo = new RouteInfo();
  clearOpen: string | null = null;
  clearOpenIntent: string | null = null;
  nativeTarget: string | null = null;
  goesNative: boolean = false;
}

export class ShellOpenTarget {
  private hasLocated: boolean = false;
  private locatedSessionId: string | null = null;
  private locatedHref: string = '';
  private locatedTrail: string[] | null = null;
  private restore: string | null = null;
  private openIntentOwner: string | null = null;

  reset(): void {
    this.hasLocated = false;
    this.locatedSessionId = null;
    this.locatedHref = '';
    this.locatedTrail = null;
    this.restore = null;
    this.openIntentOwner = null;
  }

  recordLocation(sessionId: string, rawHref: string,
    reportedTrail: string[] | null): string {
    const href = stripOpenIntentParam(rawHref);
    if (sessionId.length > 0) {
      this.hasLocated = true;
      this.locatedSessionId = sessionId;
      this.locatedHref = href;
      this.locatedTrail = reportedTrail;
    }
    return href;
  }

  pageLost(offScreen: boolean): void {
    if (!offScreen && this.hasLocated) {
      this.locatedTrail = null;
    }
  }

  render(route: RouteInfo, sessionId: string | null, pageVersion: number | null,
    focused: boolean): OpenTargetResult {
    if (sessionId !== null && this.hasLocated && this.locatedSessionId !== sessionId) {
      this.locatedSessionId = sessionId;
      this.restore = this.locatedHref.startsWith(route.pathname + '/') &&
        this.locatedHref.length <= BRIDGE_MAX_ROUTE_PARAM_CHARS_LOCAL
        ? this.locatedHref : null;
    }
    const requested = firstRouteParam(route, BRIDGE_OPEN_ROUTE_PARAM);
    const requestedOpenIntent = firstRouteParam(route, BRIDGE_OPEN_INTENT_ROUTE_PARAM);
    const ownerBefore = this.openIntentOwner;
    const nextOwner = requestedOpenIntent === undefined ? null :
      (this.openIntentOwner === null ? sessionId : this.openIntentOwner);
    if (nextOwner !== this.openIntentOwner) {
      this.openIntentOwner = nextOwner;
    }
    const opensTargets = pageVersion !== null && pageVersion >= OPENS_TARGETS_PAGE_VERSION;
    const goesNative = requested !== undefined && pageVersion !== null && !opensTargets;
    const dropOpenIntent = requestedOpenIntent !== undefined &&
      ((pageVersion !== null && pageVersion < CLEARS_OPEN_INTENT_PAGE_VERSION) ||
        (sessionId !== null && ownerBefore !== null && ownerBefore !== sessionId));
    const open: string | undefined = goesNative ? undefined :
      (requested !== undefined ? requested :
        (opensTargets ? (this.restore !== null ? this.restore : undefined) : undefined));
    const trail: string[] | null = this.hasLocated ? this.locatedTrail : null;

    const result = new OpenTargetResult();
    result.goesNative = goesNative;
    if (goesNative && requested !== undefined) {
      result.clearOpen = requested;
      if (focused && acceptsWorkspacePeerHref(requested, true)) {
        result.nativeTarget = requested;
      }
    }
    if (dropOpenIntent && requestedOpenIntent !== undefined) {
      result.clearOpenIntent = requestedOpenIntent;
    }
    const next = new RouteInfo();
    next.pathname = route.pathname;
    next.trail = route.trail === null ? null : route.trail.slice();
    if (requested === open && !dropOpenIntent) {
      next.params = copyParams(route.params);
    } else {
      const params = new Map<string, string>();
      if (route.params !== null) {
        route.params.forEach((value: string, key: string): void => {
          params.set(key, value);
        });
      }
      params.delete(BRIDGE_OPEN_ROUTE_PARAM);
      if (dropOpenIntent) {
        params.delete(BRIDGE_OPEN_INTENT_ROUTE_PARAM);
      }
      if (open !== undefined) {
        params.set(BRIDGE_OPEN_ROUTE_PARAM, open);
      }
      next.params = params;
    }
    if (trail !== null && !asksOwnScreen(route)) {
      next.trail = trail.slice();
    }
    result.route = next;
    return result;
  }

  clearRouteParam(param: string, value: string, route: RouteInfo, pageVersion: number | null):
    RouteParamClearAction {
    const out = new RouteParamClearAction();
    out.param = param;
    out.value = value;
    if (param === BRIDGE_OPEN_ROUTE_PARAM) {
      this.restore = null;
    }
    if (param === 'paneKey' && pageVersion !== null &&
      pageVersion < CLEARS_PANE_INTENT_PAGE_VERSION && route.params !== null) {
      const expected = route.params.get('expectedBotRuntimeId');
      const paneKey = route.params.get('paneKey');
      const paneIntent = route.params.get('paneIntent');
      if (expected !== undefined && expected.length > 0 && paneKey === value &&
        paneIntent !== undefined && paneIntent.length > 0) {
        out.param = SESSION_PANE_INTENT_PARAM;
        out.value = paneIntent;
      }
    }
    return out;
  }
}

export class RouteParamClearAction {
  param: string = '';
  value: string = '';
}

function copyParams(params: Map<string, string> | null): Map<string, string> | null {
  if (params === null) {
    return null;
  }
  const out = new Map<string, string>();
  params.forEach((value: string, key: string): void => {
    out.set(key, value);
  });
  return out;
}

export function canonicalExecutionHostId(value: string | null | undefined): string | null {
  if (value === 'local') {
    return 'local';
  }
  if (value === null || value === undefined) {
    return null;
  }
  const normalized = value.trim();
  if (normalized.length === 0) {
    return null;
  }
  if (normalized === 'local') {
    return 'local';
  }
  let prefix = '';
  let encoded = '';
  if (normalized.startsWith('ssh:')) {
    prefix = 'ssh:';
    encoded = normalized.substring(4);
  } else if (normalized.startsWith('runtime:')) {
    prefix = 'runtime:';
    encoded = normalized.substring(8);
  } else {
    return null;
  }
  if (encoded.length === 0 || encoded.includes('|')) {
    return null;
  }
  try {
    const decoded = decodeURIComponent(encoded);
    if (decoded.length === 0) {
      return null;
    }
  } catch (e) {
    return null;
  }
  return prefix + encoded;
}

export function workspaceExecutionHostsMatch(left: string | null, right: string | null): boolean {
  const a = canonicalExecutionHostId(left);
  const b = canonicalExecutionHostId(right);
  const leftAbsent = left === null || left.length === 0;
  const rightAbsent = right === null || right.length === 0;
  return (!leftAbsent || a !== null) && (!rightAbsent || b !== null) && a === b;
}

export function peerBoundPageRoute(route: RouteInfo, hostId: string,
  params: Map<string, string>): RouteInfo {
  const fingerprint = params.get('expectedPeerFingerprint');
  const paramHost = params.get('hostId');
  if (fingerprint === undefined || fingerprint.length === 0 || paramHost !== hostId) {
    return route;
  }
  const paramExecutionHost = params.get('executionHost');
  if (!workspaceExecutionHostsMatch(paramExecutionHost ?? null,
    firstRouteParam(route, 'executionHost') ?? null)) {
    return route;
  }
  const existing = firstRouteParam(route, 'expectedPeerFingerprint');
  if (existing !== undefined && existing.length > 0) {
    return route;
  }
  const out = new RouteInfo();
  out.pathname = route.pathname;
  const nextParams = new Map<string, string>();
  if (route.params !== null) {
    route.params.forEach((value: string, key: string): void => {
      nextParams.set(key, value);
    });
  }
  nextParams.set('expectedPeerFingerprint', fingerprint);
  out.params = nextParams;
  if (route.trail !== null) {
    out.trail = route.trail.slice();
  }
  return out;
}

export function mobileSessionPathname(hostId: string, worktreeId: string): string {
  return '/h/' + encodeURIComponent(hostId) + '/session/' + encodeURIComponent(worktreeId);
}

export function hostPathname(hostId: string): string {
  return '/h/' + encodeURIComponent(hostId);
}

export function catchAllPathname(hostId: string, segments: string[]): string {
  let out = '/h/' + encodeURIComponent(hostId);
  for (const segment of segments) {
    out += '/' + encodeURIComponent(segment);
  }
  return out;
}

export function sessionScreenIdentity(params: Map<string, string>): Map<string, string> {
  const out = new Map<string, string>();
  params.forEach((value: string, key: string): void => {
    if (!SESSION_REQUEST_PARAMS.includes(key)) {
      out.set(key, value);
    }
  });
  return out;
}

export function buildSessionRouteParams(query: RouteParamsList): Map<string, string> {
  const out = new Map<string, string>();
  for (let i = 0; i < query.names.length; i++) {
    const name = query.names[i];
    const value = query.values[i];
    if (value.length > 0 && (SESSION_OPTIONAL_PARAMS.includes(name) ||
      SESSION_REQUEST_PARAMS.includes(name))) {
      if (!out.has(name)) {
        out.set(name, value);
      }
    }
  }
  const executionHost = canonicalExecutionHostId(queryFirst(query, 'executionHost'));
  if (executionHost !== null) {
    out.set('executionHost', executionHost);
  }
  return out;
}

export function buildHostRouteParams(hostId: string, query: RouteParamsList): Map<string, string> | null {
  const open = queryFirst(query, BRIDGE_OPEN_ROUTE_PARAM) ?? '';
  const prefix = '/h/' + encodeURIComponent(hostId) + '/session/';
  if (!open.startsWith(prefix)) {
    return null;
  }
  const out = new Map<string, string>();
  out.set(BRIDGE_OPEN_ROUTE_PARAM, open);
  return out;
}

export function catchAllRouteParams(query: RouteParamsList): Map<string, string> | null {
  const out = new Map<string, string>();
  for (let i = 0; i < query.names.length; i++) {
    const name = query.names[i];
    if (name === 'hostId' || name === 'page' || name === '#') {
      continue;
    }
    if (!out.has(name)) {
      out.set(name, query.values[i]);
    }
  }
  return out.size > 0 ? out : null;
}

export function eraseSessionRequestParam(route: RouteInfo, param: string, value: string):
  Map<string, string> | null {
  if (route.params === null) {
    return null;
  }
  const held: Map<string, string> = new Map<string, string>();
  held.set('paneKey', route.params.get('paneKey') ?? '');
  held.set('paneIntent', route.params.get('paneIntent') ?? '');
  held.set('botItem', route.params.get('botItem') ?? '');
  held.set('homeDraft', route.params.get('homeDraft') ?? '');
  held.set('expectedBotRuntimeId', route.params.get('expectedBotRuntimeId') ?? '');
  held.set('openIntent', route.params.get('openIntent') ?? '');
  const heldValue = held.get(param);
  if (value.length === 0 || heldValue === undefined || value !== heldValue) {
    return null;
  }
  const expected = held.get('expectedBotRuntimeId') ?? '';
  const paneIntent = held.get('paneIntent') ?? '';
  if (param === 'paneIntent') {
    if (expected.length > 0) {
      const out = new Map<string, string>();
      out.set('expectedBotRuntimeId', '');
      out.set('expectedBotSourceId', '');
      out.set('paneKey', '');
      out.set('paneIntent', '');
      return out;
    }
    return null;
  }
  if (expected.length > 0 && paneIntent.length > 0 &&
    (param === 'expectedBotRuntimeId' || param === 'paneKey')) {
    return null;
  }
  if (param === 'expectedBotRuntimeId') {
    const out = new Map<string, string>();
    out.set('expectedBotRuntimeId', '');
    out.set('expectedBotSourceId', '');
    return out;
  }
  const out = new Map<string, string>();
  out.set(param, '');
  return out;
}

export function keepPairConfirmServerName(href: string,
  namesByCode: Map<string, string>): string {
  const queryAt = href.indexOf('?');
  if (queryAt < 0 || href.substring(0, queryAt) !== '/pair-confirm') {
    return href;
  }
  const fields = href.substring(queryAt + 1).split('&');
  const valueOf = (name: string): string | null => {
    const prefix = name + '=';
    for (const field of fields) {
      if (field.startsWith(prefix)) {
        const raw = field.substring(prefix.length);
        try {
          return decodeURIComponent(raw.replace(/\+/g, ' '));
        } catch (e) {
          return null;
        }
      }
    }
    return null;
  };
  const server = valueOf('server');
  const code = valueOf('code');
  const trimmedServer = server === null ? '' : server.trim();
  if (trimmedServer.length > 0 && code !== null && code.length > 0) {
    const stored = namesByCode.get(code);
    if (stored !== undefined) {
      namesByCode.delete(code);
    }
    namesByCode.set(code, sliceAtCodeUnitLimit(trimmedServer, 80));
    while (namesByCode.size > 4) {
      const oldest: string | null = firstMapKey(namesByCode);
      if (oldest === null) {
        break;
      }
      namesByCode.delete(oldest);
    }
  }
  const kept = fields.filter((field: string): boolean => !field.startsWith('server='));
  return '/pair-confirm?' + kept.join('&');
}

function firstMapKey(map: Map<string, string>): string | null {
  let first: string | null = null;
  map.forEach((_value: string, key: string): void => {
    if (first === null) {
      first = key;
    }
  });
  return first;
}

export function cancelledShellNavigationTarget(url: string | null | undefined): string | null {
  if (url === null || url === undefined) {
    return null;
  }
  return readBridgeExternalLinkUrl(url, 16_384);
}

export function routeOwnerHostId(pathname: string): string | null {
  if (pathname === '/') {
    return null;
  }
  const segments = pathname.split('/');
  if (segments.length >= 3 && segments[0] === '' && segments[1] === 'h' &&
    segments[2].length > 0) {
    return decodeComponentOrOriginal(segments[2]);
  }
  return null;
}

export function routeOwnedByHost(href: string, hostId: string): boolean {
  return isHostRouteOf(href, hostId);
}

function isBundleFetchRefusalCode(code: string): boolean {
  return BUNDLE_FETCH_REFUSALS.includes(code);
}

export function readMobileWebBundleErrorCode(error: Object | null | undefined): string | null {
  if (error instanceof BundleWindowError) {
    const bundleCode = (error as BundleWindowError).code;
    if (MOBILE_WEB_BUNDLE_ERROR_CODES.includes(bundleCode)) {
      return bundleCode;
    }
  }
  if (!(error instanceof Error)) {
    return null;
  }
  const message = (error as Error).message;
  const headMatch = LEADING_CODE_TOKEN.exec(message);
  if (headMatch === null) {
    return null;
  }
  const head = headMatch[0];
  if (MOBILE_WEB_BUNDLE_ERROR_CODES.includes(head)) {
    return head;
  }
  if (message.startsWith(head + ': ')) {
    const rest = message.substring(head.length + 2);
    const next = LEADING_CODE_TOKEN.exec(rest);
    if (next !== null && MOBILE_WEB_BUNDLE_ERROR_CODES.includes(next[0])) {
      return next[0];
    }
  }
  return null;
}

function isLogicalCutoverError(error: Object | null | undefined): boolean {
  return error instanceof Error &&
    (error as Error).message === 'RPC interrupted by connection migration';
}

function isHostNotConnectedError(error: Object | null | undefined): boolean {
  if (!(error instanceof Error)) {
    return false;
  }
  const message = (error as Error).message;
  return message.startsWith('Not connected:') || message === 'Client suspended' ||
    message === 'Client closed';
}

export function updateFailureCauseOf(error: Object | null | undefined): ShellFailureCause {
  const cause = new ShellFailureCause();
  if (isRpcDeliveryUnknown(error) || isLogicalCutoverError(error)) {
    cause.reason = 'connection-lost';
    cause.hostCode = null;
    return cause;
  }
  const hostCode = readMobileWebBundleErrorCode(error);
  if (hostCode !== null) {
    cause.reason = 'host-refused';
    cause.hostCode = hostCode;
    return cause;
  }
  if (error instanceof BundleWindowError) {
    const code = (error as BundleWindowError).code;
    if (isBundleFetchRefusalCode(code)) {
      cause.reason = code;
      cause.hostCode = null;
      return cause;
    }
    if (code === 'chunk-malformed' || code === 'bundle-unreadable') {
      cause.reason = 'reply-unreadable';
      cause.hostCode = null;
      return cause;
    }
  }
  if (error instanceof Error) {
    const message = (error as Error).message;
    if (message.startsWith('fetch-stopped')) {
      cause.reason = 'fetch-stopped';
      cause.hostCode = null;
      return cause;
    }
    if (message.startsWith('The host sent a reply this app could not read')) {
      cause.reason = 'reply-unreadable';
      cause.hostCode = null;
      return cause;
    }
  }
  if (isHostNotConnectedError(error)) {
    cause.reason = 'no-connection';
    cause.hostCode = null;
    return cause;
  }
  cause.reason = 'unrecognised-error';
  cause.hostCode = null;
  return cause;
}

export class GateStatusFacts {
  appVersion: string | null = null;
  capabilities: string[] = [];
  protocolVersion: number | null = null;
  minCompatibleMobileVersion: number | null = null;
}

export function sameGates(a: ShellGates | null, b: ShellGates): boolean {
  if (a === null) {
    return false;
  }
  if (a.reachability !== b.reachability || a.statusPending !== b.statusPending ||
    a.statusReadable !== b.statusReadable || a.retrying !== b.retrying ||
    a.protocolVersion !== b.protocolVersion ||
    a.minCompatibleMobileVersion !== b.minCompatibleMobileVersion ||
    a.hostCapabilities.length !== b.hostCapabilities.length) {
    return false;
  }
  for (let i = 0; i < a.hostCapabilities.length; i++) {
    if (a.hostCapabilities[i] !== b.hostCapabilities[i]) {
      return false;
    }
  }
  return true;
}

export function shellStatusHeadline(kind: string): string {
  if (kind === 'checking') {
    return 'Checking your computer';
  }
  if (kind === 'fetching') {
    return 'Downloading AICloud';
  }
  if (kind === 'activating') {
    return 'Opening AICloud';
  }
  if (kind === 'offline') {
    return 'Connecting to your computer';
  }
  if (kind === 'failed') {
    return 'Couldn’t open AICloud';
  }
  return 'AICloud';
}
