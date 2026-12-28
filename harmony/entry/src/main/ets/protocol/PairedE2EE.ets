import {
  base64DecodeStrict,
  base64Encode,
  concatBytes,
  hkdfSha256,
  randomBytes,
  sha256,
  subBytes,
  timingSafeEqual,
  utf8Decode,
  utf8Encode
} from '../core/Bytes';
import { J } from '../core/Json';
import { boxBeforenm, boxKeypairFromSecret, secretboxOpen, secretboxSeal } from '../core/Nacl';

export const PAIRED_E2EE_HOST_KEY_MISMATCH_MESSAGE: string =
  'Remote AICloud runtime identity does not match the pinned host key. If the server was reinitialized or replaced, generate a new pairing code on the server and re-pair this client.';
export const E2EE_AUTH_REJECTED: string = 'Unauthorized — pairing may be revoked';
export const FRAMING_V2: string = 'v2';
export const FRAMING_LEGACY: string = 'legacy';

const PROTOCOL_NAME: string = 'orca-mobile-e2ee';
const TRANSCRIPT_DOMAIN: string = 'orca-mobile-e2ee/v2/transcript';
const SALT_LABEL: string = 'orca-mobile-e2ee/v2/salt\u0000';
const INFO_LABEL: string = 'orca-mobile-e2ee/v2/session\u0000';
const CANONICAL_32_B64: RegExp = /^[A-Za-z0-9+/]{43}=$/;
const CANONICAL_TEXT_B64: RegExp = /^(?:[A-Za-z0-9+/]{4})*(?:[A-Za-z0-9+/]{2}==|[A-Za-z0-9+/]{3}=)?$/;
const BASE64URL_16: RegExp = /^[A-Za-z0-9_-]{16}$/;
const HEADER_LENGTH: number = 42;
const NONCE_LENGTH: number = 24;
const TAG_LENGTH: number = 16;
const MAX_CONSECUTIVE_DECRYPT_FAILURES: number = 5;

function uint32(value: number): Uint8Array {
  const b = new Uint8Array(4);
  b[0] = (value >>> 24) & 0xff;
  b[1] = (value >>> 16) & 0xff;
  b[2] = (value >>> 8) & 0xff;
  b[3] = value & 0xff;
  return b;
}

function encodeStringList(values: string[]): Uint8Array {
  const parts: Uint8Array[] = [uint32(values.length)];
  for (const value of values) {
    const bytes = utf8Encode(value);
    parts.push(uint32(bytes.length));
    parts.push(bytes);
  }
  return concatBytes(parts);
}

function hasExactKeys(node: J, keys: string[]): boolean {
  const map = node.asObject();
  if (map === null || map.size !== keys.length) {
    return false;
  }
  for (const key of keys) {
    if (!map.has(key)) {
      return false;
    }
  }
  return true;
}

function isTextBinaryPayloadKinds(node: J | null): boolean {
  if (node === null) {
    return false;
  }
  const items = node.asArray();
  if (items === null || items.length !== 2) {
    return false;
  }
  return items[0].asString() === 'text' && items[1].asString() === 'binary';
}

function decodeCanonical32B64(value: string | null): Uint8Array | null {
  if (value === null || value.length !== 44 || !CANONICAL_32_B64.test(value)) {
    return null;
  }
  const bytes = base64DecodeStrict(value);
  if (bytes === null || bytes.length !== 32) {
    return null;
  }
  if (base64Encode(bytes) !== value) {
    return null;
  }
  return bytes;
}

export function decodeHostPublicKey(value: string): Uint8Array {
  const bytes = base64DecodeStrict(value);
  if (bytes === null || bytes.length !== 32 || base64Encode(bytes) !== value) {
    throw new Error('Invalid host public key');
  }
  return bytes;
}

function writeCounter(target: Uint8Array, offset: number, high: number, low: number): void {
  target[offset] = (high >>> 24) & 0xff;
  target[offset + 1] = (high >>> 16) & 0xff;
  target[offset + 2] = (high >>> 8) & 0xff;
  target[offset + 3] = high & 0xff;
  target[offset + 4] = (low >>> 24) & 0xff;
  target[offset + 5] = (low >>> 16) & 0xff;
  target[offset + 6] = (low >>> 8) & 0xff;
  target[offset + 7] = low & 0xff;
}

