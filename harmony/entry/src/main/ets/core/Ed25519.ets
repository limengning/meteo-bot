import {
  base64DecodeStrict,
  base64Encode,
  concatBytes,
  randomBytes,
  subBytes,
  utf8Encode
} from './Bytes';
import { sha512 } from './Sha512';

const ZERO_B: bigint = BigInt(0);
const ONE_B: bigint = BigInt(1);
const TWO_B: bigint = BigInt(2);
const EIGHT_B: bigint = BigInt(8);
const SHIFTY_B: bigint = BigInt(8);
const BYTE_MASK: bigint = BigInt(255);

const P_HEX: string = '7fffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffed';
const L_HEX: string = '1000000000000000000000000000000014def9dea2f79cd65812631a5cf5d3ed';
const BASE_X_DEC: string = '15112221349535400772501151409588531511454012693041857206046113283949847762202';
const BASE_Y_DEC: string = '46316835694926478169428394003475163141307993866256225615783033603165251855960';

let primeCache: bigint | null = null;
let orderCache: bigint | null = null;
let dCache: bigint | null = null;
let d2Cache: bigint | null = null;
let baseCache: ExtPoint | null = null;

class ExtPoint {
  X: bigint;
  Y: bigint;
  Z: bigint;
  T: bigint;

  constructor(X: bigint, Y: bigint, Z: bigint, T: bigint) {
    this.X = X;
    this.Y = Y;
    this.Z = Z;
    this.T = T;
  }
}

function prime(): bigint {
  if (primeCache === null) {
    primeCache = BigInt('0x' + P_HEX);
  }
  return primeCache;
}

function groupOrder(): bigint {
  if (orderCache === null) {
    orderCache = BigInt('0x' + L_HEX);
  }
  return orderCache;
}

function mod(a: bigint, m: bigint): bigint {
  const r = a % m;
  return r >= ZERO_B ? r : r + m;
}

function modPow(base: bigint, exp: bigint, m: bigint): bigint {
  let result = ONE_B;
  let b = mod(base, m);
  let e = exp;
  while (e > ZERO_B) {
    if ((e & ONE_B) === ONE_B) {
      result = mod(result * b, m);
    }
    b = mod(b * b, m);
    e = e >> ONE_B;
  }
  return result;
}

function edwardsD(): bigint {
  if (dCache === null) {
    const p = prime();
    const inv = modPow(BigInt(121666), p - TWO_B, p);
    dCache = mod(-BigInt(121665) * inv, p);
  }
  return dCache;
}

function edwardsD2(): bigint {
  if (d2Cache === null) {
    d2Cache = mod(TWO_B * edwardsD(), prime());
  }
  return d2Cache;
}

function basePoint(): ExtPoint {
  if (baseCache === null) {
    const p = prime();
    const bx = mod(BigInt(BASE_X_DEC), p);
    const by = mod(BigInt(BASE_Y_DEC), p);
    baseCache = new ExtPoint(bx, by, ONE_B, mod(bx * by, p));
  }
  return baseCache;
}

function pointAdd(first: ExtPoint, second: ExtPoint): ExtPoint {
  const p = prime();
  const a = mod(mod(first.Y - first.X, p) * mod(second.Y - second.X, p), p);
  const b = mod(mod(first.Y + first.X, p) * mod(second.Y + second.X, p), p);
  const c = mod(edwardsD2() * mod(first.T * second.T, p), p);
  const dd = mod(TWO_B * mod(first.Z * second.Z, p), p);
  const e = mod(b - a, p);
  const f = mod(dd - c, p);
  const g = mod(dd + c, p);
  const h = mod(b + a, p);
  return new ExtPoint(mod(e * f, p), mod(g * h, p), mod(f * g, p), mod(e * h, p));
}

function scalarMultBase(scalar: bigint): ExtPoint {
  let result = new ExtPoint(ZERO_B, ONE_B, ONE_B, ZERO_B);
  const base = basePoint();
  for (let i = 255; i >= 0; i--) {
    result = pointAdd(result, result);
    if (((scalar >> BigInt(i)) & ONE_B) === ONE_B) {
      result = pointAdd(result, base);
    }
  }
  return result;
}

function encodePoint(point: ExtPoint): Uint8Array {
  const p = prime();
  const zinv = modPow(point.Z, p - TWO_B, p);
  const x = mod(point.X * zinv, p);
  const y = mod(point.Y * zinv, p);
  const out = new Uint8Array(32);
  let v = y;
  for (let i = 0; i < 32; i++) {
    out[i] = Number(v & BYTE_MASK);
    v = v >> SHIFTY_B;
  }
  if ((x & ONE_B) === ONE_B) {
    out[31] |= 0x80;
  }
  return out;
}

function littleEndianToBig(bytes: Uint8Array, start: number, end: number): bigint {
  let v = ZERO_B;
  for (let i = end - 1; i >= start; i--) {
    v = (v << SHIFTY_B) + BigInt(bytes[i]);
  }
  return v;
}

function clampedScalar(digest: Uint8Array): bigint {
  const scalarBytes = subBytes(digest, 0, 32);
  scalarBytes[0] = scalarBytes[0] & 248;
  scalarBytes[31] = (scalarBytes[31] & 63) | 64;
  return littleEndianToBig(scalarBytes, 0, 32);
}

export class MobileDeviceKeyPair {
  publicKeyB64: string = '';
  secretKeyB64: string = '';
}

export function generateMobileDeviceKeyPair(): MobileDeviceKeyPair {
  const seed = randomBytes(32);
  const digest = sha512(seed);
  const scalar = clampedScalar(digest);
  const publicKey = encodePoint(scalarMultBase(scalar));
  const secretKey = concatBytes([seed, publicKey]);
  const pair = new MobileDeviceKeyPair();
  pair.publicKeyB64 = base64Encode(publicKey);
  pair.secretKeyB64 = base64Encode(secretKey);
  return pair;
}

export function signEd25519Detached(message: Uint8Array, secretKey: Uint8Array): Uint8Array {
  if (secretKey.length !== 64) {
    throw new Error('Invalid Ed25519 secret key');
  }
  const seed = subBytes(secretKey, 0, 32);
  const publicKey = subBytes(secretKey, 32, 64);
  const digest = sha512(seed);
  const scalar = clampedScalar(digest);
  const prefix = subBytes(digest, 32, 64);
  const order = groupOrder();
  const r = mod(littleEndianToBig(sha512(concatBytes([prefix, message])), 0, 64), order);
  const rEncoded = encodePoint(scalarMultBase(r));
  const k = mod(littleEndianToBig(sha512(concatBytes([rEncoded, publicKey, message])), 0, 64), order);
  const s = mod(r + k * scalar, order);
  const signature = new Uint8Array(64);
  signature.set(rEncoded, 0);
  let v = s;
  for (let i = 0; i < 32; i++) {
    signature[32 + i] = Number(v & BYTE_MASK);
    v = v >> SHIFTY_B;
  }
  return signature;
}

export function signMobileDeviceProof(secretKeyB64: string, purpose: string, transcriptHashB64: string): string {
  const secret = base64DecodeStrict(secretKeyB64);
  const transcript = base64DecodeStrict(transcriptHashB64);
  if (secret === null || secret.length !== 64) {
    throw new Error('Invalid mobile Ed25519 secret key');
  }
  if (transcript === null || transcript.length !== 32) {
    throw new Error('Invalid E2EE v2 transcript hash');
  }
  const prefix = utf8Encode('orca-device-proof/v1\u0000' + purpose + '\u0000');
  const message = concatBytes([prefix, transcript]);
  return base64Encode(signEd25519Detached(message, secret));
}
