import { BundleManifest, BundleRouteDef, shellDownloadedAssets } from './BundleStore';
import { RouteGrantEntry, RouteView, hostAreaRoot, matchesRoutePattern, routePatternRefusal, routeViewOf } from './BridgeRouting';

export const BUNDLE_CAPABILITY: string = 'mobileWeb.bundle.v1';
export const PAGE_VERSION_FLOOR: number = 1;

export class ShellCompat {
  schemaVersion: number = 0;
  runtimeProtocolVersion: number = 0;
  minCompatibleRuntimeProtocolVersion: number = 0;
  pageVersion: number = 0;
  desktopVersion: string | null = null;
}

export class ShellGates {
  reachability: string = 'unreachable';
  statusPending: boolean = false;
  statusReadable: boolean = false;
  hostCapabilities: string[] = [];
  protocolVersion: number | null = null;
  minCompatibleMobileVersion: number | null = null;
  retrying: boolean = false;
}

export class ShellVerdict {
  kind: string = 'ok';
  reason: string = '';
  side: string = '';
  schemaVersion: number = 0;
  hostProtocolVersion: number = 0;
  requiredHostProtocolVersion: number = 0;
  pageVersion: number = 0;
  requiredPageVersion: number = 0;
  bundleRuntimeProtocolVersion: number = 0;
  requiredBundleRuntimeProtocolVersion: number = 0;
  manifestChecked: boolean = false;
}

export class ShellGateVerdict {
  kind: string = 'open';
  wall: ShellVerdict | null = null;
}

export class ShellState {
  kind: string = 'checking';
  source: string = '';
  completedAssets: number = 0;
  totalAssets: number = 0;
  receivedBytes: number = 0;
  totalBytes: number = 0;
  generationDirectory: string = '';
  sessionId: string = '';
  buildId: string = '';
  elapsedMs: number = 0;
  compat: ShellCompat | null = null;
  verdict: ShellVerdict | null = null;
  reason: string = '';
  retriedOnce: boolean = false;
  detailKind: string | null = null;
  detail: string | null = null;
  sameBuildFailed: boolean = false;
  preserveCacheOnRetry: boolean = false;
}

export class ShellCachedGeneration {
  directory: string = '';
  buildId: string = '';
  totalBytes: number = 0;
  routes: BundleRouteDef[] | null = null;
  compat: ShellCompat = new ShellCompat();
}

export class ShellManifestFacts {
  schemaVersion: number = 0;
  buildId: string = '';
  minCompatibleRuntimeProtocolVersion: number = 0;
  runtimeProtocolVersion: number = 0;
  pageVersion: number = 0;
  desktopVersion: string | null = null;
  totalBytes: number = 0;
  totalAssets: number = 0;
  routes: BundleRouteDef[] | null = null;
  bundle: BundleManifest | null = null;
}

export class ShellFailureCause {
  reason: string = 'unrecognised-error';
  hostCode: string | null = null;
}

export class ShellUpdateFailureFacts {
  reason: string = 'unrecognised-error';
  hostCode: string | null = null;
  offeredBuildId: string | null = null;
  cachedBuildId: string | null = null;
  outcome: string = 'waiting';
  wall: string | null = null;
}

export class ShellEffect {
  kind: string = '';
  directory: string = '';
  buildId: string = '';
  totalBytes: number = 0;
  inForeground: boolean = false;
  manifest: BundleManifest | null = null;
  windowBytes: number = 0;
  failure: ShellUpdateFailureFacts | null = null;
}

export class ShellActivatedEvent {
  generationDirectory: string = '';
  sessionId: string = '';
  buildId: string = '';
  totalBytes: number = 0;
  elapsedMs: number = 0;
}

export class ShellEvent {
  type: string = '';
  flow: number = -1;
  gates: ShellGates | null = null;
  generation: ShellCachedGeneration | null = null;
  refreshRequested: boolean = false;
  manifest: ShellManifestFacts | null = null;
  completedAssets: number = 0;
  totalAssets: number = 0;
  receivedBytes: number = 0;
  totalBytes: number = 0;
  activated: ShellActivatedEvent | null = null;
  cause: ShellFailureCause | null = null;
  reason: string = '';
  reclaimed: boolean = false;
  detail: string = '';
  detailKind: string = '';
  claimed: boolean = false;
  wide: boolean = false;
  sessionId: string = '';
}

export class ShellSession {
  routePathname: string = '/';
  appNamesRoute: boolean = true;
  wide: boolean = false;
  pageRoutes: string[] = [];
  pageRouteGrants: RouteGrantEntry[] = [];
  routeGrants: string[] = [];
  routes: BundleRouteDef[] | null = null;
  ownsHostArea: boolean = false;
  state: ShellState = new ShellState();
  retriedOnce: boolean = false;
  remountedOnce: boolean = false;
  reclaimedOnce: boolean = false;
  pageRemountedOnce: boolean = false;
  pageReady: boolean = false;
  pagePainted: boolean = false;
  documentLoaded: boolean = false;
  pageBackClaimed: boolean = false;
  gates: ShellGates | null = null;
  cached: ShellCachedGeneration | null = null;
  updateNotice: string | null = null;
  requestedBuildId: string | null = null;
  requestedCompat: ShellCompat | null = null;
  verdicted: boolean = false;
  resumeCheckDue: boolean = false;
  manifestFirst: boolean = false;
  pageFaultBuildId: string | null = null;
  verifiedDownloadBuildId: string | null = null;
  repairedGenerationBuildId: string | null = null;
  redownloadBuildId: string | null = null;
  retryingSameBuildId: string | null = null;
  sameBuildReopened: boolean = false;
  confirmedHostBuildId: string | null = null;
  unsupportedBuildId: string | null = null;
  flow: number = 0;
}

export class ShellStep {
  session: ShellSession = new ShellSession();
  effects: ShellEffect[] = [];
}

export type SessionPatch = (session: ShellSession) => void;

function cloneCompat(compat: ShellCompat): ShellCompat {
  const out = new ShellCompat();
  out.schemaVersion = compat.schemaVersion;
  out.runtimeProtocolVersion = compat.runtimeProtocolVersion;
  out.minCompatibleRuntimeProtocolVersion = compat.minCompatibleRuntimeProtocolVersion;
  out.pageVersion = compat.pageVersion;
  out.desktopVersion = compat.desktopVersion;
  return out;
}