class TranscriptBuilder {
  private parts: Uint8Array[] = [];

  field(name: string, value: Uint8Array): void {
    const nameBytes = utf8Encode(name);
    this.parts.push(uint32(nameBytes.length));
    this.parts.push(nameBytes);
    this.parts.push(uint32(value.length));
    this.parts.push(value);
  }

  stringField(name: string, value: string): void {
    this.field(name, utf8Encode(value));
  }

  build(): Uint8Array {
    return concatBytes(this.parts);
  }
}

class V2Context {
  transport: string = '';
  relayHostId: string = '';
}

function parseContext(node: J | null): V2Context | null {
  if (node === null || !node.isObj()) {
    return null;
  }
  const transport = node.str('transport') ?? '';
  if (transport === 'relay') {
    if (!hasExactKeys(node, ['protocol', 'initiator', 'responder', 'transport', 'relayHostId'])) {
      return null;
    }
    const relayHostId = node.str('relayHostId');
    if (relayHostId === null || !BASE64URL_16.test(relayHostId)) {
      return null;
    }
  } else if (transport === 'direct') {
    if (!hasExactKeys(node, ['protocol', 'initiator', 'responder', 'transport'])) {
      return null;
    }
  } else {
    return null;
  }
  if (node.str('protocol') !== PROTOCOL_NAME || node.str('initiator') !== 'mobile' ||
    node.str('responder') !== 'desktop') {
    return null;
  }
  const ctx = new V2Context();
  ctx.transport = transport;
  ctx.relayHostId = transport === 'relay' ? (node.str('relayHostId') ?? '') : '';
  return ctx;
}

export class V2Session {
  private readonly clientSecretKey: Uint8Array;
  private readonly clientPublicKey: Uint8Array;
  private readonly pinnedDesktopPublicKey: Uint8Array;
  private readonly clientNonce: Uint8Array;
  private readonly clientNonceB64: string;
  private readonly transport: string;
  private readonly relayHostId: string;
  private readonly helloTextValue: string;
  private mobileToDesktopKey: Uint8Array | null = null;
  private desktopToMobileKey: Uint8Array | null = null;
  private sessionId: Uint8Array | null = null;
  private transcriptHashB64Value: string | null = null;
  private outboundHigh: number = 0;
  private outboundLow: number = 0;
  private inboundHigh: number = 0;
  private inboundLow: number = 0;

  constructor(desktopPublicKeyB64: string, transport: string, relayHostId: string | null) {
    this.pinnedDesktopPublicKey = decodeHostPublicKey(desktopPublicKeyB64);
    this.transport = transport;
    this.relayHostId = relayHostId ?? '';
    this.clientSecretKey = randomBytes(32);
    this.clientPublicKey = boxKeypairFromSecret(this.clientSecretKey);
    this.clientNonce = randomBytes(32);
    this.clientNonceB64 = base64Encode(this.clientNonce);

    const framingList: J[] = [J.vNum(2)];
    const kindList: J[] = [J.vStr('text'), J.vStr('binary')];
    const caps = new Map<string, J>();
    caps.set('framing', J.vArr(framingList));
    caps.set('payloadKinds', J.vArr(kindList));

    const context = new Map<string, J>();
    context.set('protocol', J.vStr(PROTOCOL_NAME));
    context.set('initiator', J.vStr('mobile'));
    context.set('responder', J.vStr('desktop'));
    context.set('transport', J.vStr(transport));
    if (this.relayHostId.length > 0) {
      context.set('relayHostId', J.vStr(this.relayHostId));
    }

    const hello = new Map<string, J>();
    hello.set('type', J.vStr('e2ee_hello'));
    hello.set('v', J.vNum(2));
    hello.set('clientPublicKeyB64', J.vStr(base64Encode(this.clientPublicKey)));
    hello.set('clientNonceB64', J.vStr(this.clientNonceB64));
    hello.set('capabilities', J.vObj(caps));
    hello.set('context', J.vObj(context));
    this.helloTextValue = J.vObj(hello).text();
  }

  helloText(): string {
    return this.helloTextValue;
  }

  isReady(): boolean {
    return this.transcriptHashB64Value !== null;
  }

  getTranscriptHashB64(): string | null {
    return this.transcriptHashB64Value;
  }

