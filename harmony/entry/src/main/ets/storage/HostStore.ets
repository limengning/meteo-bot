import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { J } from '../core/Json';
import { E2EEV2LatchStore } from '../protocol/PairedE2EE';
import { HostMachine, HostStatus, HOST_MACHINE_KINDS } from '../pairing/HostStatus';

const PREF_NAME: string = 'orca_mobile';
const HOSTS_KEY: string = 'orca.hosts';
const LATCH_KEY: string = 'orca.e2ee-v2-hosts';
const TOKEN_PREFIX: string = 'orca.host-token.';
const DEVICE_KEY_PREFIX: string = 'orca.device-key.';
const PAGE_STORAGE_PREFIX: string = 'orca.page-storage.';
const MAX_LATCHED_HOSTS: number = 128;
const GENERATED_HOST_NAME_RE: RegExp = /^Host (\d+)$/;

export class HostProfile {
  id: string = '';
  name: string = '';
  personalName: string | null = null;
  lastKnownMachineName: string | null = null;
  lastKnownHostPlatform: string | null = null;
  lastKnownHostMachine: HostMachine | null = null;
  lastKnownInstallationId: string | null = null;
  endpoint: string = '';
  directEndpointOrigin: string | null = null;
  deviceToken: string = '';
  publicKeyB64: string = '';
  lastConnected: number = 0;
  openedBy: string | null = null;
  userDisconnected: boolean = false;
}

export class HostIdentity {
  id: string = '';
  name: string = '';
}

export class SaveHostOptions {
  preserveDeviceKey: boolean = false;
}

export class StoredDeviceKey {
  publicKeyB64: string = '';
  secretKeyB64: string = '';
  deviceId: string = '';
}

function copyMachine(machine: HostMachine | null): HostMachine | null {
  if (machine === null) {
    return null;
  }
  const out = new HostMachine();
  out.kind = machine.kind;
  out.model = machine.model;
  return out;
}

function copyHost(host: HostProfile): HostProfile {
  const out = new HostProfile();
  out.id = host.id;
  out.name = host.name;
  out.personalName = host.personalName;
  out.lastKnownMachineName = host.lastKnownMachineName;
  out.lastKnownHostPlatform = host.lastKnownHostPlatform;
  out.lastKnownHostMachine = copyMachine(host.lastKnownHostMachine);
  out.lastKnownInstallationId = host.lastKnownInstallationId;
  out.endpoint = host.endpoint;
  out.directEndpointOrigin = host.directEndpointOrigin;
  out.deviceToken = host.deviceToken;
  out.publicKeyB64 = host.publicKeyB64;
  out.lastConnected = host.lastConnected;
  out.openedBy = host.openedBy;
  out.userDisconnected = host.userDisconnected;
  return out;
}

let prefs: preferences.Preferences | null = null;
let hosts: HostProfile[] | null = null;
let latched: Set<string> | null = null;
const pendingLatches: Set<string> = new Set<string>();
let latchWriteChain: Promise<void> = Promise.resolve();

function readPrefString(key: string): string | null {
  if (prefs === null) {
    return null;
  }
  try {
    const value: preferences.ValueType = prefs.getSync(key, '');
    if (typeof value === 'string' && (value as string).length > 0) {
      return value as string;
    }
    return null;
  } catch (e) {
    return null;
  }
}

function writePrefString(key: string, value: string): void {
  if (prefs === null) {
    throw new Error('host list storage unreadable');
  }
  prefs.putSync(key, value);
  const p = prefs;
  p.flush().catch((): void => {
  });
}

function tokenKey(hostId: string): string {
  return TOKEN_PREFIX + hostId;
}

function deviceKeyKey(hostId: string): string {
  return DEVICE_KEY_PREFIX + hostId;
}

function pageStorageKey(hostId: string): string {
  return PAGE_STORAGE_PREFIX + hostId;
}

function nonEmptyString(node: J, key: string): string | null {
  const value = node.get(key);
  if (value === null || value.kind !== J.STR || value.s.length === 0) {
    return null;
  }
  return value.s;
}

function optionalNonEmptyString(node: J, key: string): string | null {
  const value = node.get(key);
  if (value === null || value.kind !== J.STR || value.s.length === 0) {
    return null;
  }
  return value.s;
}

