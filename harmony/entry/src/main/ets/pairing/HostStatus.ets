import { J } from '../core/Json';

export const HOST_MACHINE_KINDS: string[] = ['laptop', 'desktop', 'server'];

export const NODE_PLATFORM_NAMES: string[] = [
  'aix', 'android', 'darwin', 'freebsd', 'haiku', 'linux',
  'openbsd', 'sunos', 'win32', 'cygwin', 'netbsd'
];

export class HostMachine {
  kind: string = '';
  model: string | null = null;
}

export class HostDescriptorInfo {
  installationId: string | null = null;
}

export class RemoteUpdateSupport {
  installMode: string = '';
  automatic: boolean = false;
  reason: string = '';
}

export class HostStatus {
  protocolVersion: number | null = null;
  minCompatibleMobileVersion: number | null = null;
  appVersion: string | null = null;
  runtimeId: string | null = null;
  floatingWorkspaceEnabled: boolean | null = null;
  capabilities: string[] | null = null;
  hostPlatform: string | null = null;
  terminalWindowsShell: string | null = null;
  machineName: string | null = null;
  hostMachine: HostMachine | null = null;
  agentSessionsHidden: boolean | null = null;
  remoteUpdateSupport: RemoteUpdateSupport | null = null;
  hostDescriptor: HostDescriptorInfo | null = null;

  hasCapability(capability: string): boolean {
    return this.capabilities !== null && this.capabilities.includes(capability);
  }
}

function readNumber(node: J, key: string): number | null {
  const value = node.get(key);
  if (value === null || value.kind !== J.NUM || !isFinite(value.n)) {
    return null;
  }
  return value.n;
}

function readString(node: J, key: string): string | null {
  const value = node.get(key);
  if (value === null || value.kind !== J.STR) {
    return null;
  }
  return value.s;
}

function readBool(node: J, key: string): boolean | null {
  const value = node.get(key);
  if (value === null || value.kind !== J.BOOL) {
    return null;
  }
  return value.b;
}

function parseHostMachine(node: J): HostMachine | null {
  if (!node.isObj()) {
    return null;
  }
  const kind = readString(node, 'kind');
  if (kind === null || !HOST_MACHINE_KINDS.includes(kind)) {
    return null;
  }
  if (!node.has('model')) {
    return null;
  }
  const modelNode = node.get('model');
  let model: string | null = null;
  if (modelNode !== null && modelNode.kind === J.STR) {
    const trimmed = modelNode.s.trim();
    model = trimmed.length >= 1 && trimmed.length <= 128 ? trimmed : null;
  }
  const machine = new HostMachine();
  machine.kind = kind;
  machine.model = model;
  return machine;
}

function parseHostDescriptor(node: J): HostDescriptorInfo | null {
  if (!node.isObj()) {
    return null;
  }
  const info = new HostDescriptorInfo();
  const installationId = readString(node, 'installationId');
  info.installationId = installationId;
  return info;
}

function parseRemoteUpdateSupport(node: J): RemoteUpdateSupport | null {
  if (!node.isObj()) {
    return null;
  }
  const installMode = readString(node, 'installMode');
  const automatic = readBool(node, 'automatic');
  const reason = readString(node, 'reason');
  if (installMode === null || automatic === null || reason === null) {
    return null;
  }
  const support = new RemoteUpdateSupport();
  support.installMode = installMode;
  support.automatic = automatic;
  support.reason = reason;
  return support;
}

function parseCapabilities(node: J): string[] | null {
  const value = node.get('capabilities');
  if (value === null || value.kind !== J.ARR) {
    return null;
  }
  const out: string[] = [];
  for (const item of value.a) {
    if (item.kind !== J.STR) {
      return null;
    }
    out.push(item.s);
  }
  return out;
}

function parseOptionalStringOrNull(node: J, key: string): string | null {
  const value = node.get(key);
  if (value === null || value.kind === J.NULL) {
    return null;
  }
  if (value.kind !== J.STR) {
    return null;
  }
  return value.s;
}

export function parseHostStatus(node: J): HostStatus | null {
  if (!node.isObj()) {
    return null;
  }
  const status = new HostStatus();
  status.protocolVersion = readNumber(node, 'protocolVersion');
  status.minCompatibleMobileVersion = readNumber(node, 'minCompatibleMobileVersion');
  status.appVersion = readString(node, 'appVersion');
  status.runtimeId = readString(node, 'runtimeId');
  status.floatingWorkspaceEnabled = readBool(node, 'floatingWorkspaceEnabled');
  status.capabilities = parseCapabilities(node);
  const platform = readString(node, 'hostPlatform');
  status.hostPlatform = platform !== null && NODE_PLATFORM_NAMES.includes(platform) ? platform : null;
  status.terminalWindowsShell = parseOptionalStringOrNull(node, 'terminalWindowsShell');
  status.machineName = readString(node, 'machineName');
  const machineNode = node.get('hostMachine');
  status.hostMachine = machineNode === null ? null : parseHostMachine(machineNode);
  status.agentSessionsHidden = readBool(node, 'agentSessionsHidden');
  const updateNode = node.get('remoteUpdateSupport');
  status.remoteUpdateSupport = updateNode === null ? null : parseRemoteUpdateSupport(updateNode);
  const descriptorNode = node.get('hostDescriptor');
  status.hostDescriptor = descriptorNode === null ? null : parseHostDescriptor(descriptorNode);
  return status;
}