  classifyReady(ready: J | null): string {
    if (ready === null || !ready.isObj()) {
      return 'unexpected';
    }
    if (!hasExactKeys(ready, [
      'type', 'v', 'desktopPublicKeyB64', 'clientNonceB64', 'desktopNonceB64', 'selection', 'context'
    ])) {
      return 'unexpected';
    }
    if (ready.str('type') !== 'e2ee_ready' || ready.int('v') !== 2) {
      return 'unexpected';
    }
    const selection = ready.get('selection');
    if (selection === null || !selection.isObj() ||
      !hasExactKeys(selection, ['framing', 'payloadKinds']) ||
      selection.int('framing') !== 2 ||
      !isTextBinaryPayloadKinds(selection.get('payloadKinds'))) {
      return 'unexpected';
    }
    if (ready.str('clientNonceB64') !== this.clientNonceB64) {
      return 'unexpected';
    }
    const readyContext = parseContext(ready.get('context'));
    if (readyContext === null || readyContext.transport !== this.transport ||
      readyContext.relayHostId !== this.relayHostId) {
      return 'unexpected';
    }
    const desktopPublicKey = decodeCanonical32B64(ready.str('desktopPublicKeyB64'));
    const clientNonceEcho = decodeCanonical32B64(ready.str('clientNonceB64'));
    const desktopNonce = decodeCanonical32B64(ready.str('desktopNonceB64'));
    if (desktopPublicKey === null || clientNonceEcho === null || desktopNonce === null) {
      return 'unexpected';
    }
    if (!timingSafeEqual(clientNonceEcho, this.clientNonce)) {
      return 'unexpected';
    }
    if (!timingSafeEqual(desktopPublicKey, this.pinnedDesktopPublicKey)) {
      return 'host_key_mismatch';
    }

    const framingBytes = uint32(1);
    const framingValue = concatBytes([framingBytes, uint32(2)]);
    const payloadKinds = encodeStringList(['text', 'binary']);
    const tb = new TranscriptBuilder();
    tb.stringField('domain', TRANSCRIPT_DOMAIN);
    tb.stringField('mobile-to-desktop.type', 'e2ee_hello');
    tb.field('mobile-to-desktop.version', uint32(2));
    tb.field('mobile-to-desktop.client-public-key', this.clientPublicKey);
    tb.field('mobile-to-desktop.client-nonce', this.clientNonce);
    tb.field('mobile-to-desktop.capabilities.framing', framingValue);
    tb.field('mobile-to-desktop.capabilities.payload-kinds', payloadKinds);
    tb.stringField('mobile-to-desktop.context.protocol', PROTOCOL_NAME);
    tb.stringField('mobile-to-desktop.context.initiator', 'mobile');
    tb.stringField('mobile-to-desktop.context.responder', 'desktop');
    tb.stringField('mobile-to-desktop.context.transport', this.transport);
    tb.stringField('mobile-to-desktop.context.relay-host-id', this.relayHostId);
    tb.stringField('desktop-to-mobile.type', 'e2ee_ready');
    tb.field('desktop-to-mobile.version', uint32(2));
    tb.field('desktop-to-mobile.desktop-public-key', desktopPublicKey);
    tb.field('desktop-to-mobile.client-nonce-echo', this.clientNonce);
    tb.field('desktop-to-mobile.desktop-nonce', desktopNonce);
    tb.field('desktop-to-mobile.selection.framing', uint32(2));
    tb.field('desktop-to-mobile.selection.payload-kinds', payloadKinds);
    tb.stringField('desktop-to-mobile.context.protocol', PROTOCOL_NAME);
    tb.stringField('desktop-to-mobile.context.initiator', 'mobile');
    tb.stringField('desktop-to-mobile.context.responder', 'desktop');
    tb.stringField('desktop-to-mobile.context.transport', this.transport);
    tb.stringField('desktop-to-mobile.context.relay-host-id', this.relayHostId);

    const transcriptHash = sha256(tb.build());
    const salt = sha256(concatBytes([
      utf8Encode(SALT_LABEL), this.clientNonce, desktopNonce
    ]));
    const info = concatBytes([utf8Encode(INFO_LABEL), transcriptHash]);
    const sharedSecret = boxBeforenm(this.pinnedDesktopPublicKey, this.clientSecretKey);
    if (sharedSecret === null) {
      return 'unexpected';
    }
    const expanded = hkdfSha256(sharedSecret, salt, info, 96);
    this.mobileToDesktopKey = subBytes(expanded, 0, 32);
    this.desktopToMobileKey = subBytes(expanded, 32, 64);
    this.sessionId = subBytes(expanded, 64, 96);
    this.transcriptHashB64Value = base64Encode(transcriptHash);
    this.outboundHigh = 0;
    this.outboundLow = 0;
    this.inboundHigh = 0;
    this.inboundLow = 0;
    return 'accepted';
  }