function cloneVerdict(verdict: ShellVerdict | null): ShellVerdict | null {
  if (verdict === null) {
    return null;
  }
  const out = new ShellVerdict();
  out.kind = verdict.kind;
  out.reason = verdict.reason;
  out.side = verdict.side;
  out.schemaVersion = verdict.schemaVersion;
  out.hostProtocolVersion = verdict.hostProtocolVersion;
  out.requiredHostProtocolVersion = verdict.requiredHostProtocolVersion;
  out.pageVersion = verdict.pageVersion;
  out.requiredPageVersion = verdict.requiredPageVersion;
  out.bundleRuntimeProtocolVersion = verdict.bundleRuntimeProtocolVersion;
  out.requiredBundleRuntimeProtocolVersion = verdict.requiredBundleRuntimeProtocolVersion;
  out.manifestChecked = verdict.manifestChecked;
  return out;
}

function cloneGates(gates: ShellGates | null): ShellGates | null {
  if (gates === null) {
    return null;
  }
  const out = new ShellGates();
  out.reachability = gates.reachability;
  out.statusPending = gates.statusPending;
  out.statusReadable = gates.statusReadable;
  out.hostCapabilities = gates.hostCapabilities.slice();
  out.protocolVersion = gates.protocolVersion;
  out.minCompatibleMobileVersion = gates.minCompatibleMobileVersion;
  out.retrying = gates.retrying;
  return out;
}

function cloneState(state: ShellState): ShellState {
  const out = new ShellState();
  out.kind = state.kind;
  out.source = state.source;
  out.completedAssets = state.completedAssets;
  out.totalAssets = state.totalAssets;
  out.receivedBytes = state.receivedBytes;
  out.totalBytes = state.totalBytes;
  out.generationDirectory = state.generationDirectory;
  out.sessionId = state.sessionId;
  out.buildId = state.buildId;
  out.elapsedMs = state.elapsedMs;
  out.compat = state.compat === null ? null : cloneCompat(state.compat);
  out.verdict = cloneVerdict(state.verdict);
  out.reason = state.reason;
  out.retriedOnce = state.retriedOnce;
  out.detailKind = state.detailKind;
  out.detail = state.detail;
  out.sameBuildFailed = state.sameBuildFailed;
  out.preserveCacheOnRetry = state.preserveCacheOnRetry;
  return out;
}

function cloneCached(cached: ShellCachedGeneration | null): ShellCachedGeneration | null {
  if (cached === null) {
    return null;
  }
  const out = new ShellCachedGeneration();
  out.directory = cached.directory;
  out.buildId = cached.buildId;
  out.totalBytes = cached.totalBytes;
  out.routes = cached.routes;
  out.compat = cloneCompat(cached.compat);
  return out;
}

function cloneRouteGrants(entries: RouteGrantEntry[]): RouteGrantEntry[] {
  const out: RouteGrantEntry[] = [];
  for (const entry of entries) {
    const next = new RouteGrantEntry();
    next.pathname = entry.pathname;
    next.grants = entry.grants.slice();
    out.push(next);
  }
  return out;
}

export function cloneSession(session: ShellSession): ShellSession {
  const out = new ShellSession();
  out.routePathname = session.routePathname;
  out.appNamesRoute = session.appNamesRoute;
  out.wide = session.wide;
  out.pageRoutes = session.pageRoutes.slice();
  out.pageRouteGrants = cloneRouteGrants(session.pageRouteGrants);
  out.routeGrants = session.routeGrants.slice();
  out.routes = session.routes;
  out.ownsHostArea = session.ownsHostArea;
  out.state = cloneState(session.state);
  out.retriedOnce = session.retriedOnce;
  out.remountedOnce = session.remountedOnce;
  out.reclaimedOnce = session.reclaimedOnce;
  out.pageRemountedOnce = session.pageRemountedOnce;
  out.pageReady = session.pageReady;
  out.pagePainted = session.pagePainted;
  out.documentLoaded = session.documentLoaded;
  out.pageBackClaimed = session.pageBackClaimed;
  out.gates = cloneGates(session.gates);
  out.cached = cloneCached(session.cached);
  out.updateNotice = session.updateNotice;
  out.requestedBuildId = session.requestedBuildId;
  out.requestedCompat = session.requestedCompat === null ? null :
    cloneCompat(session.requestedCompat);
  out.verdicted = session.verdicted;
  out.resumeCheckDue = session.resumeCheckDue;
  out.manifestFirst = session.manifestFirst;
  out.pageFaultBuildId = session.pageFaultBuildId;
  out.verifiedDownloadBuildId = session.verifiedDownloadBuildId;
  out.repairedGenerationBuildId = session.repairedGenerationBuildId;
  out.redownloadBuildId = session.redownloadBuildId;
  out.retryingSameBuildId = session.retryingSameBuildId;
  out.sameBuildReopened = session.sameBuildReopened;
  out.confirmedHostBuildId = session.confirmedHostBuildId;
  out.unsupportedBuildId = session.unsupportedBuildId;
  out.flow = session.flow;
  return out;
}

export function step(session: ShellSession, patch: SessionPatch,
  effects: ShellEffect[] = []): ShellStep {
  const out = new ShellStep();
  out.session = cloneSession(session);
  patch(out.session);
  out.effects = effects;
  return out;
}

function effect(kind: string): ShellEffect {
  const out = new ShellEffect();
  out.kind = kind;
  return out;
}

function openGenerationEffect(directory: string, buildId: string, totalBytes: number): ShellEffect {
  const out = effect('open-generation');
  out.directory = directory;
  out.buildId = buildId;
  out.totalBytes = totalBytes;
  return out;
}

function remountEffect(inForeground: boolean): ShellEffect {
  const out = effect('remount');
  out.inForeground = inForeground;
  return out;
}

export function createMobileWebShellSession(routePathname: string, wide: boolean = false,
  appNamesRoute: boolean = true): ShellSession {
  const out = new ShellSession();
  out.routePathname = routePathname;
  out.appNamesRoute = appNamesRoute;
  out.wide = wide;
  return out;
}

function clearRetryFlags(session: ShellSession): void {
  session.manifestFirst = false;
  session.redownloadBuildId = null;
  session.retryingSameBuildId = null;
  session.sameBuildReopened = false;
}

function clearPageDocumentState(session: ShellSession): void {
  session.pageReady = false;
  session.pagePainted = false;
  session.documentLoaded = false;
  session.pageBackClaimed = false;
}

function makeCheckingState(): ShellState {
  return new ShellState();
}

function makeOfflineState(): ShellState {
  const out = new ShellState();
  out.kind = 'offline';
  return out;
}

