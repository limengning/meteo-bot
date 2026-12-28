import { url } from '@kit.ArkTS';
import {
  base64DecodeStrict,
  base64Encode,
  hexEncode,
  sha256,
  utf8Decode,
  utf8Encode
} from '../core/Bytes';
import { J } from '../core/Json';

export const PAIRING_OFFER_VERSION: number = 2;
export const PAIRING_DEVICE_TOKEN_MAX_CHARACTERS: number = 65536;
export const PAIRING_ENDPOINT_MAX_CHARACTERS: number = 16384;
export const PAIRING_PUBLIC_KEY_MAX_CHARACTERS: number = 4096;
export const PAIRING_RELAY_URL_MAX_CHARACTERS: number = 2048;
export const PAIRING_CODE_MAX_CHARACTERS: number = 131072;
export const PAIRING_INPUT_MAX_CHARACTERS: number = 132096;

const MAX_INVITE_TTL_MS: number = 10 * 60 * 1000;
const INVITE_EXPIRY_CLOCK_SKEW_MS: number = 30 * 1000;
const MAX_SAFE_INTEGER_VALUE: number = 9007199254740991;
const BASE64URL_16_RE: RegExp = /^[A-Za-z0-9_-]{16}$/;
const BASE64URL_43_RE: RegExp = /^[A-Za-z0-9_-]{43}$/;
const CANONICAL_KEY_RE: RegExp = /^[A-Za-z0-9+/]{43}=$/;
const PADDING_RE: RegExp = /^[A-Za-z0-9+/_-]+={0,2}$/;
const B64_ALPHABET: string = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/';
const UUID_V4_RE: RegExp = /^[\da-f]{8}-[\da-f]{4}-4[\da-f]{3}-[89ab][\da-f]{3}-[\da-f]{12}$/;

export class PairingRelay {
  directorUrl: string = '';
  cellUrl: string = '';
  assignmentEpoch: number = 0;
  relayHostId: string = '';
  inviteToken: string = '';
  inviteExpiresAt: number = 0;
}

export class PairingHostDescriptor {
  installationId: string = '';
  machineBinding: string | null = null;
}

export class PairingOffer {
  v: number = PAIRING_OFFER_VERSION;
  endpoint: string = '';
  deviceToken: string = '';
  publicKeyB64: string = '';
  pairedDeviceId: string | null = null;
  scope: string | null = null;
  relay: PairingRelay | null = null;
  hostDescriptor: PairingHostDescriptor | null = null;
}

export class PairingParseResult {
  ok: boolean = false;
  offer: PairingOffer | null = null;
  reason: string = '';
}

export class RuntimeAccessLinkError extends Error {
  constructor() {
    super('pairing link is for another AICloud client, not AICloud Mobile');
    this.name = 'RuntimeAccessLinkError';
  }
}

export function assertMobilePairingOffer(offer: PairingOffer): void {
  if (offer.scope === 'runtime') {
    throw new RuntimeAccessLinkError();
  }
}

function isCanonicalHttpsOrigin(value: string): boolean {
  if (value.length > PAIRING_RELAY_URL_MAX_CHARACTERS ||
    utf8Encode(value).length > PAIRING_RELAY_URL_MAX_CHARACTERS) {
    return false;
  }
  try {
    const parsed = url.URL.parseURL(value);
    return parsed.protocol === 'https:' && value === parsed.origin;
  } catch (e) {
    return false;
  }
}

export function decodeCanonicalBase64(value: string, byteLength: number): Uint8Array | null {
  if (value.length === 0 || value.length > 256) {
    return null;
  }
  const bytes = base64DecodeStrict(value);
  if (bytes === null || bytes.length !== byteLength) {
    return null;
  }
  return base64Encode(bytes) === value ? bytes : null;
}

function isCanonicalBase64Key(value: string): boolean {
  if (!CANONICAL_KEY_RE.test(value)) {
    return false;
  }
  return decodeCanonicalBase64(value, 32) !== null;
}

function isNonNegativeSafeInteger(value: number): boolean {
  return isFinite(value) && Math.floor(value) === value && value >= 0 && value <= MAX_SAFE_INTEGER_VALUE;
}