  sealText(plaintext: string): string {
    return base64Encode(this.seal(utf8Encode(plaintext), 0));
  }

  sealBinary(plaintext: Uint8Array): Uint8Array {
    return this.seal(plaintext, 1);
  }

  openText(frameB64: string): string | null {
    if (!CANONICAL_TEXT_B64.test(frameB64)) {
      return null;
    }
    const frame = base64DecodeStrict(frameB64);
    if (frame === null || base64Encode(frame) !== frameB64) {
      return null;
    }
    const plaintext = this.open(frame, 0);
    return plaintext === null ? null : utf8Decode(plaintext);
  }

  openBinary(frame: Uint8Array): Uint8Array | null {
    return this.open(frame, 1);
  }

  private seal(plaintext: Uint8Array, payloadKind: number): Uint8Array {
    const key = this.mobileToDesktopKey;
    const sessionId = this.sessionId;
    if (key === null || sessionId === null) {
      throw new Error('E2EE v2 ready has not been accepted');
    }
    const header = new Uint8Array(HEADER_LENGTH);
    header.set(sessionId, 0);
    header[32] = 0;
    header[33] = payloadKind;
    writeCounter(header, 34, this.outboundHigh, this.outboundLow);
    const nonce = new Uint8Array(NONCE_LENGTH);
    for (let i = 0; i < 12; i++) {
      nonce[i] = sessionId[i];
    }
    nonce[12] = 2;
    nonce[13] = 0;
    nonce[14] = payloadKind;
    nonce[15] = 0;
    writeCounter(nonce, 16, this.outboundHigh, this.outboundLow);
    const plaintextAll = new Uint8Array(HEADER_LENGTH + plaintext.length);
    plaintextAll.set(header, 0);
    plaintextAll.set(plaintext, HEADER_LENGTH);
    const box = secretboxSeal(plaintextAll, nonce, key);
    const frame = new Uint8Array(NONCE_LENGTH + box.length);
    frame.set(nonce, 0);
    frame.set(box, NONCE_LENGTH);
    const nextLow = (this.outboundLow + 1) >>> 0;
    if (nextLow === 0) {
      this.outboundHigh = (this.outboundHigh + 1) >>> 0;
    }
    this.outboundLow = nextLow;
    return frame;
  }

  private open(frame: Uint8Array, payloadKind: number): Uint8Array | null {
    const key = this.desktopToMobileKey;
    const sessionId = this.sessionId;
    if (key === null || sessionId === null) {
      return null;
    }
    if (frame.length < NONCE_LENGTH + TAG_LENGTH + HEADER_LENGTH) {
      return null;
    }
    const nonce = new Uint8Array(NONCE_LENGTH);
    for (let i = 0; i < 12; i++) {
      nonce[i] = sessionId[i];
    }
    nonce[12] = 2;
    nonce[13] = 1;
    nonce[14] = payloadKind;
    nonce[15] = 0;
    writeCounter(nonce, 16, this.inboundHigh, this.inboundLow);
    if (!timingSafeEqual(subBytes(frame, 0, NONCE_LENGTH), nonce)) {
      return null;
    }
    const box = subBytes(frame, NONCE_LENGTH, frame.length);
    const plaintext = secretboxOpen(box, nonce, key);
    if (plaintext === null || plaintext.length < HEADER_LENGTH) {
      return null;
    }
    const header = new Uint8Array(HEADER_LENGTH);
    header.set(sessionId, 0);
    header[32] = 1;
    header[33] = payloadKind;
    writeCounter(header, 34, this.inboundHigh, this.inboundLow);
    if (!timingSafeEqual(subBytes(plaintext, 0, HEADER_LENGTH), header)) {
      return null;
    }
    const nextLow = (this.inboundLow + 1) >>> 0;
    if (nextLow === 0) {
      this.inboundHigh = (this.inboundHigh + 1) >>> 0;
    }
    this.inboundLow = nextLow;
    return subBytes(plaintext, HEADER_LENGTH, plaintext.length);
  }
}

