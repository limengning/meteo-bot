import { url } from '@kit.ArkTS';
import { HostProfile } from '../storage/HostStore';
import { HostMachine } from '../pairing/HostStatus';

export class HostDisplay {
  title: string = '';
  descriptorLine: string | null = null;
  machineKind: string | null = null;
  machineLine: string | null = null;
}

function normalizeLabel(value: string | null | undefined): string | null {
  if (value === null || value === undefined) {
    return null;
  }
  const trimmed = value.trim();
  return trimmed.length > 0 ? trimmed : null;
}

export function hostPlatformLabel(platform: string | null): string | null {
  if (platform === null) {
    return null;
  }
  switch (platform) {
    case 'aix':
      return 'AIX';
    case 'android':
      return 'Android';
    case 'cygwin':
      return 'Cygwin';
    case 'darwin':
      return 'macOS';
    case 'freebsd':
      return 'FreeBSD';
    case 'haiku':
      return 'Haiku';
    case 'linux':
      return 'Linux';
    case 'netbsd':
      return 'NetBSD';
    case 'openbsd':
      return 'OpenBSD';
    case 'sunos':
      return 'Solaris';
    case 'win32':
      return 'Windows';
    default:
      return null;
  }
}

function machineKindLabel(kind: string): string {
  switch (kind) {
    case 'laptop':
      return 'Laptop';
    case 'desktop':
      return 'Desktop';
    case 'server':
      return 'Server';
    default:
      return '';
  }
}

export function formatHostMachineLine(machine: HostMachine | null, platform: string | null): string | null {
  if (machine === null) {
    return null;
  }
  const model = machine.model === null ? '' : machine.model.trim();
  const machinePart = model.length > 0 ? model : machineKindLabel(machine.kind);
  const platformPart = hostPlatformLabel(platform);
  const parts: string[] = [];
  if (machinePart.length > 0) {
    parts.push(machinePart);
  }
  if (platformPart !== null) {
    parts.push(platformPart);
  }
  return parts.length > 0 ? parts.join(' · ') : null;
}

export function resolveHostDisplay(host: HostProfile): HostDisplay {
  const out = new HostDisplay();
  const personal = normalizeLabel(host.personalName);
  const name = normalizeLabel(host.name);
  out.title = personal ?? name ?? 'Host';
  const platform = host.lastKnownHostPlatform;
  const parts: string[] = [];
  const platformLabel = hostPlatformLabel(platform);
  if (platformLabel !== null) {
    parts.push(platformLabel);
  }
  const machineName = normalizeLabel(host.lastKnownMachineName);
  if (machineName !== null && machineName !== out.title) {
    parts.push(machineName);
  }
  out.descriptorLine = parts.length > 0 ? parts.join(' · ') : null;
  out.machineKind = host.lastKnownHostMachine !== null ? host.lastKnownHostMachine.kind : null;
  out.machineLine = formatHostMachineLine(host.lastKnownHostMachine, platform);
  return out;
}

export function formatEndpointHost(endpoint: string): string | null {
  const trimmed = endpoint.trim();
  if (trimmed.length === 0) {
    return null;
  }
  try {
    const parsed = url.URL.parseURL(trimmed);
    const hostname = parsed.hostname;
    if (hostname === undefined || hostname.length === 0) {
      return null;
    }
    const port = parsed.port;
    if (port !== undefined && port.length > 0) {
      return hostname + ':' + port;
    }
    return hostname;
  } catch (e) {
    return null;
  }
}

export function hostEndpointLabel(endpoint: string): string {
  const host = formatEndpointHost(endpoint);
  return host ?? 'Unknown endpoint';
}