function parseStoredHostMachine(node: J | null): HostMachine | null {
  if (node === null || !node.isObj()) {
    return null;
  }
  const kind = nonEmptyString(node, 'kind');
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

function parseHostFromJ(node: J): HostProfile | null {
  if (!node.isObj()) {
    return null;
  }
  const id = nonEmptyString(node, 'id');
  const name = nonEmptyString(node, 'name');
  const endpoint = nonEmptyString(node, 'endpoint');
  const publicKeyB64 = nonEmptyString(node, 'publicKeyB64');
  const lastConnectedValue = node.get('lastConnected');
  if (
    id === null || name === null || endpoint === null || publicKeyB64 === null ||
    lastConnectedValue === null || lastConnectedValue.kind !== J.NUM ||
    !isFinite(lastConnectedValue.n)
  ) {
    return null;
  }
  const host = new HostProfile();
  host.id = id;
  host.name = name;
  host.personalName = optionalNonEmptyString(node, 'personalName');
  host.lastKnownMachineName = optionalNonEmptyString(node, 'lastKnownMachineName');
  const platform = optionalNonEmptyString(node, 'lastKnownHostPlatform');
  host.lastKnownHostPlatform = platform;
  host.lastKnownHostMachine = parseStoredHostMachine(node.get('lastKnownHostMachine'));
  host.lastKnownInstallationId = optionalNonEmptyString(node, 'lastKnownInstallationId');
  host.endpoint = endpoint;
  const origin = node.str('directEndpointOrigin');
  host.directEndpointOrigin = origin === 'host' || origin === 'manual' ? origin : null;
  host.publicKeyB64 = publicKeyB64;
  host.lastConnected = lastConnectedValue.n;
  host.openedBy = optionalNonEmptyString(node, 'openedBy');
  const disconnected = node.get('userDisconnected');
  host.userDisconnected = disconnected !== null && disconnected.kind === J.BOOL && disconnected.b;
  host.deviceToken = readPrefString(tokenKey(host.id)) ?? '';
  return host;
}

function hostToJ(host: HostProfile): J {
  const map = new Map<string, J>();
  map.set('id', J.vStr(host.id));
  map.set('name', J.vStr(host.name));
  if (host.personalName !== null) {
    map.set('personalName', J.vStr(host.personalName));
  }
  if (host.lastKnownMachineName !== null) {
    map.set('lastKnownMachineName', J.vStr(host.lastKnownMachineName));
  }
  if (host.lastKnownHostPlatform !== null) {
    map.set('lastKnownHostPlatform', J.vStr(host.lastKnownHostPlatform));
  }
  if (host.lastKnownHostMachine !== null) {
    const machineMap = new Map<string, J>();
    machineMap.set('kind', J.vStr(host.lastKnownHostMachine.kind));
    machineMap.set('model', host.lastKnownHostMachine.model === null
      ? J.vNull() : J.vStr(host.lastKnownHostMachine.model));
    map.set('lastKnownHostMachine', J.vObj(machineMap));
  }
  if (host.lastKnownInstallationId !== null) {
    map.set('lastKnownInstallationId', J.vStr(host.lastKnownInstallationId));
  }
  map.set('endpoint', J.vStr(host.endpoint));
  if (host.directEndpointOrigin !== null) {
    map.set('directEndpointOrigin', J.vStr(host.directEndpointOrigin));
  }
  map.set('publicKeyB64', J.vStr(host.publicKeyB64));
  map.set('lastConnected', J.vNum(host.lastConnected));
  if (host.openedBy !== null) {
    map.set('openedBy', J.vStr(host.openedBy));
  }
  if (host.userDisconnected) {
    map.set('userDisconnected', J.vBool(true));
  }
  return J.vObj(map);
}

function loadHostsFromPrefs(): HostProfile[] | null {
  const raw = readPrefString(HOSTS_KEY);
  if (raw === null) {
    const empty: HostProfile[] = [];
    return empty;
  }
  const root = J.parse(raw);
  if (root === null) {
    return null;
  }
  const arr = root.asArray();
  if (arr === null) {
    return null;
  }
  const out: HostProfile[] = [];
  for (const item of arr) {
    const host = parseHostFromJ(item);
    if (host !== null) {
      out.push(host);
    }
  }
  return out;
}

function persistHosts(): void {
  if (hosts === null) {
    return;
  }
  const arr: J[] = [];
  for (const host of hosts) {
    arr.push(hostToJ(host));
  }
  try {
    writePrefString(HOSTS_KEY, J.vArr(arr).text());
  } catch (e) {
    // Metadata write failure surfaces through the next load; keep the in-memory list usable.
  }
}

function parseLatchedHosts(raw: string | null): string[] {
  if (raw === null || raw.length === 0) {
    return [];
  }
  const root = J.parse(raw);
  if (root === null) {
    return [];
  }
  const arr = root.asArray();
  if (arr === null) {
    return [];
  }
  const out: string[] = [];
  for (const item of arr) {
    if (item.kind === J.STR && item.s.length > 0) {
      out.push(item.s);
    }
  }
  return out;
}

function loadLatchFromPrefs(): boolean {
  try {
    const raw = readPrefString(LATCH_KEY);
    const stored = parseLatchedHosts(raw);
    const next = new Set<string>();
    for (const key of stored) {
      next.add(key);
    }
    latched = next;
    return true;
  } catch (e) {
    return false;
  }
}

function persistLatch(): void {
  if (latched === null) {
    return;
  }
  const snapshot: string[] = [];
  latched.forEach((key: string) => {
    snapshot.push(key);
  });
  const trimmed = snapshot.length > MAX_LATCHED_HOSTS
    ? snapshot.slice(snapshot.length - MAX_LATCHED_HOSTS) : snapshot;
  const arr: J[] = [];
  for (const key of trimmed) {
    arr.push(J.vStr(key));
  }
  const text = J.vArr(arr).text();
  latchWriteChain = latchWriteChain.then((): void => {
    try {
      writePrefString(LATCH_KEY, text);
    } catch (e) {
      // The in-memory latch still applies for this app session.
    }
  }).catch((): void => {
  });
}

export function initOrcaStorage(context: common.UIAbilityContext): void {
  try {
    const options: preferences.Options = { name: PREF_NAME };
    prefs = preferences.getPreferencesSync(context, options);
    hosts = loadHostsFromPrefs();
    loadLatchFromPrefs();
  } catch (e) {
    prefs = null;
    hosts = null;
    latched = null;
  }
}

export function isHostStorageReady(): boolean {
  return prefs !== null && hosts !== null;
}

export function loadHosts(): HostProfile[] {
  if (hosts === null) {
    return [];
  }
  const out: HostProfile[] = [];
  for (const host of hosts) {
    out.push(copyHost(host));
  }
  return out;
}

export function getHost(hostId: string): HostProfile | null {
  if (hosts === null) {
    return null;
  }
  const match = hosts.find((host: HostProfile): boolean => host.id === hostId);
  return match === undefined ? null : copyHost(match);
}

function getNextHostNameFromHosts(list: HostProfile[]): string {
  let largest = 0;
  for (const host of list) {
    const match = GENERATED_HOST_NAME_RE.exec(host.name);
    if (match === null) {
      continue;
    }
    const parsed = Number.parseInt(match[1], 10);
    if (parsed > largest) {
      largest = parsed;
    }
  }
  return 'Host ' + (largest + 1);
}

function sameNullable(a: string | null, b: string | null): boolean {
  return a === b;
}

export function resolvePairingHostIdentity(
  publicKeyB64: string,
  newHostId: string,
  openedBy: string | null
): HostIdentity {
  const identity = new HostIdentity();
  const list = hosts ?? [];
  const match = list.find((host: HostProfile): boolean =>
    host.publicKeyB64 === publicKeyB64 && sameNullable(host.openedBy, openedBy));
  if (match !== undefined) {
    identity.id = match.id;
    identity.name = match.name;
    return identity;
  }
  identity.id = newHostId;
  identity.name = getNextHostNameFromHosts(list);
  return identity;
}

function mergeHostNameIdentity(incoming: HostProfile, existing: HostProfile): HostProfile {
  const merged = copyHost(incoming);
  merged.name = existing.name;
  merged.personalName = existing.personalName;
  merged.lastKnownMachineName = existing.lastKnownMachineName;
  merged.lastKnownHostPlatform = existing.lastKnownHostPlatform;
  merged.lastKnownHostMachine = copyMachine(existing.lastKnownHostMachine);
  merged.lastKnownInstallationId = existing.lastKnownInstallationId;
  return merged;
}

function deleteDeviceKeyPref(hostId: string): void {
  if (prefs === null) {
    return;
  }
  try {
    prefs.deleteSync(deviceKeyKey(hostId));
    const p = prefs;
    p.flush().catch((): void => {
    });
  } catch (e) {
    // Best effort cleanup.
  }
}

export function savePairedHost(host: HostProfile, options?: SaveHostOptions): void {
  if (prefs === null || hosts === null) {
    throw new Error('host list storage unreadable');
  }
  const incoming = copyHost(host);
  const duplicateIds: string[] = [];
  for (const candidate of hosts) {
    if (candidate.id !== incoming.id && candidate.publicKeyB64 === incoming.publicKeyB64 &&
      sameNullable(candidate.openedBy, incoming.openedBy)) {
      duplicateIds.push(candidate.id);
    }
  }
  const next: HostProfile[] = [];
  for (const candidate of hosts) {
    if (!duplicateIds.includes(candidate.id)) {
      next.push(candidate);
    }
  }
  const index = next.findIndex((candidate: HostProfile): boolean => candidate.id === incoming.id);
  if (index !== -1) {
    next[index] = mergeHostNameIdentity(incoming, next[index]);
  } else {
    next.push(incoming);
  }
  writePrefString(tokenKey(incoming.id), incoming.deviceToken);
  hosts = next;
  persistHosts();
  if (options === undefined || !options.preserveDeviceKey) {
    deleteDeviceKeyPref(incoming.id);
  }
}

export function deleteHost(hostId: string): void {
  if (hosts === null) {
    return;
  }
  const next = hosts.filter((candidate: HostProfile): boolean => candidate.id !== hostId);
  hosts = next;
  persistHosts();
  if (prefs !== null) {
    try {
      prefs.deleteSync(tokenKey(hostId));
      prefs.deleteSync(deviceKeyKey(hostId));
      prefs.deleteSync(pageStorageKey(hostId));
      const p = prefs;
      p.flush().catch((): void => {
      });
    } catch (e) {
      // Best effort cleanup.
    }
  }
}

export function renameHost(hostId: string, name: string): void {
  if (hosts === null) {
    return;
  }
  const trimmed = name.trim();
  if (trimmed.length === 0) {
    return;
  }
  const index = hosts.findIndex((candidate: HostProfile): boolean => candidate.id === hostId);
  if (index === -1) {
    return;
  }
  const updated = copyHost(hosts[index]);
  updated.name = trimmed;
  updated.personalName = trimmed;
  hosts[index] = updated;
  persistHosts();
}

export function markHostLastConnected(hostId: string): void {
  if (hosts === null) {
    return;
  }
  const index = hosts.findIndex((candidate: HostProfile): boolean => candidate.id === hostId);
  if (index === -1) {
    return;
  }
  const updated = copyHost(hosts[index]);
  updated.lastConnected = Date.now();
  hosts[index] = updated;
  persistHosts();
}

export function setHostUserDisconnected(hostId: string, disconnected: boolean): void {
  if (hosts === null) {
    return;
  }
  const index = hosts.findIndex((candidate: HostProfile): boolean => candidate.id === hostId);
  if (index === -1) {
    return;
  }
  const updated = copyHost(hosts[index]);
  updated.userDisconnected = disconnected;
  hosts[index] = updated;
  persistHosts();
}

export function readHostPageStorage(hostId: string): Map<string, string> {
  const out = new Map<string, string>();
  const raw = readPrefString(pageStorageKey(hostId));
  if (raw === null) {
    return out;
  }
  const node = J.parse(raw);
  if (node === null || !node.isObj()) {
    return out;
  }
  node.o.forEach((value: J, key: string) => {
    if (value.kind === J.STR) {
      out.set(key, value.s);
    }
  });
  return out;
}

export function writeHostPageStorage(hostId: string, entries: Map<string, string>): void {
  const map = new Map<string, J>();
  entries.forEach((value: string, key: string) => {
    map.set(key, J.vStr(value));
  });
  try {
    writePrefString(pageStorageKey(hostId), J.vObj(map).text());
  } catch (e) {
    // Storage is best effort; the page keeps its in-memory copy.
  }
}

export function recordHostDescriptorFromStatus(hostId: string, status: HostStatus): void {
  if (prefs === null || hosts === null) {
    return;
  }
  const index = hosts.findIndex((candidate: HostProfile): boolean => candidate.id === hostId);
  if (index === -1) {
    return;
  }
  const current = hosts[index];
  const machineName = status.machineName !== null && status.machineName.trim().length > 0
    ? status.machineName.trim() : null;
  const platform = status.hostPlatform;
  const machine = status.hostMachine;
  const installationId = status.hostDescriptor !== null &&
    status.hostDescriptor.installationId !== null &&
    status.hostDescriptor.installationId.trim().length > 0
    ? status.hostDescriptor.installationId.trim() : null;
  const updated = copyHost(current);
  updated.lastKnownMachineName = machineName;
  updated.lastKnownHostPlatform = platform;
  updated.lastKnownHostMachine = copyMachine(machine);
  updated.lastKnownInstallationId = installationId;
  updated.name = current.personalName !== null
    ? current.personalName : (machineName !== null ? machineName : current.name);
  hosts[index] = updated;
  persistHosts();
}

export function saveHostDeviceKey(hostId: string, key: StoredDeviceKey): void {
  if (prefs === null) {
    throw new Error('host list storage unreadable');
  }
  const map = new Map<string, J>();
  map.set('publicKeyB64', J.vStr(key.publicKeyB64));
  map.set('secretKeyB64', J.vStr(key.secretKeyB64));
  map.set('deviceId', J.vStr(key.deviceId));
  writePrefString(deviceKeyKey(hostId), J.vObj(map).text());
}

export function loadHostDeviceKey(hostId: string): StoredDeviceKey | null {
  const raw = readPrefString(deviceKeyKey(hostId));
  if (raw === null) {
    return null;
  }
  const node = J.parse(raw);
  if (node === null || !node.isObj()) {
    return null;
  }
  const publicKeyB64 = node.str('publicKeyB64');
  const secretKeyB64 = node.str('secretKeyB64');
  const deviceId = node.str('deviceId');
  if (publicKeyB64 === null || secretKeyB64 === null || deviceId === null) {
    return null;
  }
  const key = new StoredDeviceKey();
  key.publicKeyB64 = publicKeyB64;
  key.secretKeyB64 = secretKeyB64;
  key.deviceId = deviceId;
  return key;
}

class PersistentLatchStore implements E2EEV2LatchStore {
  isLatched: (hostPublicKeyB64: string) => boolean | null =
    (hostPublicKeyB64: string): boolean | null => {
      if (pendingLatches.has(hostPublicKeyB64)) {
        return true;
      }
      return latched === null ? null : latched.has(hostPublicKeyB64);
    };

  latch: (hostPublicKeyB64: string) => void = (hostPublicKeyB64: string): void => {
    if (hostPublicKeyB64.length === 0) {
      return;
    }
    if (latched === null) {
      pendingLatches.add(hostPublicKeyB64);
      void this.hydrate();
      return;
    }
    if (latched.has(hostPublicKeyB64)) {
      return;
    }
    latched.add(hostPublicKeyB64);
    persistLatch();
  };

  hydrate: () => Promise<void> = (): Promise<void> => {
    if (latched !== null) {
      return Promise.resolve();
    }
    if (loadLatchFromPrefs() && latched !== null) {
      if (pendingLatches.size > 0) {
        pendingLatches.forEach((key: string) => {
          latched?.add(key);
        });
        pendingLatches.clear();
        persistLatch();
      }
      return Promise.resolve();
    }
    return Promise.resolve();
  };
}

let sharedLatchStore: PersistentLatchStore | null = null;

export function persistentLatchStore(): E2EEV2LatchStore {
  if (sharedLatchStore === null) {
    sharedLatchStore = new PersistentLatchStore();
  }
  return sharedLatchStore;
}