function legacySeal(plaintext: Uint8Array, key: Uint8Array): Uint8Array {
  const nonce = randomBytes(NONCE_LENGTH);
  const box = secretboxSeal(plaintext, nonce, key);
  return concatBytes([nonce, box]);
}

function legacyOpen(bundle: Uint8Array, key: Uint8Array): Uint8Array | null {
  if (bundle.length < NONCE_LENGTH + TAG_LENGTH) {
    return null;
  }
  return secretboxOpen(subBytes(bundle, NONCE_LENGTH, bundle.length),
    subBytes(bundle, 0, NONCE_LENGTH), key);
}

export interface SocketCryptoEvents {
  onReadyAccepted: () => void;
  onAuthenticated: () => void;
  onText: (plaintext: string) => void;
  onBinary: (plaintext: Uint8Array) => void;
  onAuthRejected: (code: string | null, deviceId: string | null) => void;
  onProtocolError: (message: string) => void;
}

export interface E2EEV2LatchStore {
  isLatched: (hostPublicKeyB64: string) => boolean | null;
  latch: (hostPublicKeyB64: string) => void;
  hydrate: () => Promise<void>;
}

export class FramingPolicy {
  private readonly hostPublicKeyB64: string;
  private readonly store: E2EEV2LatchStore;
  private helloRefused: boolean = false;

  constructor(hostPublicKeyB64: string, store: E2EEV2LatchStore) {
    this.hostPublicKeyB64 = hostPublicKeyB64;
    this.store = store;
    void store.hydrate();
  }

  framingForNextDial(): string {
    return this.helloRefused && this.mayUseLegacy() ? FRAMING_LEGACY : FRAMING_V2;
  }

  mayUseLegacy(): boolean {
    return this.store.isLatched(this.hostPublicKeyB64) === false;
  }

  helloRefusalIsAuthFailure(): boolean {
    return this.store.isLatched(this.hostPublicKeyB64) === true;
  }

  noteV2Authenticated(): void {
    this.helloRefused = false;
    this.store.latch(this.hostPublicKeyB64);
  }

  noteV2HelloRefused(): void {
    this.helloRefused = true;
    void this.store.hydrate();
  }
}

export class SocketCrypto {
  private readonly hostPublicKeyB64: string;
  private readonly deviceToken: string;
  private readonly events: SocketCryptoEvents;
  private readonly sendRaw: (text: string) => void;
  private readonly framingKind: string;
  private readonly mayUseLegacyFn: () => boolean;
  private phase: string = 'awaiting-ready';
  private v2: V2Session | null = null;
  private legacyKey: Uint8Array | null = null;
  private legacyKeyed: boolean = false;
  private legacyAuthenticated: boolean = false;
  private readyAccepted: boolean = false;
  private disposed: boolean = false;
  private consecutiveDecryptFailures: number = 0;

  constructor(hostPublicKeyB64: string, deviceToken: string, framing: string, events: SocketCryptoEvents,
    sendRaw: (text: string) => void, mayUseLegacy: () => boolean) {
    this.hostPublicKeyB64 = hostPublicKeyB64;
    this.deviceToken = deviceToken;
    this.events = events;
    this.sendRaw = sendRaw;
    this.framingKind = framing;
    this.mayUseLegacyFn = mayUseLegacy;
  }

  getFramingKind(): string {
    return this.framingKind;
  }

  isReadyAccepted(): boolean {
    return this.readyAccepted;
  }

  getTranscriptHashB64(): string | null {
    return this.v2 === null ? null : this.v2.getTranscriptHashB64();
  }