function makeRouteUnavailableState(): ShellState {
  const out = new ShellState();
  out.kind = 'route-unavailable';
  return out;
}

function makeWallState(verdict: ShellVerdict): ShellState {
  const out = new ShellState();
  out.kind = 'wall';
  out.verdict = verdict;
  return out;
}

function makeActivatingState(source: string): ShellState {
  const out = new ShellState();
  out.kind = 'activating';
  out.source = source;
  return out;
}

function makeFetchingState(totalAssets: number, totalBytes: number): ShellState {
  const out = new ShellState();
  out.kind = 'fetching';
  out.completedAssets = 0;
  out.totalAssets = totalAssets;
  out.receivedBytes = 0;
  out.totalBytes = totalBytes;
  return out;
}

function makeReadyState(directory: string, sessionId: string, buildId: string, totalBytes: number,
  elapsedMs: number, compat: ShellCompat): ShellState {
  const out = new ShellState();
  out.kind = 'ready';
  out.generationDirectory = directory;
  out.sessionId = sessionId;
  out.buildId = buildId;
  out.totalBytes = totalBytes;
  out.elapsedMs = elapsedMs;
  out.compat = compat;
  return out;
}

function makeFailedState(reason: string, retriedOnce: boolean, buildId: string | null,
  detailKind: string | null, detail: string | null, sameBuildFailed: boolean,
  preserveCacheOnRetry: boolean): ShellState {
  const out = new ShellState();
  out.kind = 'failed';
  out.reason = reason;
  out.retriedOnce = retriedOnce;
  out.buildId = buildId === null ? '' : buildId;
  out.detailKind = detailKind;
  out.detail = detail === null || detail.length === 0 ? null : detail;
  out.sameBuildFailed = sameBuildFailed;
  out.preserveCacheOnRetry = preserveCacheOnRetry;
  return out;
}

export function compatOfManifest(manifest: BundleManifest): ShellCompat {
  const out = new ShellCompat();
  out.schemaVersion = manifest.schemaVersion;
  out.runtimeProtocolVersion = manifest.runtimeProtocolVersion;
  out.minCompatibleRuntimeProtocolVersion = manifest.minCompatibleRuntimeProtocolVersion;
  out.pageVersion = manifest.pageVersion;
  out.desktopVersion = manifest.desktopVersion;
  return out;
}

export function compatOfFacts(manifest: ShellManifestFacts): ShellCompat {
  const out = new ShellCompat();
  out.schemaVersion = manifest.schemaVersion;
  out.runtimeProtocolVersion = manifest.runtimeProtocolVersion;
  out.minCompatibleRuntimeProtocolVersion = manifest.minCompatibleRuntimeProtocolVersion;
  out.pageVersion = manifest.pageVersion;
  out.desktopVersion = manifest.desktopVersion;
  return out;
}

export function manifestFactsOf(manifest: BundleManifest): ShellManifestFacts {
  const out = new ShellManifestFacts();
  out.schemaVersion = manifest.schemaVersion;
  out.buildId = manifest.buildId;
  out.minCompatibleRuntimeProtocolVersion = manifest.minCompatibleRuntimeProtocolVersion;
  out.runtimeProtocolVersion = manifest.runtimeProtocolVersion;
  out.pageVersion = manifest.pageVersion;
  out.desktopVersion = manifest.desktopVersion;
  let totalBytes = 0;
  const downloaded = shellDownloadedAssets(manifest);
  for (const asset of downloaded) {
    totalBytes += asset.byteLength;
  }
  out.totalBytes = totalBytes;
  out.totalAssets = downloaded.length;
  out.routes = manifest.routes;
  out.bundle = manifest;
  return out;
}

export function evaluateCompat(gates: ShellGates, compat: ShellCompat | null): ShellVerdict {
  if (!gates.hostCapabilities.includes(BUNDLE_CAPABILITY)) {
    const verdict = new ShellVerdict();
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-unavailable';
    return verdict;
  }
  if (compat === null) {
    const verdict = new ShellVerdict();
    verdict.kind = 'ok';
    verdict.manifestChecked = false;
    return verdict;
  }
  if (compat.schemaVersion !== 1) {
    const verdict = new ShellVerdict();
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-shell-too-old';
    verdict.schemaVersion = compat.schemaVersion;
    return verdict;
  }
  if (compat.pageVersion < PAGE_VERSION_FLOOR) {
    const verdict = new ShellVerdict();
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-incompatible';
    verdict.side = 'desktop';
    verdict.pageVersion = compat.pageVersion;
    verdict.requiredPageVersion = PAGE_VERSION_FLOOR;
    return verdict;
  }
  const hostProtocolVersion = gates.protocolVersion === null ? 0 : gates.protocolVersion;
  if (hostProtocolVersion < compat.minCompatibleRuntimeProtocolVersion) {
    const verdict = new ShellVerdict();
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-incompatible';
    verdict.side = 'desktop';
    verdict.hostProtocolVersion = hostProtocolVersion;
    verdict.requiredHostProtocolVersion = compat.minCompatibleRuntimeProtocolVersion;
    return verdict;
  }
  const requiredBundle = gates.minCompatibleMobileVersion === null ? 0 :
    gates.minCompatibleMobileVersion;
  if (compat.runtimeProtocolVersion < requiredBundle) {
    const verdict = new ShellVerdict();
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-incompatible';
    verdict.side = 'mobile';
    verdict.bundleRuntimeProtocolVersion = compat.runtimeProtocolVersion;
    verdict.requiredBundleRuntimeProtocolVersion = requiredBundle;
    return verdict;
  }
  const verdict = new ShellVerdict();
  verdict.kind = 'ok';
  verdict.manifestChecked = true;
  return verdict;
}

export function gateVerdict(gates: ShellGates): ShellGateVerdict {
  const out = new ShellGateVerdict();
  if (gates.reachability === 'connecting') {
    out.kind = 'dialling';
    return out;
  }
  if (gates.reachability === 'unreachable') {
    out.kind = 'offline';
    return out;
  }
  if (gates.statusPending) {
    out.kind = 'pending';
    return out;
  }
  if (!gates.statusReadable) {
    out.kind = 'status-unreadable';
    return out;
  }
  const verdict = evaluateCompat(gates, null);
  if (verdict.kind === 'blocked') {
    out.kind = 'wall';
    out.wall = verdict;
    return out;
  }
  out.kind = 'open';
  return out;
}

