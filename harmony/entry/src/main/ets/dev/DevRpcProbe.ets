import {
  base64UrlEncode,
  concatBytes,
  hexDecode,
  hexEncode,
  utf8Encode
} from '../core/Bytes';
import { generateMobileDeviceKeyPair, signEd25519Detached } from '../core/Ed25519';
import { J } from '../core/Json';
import { sha512 } from '../core/Sha512';
import {
  formatHostKeyFingerprint,
  PairingParseResult,
  parsePairingCodeDetailed
} from '../pairing/Pairing';
import {
  PairingAttempt,
  PairingCodeRejectedError,
  PairingOptions,
  PairingResult,
  resolveMobileDeviceLabel,
  startDirectPairing
} from '../pairing/PairingClient';
import { HostStatus } from '../pairing/HostStatus';
import {
  getHost,
  HostProfile,
  isHostStorageReady,
  loadHostDeviceKey,
  loadHosts,
  persistentLatchStore
} from '../storage/HostStore';
import { RpcClient, RpcConnectOptions, RpcResponse, SendRequestOptions } from '../transport/RpcClient';

const DEV_V2_HOST_KEY: string = 'j0DFrbaPJWJK5bIU6nZ6bslNgp09e14a0bpvPiE4KF8=';
const DEV_V2_ENDPOINT: string = 'ws://127.0.0.1:6798';
const DEVICE_KEY_TICKET: string = 'pair-device-key-ticket';
const EXCHANGE_TICKET: string = 'pair-exchange-ticket';

function log(msg: string): void {
  console.info('OrcaProbe ' + msg);
}

function messageOf(error: Object | null | undefined): string {
  if (error instanceof Error) {
    return (error as Error).message;
  }
  return error === null || error === undefined ? '' : error.toString();
}

function runCryptoVectors(): void {
  const sha = hexEncode(sha512(utf8Encode('abc')));
  const shaExpected = 'ddaf35a193617abacc417349ae20413112e6fa4e89a97ea20a9eeee64b55d39a' +
    '2192992a274fc1a836ba3c23a3feebbd454d4423643ce80e2a9ac94fa54ca49f';
  log('vector sha512 ' + (sha === shaExpected ? 'PASS' : 'FAIL ' + sha));
  const seed = hexDecode('9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60');
  const pub = hexDecode('d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a');
  if (seed === null || pub === null) {
    log('vector ed25519 FAIL decode');
    return;
  }
  const expectedSig = 'e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e06522490155' +
    '5fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b';
  const sigHex = hexEncode(signEd25519Detached(new Uint8Array(0), concatBytes([seed, pub])));
  log('vector ed25519 ' + (sigHex === expectedSig ? 'PASS' : 'FAIL ' + sigHex));
  const generated = generateMobileDeviceKeyPair();
  log('generated device key pub=' + generated.publicKeyB64 + ' secretLen=' +
    generated.secretKeyB64.length);
}

function safeFingerprint(publicKeyB64: string): string {
  const fp = formatHostKeyFingerprint(publicKeyB64);
  return fp === null ? 'null' : fp;
}

function encodeOfferLink(offer: J): string {
  return 'orca://pair?code=' + base64UrlEncode(utf8Encode(offer.text()));
}

function buildOfferNode(endpoint: string, deviceToken: string, publicKeyB64: string): J {
  const map = new Map<string, J>();
  map.set('v', J.vNum(2));
  map.set('endpoint', J.vStr(endpoint));
  map.set('deviceToken', J.vStr(deviceToken));
  map.set('publicKeyB64', J.vStr(publicKeyB64));
  map.set('scope', J.vStr('mobile'));
  const descriptor = new Map<string, J>();
  descriptor.set('installationId', J.vStr('22222222-2222-4222-8222-222222222222'));
  descriptor.set('machineBinding', J.vStr('AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA'));
  map.set('hostDescriptor', J.vObj(descriptor));
  return J.vObj(map);
}

function logParse(label: string, input: string): void {
  const parsed: PairingParseResult = parsePairingCodeDetailed(input);
  if (parsed.ok && parsed.offer !== null) {
    log('parse ' + label + ' ok endpoint=' + parsed.offer.endpoint + ' scope=' +
      (parsed.offer.scope === null ? 'null' : parsed.offer.scope) + ' hostDescriptor=' +
      (parsed.offer.hostDescriptor === null ? 'null' : parsed.offer.hostDescriptor.installationId) +
      ' fingerprint=' + safeFingerprint(parsed.offer.publicKeyB64));
  } else {
    log('parse ' + label + ' fail reason=' + parsed.reason);
  }
}

function runParseProbes(validLink: string): void {
  logParse('valid-link', validLink);
  logParse('valid-with-quotes', '"' + validLink + '"');
  logParse('empty', '   ');
  const unsupported = new Map<string, J>();
  unsupported.set('v', J.vNum(3));
  logParse('unsupported-version', encodeOfferLink(J.vObj(unsupported)));
  const mobileOnly = new Map<string, J>();
  mobileOnly.set('scope', J.vStr('mobile'));
  logParse('mobile-only', 'orca://pair#' + base64UrlEncode(utf8Encode(J.vObj(mobileOnly).text())));
  const expired = new Map<string, J>();
  expired.set('v', J.vNum(2));
  const relay = new Map<string, J>();
  relay.set('inviteExpiresAt', J.vNum(1));
  expired.set('relay', J.vObj(relay));
  logParse('expired-link', encodeOfferLink(J.vObj(expired)));
  logParse('hash-link', 'orca://pair#' + validLink.substring('orca://pair?code='.length));
  log('device label=' + resolveMobileDeviceLabel());
}