function readBoundedString(node: J, key: string, minLength: number, maxLength: number): string | null {
  const value = node.get(key);
  if (value === null || value.kind !== J.STR) {
    return null;
  }
  if (value.s.length < minLength || value.s.length > maxLength) {
    return null;
  }
  return value.s;
}

function parseRelayNode(node: J | null, now: number): PairingRelay | null {
  if (node === null || !node.isObj()) {
    return null;
  }
  const v = node.get('v');
  if (v === null || v.kind !== J.NUM || v.n !== 1) {
    return null;
  }
  const directorUrl = readBoundedString(node, 'directorUrl', 1, Number.MAX_SAFE_INTEGER);
  const cellUrl = readBoundedString(node, 'cellUrl', 1, Number.MAX_SAFE_INTEGER);
  if (directorUrl === null || !isCanonicalHttpsOrigin(directorUrl)) {
    return null;
  }
  if (cellUrl === null || !isCanonicalHttpsOrigin(cellUrl)) {
    return null;
  }
  const epochNode = node.get('assignmentEpoch');
  if (epochNode === null || epochNode.kind !== J.NUM || !isNonNegativeSafeInteger(epochNode.n)) {
    return null;
  }
  const relayHostId = readBoundedString(node, 'relayHostId', 1, Number.MAX_SAFE_INTEGER);
  if (relayHostId === null || !BASE64URL_16_RE.test(relayHostId)) {
    return null;
  }
  const inviteToken = readBoundedString(node, 'inviteToken', 1, Number.MAX_SAFE_INTEGER);
  if (inviteToken === null || !BASE64URL_43_RE.test(inviteToken)) {
    return null;
  }
  const framing = node.get('e2eeFraming');
  if (framing === null || framing.kind !== J.NUM || framing.n !== 2) {
    return null;
  }
  const expiresNode = node.get('inviteExpiresAt');
  if (expiresNode === null || expiresNode.kind !== J.NUM || !isFinite(expiresNode.n) ||
    Math.floor(expiresNode.n) !== expiresNode.n) {
    return null;
  }
  const expiresAt = expiresNode.n;
  if (expiresAt <= now || expiresAt > now + MAX_INVITE_TTL_MS + INVITE_EXPIRY_CLOCK_SKEW_MS) {
    return null;
  }
  const relay = new PairingRelay();
  relay.directorUrl = directorUrl;
  relay.cellUrl = cellUrl;
  relay.assignmentEpoch = epochNode.n;
  relay.relayHostId = relayHostId;
  relay.inviteToken = inviteToken;
  relay.inviteExpiresAt = expiresAt;
  return relay;
}

function parseHostDescriptorLoose(node: J | null): PairingHostDescriptor | null {
  if (node === null || !node.isObj()) {
    return null;
  }
  const installationId = node.get('installationId');
  if (installationId === null || installationId.kind !== J.STR ||
    !UUID_V4_RE.test(installationId.s)) {
    return null;
  }
  const descriptor = new PairingHostDescriptor();
  descriptor.installationId = installationId.s;
  if (node.has('machineBinding')) {
    const binding = node.get('machineBinding');
    if (binding === null || binding.kind !== J.STR || !BASE64URL_43_RE.test(binding.s)) {
      return null;
    }
    descriptor.machineBinding = binding.s;
  }
  return descriptor;
}

