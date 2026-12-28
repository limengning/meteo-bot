import { HostStatus, parseHostStatus } from './HostStatus';
import {
  hexEncode,
  randomBytes
} from '../core/Bytes';
import {
  generateMobileDeviceKeyPair,
  MobileDeviceKeyPair,
  signMobileDeviceProof
} from '../core/Ed25519';
import { J } from '../core/Json';
import { deviceInfo } from '@kit.BasicServicesKit';
import {
  AUTH_REJECTED,
  RpcClient,
  RpcConnectOptions,
  RpcResponse
} from '../transport/RpcClient';
import {
  HostIdentity,
  HostProfile,
  persistentLatchStore,
  recordHostDescriptorFromStatus,
  resolvePairingHostIdentity,
  SaveHostOptions,
  saveHostDeviceKey,
  savePairedHost,
  StoredDeviceKey
} from '../storage/HostStore';
import { assertMobilePairingOffer, PairingOffer } from './Pairing';

export const DEVICE_KEY_RUNTIME_CAPABILITY: string = 'pairing.device-key.v1';
export const TICKET_EXCHANGE_RUNTIME_CAPABILITY: string = 'pairing.ticket-exchange.v1';
export const REGISTER_DEVICE_KEY_METHOD: string = 'pairing.registerDeviceKey';
export const EXCHANGE_PAIRING_TICKET_METHOD: string = 'pairing.exchangeTicket';
const PAIRING_TIMEOUT_MS: number = 25_000;
const PLACEHOLDER_MOBILE_LABEL_RE: RegExp = /^(?:Mobile(?: Device)?|(?:Orca|AICloud) Mobile|Unknown)$/i;
const GENERIC_DEVICE_LABEL_RE: RegExp = /^(?:iPhone|iPad|Android)$/i;

export class PairingCodeRejectedError extends Error {
  constructor() {
    super('desktop rejected the pairing code');
    this.name = 'PairingCodeRejectedError';
  }
}

export class PairingOptions {
  timeoutMs: number = PAIRING_TIMEOUT_MS;
  openedBy: string | null = null;
  deviceLabel: string | null = null;
  log: ((message: string) => void) | null = null;
}

export class PairingResult {
  hostId: string = '';
  hostName: string = '';
  deviceToken: string = '';
  usedDeviceKey: boolean = false;
  usedTicketExchange: boolean = false;
  status: HostStatus | null = null;
}

class RegisteredDeviceKey {
  publicKeyB64: string = '';
  secretKeyB64: string = '';
  deviceId: string = '';
}

class FinalizedCredential {
  deviceToken: string = '';
  registeredKey: RegisteredDeviceKey | null = null;
  usedDeviceKey: boolean = false;
  usedTicketExchange: boolean = false;
}

export class PairingAttempt {
  readonly result: Promise<PairingResult>;
  private readonly disposeFn: () => void;
  private readonly timedOutFn: () => boolean;

  constructor(result: Promise<PairingResult>, disposeFn: () => void, timedOutFn: () => boolean) {
    this.result = result;
    this.disposeFn = disposeFn;
    this.timedOutFn = timedOutFn;
  }

  dispose(): void {
    this.disposeFn();
  }

  get timedOut(): boolean {
    return this.timedOutFn();
  }
}

function messageOf(error: Object | null | undefined): string {
  if (error instanceof Error) {
    return (error as Error).message;
  }
  if (error === null || error === undefined) {
    return '';
  }
  return error.toString();
}

function sliceCodeUnits(value: string, limit: number): string {
  if (value.length <= limit) {
    return value;
  }
  const end = value.charCodeAt(limit - 1) >= 0xD800 && value.charCodeAt(limit - 1) <= 0xDBFF
    ? limit - 1 : limit;
  return value.substring(0, end);
}

function isAcceptableLabel(label: string): boolean {
  if (label.length === 0) {
    return false;
  }
  return !PLACEHOLDER_MOBILE_LABEL_RE.test(label) && !GENERIC_DEVICE_LABEL_RE.test(label);
}

export function resolveMobileDeviceLabel(): string {
  let marketName = '';
  try {
    marketName = deviceInfo.marketName.trim();
  } catch (e) {
    marketName = '';
  }
  if (isAcceptableLabel(marketName)) {
    return sliceCodeUnits(marketName, 64);
  }
  let productModel = '';
  try {
    productModel = deviceInfo.productModel.trim();
  } catch (e) {
    productModel = '';
  }
  if (isAcceptableLabel(productModel)) {
    return sliceCodeUnits(productModel, 64);
  }
  return 'HarmonyOS';
}

function readRegisteredDeviceId(result: J): string | null {
  if (!result.isObj()) {
    return null;
  }
  const deviceId = result.str('deviceId');
  return deviceId !== null && deviceId.length > 0 ? deviceId : null;
}