export function gateState(verdict: ShellGateVerdict, retriedOnce: boolean): ShellState | null {
  if (verdict.kind === 'wall') {
    return makeWallState(verdict.wall === null ? new ShellVerdict() : verdict.wall);
  }
  if (verdict.kind === 'status-unreadable') {
    return makeFailedState('status-unreadable', retriedOnce, null, null, null, false, false);
  }
  return null;
}

export function cachedGenerationWall(verdict: ShellGateVerdict, gates: ShellGates,
  compat: ShellCompat): ShellVerdict | null {
  if (verdict.kind !== 'open') {
    return null;
  }
  const blocked = evaluateCompat(gates, compat);
  return blocked.kind === 'blocked' ? blocked : null;
}

export function shellRunsGeneration(compat: ShellCompat): boolean {
  return compat.schemaVersion === 1 && compat.pageVersion >= PAGE_VERSION_FLOOR;
}

export function documentMayTalk(compat: ShellCompat | null, gates: ShellGates | null): boolean {
  if (compat === null || gates === null) {
    return false;
  }
  const verdict = gateVerdict(gates);
  return verdict.kind === 'open' && cachedGenerationWall(verdict, gates, compat) === null;
}

export function awaitsGates(state: ShellState): boolean {
  if (state.kind === 'failed') {
    return state.reason === 'status-unreadable';
  }
  return state.kind === 'checking' || state.kind === 'offline';
}

export function gateKey(gates: ShellGates): string {
  const kind = gateVerdict(gates).kind;
  if (kind === 'offline' && gates.retrying) {
    return 'offline-retrying';
  }
  return kind;
}

export function showsDocument(state: ShellState): boolean {
  return state.kind === 'ready' || (state.kind === 'activating' && state.source === 'cache');
}

export function rendersRoute(pageRoutes: string[], pathname: string): boolean {
  for (const pattern of pageRoutes) {
    if (matchesRoutePattern(pathname, pattern)) {
      return true;
    }
  }
  return false;
}

function sameStringArray(a: string[], b: string[]): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (let i = 0; i < a.length; i++) {
    if (a[i] !== b[i]) {
      return false;
    }
  }
  return true;
}

export function sameRouteView(view: RouteView, session: ShellSession): boolean {
  if (view.ownsHostArea !== session.ownsHostArea) {
    return false;
  }
  if (!sameStringArray(view.pageRoutes, session.pageRoutes)) {
    return false;
  }
  if (view.pageRouteGrants.length !== session.pageRouteGrants.length) {
    return false;
  }
  for (let i = 0; i < view.pageRouteGrants.length; i++) {
    if (view.pageRouteGrants[i].pathname !== session.pageRouteGrants[i].pathname) {
      return false;
    }
  }
  return sameStringArray(view.routeGrants, session.routeGrants);
}

function declaredServesWideLayout(entries: BundleRouteDef[], pathname: string, wide: boolean): boolean {
  if (!wide) {
    return true;
  }
  const root = hostAreaRoot(pathname);
  if (root === null) {
    return false;
  }
  for (const route of entries) {
    if (route.canOwnHostArea && matchesRoutePattern(root, route.pathname)) {
      return true;
    }
  }
  return false;
}

export function pageRouteRefusalVerdict(routes: BundleRouteDef[] | null, pathname: string,
  wide: boolean): ShellVerdict | null {
  const declared = routes === null ? [] : routes;
  for (const route of declared) {
    if (routePatternRefusal(route.pathname) !== null) {
      return null;
    }
  }
  let servesPattern = false;
  for (const route of declared) {
    if (matchesRoutePattern(pathname, route.pathname)) {
      servesPattern = true;
      break;
    }
  }
  const servedWithEveryGrant = declaredServesWideLayout(declared, pathname, wide) && servesPattern;
  const verdict = new ShellVerdict();
  verdict.kind = 'blocked';
  verdict.reason = servedWithEveryGrant ? 'page-route-grant-missing' : 'page-route-unlisted';
  return verdict;
}

function applyRouteView(session: ShellSession, view: RouteView, routes: BundleRouteDef[] | null): void {
  session.ownsHostArea = view.ownsHostArea;
  session.pageRoutes = view.pageRoutes.slice();
  session.pageRouteGrants = cloneRouteGrants(view.pageRouteGrants);
  session.routeGrants = view.routeGrants.slice();
  session.routes = routes;
}

function startFlow(session: ShellSession, gates: ShellGates, patch: SessionPatch | null,
  before: ShellEffect[] = []): ShellStep {
  const probe = cloneSession(session);
  if (patch !== null) {
    patch(probe);
  }
  const gated = gateState(gateVerdict(gates), probe.retriedOnce);
  const effects: ShellEffect[] = before.slice();
  if (gated !== null) {
    return step(session, (s: ShellSession): void => {
      s.updateNotice = null;
      s.requestedBuildId = null;
      s.requestedCompat = null;
      s.confirmedHostBuildId = null;
      s.verdicted = false;
      if (patch !== null) {
        patch(s);
      }
      s.gates = cloneGates(gates);
      s.flow = session.flow + 1;
      s.state = gated;
    }, effects);
  }
  effects.push(effect('open-cache'));
  return step(session, (s: ShellSession): void => {
    s.updateNotice = null;
    s.requestedBuildId = null;
    s.requestedCompat = null;
    s.confirmedHostBuildId = null;
    s.verdicted = false;
    if (patch !== null) {
      patch(s);
    }
    s.gates = cloneGates(gates);
    s.flow = session.flow + 1;
    s.state = makeCheckingState();
  }, effects);
}

function openByOwnRoutes(session: ShellSession, generation: ShellCachedGeneration,
  unclaimed: ShellState, patch: SessionPatch | null, served: SessionPatch | null,
  wall: ShellVerdict | null): ShellStep {
  const view = routeViewOf(generation.routes, session.routePathname, session.wide);
  if (!rendersRoute(view.pageRoutes, session.routePathname)) {
    return step(session, (s: ShellSession): void => {
      if (patch !== null) {
        patch(s);
      }
      applyRouteView(s, view, generation.routes);
      s.state = unclaimed;
    });
  }
  if (wall !== null) {
    return step(session, (s: ShellSession): void => {
      if (patch !== null) {
        patch(s);
      }
      applyRouteView(s, view, generation.routes);
      s.state = makeWallState(wall);
    });
  }
  const openEffect = openGenerationEffect(generation.directory, generation.buildId,
    generation.totalBytes);
  return step(session, (s: ShellSession): void => {
    if (patch !== null) {
      patch(s);
    }
    if (served !== null) {
      served(s);
    }
    applyRouteView(s, view, generation.routes);
    s.state = makeActivatingState('cache');
  }, [openEffect]);
}

