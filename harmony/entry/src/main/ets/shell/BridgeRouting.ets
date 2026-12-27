import { utf8Encode } from '../core/Bytes';
import { J } from '../core/Json';
import { BundleRouteDef } from './BundleStore';

export const BRIDGE_PROTOCOL_VERSION: number = 1;
export const BRIDGE_ID_PATTERN: RegExp = /^[A-Za-z0-9_-]{22}$/;
export const BRIDGE_MAX_MESSAGE_BYTES: number = 640 * 1024;
export const BRIDGE_MAX_REPLY_BYTES: number = 8 * 1024 * 1024;
export const BRIDGE_MAX_REPLY_PARTS: number = Math.ceil((BRIDGE_MAX_REPLY_BYTES * 2) /
  BRIDGE_MAX_MESSAGE_BYTES) + 1;
export const BRIDGE_MAX_DEPTH: number = 16;
export const BRIDGE_MAX_NODES: number = 20_000;
export const BRIDGE_MAX_METHOD_CHARS: number = 64;
export const BRIDGE_MAX_ERROR_MESSAGE_CHARS: number = 16 * 1024;
export const BRIDGE_MAX_ROUTE_PATHNAME_CHARS: number = 1024;
export const BRIDGE_MAX_ROUTE_PARAM_CHARS: number = 1024;
export const BRIDGE_MAX_ROUTE_PARAMS: number = 32;
export const BRIDGE_MAX_ROUTE_HREF_CHARS: number = 2048;
export const BRIDGE_MAX_ROUTE_TRAIL_ENTRIES: number = 12;
export const BRIDGE_MAX_EXTERNAL_LINK_CHARS: number = 16_384;
export const BRIDGE_LEGACY_EXTERNAL_LINK_CHARS: number = 2048;
export const BRIDGE_MAX_PAGE_ROUTES: number = 64;
export const BRIDGE_MAX_HOST_FIELD_CHARS: number = 1024;
export const BRIDGE_MAX_PENDING_REQUESTS: number = 64;
export const BRIDGE_MAX_PENDING_DESKTOP_REQUESTS: number = 60;
export const BRIDGE_MAX_SUBSCRIPTIONS: number = 32;
export const BRIDGE_MAX_VIEWPORT_COLS: number = 1000;
export const BRIDGE_MAX_VIEWPORT_ROWS: number = 500;
export const BRIDGE_MAX_UNACKED_FRAMES: number = 256;
export const BRIDGE_MAX_UNACKED_BYTES: number = 4 * 1024 * 1024;
export const BRIDGE_MAX_SAFE_AREA_INSET: number = 4096;

export const BRIDGE_FAULT_GRANT: string = 'fault';
export const BRIDGE_NAVIGATE_BACK_NOTIFY: string = 'navigate-back';
export const BRIDGE_EXTERNAL_LINK_GRANT: string = 'externalLink';
export const BRIDGE_RPC_ENVELOPE_GRANT: string = 'rpcEnvelope';
export const BRIDGE_LONG_EXTERNAL_LINK_GRANT: string = 'externalLinkLong';
export const BRIDGE_HOST_CATALOGS_GRANT: string = 'hostCatalogs';
export const BRIDGE_SESSION_PANE_RETURN_GRANT: string = 'sessionPaneReturn';
export const BRIDGE_CHAT_VISUAL_FRAME_GRANT: string = 'chatVisualFrame';
export const BRIDGE_RELAYED_GROUP_ROUTE_GRANT: string = 'relayedGroupRoute';
export const BRIDGE_CONNECTOR_RETURN_GRANT: string = 'connectorReturn';
export const BRIDGE_CHAT_DISMISS_ZONE_GRANT: string = 'chatDismissZone';
export const BRIDGE_WORKSPACE_PEER_ROUTES_GRANT: string = 'workspacePeerRoutes';
export const BRIDGE_SCREENCAST_BINARY_GRANT: string = 'screencastBinary';
export const BRIDGE_HAPTICS_GRANT: string = 'haptics';
export const BRIDGE_EXTERNAL_NAVIGATION_GRANT: string = 'externalNavigation';
export const BRIDGE_TERMINAL_KEY_RAIL_GRANT: string = 'terminalKeyRail';
export const BRIDGE_STORAGE_GRANT: string = 'storage';
export const BRIDGE_NAVIGATE_GRANT: string = 'navigate';

export const BRIDGE_SHELL_GRANTS: string[] = [
  BRIDGE_FAULT_GRANT,
  BRIDGE_RPC_ENVELOPE_GRANT,
  BRIDGE_HOST_CATALOGS_GRANT,
  BRIDGE_SESSION_PANE_RETURN_GRANT,
  BRIDGE_CHAT_VISUAL_FRAME_GRANT,
  BRIDGE_LONG_EXTERNAL_LINK_GRANT,
  BRIDGE_RELAYED_GROUP_ROUTE_GRANT,
  BRIDGE_CONNECTOR_RETURN_GRANT,
  BRIDGE_WORKSPACE_PEER_ROUTES_GRANT
];