function parsePairingOfferNode(raw: J, now: number): PairingOffer | null {
  if (!raw.isObj()) {
    return null;
  }
  const v = raw.get('v');
  if (v === null || v.kind !== J.NUM || v.n !== PAIRING_OFFER_VERSION) {
    return null;
  }
  const endpoint = readBoundedString(raw, 'endpoint', 1, PAIRING_ENDPOINT_MAX_CHARACTERS);
  if (endpoint === null) {
    return null;
  }
  const deviceToken = readBoundedString(raw, 'deviceToken', 1, PAIRING_DEVICE_TOKEN_MAX_CHARACTERS);
  if (deviceToken === null) {
    return null;
  }
  const publicKeyB64 = readBoundedString(raw, 'publicKeyB64', 1, PAIRING_PUBLIC_KEY_MAX_CHARACTERS);
  if (publicKeyB64 === null) {
    return null;
  }
  const offer = new PairingOffer();
  offer.endpoint = endpoint;
  offer.deviceToken = deviceToken;
  offer.publicKeyB64 = publicKeyB64;

  if (raw.has('pairedDeviceId')) {
    const pairedDeviceId = readBoundedString(raw, 'pairedDeviceId', 1, 128);
    if (pairedDeviceId === null) {
      return null;
    }
    offer.pairedDeviceId = pairedDeviceId;
  }
  if (raw.has('scope')) {
    const scope = raw.get('scope');
    if (scope === null || scope.kind !== J.STR || (scope.s !== 'mobile' && scope.s !== 'runtime')) {
      return null;
    }
    offer.scope = scope.s;
  }
  if (raw.has('relay')) {
    const relay = parseRelayNode(raw.get('relay'), now);
    if (relay === null) {
      return null;
    }
    offer.relay = relay;
  }
  if (raw.has('hostDescriptor')) {
    offer.hostDescriptor = parseHostDescriptorLoose(raw.get('hostDescriptor'));
  }
  if (offer.relay !== null && offer.scope === 'runtime') {
    return null;
  }
  if (offer.relay !== null && !isCanonicalBase64Key(offer.publicKeyB64)) {
    return null;
  }
  return offer;
}

function b64CharValue(ch: string): number {
  return B64_ALPHABET.indexOf(ch);
}

export function normalizePairingBase64(base64url: string): string {
  if (base64url.length === 0 || base64url.length > PAIRING_CODE_MAX_CHARACTERS ||
    !PADDING_RE.test(base64url)) {
    throw new Error('Invalid pairing code');
  }
  let base64 = base64url.replace(/-/g, '+').replace(/_/g, '/');
  while (base64.endsWith('=')) {
    base64 = base64.substring(0, base64.length - 1);
  }
  const rem = base64.length % 4;
  if (rem === 1) {
    throw new Error('Invalid pairing code');
  }
  // atob ignores unused trailing bits; zero them so the strict decoder preserves the same bytes.
  if (rem === 2) {
    const last = base64.charAt(base64.length - 1);
    const masked = b64CharValue(last) & 0x30;
    base64 = base64.substring(0, base64.length - 1) + B64_ALPHABET.charAt(masked);
  } else if (rem === 3) {
    const last = base64.charAt(base64.length - 1);
    const masked = b64CharValue(last) & 0x3C;
    base64 = base64.substring(0, base64.length - 1) + B64_ALPHABET.charAt(masked);
  }
  const pad = (4 - (base64.length % 4)) % 4;
  for (let i = 0; i < pad; i++) {
    base64 += '=';
  }
  return base64;
}

function hexValue(code: number): number {
  if (code >= 48 && code <= 57) {
    return code - 48;
  }
  if (code >= 65 && code <= 70) {
    return code - 55;
  }
  if (code >= 97 && code <= 102) {
    return code - 87;
  }
  return -1;
}

function appendUtf8Bytes(target: number[], cp: number): void {
  if (cp < 0x80) {
    target.push(cp);
  } else if (cp < 0x800) {
    target.push(0xC0 | (cp >> 6));
    target.push(0x80 | (cp & 0x3F));
  } else if (cp < 0x10000) {
    target.push(0xE0 | (cp >> 12));
    target.push(0x80 | ((cp >> 6) & 0x3F));
    target.push(0x80 | (cp & 0x3F));
  } else {
    target.push(0xF0 | (cp >> 18));
    target.push(0x80 | ((cp >> 12) & 0x3F));
    target.push(0x80 | ((cp >> 6) & 0x3F));
    target.push(0x80 | (cp & 0x3F));
  }
}