function onCacheRead(session: ShellSession, generation: ShellCachedGeneration | null,
  refreshRequested: boolean): ShellStep {
  const gates = session.gates;
  if (gates === null) {
    return step(session, (s: ShellSession): void => {
      s.cached = cloneCached(generation);
    });
  }
  const manifestFirst = session.manifestFirst || refreshRequested;
  const patch: SessionPatch = (s: ShellSession): void => {
    s.cached = cloneCached(generation);
    s.manifestFirst = false;
  };
  const verdict = gateVerdict(gates);
  if (verdict.kind === 'open') {
    if (generation !== null && !manifestFirst &&
      generation.buildId !== session.unsupportedBuildId &&
      shellRunsGeneration(generation.compat) &&
      cachedGenerationWall(verdict, gates, generation.compat) === null) {
      const opened = openByOwnRoutes(session, generation, makeCheckingState(), patch, null, null);
      if (opened.session.state.kind === 'activating') {
        return opened;
      }
    }
    const read = effect('read-manifest');
    return step(session, (s: ShellSession): void => {
      s.cached = cloneCached(generation);
      s.manifestFirst = manifestFirst;
      s.state = makeCheckingState();
    }, [read]);
  }
  if (generation === null || generation.buildId === session.unsupportedBuildId ||
    !shellRunsGeneration(generation.compat)) {
    const settledOffline = verdict.kind === 'offline' && !gates.retrying;
    return step(session, (s: ShellSession): void => {
      patch(s);
      if (settledOffline) {
        s.state = makeOfflineState();
      }
    });
  }
  if (manifestFirst && (verdict.kind === 'dialling' || verdict.kind === 'pending' ||
    (verdict.kind === 'offline' && gates.retrying))) {
    return step(session, (s: ShellSession): void => {
      s.cached = cloneCached(generation);
      s.manifestFirst = true;
    });
  }
  const unclaimed = verdict.kind === 'offline' ? makeOfflineState() : makeCheckingState();
  const fallbackPatch: SessionPatch = (s: ShellSession): void => {
    patch(s);
    clearRetryFlags(s);
  };
  return openByOwnRoutes(session, generation, unclaimed, fallbackPatch, null, null);
}

function onDocumentGates(session: ShellSession, gates: ShellGates, compat: ShellCompat): ShellStep {
  const verdict = gateVerdict(gates);
  if (verdict.kind === 'wall') {
    return step(session, (s: ShellSession): void => {
      s.gates = cloneGates(gates);
      s.state = makeWallState(verdict.wall === null ? new ShellVerdict() : verdict.wall);
    });
  }
  if (verdict.kind === 'status-unreadable' && !session.verdicted) {
    return startFlow(session, gates, null, []);
  }
  if (verdict.kind !== 'open') {
    return step(session, (s: ShellSession): void => {
      s.gates = cloneGates(gates);
    });
  }
  const wall = cachedGenerationWall(verdict, gates, compat);
  if (wall === null) {
    if (session.verdicted && !session.resumeCheckDue) {
      return step(session, (s: ShellSession): void => {
        s.gates = cloneGates(gates);
      });
    }
    return step(session, (s: ShellSession): void => {
      s.gates = cloneGates(gates);
      s.verdicted = true;
      s.resumeCheckDue = false;
    }, [effect('read-manifest')]);
  }
  if (session.verdicted) {
    return step(session, (s: ShellSession): void => {
      s.gates = cloneGates(gates);
      s.state = makeWallState(wall);
    });
  }
  return startFlow(session, gates, null, []);
}

function onUpdateManifest(session: ShellSession, gates: ShellGates,
  manifest: ShellManifestFacts): ShellStep {
  const shown = session.state.kind === 'ready' ? session.state.buildId :
    (session.cached === null ? null : session.cached.buildId);
  const verdict = evaluateCompat(gates, compatOfFacts(manifest));
  if (verdict.kind === 'blocked') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  if (manifest.buildId === shown) {
    return step(session, (s: ShellSession): void => {
      s.updateNotice = null;
      s.confirmedHostBuildId = manifest.buildId;
    }, [effect('forget-update-failures')]);
  }
  const stage = effect('stage-update');
  stage.manifest = manifest.bundle;
  stage.buildId = manifest.buildId;
  return step(session, (s: ShellSession): void => {
    s.requestedBuildId = manifest.buildId;
    s.confirmedHostBuildId = manifest.buildId;
  }, [stage]);
}

function readFailureSide(reason: string): string {
  return reason === 'no-connection' || reason === 'connection-lost' ? 'transport' : 'bundle';
}

export function updateFailureWallOf(verdict: ShellVerdict): string {
  if (verdict.reason === 'bundle-swap-deferred') {
    return 'bundle-too-old-for-host';
  }
  if (verdict.reason !== 'bundle-incompatible') {
    return verdict.reason;
  }
  return verdict.side === 'desktop' ? 'host-too-old-for-bundle' : 'bundle-too-old-for-host';
}

class UpdateFailureOutcome {
  outcome: string = 'waiting';
  wall: string | null = null;
}

function updateFailureOutcomeOf(state: ShellState): UpdateFailureOutcome {
  const out = new UpdateFailureOutcome();
  if (state.kind === 'activating' || state.kind === 'ready') {
    out.outcome = 'opened-cached';
  } else if (state.kind === 'route-unavailable') {
    out.outcome = 'route-unavailable';
  } else if (state.kind === 'wall') {
    out.outcome = 'wall';
    out.wall = state.verdict === null ? null : updateFailureWallOf(state.verdict);
  } else if (state.kind === 'failed') {
    out.outcome = 'failed';
  }
  return out;
}

function updateFailureRecordEffect(session: ShellSession, cause: ShellFailureCause,
  landed: ShellState): ShellEffect {
  const facts = new ShellUpdateFailureFacts();
  facts.reason = cause.reason;
  facts.hostCode = cause.hostCode;
  facts.offeredBuildId = session.requestedBuildId;
  facts.cachedBuildId = session.cached === null ? null : session.cached.buildId;
  const outcome = updateFailureOutcomeOf(landed);
  facts.outcome = outcome.outcome;
  facts.wall = outcome.wall;
  const out = effect('record-update-failure');
  out.failure = facts;
  return out;
}

function onUpdateFailed(session: ShellSession, cause: ShellFailureCause): ShellStep {
  const record = updateFailureRecordEffect(session, cause, session.state);
  const bundleFailure = readFailureSide(cause.reason) === 'bundle';
  return step(session, (s: ShellSession): void => {
    if (bundleFailure) {
      s.updateNotice = 'update-failed';
    }
  }, [record]);
}