export const BRIDGE_NATIVE_VERB_NAMES: string[] = [
  'native.clipboard.write',
  'native.clipboard.read',
  'native.media.pick',
  'native.media.read',
  'native.media.release',
  'native.media.name',
  'native.media.skipped',
  'native.audio.start',
  'native.audio.read',
  'native.audio.stop',
  'native.storage.read',
  'native.pdf.view',
  'native.document.view',
  'native.file.share',
  'native.video.save',
  'native.image.act',
  'native.speech.act',
  'native.store.rows',
  'native.a11y.announce',
  'native.link.open',
  'native.sharedagents.act',
  'native.pairings.installations'
];

export const MOBILE_WEB_SHELL_GRANTS: string[] = [
  'navigate',
  'storage',
  'externalLink',
  BRIDGE_SCREENCAST_BINARY_GRANT,
  BRIDGE_HAPTICS_GRANT,
  BRIDGE_EXTERNAL_NAVIGATION_GRANT,
  BRIDGE_TERMINAL_KEY_RAIL_GRANT,
  ...BRIDGE_NATIVE_VERB_NAMES
];

export function bridgePendingRequestCap(isNative: boolean): number {
  return isNative ? BRIDGE_MAX_PENDING_REQUESTS : BRIDGE_MAX_PENDING_DESKTOP_REQUESTS;
}

export const BRIDGE_ROUTE_SEGMENT_SOURCE: string =
  '(?!(?:\\.|%2[eE]){1,2}(?:[/?]|$))[^/\\\\?#\\s]+';
const ROUTE_PATH_SOURCE: string = '/(?:' + BRIDGE_ROUTE_SEGMENT_SOURCE + '(?:/' +
  BRIDGE_ROUTE_SEGMENT_SOURCE + ')*/?)?';
export const BRIDGE_ROUTE_PATHNAME_PATTERN: RegExp = new RegExp('^' + ROUTE_PATH_SOURCE + '$');
export const BRIDGE_ROUTE_HREF_PATTERN: RegExp =
  new RegExp('^' + ROUTE_PATH_SOURCE + '(?:\\?[^#\\s]*)?$');

export class RouteInfo {
  pathname: string = '/';
  params: Map<string, string> | null = null;
  trail: string[] | null = null;
}

export function matchesRoutePathname(pathname: string): boolean {
  return BRIDGE_ROUTE_PATHNAME_PATTERN.test(pathname);
}

export function matchesRouteHref(href: string): boolean {
  return BRIDGE_ROUTE_HREF_PATTERN.test(href);
}

export function readBridgeRoute(node: J | null): RouteInfo | null {
  if (node === null || !node.isObj()) {
    return null;
  }
  const pathname = node.str('pathname');
  if (pathname === null || pathname.length < 1 || pathname.length > BRIDGE_MAX_ROUTE_PATHNAME_CHARS ||
    !BRIDGE_ROUTE_PATHNAME_PATTERN.test(pathname)) {
    return null;
  }
  const route = new RouteInfo();
  route.pathname = pathname;
  const paramsNode = node.get('params');
  if (paramsNode !== null) {
    if (!paramsNode.isObj()) {
      return null;
    }
    const obj = paramsNode.asObject();
    if (obj === null || obj.size > BRIDGE_MAX_ROUTE_PARAMS) {
      return null;
    }
    let valid = true;
    const params = new Map<string, string>();
    obj.forEach((value: J, key: string) => {
      if (!valid) {
        return;
      }
      if (key.length < 1 || key.length > BRIDGE_MAX_ROUTE_PARAM_CHARS ||
        value.kind !== J.STR || value.s.length > BRIDGE_MAX_ROUTE_PARAM_CHARS) {
        valid = false;
        return;
      }
      params.set(key, value.s);
    });
    if (!valid) {
      return null;
    }
    route.params = params;
  }
  const trailNode = node.get('trail');
  if (trailNode !== null) {
    const arr = trailNode.asArray();
    if (arr === null || arr.length < 2 || arr.length > BRIDGE_MAX_ROUTE_TRAIL_ENTRIES) {
      return null;
    }
    const trail: string[] = [];
    for (const item of arr) {
      if (item.kind !== J.STR || item.s.length < 1 ||
        item.s.length > BRIDGE_MAX_ROUTE_HREF_CHARS || !BRIDGE_ROUTE_HREF_PATTERN.test(item.s)) {
        return null;
      }
      trail.push(item.s);
    }
    route.trail = trail;
  }
  return route;
}