async function submitDeviceKeyRegistration(
  client: RpcClient,
  keyPair: MobileDeviceKeyPair,
  status: HostStatus | null,
  deviceLabel: string,
  log: ((message: string) => void) | null
): Promise<RegisteredDeviceKey | null> {
  if (status === null || !status.hasCapability(DEVICE_KEY_RUNTIME_CAPABILITY)) {
    return null;
  }
  const transcriptHashB64 = client.getTranscriptHashB64();
  if (transcriptHashB64 === null || transcriptHashB64.length === 0) {
    return null;
  }
  try {
    const deviceProofB64 = signMobileDeviceProof(keyPair.secretKeyB64, 'register', transcriptHashB64);
    const params = new Map<string, J>();
    params.set('devicePublicKeyB64', J.vStr(keyPair.publicKeyB64));
    params.set('deviceProofB64', J.vStr(deviceProofB64));
    params.set('deviceLabel', J.vStr(deviceLabel));
    const response = await client.sendRequest(REGISTER_DEVICE_KEY_METHOD, J.vObj(params));
    if (!response.ok) {
      if (log !== null) {
        log('device key registration declined; keeping token auth: ' + response.errorCode);
      }
      return null;
    }
    const deviceId = readRegisteredDeviceId(response.result);
    if (deviceId === null) {
      return null;
    }
    if (log !== null) {
      log('registered Ed25519 device key ' + deviceId);
    }
    const registered = new RegisteredDeviceKey();
    registered.publicKeyB64 = keyPair.publicKeyB64;
    registered.secretKeyB64 = keyPair.secretKeyB64;
    registered.deviceId = deviceId;
    return registered;
  } catch (e) {
    if (log !== null) {
      log('device key registration failed; keeping token auth: ' + messageOf(e as Error));
    }
    return null;
  }
}

async function registerFreshMobileDeviceKey(
  client: RpcClient,
  status: HostStatus | null,
  deviceLabel: string,
  log: ((message: string) => void) | null
): Promise<RegisteredDeviceKey | null> {
  if (status === null || !status.hasCapability(DEVICE_KEY_RUNTIME_CAPABILITY)) {
    return null;
  }
  const transcript = client.getTranscriptHashB64();
  if (transcript === null || transcript.length === 0) {
    return null;
  }
  let keyPair: MobileDeviceKeyPair;
  try {
    keyPair = generateMobileDeviceKeyPair();
  } catch (e) {
    if (log !== null) {
      log('device key generation failed: ' + messageOf(e as Error));
    }
    return null;
  }
  return submitDeviceKeyRegistration(client, keyPair, status, deviceLabel, log);
}

async function exchangePairingTicket(
  client: RpcClient,
  status: HostStatus | null,
  ticket: string,
  log: ((message: string) => void) | null
): Promise<string> {
  if (status === null || !status.hasCapability(TICKET_EXCHANGE_RUNTIME_CAPABILITY)) {
    return ticket;
  }
  const deviceToken = hexEncode(randomBytes(24));
  try {
    const params = new Map<string, J>();
    params.set('deviceToken', J.vStr(deviceToken));
    const response: RpcResponse = await client.sendRequest(EXCHANGE_PAIRING_TICKET_METHOD,
      J.vObj(params));
    if (!response.ok || readRegisteredDeviceId(response.result) === null) {
      if (log !== null) {
        log('keeping the scanned pairing code: ' + response.errorCode);
      }
      return ticket;
    }
    if (log !== null) {
      log('pairing code exchanged for a token held only by this phone');
    }
    return deviceToken;
  } catch (e) {
    if (log !== null) {
      log('keeping the scanned pairing code: ' + messageOf(e as Error));
    }
    return ticket;
  }
}

async function finalizeCredential(
  client: RpcClient,
  status: HostStatus | null,
  ticket: string,
  options: PairingOptions
): Promise<FinalizedCredential> {
  const deviceLabel = options.deviceLabel !== null && options.deviceLabel.length > 0
    ? options.deviceLabel : resolveMobileDeviceLabel();
  const finalized = new FinalizedCredential();
  const registered = await registerFreshMobileDeviceKey(client, status, deviceLabel, options.log);
  if (registered !== null) {
    finalized.deviceToken = ticket;
    finalized.registeredKey = registered;
    finalized.usedDeviceKey = true;
    return finalized;
  }
  const exchanged = await exchangePairingTicket(client, status, ticket, options.log);
  finalized.deviceToken = exchanged;
  finalized.usedTicketExchange = exchanged !== ticket;
  return finalized;
}

async function probeHostStatus(client: RpcClient): Promise<HostStatus | null> {
  let reply: RpcResponse;
  try {
    reply = await client.sendRequest('status.get');
  } catch (e) {
    if (messageOf(e as Error) === AUTH_REJECTED) {
      throw new PairingCodeRejectedError();
    }
    throw new Error('direct and relay pairing paths both failed');
  }
  if (!reply.ok) {
    if (reply.errorCode === 'unauthorized') {
      throw new PairingCodeRejectedError();
    }
    throw new Error('direct and relay pairing paths both failed');
  }
  return parseHostStatus(reply.result);
}