function onDownloadFailedDecided(session: ShellSession, cause: ShellFailureCause): ShellStep {
  const cached = session.cached;
  const gates = session.gates;
  if (cached === null || gates === null || cached.buildId === session.unsupportedBuildId) {
    return step(session, (s: ShellSession): void => {
      s.state = makeFailedState('download-failed', session.retriedOnce, null, null, null, false,
        false);
    });
  }
  const verdict = gateVerdict(gates);
  const gated = gateState(verdict, session.retriedOnce);
  if (gated !== null) {
    return step(session, (s: ShellSession): void => {
      s.state = gated;
    });
  }
  const unclaimed = makeFailedState('download-failed', session.retriedOnce, null, null, null, false,
    false);
  const served: SessionPatch = (s: ShellSession): void => {
    s.updateNotice = readFailureSide(cause.reason) === 'bundle' ? 'update-failed' : null;
  };
  return openByOwnRoutes(session, cached, unclaimed, null, served,
    cachedGenerationWall(verdict, gates, cached.compat));
}

function onDownloadFailed(session: ShellSession, cause: ShellFailureCause): ShellStep {
  const decided = onDownloadFailedDecided(session, cause);
  const effects = decided.effects.slice();
  effects.push(updateFailureRecordEffect(session, cause, decided.session.state));
  decided.effects = effects;
  return decided;
}

function onActivated(session: ShellSession, event: ShellActivatedEvent): ShellStep {
  const fromCache = session.state.kind === 'activating' && session.state.source === 'cache';
  const compat = fromCache ? (session.cached === null ? null : session.cached.compat) :
    session.requestedCompat;
  if (compat === null) {
    return step(session, (_s: ShellSession): void => {
    });
  }
  const effects: ShellEffect[] = [];
  if (!fromCache) {
    effects.push(effect('forget-update-failures'));
  }
  effects.push(effect('await-document-load'));
  const opened = step(session, (s: ShellSession): void => {
    clearPageDocumentState(s);
    if (event.buildId !== session.unsupportedBuildId) {
      s.unsupportedBuildId = null;
    }
    if (!fromCache) {
      s.verifiedDownloadBuildId = event.buildId;
      s.confirmedHostBuildId = event.buildId;
      s.redownloadBuildId = null;
      s.retryingSameBuildId = null;
      s.sameBuildReopened = false;
    }
    s.state = makeReadyState(event.generationDirectory, event.sessionId, event.buildId,
      event.totalBytes, event.elapsedMs, cloneCompat(compat));
  }, effects);
  if (opened.session.gates === null) {
    return opened;
  }
  const judged = onDocumentGates(opened.session, opened.session.gates, compat);
  const merged = new ShellStep();
  merged.session = judged.session;
  merged.effects = opened.effects.slice();
  for (const item of judged.effects) {
    merged.effects.push(item);
  }
  return merged;
}

function onResumeEvent(session: ShellSession, type: string): ShellStep {
  const gates = session.gates;
  if (gates === null) {
    return step(session, (_s: ShellSession): void => {
    });
  }
  if (type === 'app-resumed' && isRecheckableWall(session) && gateVerdict(gates).kind === 'open') {
    return startFlow(session, gates, (s: ShellSession): void => {
      s.manifestFirst = true;
    }, []);
  }
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  if (type === 'update-swap') {
    return startFlow(session, gates, (s: ShellSession): void => {
      s.cached = null;
    }, []);
  }
  if (session.verdicted) {
    const temp = cloneSession(session);
    temp.resumeCheckDue = true;
    return onDocumentGates(temp, gates, session.state.compat === null ? new ShellCompat() :
      session.state.compat);
  }
  return step(session, (_s: ShellSession): void => {
  });
}

export function reduceGatesChanged(session: ShellSession, gates: ShellGates): ShellStep {
  if (awaitsGates(session.state)) {
    if (session.gates === null || gateKey(session.gates) !== gateKey(gates)) {
      return startFlow(session, gates, null, []);
    }
    return step(session, (s: ShellSession): void => {
      s.gates = cloneGates(gates);
    });
  }
  if (isRecheckableWall(session) && session.gates !== null &&
    gateVerdict(session.gates).kind !== 'open' && gateVerdict(gates).kind === 'open') {
    return startFlow(session, gates, (s: ShellSession): void => {
      s.manifestFirst = true;
    }, []);
  }
  if (session.state.kind === 'ready') {
    return onDocumentGates(session, gates, session.state.compat === null ? new ShellCompat() :
      session.state.compat);
  }
  return step(session, (s: ShellSession): void => {
    s.gates = cloneGates(gates);
  });
}

export function reduceCacheRead(session: ShellSession, generation: ShellCachedGeneration | null,
  refreshRequested: boolean): ShellStep {
  return onCacheRead(session, generation, refreshRequested);
}

export function reduceManifestRead(session: ShellSession, manifest: ShellManifestFacts): ShellStep {
  const gates = session.gates;
  if (gates === null) {
    return step(session, (_s: ShellSession): void => {
    });
  }
  if (showsDocument(session.state)) {
    return onUpdateManifest(session, gates, manifest);
  }
  const verdict = evaluateCompat(gates, compatOfFacts(manifest));
  if (verdict.kind === 'blocked') {
    return step(session, (s: ShellSession): void => {
      clearRetryFlags(s);
      s.state = makeWallState(verdict);
    });
  }
  const view = routeViewOf(manifest.routes, session.routePathname, session.wide);
  if (!rendersRoute(view.pageRoutes, session.routePathname)) {
    const refusal = pageRouteRefusalVerdict(manifest.routes, session.routePathname, session.wide);
    const wall = refusal !== null && (session.appNamesRoute ||
      refusal.reason === 'page-route-grant-missing');
    return step(session, (s: ShellSession): void => {
      applyRouteView(s, view, manifest.routes);
      clearRetryFlags(s);
      s.state = wall && refusal !== null ? makeWallState(refusal) : makeRouteUnavailableState();
    });
  }
  if (session.unsupportedBuildId === manifest.buildId) {
    const wall = new ShellVerdict();
    wall.kind = 'blocked';
    wall.reason = 'page-route-unlisted';
    return step(session, (s: ShellSession): void => {
      applyRouteView(s, view, manifest.routes);
      clearRetryFlags(s);
      s.confirmedHostBuildId = manifest.buildId;
      s.state = makeWallState(wall);
    });
  }
  const cached = session.cached;
  const sameBuild = cached !== null && cached.buildId === manifest.buildId;
  const deleteCache = sameBuild && session.redownloadBuildId === manifest.buildId;
  if (sameBuild && !deleteCache && cached !== null) {
    const openEffect = openGenerationEffect(cached.directory, cached.buildId, cached.totalBytes);
    return step(session, (s: ShellSession): void => {
      applyRouteView(s, view, manifest.routes);
      clearRetryFlags(s);
      s.confirmedHostBuildId = manifest.buildId;
      s.verdicted = true;
      s.sameBuildReopened = session.retryingSameBuildId === manifest.buildId;
      s.state = makeActivatingState('cache');
    }, [openEffect, effect('forget-update-failures')]);
  }
  const effects: ShellEffect[] = [];
  if (deleteCache) {
    effects.push(effect('delete-cache'));
  }
  const download = effect('download');
  download.manifest = manifest.bundle;
  download.buildId = manifest.buildId;
  effects.push(download);
  return step(session, (s: ShellSession): void => {
    applyRouteView(s, view, manifest.routes);
    clearRetryFlags(s);
    if (deleteCache) {
      s.cached = null;
      s.repairedGenerationBuildId = manifest.buildId;
    }
    s.verdicted = true;
    s.requestedBuildId = manifest.buildId;
    s.requestedCompat = compatOfFacts(manifest);
    s.state = makeFetchingState(manifest.totalAssets, manifest.totalBytes);
  }, effects);
}