function logStoredHost(label: string, hostId: string): void {
  const host = getHost(hostId);
  const key = loadHostDeviceKey(hostId);
  log(label + ' stored count=' + loadHosts().length + ' host=' + (host === null ? 'null' :
    ('id=' + host.id + ' name=' + host.name + ' endpoint=' + host.endpoint + ' tokenPrefix=' +
      host.deviceToken.substring(0, 12) + ' machine=' +
      (host.lastKnownMachineName === null ? 'null' : host.lastKnownMachineName) + ' platform=' +
      (host.lastKnownHostPlatform === null ? 'null' : host.lastKnownHostPlatform) + ' machineKind=' +
      (host.lastKnownHostMachine === null ? 'null' : host.lastKnownHostMachine.kind) +
      ' installationId=' +
      (host.lastKnownInstallationId === null ? 'null' : host.lastKnownInstallationId))) +
    ' deviceKey=' + (key === null ? 'null' : key.deviceId + ':' + key.publicKeyB64));
}

function reconnectAndProbeHost(label: string, hostId: string): void {
  const host: HostProfile | null = getHost(hostId);
  if (host === null) {
    log(label + ' reconnect skipped host missing');
    return;
  }
  const opts = new RpcConnectOptions();
  opts.latchStore = persistentLatchStore();
  opts.onStateChange = (s: string) => {
    log(label + ' reconnect state ' + s);
  };
  const client = new RpcClient(host.endpoint, host.deviceToken, host.publicKeyB64, opts);
  const reqOpts = new SendRequestOptions();
  reqOpts.timeoutMs = 15000;
  client.sendRequest('status.get', undefined, reqOpts).then((reply: RpcResponse) => {
    log(label + ' reconnect ok=' + reply.ok + ' runtimeId=' +
      (reply.result.str('runtimeId') ?? 'null') + ' err=' + reply.errorCode + ':' +
      reply.errorMessage);
  }).catch((e: Error) => {
    log(label + ' reconnect rejected ' + e.message);
  }).then(() => {
    setTimeout(() => {
      client.close();
    }, 1000);
  });
}

async function pairAndVerify(label: string, ticket: string): Promise<void> {
  const link = 'orca://pair?code=' + base64UrlEncode(utf8Encode(
    buildOfferNode(DEV_V2_ENDPOINT, ticket, DEV_V2_HOST_KEY).text()));
  const parsed = parsePairingCodeDetailed(link);
  if (!parsed.ok || parsed.offer === null) {
    log(label + ' aborted parse reason=' + parsed.reason);
    return;
  }
  const options = new PairingOptions();
  options.timeoutMs = 25000;
  options.log = (m: string): void => {
    log(label + ' ' + m);
  };
  const attempt: PairingAttempt = startDirectPairing(parsed.offer, options);
  try {
    const result: PairingResult = await attempt.result;
    const status: HostStatus | null = result.status;
    const statusText = status === null ? 'null' :
      ('machine=' + (status.machineName ?? 'null') + ' platform=' + (status.hostPlatform ?? 'null') +
        ' caps=' + (status.capabilities === null ? 'null' : status.capabilities.join(',')) +
        ' installationId=' + (status.hostDescriptor === null ? 'null' :
          (status.hostDescriptor.installationId ?? 'null')));
    log(label + ' paired host=' + result.hostId + ' name=' + result.hostName + ' tokenPrefix=' +
      result.deviceToken.substring(0, 12) + ' usedDeviceKey=' + result.usedDeviceKey +
      ' usedTicketExchange=' + result.usedTicketExchange + ' timedOut=' + attempt.timedOut +
      ' status=' + statusText);
    logStoredHost(label, result.hostId);
    reconnectAndProbeHost(label, result.hostId);
  } catch (e) {
    log(label + ' failed ' + messageOf(e as Error));
  }
}

async function expectPairingFailure(
  label: string,
  endpoint: string,
  token: string,
  timeoutMs: number
): Promise<void> {
  const link = 'orca://pair?code=' + base64UrlEncode(utf8Encode(
    buildOfferNode(endpoint, token, DEV_V2_HOST_KEY).text()));
  const parsed = parsePairingCodeDetailed(link);
  if (!parsed.ok || parsed.offer === null) {
    log(label + ' aborted parse reason=' + parsed.reason);
    return;
  }
  const options = new PairingOptions();
  options.timeoutMs = timeoutMs;
  const started = Date.now();
  try {
    await startDirectPairing(parsed.offer, options).result;
    log(label + ' unexpected success');
  } catch (e) {
    log(label + ' error=' + messageOf(e as Error) + ' rejected=' +
      (e instanceof PairingCodeRejectedError) + ' elapsedMs=' + (Date.now() - started));
  }
}

async function runNegativeProbes(): Promise<void> {
  await expectPairingFailure('rejectProbe', DEV_V2_ENDPOINT, 'wrong-token', 25000);
  await expectPairingFailure('timeoutProbe', 'ws://127.0.0.1:6797', DEVICE_KEY_TICKET, 1500);
}

async function runPairingProbe(): Promise<void> {
  log('storage ready=' + isHostStorageReady());
  await pairAndVerify('pairA', DEVICE_KEY_TICKET);
  await pairAndVerify('pairB', EXCHANGE_TICKET);
  await runNegativeProbes();
}

export function runDevRpcProbe(): void {
  runCryptoVectors();
  const validLink = 'orca://pair?code=' +
    base64UrlEncode(utf8Encode(buildOfferNode(DEV_V2_ENDPOINT, DEVICE_KEY_TICKET, DEV_V2_HOST_KEY).text()));
  runParseProbes(validLink);
  runPairingProbe().catch((e: Error) => {
    log('pairing probe crashed ' + e.message);
  });
}