export function routeToJ(route: RouteInfo): J {
  const map = new Map<string, J>();
  map.set('pathname', J.vStr(route.pathname));
  if (route.params !== null) {
    const paramsMap = new Map<string, J>();
    route.params.forEach((value: string, key: string) => {
      paramsMap.set(key, J.vStr(value));
    });
    map.set('params', J.vObj(paramsMap));
  }
  if (route.trail !== null) {
    const trail: J[] = [];
    for (const href of route.trail) {
      trail.push(J.vStr(href));
    }
    map.set('trail', J.vArr(trail));
  }
  return J.vObj(map);
}

export function cloneRoute(route: RouteInfo): RouteInfo {
  const out = new RouteInfo();
  out.pathname = route.pathname;
  if (route.params !== null) {
    const params = new Map<string, string>();
    route.params.forEach((value: string, key: string) => {
      params.set(key, value);
    });
    out.params = params;
  }
  if (route.trail !== null) {
    out.trail = route.trail.slice();
  }
  return out;
}

export function validateRoute(route: RouteInfo | null): RouteInfo | null {
  if (route === null) {
    return null;
  }
  return readBridgeRoute(routeToJ(route));
}

const SEARCH_PARAM_HEX: string = '0123456789ABCDEF';

function pctByte(byte: number): string {
  return '%' + SEARCH_PARAM_HEX.charAt((byte >> 4) & 15) + SEARCH_PARAM_HEX.charAt(byte & 15);
}

export function encodeSearchParamsComponent(value: string): string {
  const bytes = utf8Encode(value);
  let out = '';
  for (let i = 0; i < bytes.length; i++) {
    const b = bytes[i];
    if (b === 0x20) {
      out += '+';
      continue;
    }
    const alnum = (b >= 0x30 && b <= 0x39) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A);
    if (alnum || b === 0x2A || b === 0x2D || b === 0x2E || b === 0x5F) {
      out += String.fromCharCode(b);
    } else {
      out += pctByte(b);
    }
  }
  return out;
}

export function decodeSearchParamsComponent(raw: string): string {
  const spaced = raw.split('+').join(' ');
  try {
    return decodeURIComponent(spaced);
  } catch (e) {
    return spaced;
  }
}

export function shellScreenRouteKey(route: RouteInfo): string {
  if (route.params === null || route.params.size === 0) {
    return route.pathname;
  }
  const parts: string[] = [];
  route.params.forEach((value: string, key: string) => {
    parts.push(encodeSearchParamsComponent(key) + '=' + encodeSearchParamsComponent(value));
  });
  return parts.length === 0 ? route.pathname : route.pathname + '?' + parts.join('&');
}

export function shellScreenRoute(route: RouteInfo | null): RouteInfo | null {
  return readBridgeRoute(route === null ? null : routeToJ(route));
}

export function bridgeRouteMoved(held: RouteInfo | null, next: RouteInfo | null): boolean {
  if (held === null || next === null) {
    return held !== next;
  }
  return shellScreenRouteKey(held) !== shellScreenRouteKey(next);
}

export class BridgeRouteUpdate {
  kind: string = 'refuse';
  route: RouteInfo | null = null;
  issue: string = '';
}

export function readBridgeRouteUpdate(held: RouteInfo | null, next: RouteInfo | null,
  deliverable: boolean): BridgeRouteUpdate {
  const update = new BridgeRouteUpdate();
  if (held === null) {
    update.issue = 'no-route';
    return update;
  }
  const parsed = validateRoute(next);
  if (parsed === null) {
    update.issue = 'unreadable-route';
    return update;
  }
  if (parsed.pathname !== held.pathname) {
    update.issue = 'not-this-screen';
    return update;
  }
  update.route = parsed;
  update.kind = bridgeRouteMoved(held, parsed) && deliverable ? 'send' : 'hold';
  return update;
}

function isDynamicSegment(segment: string): boolean {
  return segment.startsWith('[') && segment.endsWith(']');
}

function isRestSegment(segment: string): boolean {
  return isDynamicSegment(segment) && segment.slice(1, -1).startsWith('...');
}

export function routePatternRefusal(pattern: string): string | null {
  const segments = pattern.split('/');
  const rest: number[] = [];
  for (let i = 0; i < segments.length; i++) {
    if (isRestSegment(segments[i])) {
      rest.push(i);
    }
  }
  if (rest.length > 1) {
    return 'rest-segments-repeated';
  }
  return rest.length === 1 && rest[0] !== segments.length - 1 ? 'rest-segment-not-last' : null;
}