export function reduceFetchProgress(session: ShellSession, completedAssets: number,
  totalAssets: number, receivedBytes: number, totalBytes: number): ShellStep {
  if (session.state.kind !== 'fetching') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return step(session, (s: ShellSession): void => {
    s.state = makeFetchingState(totalAssets, totalBytes);
    s.state.completedAssets = completedAssets;
    s.state.receivedBytes = receivedBytes;
  });
}

export function reduceDownloadStaged(session: ShellSession): ShellStep {
  if (session.state.kind !== 'fetching') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return step(session, (s: ShellSession): void => {
    s.state = makeActivatingState('download');
  });
}

export function reduceDownloadDeferred(session: ShellSession): ShellStep {
  if (session.state.kind === 'activating' || session.state.kind === 'fetching') {
    const wall = new ShellVerdict();
    wall.kind = 'blocked';
    wall.reason = 'bundle-swap-deferred';
    return step(session, (s: ShellSession): void => {
      clearRetryFlags(s);
      s.state = makeWallState(wall);
    });
  }
  return step(session, (_s: ShellSession): void => {
  });
}

export function reduceActivated(session: ShellSession, event: ShellActivatedEvent): ShellStep {
  return onActivated(session, event);
}

export function reduceDownloadFailed(session: ShellSession, cause: ShellFailureCause): ShellStep {
  if (showsDocument(session.state)) {
    return onUpdateFailed(session, cause);
  }
  return onDownloadFailed(session, cause);
}

function isRecheckableWall(session: ShellSession): boolean {
  return session.state.kind === 'wall' &&
    (session.unsupportedBuildId !== null ||
      (session.state.verdict !== null && session.state.verdict.reason === 'bundle-swap-deferred'));
}

function reduceShellFailed(session: ShellSession, reason: string, reclaimed: boolean,
  detail: string, detailKind: string): ShellStep {
  if (reason === 'host-profile-unreadable') {
    return step(session, (s: ShellSession): void => {
      s.state = makeFailedState(reason, session.retriedOnce, null, null, null, false, false);
      s.flow = session.flow + 1;
    });
  }
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  const buildId = session.state.buildId;
  if (reason === 'isolation-unavailable') {
    return step(session, (s: ShellSession): void => {
      s.state = makeFailedState(reason, session.retriedOnce, null, null, null, false, false);
      s.flow = session.flow + 1;
    });
  }
  if (reason === 'render-process-gone') {
    if (reclaimed && !session.reclaimedOnce) {
      return step(session, (s: ShellSession): void => {
        s.reclaimedOnce = true;
      }, [remountEffect(true)]);
    }
    if (session.remountedOnce) {
      return step(session, (s: ShellSession): void => {
        s.state = makeFailedState(reason, session.retriedOnce, null, null, null, false, false);
      });
    }
    return step(session, (s: ShellSession): void => {
      s.remountedOnce = true;
    }, [remountEffect(false)]);
  }
  if (reason === 'document-load-failed' || reason === 'page-fault') {
    if (!session.pageRemountedOnce && !session.sameBuildReopened) {
      return step(session, (s: ShellSession): void => {
        s.pageRemountedOnce = true;
      }, [remountEffect(false)]);
    }
    const firstPaintedFault = reason === 'page-fault' && session.pagePainted &&
      session.pageFaultBuildId !== buildId;
    const detailKindValue = detailKind.length === 0 ? null : detailKind;
    return step(session, (s: ShellSession): void => {
      if (firstPaintedFault) {
        s.pageFaultBuildId = buildId;
      }
      s.sameBuildReopened = false;
      s.state = makeFailedState(reason, session.retriedOnce, buildId, detailKindValue,
        detail, session.sameBuildReopened, firstPaintedFault);
    });
  }
  if (reason === 'generation-unreadable') {
    const alreadyRepaired = buildId === session.repairedGenerationBuildId;
    if (session.retriedOnce || alreadyRepaired || session.gates === null) {
      return step(session, (s: ShellSession): void => {
        s.sameBuildReopened = false;
        s.state = makeFailedState(reason, session.retriedOnce, buildId, null, detail,
          session.sameBuildReopened, false);
      });
    }
    return startFlow(session, session.gates, (s: ShellSession): void => {
      s.retriedOnce = true;
      s.repairedGenerationBuildId = buildId;
      s.cached = null;
      clearRetryFlags(s);
    }, [effect('delete-cache')]);
  }
  return step(session, (_s: ShellSession): void => {
  });
}

export function reduceShellFailure(session: ShellSession, reason: string, reclaimed: boolean = false,
  detail: string = '', detailKind: string = ''): ShellStep {
  return reduceShellFailed(session, reason, reclaimed, detail, detailKind);
}

export function reduceRemounted(session: ShellSession, sessionId: string): ShellStep {
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return step(session, (s: ShellSession): void => {
    clearPageDocumentState(s);
    s.flow = session.flow + 1;
    const state = cloneState(session.state);
    state.sessionId = sessionId;
    s.state = state;
  }, [effect('await-document-load')]);
}