async function runPairing(
  offer: PairingOffer,
  options: PairingOptions,
  clients: RpcClient[],
  isDisposed: () => boolean,
  onProgress: () => void
): Promise<PairingResult> {
  assertMobilePairingOffer(offer);
  const now = Date.now();
  const identity: HostIdentity = resolvePairingHostIdentity(offer.publicKeyB64, 'host-' + now,
    options.openedBy);
  if (isDisposed()) {
    throw new Error('mobile pairing cancelled');
  }
  const connectOptions = new RpcConnectOptions();
  connectOptions.latchStore = persistentLatchStore();
  const client = new RpcClient(offer.endpoint, offer.deviceToken, offer.publicKeyB64,
    connectOptions);
  clients.push(client);
  if (isDisposed()) {
    throw new Error('mobile pairing cancelled');
  }
  const status = await probeHostStatus(client);
  onProgress();
  if (isDisposed()) {
    throw new Error('mobile pairing cancelled');
  }
  const finalized = await finalizeCredential(client, status, offer.deviceToken, options);
  if (isDisposed()) {
    throw new Error('mobile pairing cancelled');
  }
  const host = new HostProfile();
  host.id = identity.id;
  host.name = identity.name;
  host.endpoint = offer.endpoint;
  host.deviceToken = finalized.deviceToken;
  host.publicKeyB64 = offer.publicKeyB64;
  host.lastConnected = now;
  host.openedBy = options.openedBy;
  let keyActivated = false;
  if (finalized.registeredKey !== null) {
    try {
      const stored = new StoredDeviceKey();
      stored.publicKeyB64 = finalized.registeredKey.publicKeyB64;
      stored.secretKeyB64 = finalized.registeredKey.secretKeyB64;
      stored.deviceId = finalized.registeredKey.deviceId;
      saveHostDeviceKey(host.id, stored);
      keyActivated = true;
    } catch (e) {
      keyActivated = false;
    }
  }
  if (keyActivated) {
    const saveOptions = new SaveHostOptions();
    saveOptions.preserveDeviceKey = true;
    savePairedHost(host, saveOptions);
  } else {
    savePairedHost(host);
  }
  if (status !== null) {
    try {
      recordHostDescriptorFromStatus(host.id, status);
    } catch (e) {
      // Best-effort descriptor bookkeeping; the host is already saved.
    }
  }
  const result = new PairingResult();
  result.hostId = host.id;
  result.hostName = host.name;
  result.deviceToken = finalized.deviceToken;
  result.usedDeviceKey = finalized.usedDeviceKey;
  result.usedTicketExchange = finalized.usedTicketExchange;
  result.status = status;
  return result;
}

class PairingDeadline {
  private readonly timeoutMs: number;
  private readonly onExpire: () => void;
  private timer: number = -1;
  private stopped: boolean = false;

  constructor(timeoutMs: number, onExpire: () => void) {
    this.timeoutMs = timeoutMs;
    this.onExpire = onExpire;
  }

  arm(): void {
    if (this.stopped) {
      return;
    }
    this.clear();
    this.timer = setTimeout(() => {
      this.timer = -1;
      this.onExpire();
    }, this.timeoutMs);
  }

  stop(): void {
    this.stopped = true;
    this.clear();
  }

  private clear(): void {
    if (this.timer >= 0) {
      clearTimeout(this.timer);
      this.timer = -1;
    }
  }
}

export function startDirectPairing(offer: PairingOffer, options?: PairingOptions): PairingAttempt {
  const opts = options === undefined ? new PairingOptions() : options;
  const clients: RpcClient[] = [];
  let disposed = false;
  let timedOut = false;

  let deadline: PairingDeadline | null = null;
  const closeClients = (): void => {
    for (const client of clients) {
      client.close();
    }
    clients.length = 0;
  };
  const dispose = (): void => {
    if (disposed) {
      return;
    }
    disposed = true;
    if (deadline !== null) {
      deadline.stop();
    }
    closeClients();
  };
  deadline = new PairingDeadline(opts.timeoutMs, (): void => {
    timedOut = true;
    dispose();
  });
  deadline.arm();

  const run = async (): Promise<PairingResult> => {
    try {
      return await runPairing(offer, opts, clients, (): boolean => disposed,
        (): void => {
          if (deadline !== null) {
            deadline.arm();
          }
        });
    } catch (e) {
      if (timedOut) {
        throw new Error('mobile pairing timed out');
      }
      throw e as Error;
    } finally {
      if (deadline !== null) {
        deadline.stop();
      }
      dispose();
    }
  };
  return new PairingAttempt(run(), dispose, (): boolean => timedOut);
}