  start(): void {
    if (this.framingKind === FRAMING_V2) {
      const session = new V2Session(this.hostPublicKeyB64, 'direct', null);
      this.v2 = session;
      this.phase = 'awaiting-ready';
      this.sendRaw(session.helloText());
      return;
    }
    const secret = randomBytes(32);
    const pub = boxKeypairFromSecret(secret);
    const hostPub = decodeHostPublicKey(this.hostPublicKeyB64);
    const key = boxBeforenm(hostPub, secret);
    if (key === null) {
      throw new Error('Invalid host public key');
    }
    this.legacyKey = key;
    const hello = new Map<string, J>();
    hello.set('type', J.vStr('e2ee_hello'));
    hello.set('publicKeyB64', J.vStr(base64Encode(pub)));
    this.sendRaw(J.vObj(hello).text());
    this.legacyKeyed = true;
  }

  handleText(text: string): void {
    if (this.disposed) {
      return;
    }
    if (this.framingKind === FRAMING_V2) {
      this.handleV2Text(text);
      return;
    }
    this.handleLegacyText(text);
  }

  handleBinary(bytes: Uint8Array): void {
    if (this.disposed) {
      return;
    }
    if (this.framingKind === FRAMING_V2) {
      this.handleV2Binary(bytes);
      return;
    }
    if (!this.legacyAuthenticated || this.legacyKey === null) {
      return;
    }
    const plaintext = legacyOpen(bytes, this.legacyKey);
    if (plaintext !== null) {
      this.events.onBinary(plaintext);
    }
  }

  sendText(plaintext: string): boolean {
    if (this.disposed) {
      return false;
    }
    if (this.framingKind === FRAMING_V2) {
      const session = this.v2;
      if (this.phase !== 'ready' || session === null) {
        return false;
      }
      const frame = session.sealText(plaintext);
      try {
        this.sendRaw(frame);
      } catch (e) {
        this.events.onProtocolError('Socket write failed');
        return false;
      }
      return true;
    }
    if (!this.legacyKeyed || this.legacyKey === null) {
      return false;
    }
    const frame = base64Encode(legacySeal(utf8Encode(plaintext), this.legacyKey));
    try {
      this.sendRaw(frame);
    } catch (e) {
      this.events.onProtocolError('Socket write failed');
      return false;
    }
    return true;
  }

  dispose(): void {
    this.disposed = true;
    this.v2 = null;
    this.legacyKey = null;
    this.legacyKeyed = false;
    this.legacyAuthenticated = false;
  }

  private handleV2Text(text: string): void {
    const session = this.v2;
    if (session === null) {
      return;
    }
    if (this.phase === 'awaiting-ready') {
      const verdict = session.classifyReady(J.parse(text));
      if (verdict === 'accepted') {
        this.phase = 'awaiting-authenticated';
        this.sendV2Auth();
        return;
      }
      this.failPreReady(verdict === 'host_key_mismatch' ? PAIRED_E2EE_HOST_KEY_MISMATCH_MESSAGE :
        'Invalid E2EE v2 ready');
      return;
    }
    const plaintext = session.openText(text);
    if (plaintext === null) {
      this.handleDecryptFailure();
      return;
    }
    this.consecutiveDecryptFailures = 0;
    this.handleV2OpenedText(plaintext);
  }

  private handleV2Binary(bytes: Uint8Array): void {
    if (this.phase === 'awaiting-ready') {
      this.failPreReady('Expected plaintext E2EE v2 ready');
      return;
    }
    const session = this.v2;
    if (session === null) {
      return;
    }
    const plaintext = session.openBinary(bytes);
    if (plaintext === null) {
      this.handleDecryptFailure();
      return;
    }
    this.consecutiveDecryptFailures = 0;
    if (this.phase === 'awaiting-authenticated') {
      this.failProtocol('Invalid E2EE v2 authenticated response');
      return;
    }
    this.events.onBinary(plaintext);
  }

  private handleV2OpenedText(plaintext: string): void {
    const session = this.v2;
    if (session === null) {
      return;
    }
    if (this.phase === 'awaiting-authenticated') {
      const reply = J.parse(plaintext);
      if (reply === null) {
        this.failProtocol('Invalid E2EE v2 authenticated response');
        return;
      }
      const expectedHash = session.getTranscriptHashB64() ?? '';
      if (reply.isObj() && hasExactKeys(reply, ['transcriptHashB64', 'type', 'v']) &&
        reply.str('type') === 'e2ee_authenticated' && reply.int('v') === 2 &&
        reply.str('transcriptHashB64') === expectedHash) {
        this.phase = 'ready';
        this.events.onAuthenticated();
        return;
      }
      let code: string | null = null;
      let deviceId: string | null = null;
      const error = reply.get('error');
      if (error !== null && error.isObj()) {
        code = error.str('code');
        deviceId = error.str('deviceId');
      }
      this.events.onAuthRejected(code, deviceId);
      return;
    }
    this.events.onText(plaintext);
  }