export function reduceDocumentStarted(session: ShellSession): ShellStep {
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return step(session, (s: ShellSession): void => {
    clearPageDocumentState(s);
  }, [effect('await-document-load')]);
}

export function reduceDocumentLoaded(session: ShellSession): ShellStep {
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  if (session.pageReady) {
    return step(session, (s: ShellSession): void => {
      s.documentLoaded = true;
    });
  }
  return step(session, (s: ShellSession): void => {
    s.documentLoaded = true;
  }, [effect('await-page-ready')]);
}

export function reducePageReadyDeadline(session: ShellSession): ShellStep {
  if (session.pageReady) {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return reduceShellFailed(session, 'document-load-failed', false, '', 'page-ready-deadline');
}

export function reduceDocumentLoadDeadline(session: ShellSession): ShellStep {
  if (session.state.kind !== 'ready' || session.documentLoaded || session.pageReady) {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return reduceShellFailed(session, 'document-load-failed', false, '', 'document-load-deadline');
}

export function reducePageReady(session: ShellSession): ShellStep {
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return step(session, (s: ShellSession): void => {
    s.pageReady = true;
    s.pageBackClaimed = false;
  }, [effect('cancel-deadlines')]);
}

export function reducePagePainted(session: ShellSession): ShellStep {
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return step(session, (s: ShellSession): void => {
    s.pagePainted = true;
    s.remountedOnce = false;
    s.reclaimedOnce = false;
    s.sameBuildReopened = false;
  });
}

export function reducePageBackClaim(session: ShellSession, claimed: boolean): ShellStep {
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  return step(session, (s: ShellSession): void => {
    s.pageBackClaimed = claimed;
  });
}

export function reduceLayoutChanged(session: ShellSession, wide: boolean): ShellStep {
  if (session.state.kind === 'failed' && session.state.reason === 'host-profile-unreadable') {
    return step(session, (s: ShellSession): void => {
      s.wide = wide;
    });
  }
  const view = routeViewOf(session.routes, session.routePathname, wide);
  if (session.gates === null || sameRouteView(view, session)) {
    return step(session, (s: ShellSession): void => {
      s.wide = wide;
    });
  }
  const fresh = createMobileWebShellSession(session.routePathname, wide, session.appNamesRoute);
  fresh.verifiedDownloadBuildId = session.verifiedDownloadBuildId;
  fresh.repairedGenerationBuildId = session.repairedGenerationBuildId;
  fresh.unsupportedBuildId = session.unsupportedBuildId;
  fresh.flow = session.flow;
  return startFlow(fresh, session.gates, null, []);
}

export function reduceResumeEvent(session: ShellSession, type: string): ShellStep {
  return onResumeEvent(session, type);
}

export function reduceRetryPressed(session: ShellSession): ShellStep {
  const failed = session.state.kind === 'failed' ? session.state : null;
  const openFailure = failed !== null && (failed.reason === 'document-load-failed' ||
    failed.reason === 'page-fault' || failed.reason === 'generation-unreadable');
  const failedBuildId = openFailure && failed !== null && failed.buildId.length > 0 ?
    failed.buildId : null;
  const unreadable = failed !== null && failed.reason === 'generation-unreadable';
  const alreadyVerified = failedBuildId !== null &&
    failedBuildId === session.verifiedDownloadBuildId;
  const alreadyRepaired = failedBuildId !== null &&
    failedBuildId === session.repairedGenerationBuildId;
  const redownloadIfSameBuild = openFailure && failedBuildId !== null &&
    (unreadable ? !alreadyRepaired : !alreadyVerified) &&
    (failed === null || !failed.preserveCacheOnRetry);
  const retrySameBuild = openFailure && !redownloadIfSameBuild;
  const resetPatch: SessionPatch = (s: ShellSession): void => {
    s.retriedOnce = false;
    s.remountedOnce = false;
    s.reclaimedOnce = false;
    s.pageRemountedOnce = false;
    s.manifestFirst = openFailure;
    s.redownloadBuildId = redownloadIfSameBuild ? failedBuildId : null;
    s.retryingSameBuildId = retrySameBuild ? failedBuildId : null;
    s.sameBuildReopened = false;
  };
  if (session.gates === null) {
    return step(session, (s: ShellSession): void => {
      resetPatch(s);
      s.updateNotice = null;
      s.requestedBuildId = null;
      s.requestedCompat = null;
      s.state = makeCheckingState();
      s.flow = session.flow + 1;
    });
  }
  const withCached: SessionPatch = (s: ShellSession): void => {
    resetPatch(s);
    s.cached = null;
  };
  return startFlow(session, session.gates, withCached, []);
}

export function reduceRouteUnsupported(session: ShellSession): ShellStep {
  if (session.state.kind !== 'ready') {
    return step(session, (_s: ShellSession): void => {
    });
  }
  const buildId = session.state.buildId;
  const gates = session.gates;
  if (gates === null) {
    return step(session, (s: ShellSession): void => {
      clearRetryFlags(s);
      s.manifestFirst = true;
      s.unsupportedBuildId = buildId;
      s.state = makeCheckingState();
      s.flow = session.flow + 1;
    });
  }
  const verdict = gateVerdict(gates);
  if (verdict.kind === 'open') {
    if (session.confirmedHostBuildId === buildId) {
      const wall = new ShellVerdict();
      wall.kind = 'blocked';
      wall.reason = 'page-route-unlisted';
      return step(session, (s: ShellSession): void => {
        clearRetryFlags(s);
        s.unsupportedBuildId = buildId;
        s.state = makeWallState(wall);
        s.flow = session.flow + 1;
      });
    }
    return startFlow(session, gates, (s: ShellSession): void => {
      s.manifestFirst = true;
      s.unsupportedBuildId = buildId;
    }, []);
  }
  const gated = gateState(verdict, session.retriedOnce);
  if (gated !== null) {
    return step(session, (s: ShellSession): void => {
      clearRetryFlags(s);
      s.unsupportedBuildId = buildId;
      s.state = gated;
      s.flow = session.flow + 1;
    });
  }
  const settledOffline = verdict.kind === 'offline' && !gates.retrying;
  return step(session, (s: ShellSession): void => {
    clearRetryFlags(s);
    s.manifestFirst = true;
    s.unsupportedBuildId = buildId;
    s.state = settledOffline ? makeOfflineState() : makeCheckingState();
    s.flow = session.flow + 1;
  });
}

export function isCheckableWallForResume(session: ShellSession): boolean {
  return isRecheckableWall(session);
}