function percentDecodeQuery(value: string): string {
  const bytes: number[] = [];
  let i = 0;
  while (i < value.length) {
    const ch = value.charAt(i);
    if (ch === '%') {
      if (i + 2 < value.length) {
        const hi = hexValue(value.charCodeAt(i + 1));
        const lo = hexValue(value.charCodeAt(i + 2));
        if (hi >= 0 && lo >= 0) {
          bytes.push((hi << 4) | lo);
          i += 3;
          continue;
        }
      }
      bytes.push(37);
      i++;
      continue;
    }
    if (ch === '+') {
      bytes.push(32);
      i++;
      continue;
    }
    let cp = value.charCodeAt(i);
    i++;
    if (cp >= 0xD800 && cp <= 0xDBFF && i < value.length) {
      const low = value.charCodeAt(i);
      if (low >= 0xDC00 && low <= 0xDFFF) {
        cp = 0x10000 + ((cp - 0xD800) << 10) + (low - 0xDC00);
        i++;
      } else {
        cp = 0xFFFD;
      }
    } else if (cp >= 0xDC00 && cp <= 0xDFFF) {
      cp = 0xFFFD;
    }
    appendUtf8Bytes(bytes, cp);
  }
  return utf8Decode(new Uint8Array(bytes));
}

function queryParam(query: string, name: string): string | null {
  const fields = query.split('&');
  for (const field of fields) {
    if (field.length === 0) {
      continue;
    }
    const eq = field.indexOf('=');
    const rawKey = eq === -1 ? field : field.substring(0, eq);
    if (percentDecodeQuery(rawKey) !== name) {
      continue;
    }
    const rawValue = eq === -1 ? '' : field.substring(eq + 1);
    return percentDecodeQuery(rawValue);
  }
  return null;
}