export function matchesRoutePattern(pathname: string, pattern: string): boolean {
  if (routePatternRefusal(pattern) !== null) {
    return false;
  }
  const actual = pathname.split('/');
  const expected = pattern.split('/');
  const lastExpected = expected.length > 0 ? expected[expected.length - 1] : '';
  const fixed = isRestSegment(lastExpected) ? expected.length - 1 : expected.length;
  if (fixed === expected.length ? actual.length !== fixed : actual.length <= fixed) {
    return false;
  }
  for (let i = 0; i < fixed; i++) {
    const segment = expected[i];
    const value = actual[i];
    if (value === undefined) {
      return false;
    }
    if (isDynamicSegment(segment)) {
      if (value.length === 0) {
        return false;
      }
    } else if (segment !== value) {
      return false;
    }
  }
  for (let i = fixed; i < actual.length; i++) {
    if (actual[i].length === 0) {
      return false;
    }
  }
  return true;
}

function implementsMobileWebGrant(name: string): boolean {
  return MOBILE_WEB_SHELL_GRANTS.some((grant: string): boolean => grant === name);
}

export function implementedRouteEntries(routes: BundleRouteDef[] | null): BundleRouteDef[] {
  const list = routes ?? [];
  const out: BundleRouteDef[] = [];
  for (const route of list) {
    if (route.grants.every((grant: string): boolean => implementsMobileWebGrant(grant))) {
      out.push(route);
    }
  }
  return out;
}

export function effectiveRouteGrants(route: BundleRouteDef): string[] {
  const all: string[] = [];
  for (const grant of route.grants) {
    if (implementsMobileWebGrant(grant)) {
      all.push(grant);
    }
  }
  for (const grant of route.optionalGrants) {
    if (implementsMobileWebGrant(grant)) {
      all.push(grant);
    }
  }
  return all;
}

export function grantsForRoute(routes: BundleRouteDef[] | null, pathname: string): string[] {
  const list = routes ?? [];
  const matching: BundleRouteDef[] = [];
  for (const route of list) {
    if (matchesRoutePattern(pathname, route.pathname)) {
      matching.push(route);
    }
  }
  let declared: BundleRouteDef | null = null;
  for (const route of matching) {
    const hasRest = route.pathname.split('/').some((segment: string): boolean =>
      isRestSegment(segment));
    if (!hasRest) {
      declared = route;
      break;
    }
  }
  if (declared === null && matching.length > 0) {
    declared = matching[0];
  }
  return declared === null ? [] : effectiveRouteGrants(declared);
}

export function hostAreaRoot(pathname: string): string | null {
  const parts = pathname.split('/');
  if (parts.length < 3) {
    return null;
  }
  const empty = parts[0];
  const h = parts[1];
  const host = parts[2];
  return empty === '' && h === 'h' && host !== undefined && host !== '' ? '/h/' + host : null;
}

function pageCanOwnHostArea(entries: BundleRouteDef[], root: string): boolean {
  for (const route of entries) {
    if (route.canOwnHostArea && matchesRoutePattern(root, route.pathname)) {
      return true;
    }
  }
  return false;
}

function servesWideLayout(entries: BundleRouteDef[], pathname: string, wide: boolean): boolean {
  const root = hostAreaRoot(pathname);
  return !wide || (root !== null && pageCanOwnHostArea(entries, root));
}

export class RouteGrantEntry {
  pathname: string = '';
  grants: string[] = [];
}

export class RouteView {
  pageRoutes: string[] = [];
  pageRouteGrants: RouteGrantEntry[] = [];
  routeGrants: string[] = [];
  ownsHostArea: boolean = false;
}

function hostAreaGrants(entries: BundleRouteDef[]): string[] {
  const seen = new Set<string>();
  const out: string[] = [];
  for (const entry of entries) {
    for (const grant of effectiveRouteGrants(entry)) {
      if (!seen.has(grant)) {
        seen.add(grant);
        out.push(grant);
      }
    }
  }
  if (!seen.has('native.storage.read')) {
    out.push('native.storage.read');
  }
  return out;
}

export function routeViewOf(routes: BundleRouteDef[] | null, pathname: string,
  wide: boolean): RouteView {
  const view = new RouteView();
  const entries = implementedRouteEntries(routes);
  const root = hostAreaRoot(pathname);
  if (!servesWideLayout(entries, pathname, wide)) {
    return view;
  }
  let canOwn = false;
  if (root !== null) {
    for (const route of entries) {
      if (route.canOwnHostArea && matchesRoutePattern(root, route.pathname) &&
        (wide || route.canOwnHostAreaAcrossLayouts)) {
        canOwn = true;
        break;
      }
    }
  }
  const owns = canOwn && pathname === root;
  const paired: BundleRouteDef[] = [];
  if (canOwn && !owns && root !== null) {
    for (const route of entries) {
      if (!matchesRoutePattern(root, route.pathname)) {
        paired.push(route);
      }
    }
  } else {
    for (const route of entries) {
      paired.push(route);
    }
  }
  for (const route of entries) {
    view.pageRoutes.push(route.pathname);
  }
  for (const route of paired) {
    const entry = new RouteGrantEntry();
    entry.pathname = route.pathname;
    entry.grants = effectiveRouteGrants(route);
    view.pageRouteGrants.push(entry);
  }
  view.routeGrants = owns ? hostAreaGrants(entries) : grantsForRoute(routes, pathname);
  view.ownsHostArea = owns;
  return view;
}