  private handleLegacyText(text: string): void {
    if (!this.legacyAuthenticated) {
      const parsed = J.parse(text);
      if (parsed !== null && parsed.isObj() && parsed.str('type') === 'e2ee_ready') {
        if (!this.mayUseLegacyFn()) {
          this.failLegacyDowngrade();
          return;
        }
        this.events.onReadyAccepted();
        this.readyAccepted = true;
        this.sendLegacyAuth();
        return;
      }
      const key = this.legacyKey;
      if (key === null || !this.legacyKeyed) {
        return;
      }
      const plaintext = this.openLegacyText(text, key);
      if (plaintext === null) {
        return;
      }
      const reply = J.parse(plaintext);
      if (reply === null || !reply.isObj()) {
        return;
      }
      const type = reply.str('type');
      if (type === 'e2ee_authenticated') {
        this.legacyAuthenticated = true;
        this.phase = 'ready';
        this.events.onAuthenticated();
        return;
      }
      const error = reply.get('error');
      const errorCode = error !== null && error.isObj() ? error.str('code') : null;
      if (type === 'e2ee_error' || errorCode === 'unauthorized') {
        this.events.onAuthRejected(null, null);
      }
      return;
    }
    const key = this.legacyKey;
    if (key === null) {
      return;
    }
    const plaintext = this.openLegacyText(text, key);
    if (plaintext !== null) {
      this.events.onText(plaintext);
    }
  }

  private openLegacyText(frame: string, key: Uint8Array): string | null {
    const bundle = base64DecodeStrict(frame);
    if (bundle === null) {
      return null;
    }
    const plaintext = legacyOpen(bundle, key);
    return plaintext === null ? null : utf8Decode(plaintext);
  }

  private sendLegacyAuth(): void {
    const key = this.legacyKey;
    if (key === null) {
      return;
    }
    try {
      if (!this.mayUseLegacyFn()) {
        this.failLegacyDowngrade();
        return;
      }
      const auth = new Map<string, J>();
      auth.set('type', J.vStr('e2ee_auth'));
      auth.set('deviceToken', J.vStr(this.deviceToken));
      const frame = base64Encode(legacySeal(utf8Encode(J.vObj(auth).text()), key));
      this.sendRaw(frame);
    } catch (e) {
      this.failProtocol('Socket write failed');
    }
  }

  private sendV2Auth(): void {
    const session = this.v2;
    if (session === null) {
      return;
    }
    const transcriptHashB64 = session.getTranscriptHashB64() ?? '';
    const auth = new Map<string, J>();
    auth.set('type', J.vStr('e2ee_auth'));
    auth.set('v', J.vNum(2));
    auth.set('transcriptHashB64', J.vStr(transcriptHashB64));
    auth.set('deviceToken', J.vStr(this.deviceToken));
    const frame = session.sealText(J.vObj(auth).text());
    try {
      this.sendRaw(frame);
    } catch (e) {
      this.failPreReady('Socket write failed');
      return;
    }
    this.readyAccepted = true;
    this.events.onReadyAccepted();
  }

  private handleDecryptFailure(): void {
    if (this.phase === 'awaiting-authenticated') {
      this.failProtocol('E2EE v2 authentication decryption failed');
      return;
    }
    this.consecutiveDecryptFailures++;
    if (this.consecutiveDecryptFailures >= MAX_CONSECUTIVE_DECRYPT_FAILURES) {
      this.failProtocol('Too many E2EE v2 decryption failures');
    }
  }

  private failPreReady(message: string): void {
    if (this.readyAccepted) {
      this.failProtocol(message);
    } else {
      this.events.onAuthRejected(null, null);
    }
  }

  private failProtocol(message: string): void {
    this.events.onProtocolError(message);
  }

  private failLegacyDowngrade(): void {
    this.events.onProtocolError('host is latched to E2EE v2; refusing legacy handshake');
  }
}