export function extractPairingCodeFromUrl(input: string): string | null {
  if (input.length > PAIRING_INPUT_MAX_CHARACTERS) {
    return null;
  }
  const trimmed = input.trim();
  const match = /^orca:\/\/([^/?#]*)([^?#]*)?/i.exec(trimmed);
  if (match === null) {
    return null;
  }
  const host = (match[1] ?? '').toLowerCase();
  const pathname = match[2] ?? '';
  if ((host !== 'pair' && host !== 'pair-scan') || (pathname !== '' && pathname !== '/')) {
    return null;
  }
  const rest = trimmed.substring(match[0].length);
  const queryIndex = rest.indexOf('?');
  if (queryIndex !== -1) {
    const hashAt = rest.indexOf('#', queryIndex + 1);
    const query = hashAt === -1 ? rest.substring(queryIndex + 1)
      : rest.substring(queryIndex + 1, hashAt);
    const code = queryParam(query, 'code');
    if (code !== null && code.length > 0) {
      return code;
    }
  }
  const hashIndex = rest.indexOf('#');
  if (hashIndex !== -1) {
    const hash = rest.substring(hashIndex + 1);
    return hash.length > 0 ? hash : null;
  }
  return null;
}

function decodePairingBase64(base64url: string): PairingOffer | null {
  const base64 = normalizePairingBase64(base64url);
  const bytes = base64DecodeStrict(base64);
  if (bytes === null) {
    return null;
  }
  const root = J.parse(utf8Decode(bytes));
  if (root === null) {
    return null;
  }
  return parsePairingOfferNode(root, Date.now());
}

export function parsePairingCode(input: string): PairingOffer | null {
  if (input.length > PAIRING_INPUT_MAX_CHARACTERS) {
    return null;
  }
  const trimmed = input.trim();
  if (trimmed.length === 0) {
    return null;
  }
  try {
    if (/^orca:\/\//i.test(trimmed)) {
      const code = extractPairingCodeFromUrl(trimmed);
      if (code === null) {
        return null;
      }
      return decodePairingBase64(code);
    }
    return decodePairingBase64(trimmed);
  } catch (e) {
    return null;
  }
}

function isOpenWrapper(ch: string): boolean {
  return ch === '\'' || ch === '"' || ch === '`' || ch === '<';
}

function isCloseWrapper(ch: string): boolean {
  return ch === '\'' || ch === '"' || ch === '`' || ch === '>';
}

function stripOuterWrappers(value: string): string {
  let start = 0;
  while (start < value.length && isOpenWrapper(value.charAt(start))) {
    start++;
  }
  let end = value.length;
  while (end > start && isCloseWrapper(value.charAt(end - 1))) {
    end--;
  }
  return value.substring(start, end);
}

function hasSurroundingQuotesOrExtraText(trimmed: string): boolean {
  const lower = trimmed.toLowerCase();
  const pairIndex = lower.indexOf('orca://pair');
  if (pairIndex > 0) {
    return true;
  }
  if (pairIndex === 0 && isCloseWrapper(trimmed.charAt(trimmed.length - 1))) {
    return true;
  }
  const unwrapped = stripOuterWrappers(trimmed).trim();
  if (unwrapped !== trimmed &&
    (unwrapped.toLowerCase().startsWith('orca://') || /^eyJ[A-Za-z0-9+/_-]{8,}/.test(unwrapped))) {
    return true;
  }
  return false;
}

function trimStartText(value: string): string {
  return value.replace(/^\s+/, '');
}

function classifyInvalidPairingPayload(raw: J): string {
  if (!raw.isObj()) {
    return 'invalid-input';
  }
  const scope = raw.get('scope');
  if (scope !== null && scope.kind === J.STR && scope.s === 'mobile') {
    return 'mobile-only';
  }
  const v = raw.get('v');
  if (v !== null && v.kind === J.NUM && v.n !== PAIRING_OFFER_VERSION) {
    return 'unsupported-version';
  }
  const relay = raw.get('relay');
  if (relay !== null && relay.isObj()) {
    const expires = relay.get('inviteExpiresAt');
    if (expires !== null && expires.kind === J.NUM && expires.n <= Date.now()) {
      return 'expired-link';
    }
  }
  return 'incompatible-payload';
}

function failureResult(reason: string): PairingParseResult {
  const result = new PairingParseResult();
  result.ok = false;
  result.offer = null;
  result.reason = reason;
  return result;
}

export function parsePairingCodeDetailed(input: string): PairingParseResult {
  if (input.length > PAIRING_INPUT_MAX_CHARACTERS) {
    return failureResult('invalid-input');
  }
  const trimmed = input.trim();
  if (trimmed.length === 0) {
    return failureResult('empty');
  }
  if (hasSurroundingQuotesOrExtraText(trimmed)) {
    return failureResult('extra-text-or-quotes');
  }
  const isOrcaUrl = trimmed.toLowerCase().startsWith('orca://');
  let code = '';
  if (isOrcaUrl) {
    const extracted = extractPairingCodeFromUrl(trimmed);
    if (extracted === null) {
      return failureResult('invalid-input');
    }
    code = extracted;
  } else {
    if (/^[a-z][a-z0-9+.-]*:\/\//i.test(trimmed)) {
      return failureResult('invalid-input');
    }
    code = trimmed;
  }
  if (/\s/.test(code)) {
    return failureResult(
      isOrcaUrl || /^eyJ[A-Za-z0-9+/_-]{8,}/.test(code) ? 'whitespace-in-code' : 'invalid-input'
    );
  }
  let base64 = '';
  try {
    base64 = normalizePairingBase64(code);
  } catch (e) {
    return failureResult(
      isOrcaUrl || /^eyJ[A-Za-z0-9+/_-]+={0,2}$/.test(code) ? 'incomplete-code' : 'invalid-input'
    );
  }
  let json = '';
  let raw: J | null = null;
  const bytes = base64DecodeStrict(base64);
  if (bytes !== null) {
    json = utf8Decode(bytes);
    raw = J.parse(json);
  }
  if (raw === null) {
    return failureResult(
      isOrcaUrl || trimStartText(json).startsWith('{') ? 'incomplete-code' : 'invalid-input'
    );
  }
  const offer = parsePairingOfferNode(raw, Date.now());
  if (offer === null) {
    return failureResult(classifyInvalidPairingPayload(raw));
  }
  const result = new PairingParseResult();
  result.ok = true;
  result.offer = offer;
  result.reason = '';
  return result;
}

export function formatHostKeyFingerprint(publicKeyB64: string): string | null {
  const bytes = decodeCanonicalBase64(publicKeyB64, 32);
  if (bytes === null) {
    return null;
  }
  const hex = hexEncode(sha256(bytes)).toUpperCase();
  return hex.substring(0, 4) + ' ' + hex.substring(4, 8) + ' ' + hex.substring(8, 12) + ' ' +
    hex.substring(12, 16);
}