export function isHostRouteOf(href: string, hostId: string): boolean {
  const cut = href.search(/[?#]/);
  const path = cut < 0 ? href : href.substring(0, cut);
  return path === '/h/' + hostId || path === '/h/' + encodeURIComponent(hostId);
}

/* Page storage allowlist and negotiation. */

export const PAGE_STORAGE_CLOSED_BOT_GROUP_THREADS_PREFIX: string = 'orca:closedBotGroupThreads:';

export const TERMINAL_SHORTCUT_STORAGE_KEYS: string[] = [
  'orca:terminal-accessory-layout',
  'orca:custom-accessory-keys'
];

export const PAGE_STORAGE_EXACT_KEYS: string[] = [
  'orca:last-visited-worktree',
  'orca:hostSidebarWidth',
  'orca:hostDockWidth',
  'orca:terminal-accessory-layout',
  'orca:custom-accessory-keys',
  'orca:defaultSessionView',
  'orca:mobileStructuredSendOperations:v1',
  'orca:terminalTextScale',
  'orca:terminalAutocompleteEnabled',
  'orca:terminalLinkOpenMode',
  'orca:terminalSplitLayout',
  'orca:terminalFontStyle',
  'orca:nativeChatText',
  'orca:newAgentSurface',
  'orca:usagePercentageDisplay',
  'orca:fileExplorerCompactFolders',
  'orca:terminal-input-history',
  'orca:terminal-direction-pad',
  'orca:terminalPredictiveEchoMode',
  'orca:terminalPredictiveEchoStyle',
  'orca:browserViewModes',
  'orca:nativeChat:recentMentions',
  'orca:hiddenTaskSources',
  'orca:botGroupItemsEverywhere'
];

export const NEGOTIATED_PAGE_STORAGE_KEYS: string[] = [
  'orca:terminalSplitLayout',
  'orca:terminalFontStyle',
  'orca:nativeChatText',
  'orca:newAgentSurface',
  'orca:usagePercentageDisplay',
  'orca:fileExplorerCompactFolders',
  'orca:terminal-input-history',
  'orca:terminal-direction-pad',
  'orca:terminalPredictiveEchoMode',
  'orca:terminalPredictiveEchoStyle',
  'orca:browserViewModes',
  'orca:nativeChat:recentMentions',
  'orca:hiddenTaskSources',
  'orca:botGroupItemsEverywhere',
  PAGE_STORAGE_CLOSED_BOT_GROUP_THREADS_PREFIX
];

export const PAGE_STORAGE_KEY_PREFIXES: string[] = [
  'orca:pins:',
  'orca:nativeChatTabs:',
  'orca:terminalLiveInputDisabled:',
  'orca:terminalDrafts:',
  PAGE_STORAGE_CLOSED_BOT_GROUP_THREADS_PREFIX
];

export const PAGE_STORAGE_MAX_VALUE_CHARS: number = 16 * 1024;
export const PAGE_STORAGE_MAX_KEY_CHARS: number = 256;
export const PAGE_STORAGE_MAX_ENTRIES: number = 32;

const WORKSPACE_KEY_PREFIXES: string[] = [
  'orca:nativeChatTabs:',
  'orca:terminalLiveInputDisabled:',
  'orca:terminalDrafts:'
];

const HOST_SCOPED_KEY_PREFIXES: string[] = [
  'orca:nativeChatTabs:',
  'orca:terminalLiveInputDisabled:',
  'orca:terminalDrafts:',
  PAGE_STORAGE_CLOSED_BOT_GROUP_THREADS_PREFIX
];

export class PageStorageHeld {
  storage: Map<string, string> = new Map<string, string>();
  storageOversize: string[] = [];
}

export class PageStorageInitResult {
  entries: Map<string, string> = new Map<string, string>();
  dropped: string[] = [];
  oversize: string[] = [];
}

export class RouteScope {
  hostId: string = '';
  id: string = '';
}

export function isPageStorageKey(key: string): boolean {
  if (key.length > PAGE_STORAGE_MAX_KEY_CHARS) {
    return false;
  }
  for (const allowed of PAGE_STORAGE_EXACT_KEYS) {
    if (allowed === key) {
      return true;
    }
  }
  for (const prefix of PAGE_STORAGE_KEY_PREFIXES) {
    if (key.startsWith(prefix) && key.length > prefix.length) {
      return true;
    }
  }
  return false;
}

export function pageReadsStorageKey(key: string, declared: string[] | null): boolean {
  const negotiationKey = key.startsWith(PAGE_STORAGE_CLOSED_BOT_GROUP_THREADS_PREFIX)
    ? PAGE_STORAGE_CLOSED_BOT_GROUP_THREADS_PREFIX : key;
  let negotiated = false;
  for (const candidate of NEGOTIATED_PAGE_STORAGE_KEYS) {
    if (candidate === negotiationKey) {
      negotiated = true;
      break;
    }
  }
  if (!negotiated) {
    return true;
  }
  return declared !== null && declared.includes(negotiationKey);
}

export function pageStorageForReader(held: PageStorageHeld, declared: string[] | null): PageStorageHeld {
  const out = new PageStorageHeld();
  held.storage.forEach((value: string, key: string) => {
    if (pageReadsStorageKey(key, declared)) {
      out.storage.set(key, value);
    }
  });
  for (const key of held.storageOversize) {
    if (pageReadsStorageKey(key, declared)) {
      out.storageOversize.push(key);
    }
  }
  return out;
}

function pageRouteScope(pathname: string, route: string): RouteScope | null {
  const segments = pathname.split('/');
  if (segments.length !== 5 || segments[0] !== '' || segments[1] !== 'h' || segments[3] !== route) {
    return null;
  }
  try {
    const hostId = decodeURIComponent(segments[2] !== undefined ? segments[2] : '');
    const id = decodeURIComponent(segments[4] !== undefined ? segments[4] : '');
    if (hostId === '' || id === '') {
      return null;
    }
    const scope = new RouteScope();
    scope.hostId = hostId;
    scope.id = id;
    return scope;
  } catch (e) {
    return null;
  }
}

export function pageRouteWorkspace(pathname: string): RouteScope | null {
  return pageRouteScope(pathname, 'session');
}

export function workspaceScopedKey(prefix: string, hostId: string, worktreeId: string): string {
  return prefix + encodeURIComponent(hostId) + ':' + encodeURIComponent(worktreeId);
}

export function closedBotGroupThreadsStorageKey(hostId: string, groupId: string): string {
  return workspaceScopedKey(PAGE_STORAGE_CLOSED_BOT_GROUP_THREADS_PREFIX, hostId, groupId);
}

export function isHostWorkspaceStorageKey(key: string, hostId: string): boolean {
  const scope = encodeURIComponent(hostId) + ':';
  if (!isPageStorageKey(key)) {
    return false;
  }
  for (const prefix of HOST_SCOPED_KEY_PREFIXES) {
    if (key.startsWith(prefix + scope) && key.length > prefix.length + scope.length) {
      return true;
    }
  }
  return false;
}

export function pageStorageKeysForRoute(hostId: string, routePathname: string): string[] {
  const workspace = pageRouteWorkspace(routePathname);
  const group = pageRouteScope(routePathname, 'group');
  const keys: string[] = [];
  for (const key of PAGE_STORAGE_EXACT_KEYS) {
    keys.push(key);
  }
  keys.push('orca:pins:' + hostId);
  if (workspace !== null && workspace.hostId === hostId) {
    for (const prefix of WORKSPACE_KEY_PREFIXES) {
      keys.push(workspaceScopedKey(prefix, hostId, workspace.id));
    }
  }
  if (group !== null && group.hostId === hostId) {
    keys.push(closedBotGroupThreadsStorageKey(hostId, group.id));
  }
  return keys.filter((key: string): boolean => isPageStorageKey(key));
}

export function isPageStorageKeyForRoute(key: string, hostId: string, routePathname: string,
  hostArea: boolean): boolean {
  if (key.length > PAGE_STORAGE_MAX_KEY_CHARS) {
    return false;
  }
  return pageStorageKeysForRoute(hostId, routePathname).includes(key) ||
    (hostArea && isHostWorkspaceStorageKey(key, hostId));
}

export function pageMayWriteStorageKey(key: string, hostId: string, route: RouteInfo | null,
  held: PageStorageHeld, hostArea: boolean): boolean {
  return route !== null && isPageStorageKeyForRoute(key, hostId, route.pathname, hostArea) &&
    !held.storageOversize.includes(key);
}

export function pageStorageEntriesForInit(held: PageStorageHeld): PageStorageInitResult {
  const result = new PageStorageInitResult();
  held.storage.forEach((value: string, key: string) => {
    if (value.length > PAGE_STORAGE_MAX_VALUE_CHARS) {
      result.dropped.push(key);
      result.oversize.push(key);
      return;
    }
    if (result.entries.size >= PAGE_STORAGE_MAX_ENTRIES) {
      result.dropped.push(key);
      return;
    }
    result.entries.set(key, value);
  });
  return result;
}

/* Workspace peer route support. */

export class QueryParams {
  names: string[] = [];
  values: string[] = [];
}

function parseQueryString(query: string): QueryParams {
  const params = new QueryParams();
  if (query.length === 0) {
    return params;
  }
  const parts = query.split('&');
  for (const part of parts) {
    if (part.length === 0) {
      continue;
    }
    const eq = part.indexOf('=');
    const rawName = eq < 0 ? part : part.substring(0, eq);
    const rawValue = eq < 0 ? '' : part.substring(eq + 1);
    params.names.push(decodeSearchParamsComponent(rawName));
    params.values.push(decodeSearchParamsComponent(rawValue));
  }
  return params;
}

export function hrefQueryParams(href: string): QueryParams {
  const hash = href.indexOf('#');
  const path = hash < 0 ? href : href.substring(0, hash);
  const start = path.indexOf('?');
  return parseQueryString(start < 0 ? '' : path.substring(start + 1));
}

function getAll(params: QueryParams, name: string): string[] {
  const out: string[] = [];
  for (let i = 0; i < params.names.length; i++) {
    if (params.names[i] === name) {
      out.push(params.values[i]);
    }
  }
  return out;
}

function acceptsPeer(params: QueryParams, supported: boolean): boolean {
  const peers = getAll(params, 'expectedPeerFingerprint');
  for (const peer of peers) {
    if (peer.length > 0) {
      return supported && peers.length === 1 && getAll(params, 'executionHost').length <= 1;
    }
  }
  return true;
}

export function acceptsWorkspacePeerRoute(expectedPeerFingerprint: string | null,
  open: string | null, supported: boolean): boolean {
  if (expectedPeerFingerprint !== null && expectedPeerFingerprint.length > 0 && !supported) {
    return false;
  }
  if (open !== null && open.length > 0 && !acceptsPeer(hrefQueryParams(open), supported)) {
    return false;
  }
  return true;
}

export function acceptsWorkspacePeerHref(href: string, supported: boolean): boolean {
  const params = hrefQueryParams(href);
  if (!acceptsPeer(params, supported)) {
    return false;
  }
  const opens = getAll(params, 'open');
  for (const open of opens) {
    if (!acceptsPeer(hrefQueryParams(open), supported && opens.length === 1)) {
      return false;
    }
  }
  return true;
}

/* External link URL validation and normalization. */

function trimUrlControls(url: string): string {
  let start = 0;
  let end = url.length;
  while (start < end && url.charCodeAt(start) <= 0x20) {
    start++;
  }
  while (end > start && url.charCodeAt(end - 1) <= 0x20) {
    end--;
  }
  return url.substring(start, end).replace(/[\t\n\r]/g, '');
}

function isUrlCharAllowed(code: number): boolean {
  if (code > 0x20 && code < 0x7F) {
    if (code === 0x22 || code === 0x3C || code === 0x3E || code === 0x60) {
      return false;
    }
    return true;
  }
  return false;
}

function encodeUrlChars(value: string): string {
  let out = '';
  let i = 0;
  while (i < value.length) {
    const code = value.charCodeAt(i);
    if (isUrlCharAllowed(code)) {
      out += value.charAt(i);
      i++;
      continue;
    }
    let unit = value.charAt(i);
    if (code >= 0xD800 && code <= 0xDBFF && i + 1 < value.length) {
      const next = value.charCodeAt(i + 1);
      if (next >= 0xDC00 && next <= 0xDFFF) {
        unit = value.substring(i, i + 2);
        i++;
      }
    }
    const bytes = utf8Encode(unit);
    for (const b of bytes) {
      out += pctByte(b);
    }
    i++;
  }
  return out;
}

function removeDotSegments(path: string): string {
  const segments = path.split('/');
  const out: string[] = [];
  for (let i = 0; i < segments.length; i++) {
    const segment = segments[i];
    if (segment === '.') {
      if (i === segments.length - 1) {
        out.push('');
      }
      continue;
    }
    if (segment === '..') {
      if (out.length > 1) {
        out.pop();
      }
      if (i === segments.length - 1) {
        out.push('');
      }
      continue;
    }
    out.push(segment);
  }
  let joined = out.join('/');
  if (!joined.startsWith('/')) {
    joined = '/' + joined;
  }
  return joined;
}

function parseUrlPort(raw: string): number | null {
  if (raw.length === 0) {
    return -1;
  }
  for (let i = 0; i < raw.length; i++) {
    const code = raw.charCodeAt(i);
    if (code < 0x30 || code > 0x39) {
      return null;
    }
  }
  const value = Number.parseInt(raw, 10);
  if (!isFinite(value) || value > 65535) {
    return null;
  }
  return value;
}

function validHost(host: string): boolean {
  if (host.length === 0) {
    return false;
  }
  for (let i = 0; i < host.length; i++) {
    const code = host.charCodeAt(i);
    if (code <= 0x20 || code === 0x7F || code === 0x2F || code === 0x5C || code === 0x3F ||
      code === 0x23 || code === 0x40 || code === 0x25) {
      return false;
    }
    if (code > 0x7F) {
      return false;
    }
  }
  return true;
}

function normalizeHttpUrl(scheme: string, rest: string, maxChars: number): string | null {
  const slashed = rest.split('\\').join('/');
  let start = 0;
  while (start < slashed.length && slashed.charAt(start) === '/') {
    start++;
  }
  const body = slashed.substring(start);
  if (body.length === 0) {
    return null;
  }
  let authorityEnd = body.length;
  for (let i = 0; i < body.length; i++) {
    const ch = body.charAt(i);
    if (ch === '/' || ch === '?' || ch === '#') {
      authorityEnd = i;
      break;
    }
  }
  const authority = body.substring(0, authorityEnd);
  let remainder = body.substring(authorityEnd);
  if (authority.length === 0) {
    return null;
  }
  let userinfo = '';
  let hostport = authority;
  const at = authority.lastIndexOf('@');
  if (at >= 0) {
    userinfo = authority.substring(0, at);
    hostport = authority.substring(at + 1);
  }
  let host = hostport;
  let port = -1;
  if (hostport.startsWith('[')) {
    const close = hostport.indexOf(']');
    if (close < 0) {
      return null;
    }
    host = hostport.substring(0, close + 1);
    const after = hostport.substring(close + 1);
    if (after.length > 0) {
      if (!after.startsWith(':')) {
        return null;
      }
      const parsed = parseUrlPort(after.substring(1));
      if (parsed === null) {
        return null;
      }
      port = parsed;
    }
  } else {
    const colon = hostport.lastIndexOf(':');
    if (colon >= 0) {
      if (hostport.indexOf(':') !== colon) {
        return null;
      }
      host = hostport.substring(0, colon);
      const parsed = parseUrlPort(hostport.substring(colon + 1));
      if (parsed === null) {
        return null;
      }
      port = parsed;
    }
  }
  const lowerHost = host.toLowerCase();
  if (!validHost(lowerHost)) {
    return null;
  }
  if (scheme === 'https' && port === 443) {
    port = -1;
  }
  if (scheme === 'http' && port === 80) {
    port = -1;
  }
  if (remainder.length === 0 || remainder.startsWith('?') || remainder.startsWith('#')) {
    remainder = '/' + remainder;
  }
  let path = remainder;
  let suffix = '';
  const q = remainder.indexOf('?');
  const h = remainder.indexOf('#');
  let cut = -1;
  if (q >= 0 && h >= 0) {
    cut = Math.min(q, h);
  } else if (q >= 0) {
    cut = q;
  } else if (h >= 0) {
    cut = h;
  }
  if (cut >= 0) {
    path = remainder.substring(0, cut);
    suffix = remainder.substring(cut);
  }
  const safePath = removeDotSegments(encodeUrlChars(path));
  const safeSuffix = encodeUrlChars(suffix);
  let href = scheme + '://';
  if (userinfo.length > 0) {
    href += encodeUrlChars(userinfo) + '@';
  }
  href += lowerHost;
  if (port >= 0) {
    href += ':' + port;
  }
  href += safePath + safeSuffix;
  return href.length > maxChars ? null : href;
}

export function readBridgeExternalLinkUrl(url: string, maxChars: number): string | null {
  if (url.length > maxChars) {
    return null;
  }
  const cleaned = trimUrlControls(url);
  const match = /^([A-Za-z][A-Za-z0-9+.-]*):/.exec(cleaned);
  if (match === null) {
    return null;
  }
  const scheme = match[1].toLowerCase();
  const rest = cleaned.substring(match[0].length);
  if (scheme === 'https' || scheme === 'http') {
    return normalizeHttpUrl(scheme, rest, maxChars);
  }
  if (scheme === 'mailto') {
    const href = 'mailto:' + encodeUrlChars(rest);
    return href.length > maxChars ? null : href;
  }
  return null;
}

export function isBridgeExternalLinkUrl(url: string): boolean {
  return readBridgeExternalLinkUrl(url, BRIDGE_MAX_EXTERNAL_LINK_CHARS) !== null;
}

export function bridgeExternalLinkMaxChars(hasGrant: (grant: string) => boolean): number {
  return hasGrant(BRIDGE_LONG_EXTERNAL_LINK_GRANT) ? BRIDGE_MAX_EXTERNAL_LINK_CHARS :
    BRIDGE_LEGACY_EXTERNAL_LINK_CHARS;
}
