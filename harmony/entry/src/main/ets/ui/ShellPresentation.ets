import { ShellState, ShellVerdict } from '../shell/WebShellModel';
import { RouteInfo } from '../shell/BridgeRouting';
import { WebShellSession } from '../shell/WebShellSession';

export function failureMessage(reason: string): string {
  switch (reason) {
    case 'isolation-unavailable':
      return "This device's WebView is too old to open the workspace safely.";
    case 'download-failed':
      return 'The latest app could not be downloaded from this host.';
    case 'host-profile-unreadable':
      return 'Could not read this host on your device. Try again.';
    case 'status-unreadable':
      return "Could not read this host's status. Go back and reopen it.";
    case 'render-process-gone':
      return 'The workspace stopped responding.';
    case 'generation-unreadable':
    case 'document-load-failed':
    case 'page-fault':
      return 'The downloaded app could not be opened.';
    default:
      return 'The downloaded app could not be opened.';
  }
}

export function isRetryableFailure(reason: string): boolean {
  return reason !== 'isolation-unavailable' && reason !== 'status-unreadable';
}

export function openFailureDetail(state: ShellState): string | null {
  if (state.sameBuildFailed) {
    return 'Your computer is still serving the same app build. Update AICloud on your computer or check diagnostics.';
  }
  if (state.reason === 'generation-unreadable') {
    return 'The cached app files could not be read.';
  }
  if (state.reason === 'page-fault') {
    return 'The app ran into an error while opening.';
  }
  if (state.detailKind === 'document-load-deadline') {
    return 'The app took too long to load.';
  }
  if (state.detailKind === 'page-ready-deadline') {
    return 'The app loaded, but did not finish starting.';
  }
  if (state.reason === 'document-load-failed') {
    return 'The page could not be loaded.';
  }
  return null;
}

function routeParam(route: RouteInfo, key: string): string | null {
  const params = route.params;
  if (params === null || !params.has(key)) {
    return null;
  }
  const value = params.get(key);
  return value === undefined ? null : value;
}

export function openingLabel(session: WebShellSession): string {
  const pageParam = routeParam(session.getPageRoute(), 'itemOnly');
  const routeParamValue = pageParam !== null ? pageParam : routeParam(session.getRoute(), 'itemOnly');
  return routeParamValue === '1' ? 'Opening item' : 'Opening workspace';
}

export function formatMegabytes(bytes: number): string {
  const value = bytes > 0 ? bytes / 1_000_000 : 0;
  return value.toFixed(1);
}

export class WallContent {
  title: string = '';
  body: string = '';
  recoveryNote: string = '';
}

function wallRemedy(verdict: ShellVerdict): string {
  switch (verdict.reason) {
    case 'mobile-too-old':
    case 'bundle-shell-too-old':
    case 'page-route-grant-missing':
      return 'update-mobile';
    case 'desktop-too-old':
    case 'bundle-unavailable':
    case 'page-route-unlisted':
      return 'update-desktop';
    case 'bundle-swap-deferred':
      return 'refresh-bundle';
    case 'bundle-incompatible':
      return verdict.side === 'desktop' ? 'update-desktop' : 'refresh-bundle';
    default:
      return 'update-mobile';
  }
}

export function wallContent(verdict: ShellVerdict): WallContent {
  const out = new WallContent();
  const remedy = wallRemedy(verdict);
  if (remedy === 'update-desktop') {
    out.title = 'Update AICloud on your computer';
    out.body = 'This phone needs a newer AICloud there. On the computer, open AICloud and check for updates.';
    out.recoveryNote =
      'Already updated? Go back to Hosts and refresh the connection. If this message stays, remove this host and pair it again.';
    return out;
  }
  if (remedy === 'refresh-bundle') {
    out.title = 'Refresh the mobile workspace';
    out.body =
      'The workspace cached for this host is older than the host expects. Reconnect to this host to download the current one.';
    out.recoveryNote = 'If this message stays, remove this host and pair it again.';
    return out;
  }
  out.title = 'Update AICloud Mobile';
  if (verdict.reason === 'mobile-too-old') {
    out.body = 'This host needs a newer AICloud Mobile app. Update AICloud Mobile, then try this host again.';
  } else {
    out.body = "This host's mobile workspace needs a newer AICloud Mobile app. Update AICloud Mobile, then try this host again.";
  }
  out.recoveryNote =
    'Already updated? Go back to Hosts and refresh the connection. If this message stays, remove this host and pair it again.';
  return out;
}
