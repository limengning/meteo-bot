const MASK_64: bigint = (BigInt(1) << BigInt(64)) - BigInt(1);
const ZERO_B: bigint = BigInt(0);
const ONE_B: bigint = BigInt(1);
const SHIFT_32: bigint = BigInt(32);
const SHIFT_8: bigint = BigInt(8);
const SHIFT_7: bigint = BigInt(7);
const SHIFT_6: bigint = BigInt(6);

const K_HEX: string[] = [
  '428a2f98d728ae22', '7137449123ef65cd', 'b5c0fbcfec4d3b2f', 'e9b5dba58189dbbc',
  '3956c25bf348b538', '59f111f1b605d019', '923f82a4af194f9b', 'ab1c5ed5da6d8118',
  'd807aa98a3030242', '12835b0145706fbe', '243185be4ee4b28c', '550c7dc3d5ffb4e2',
  '72be5d74f27b896f', '80deb1fe3b1696b1', '9bdc06a725c71235', 'c19bf174cf692694',
  'e49b69c19ef14ad2', 'efbe4786384f25e3', '0fc19dc68b8cd5b5', '240ca1cc77ac9c65',
  '2de92c6f592b0275', '4a7484aa6ea6e483', '5cb0a9dcbd41fbd4', '76f988da831153b5',
  '983e5152ee66dfab', 'a831c66d2db43210', 'b00327c898fb213f', 'bf597fc7beef0ee4',
  'c6e00bf33da88fc2', 'd5a79147930aa725', '06ca6351e003826f', '142929670a0e6e70',
  '27b70a8546d22ffc', '2e1b21385c26c926', '4d2c6dfc5ac42aed', '53380d139d95b3df',
  '650a73548baf63de', '766a0abb3c77b2a8', '81c2c92e47edaee6', '92722c851482353b',
  'a2bfe8a14cf10364', 'a81a664bbc423001', 'c24b8b70d0f89791', 'c76c51a30654be30',
  'd192e819d6ef5218', 'd69906245565a910', 'f40e35855771202a', '106aa07032bbd1b8',
  '19a4c116b8d2d0c8', '1e376c085141ab53', '2748774cdf8eeb99', '34b0bcb5e19b48a8',
  '391c0cb3c5c95a63', '4ed8aa4ae3418acb', '5b9cca4f7763e373', '682e6ff3d6b2b8a3',
  '748f82ee5defb2fc', '78a5636f43172f60', '84c87814a1f0ab72', '8cc702081a6439ec',
  '90befffa23631e28', 'a4506cebde82bde9', 'bef9a3f7b2c67915', 'c67178f2e372532b',
  'ca273eceea26619c', 'd186b8c721c0c207', 'eada7dd6cde0eb1e', 'f57d4f7fee6ed178',
  '06f067aa72176fba', '0a637dc5a2c898a6', '113f9804bef90dae', '1b710b35131c471b',
  '28db77f523047d84', '32caab7b40c72493', '3c9ebe0a15c9bebc', '431d67c49c100d4c',
  '4cc5d4becb3e42b6', '597f299cfc657e2a', '5fcb6fab3ad6faec', '6c44198c4a475817'
];

const IV_HEX: string[] = [
  '6a09e667f3bcc908', 'bb67ae8584caa73b', '3c6ef372fe94f82b', 'a54ff53a5f1d36f1',
  '510e527fade682d1', '9b05688c2b3e6c1f', '1f83d9abfb41bd6b', '5be0cd19137e2179'
];

let kCache: bigint[] | null = null;
let ivCache: bigint[] | null = null;

function kValues(): bigint[] {
  if (kCache === null) {
    const out: bigint[] = [];
    for (const hex of K_HEX) {
      out.push(BigInt('0x' + hex));
    }
    kCache = out;
  }
  return kCache;
}

function ivValues(): bigint[] {
  if (ivCache === null) {
    const out: bigint[] = [];
    for (const hex of IV_HEX) {
      out.push(BigInt('0x' + hex));
    }
    ivCache = out;
  }
  return ivCache;
}

function rotr64(x: bigint, n: number): bigint {
  const shift = BigInt(n);
  return ((x >> shift) | ((x << (BigInt(64) - shift)) & MASK_64)) & MASK_64;
}

function readWord64(buf: Uint8Array, off: number): bigint {
  let hi = 0;
  let lo = 0;
  for (let i = 0; i < 4; i++) {
    hi = ((hi << 8) | buf[off + i]) >>> 0;
    lo = ((lo << 8) | buf[off + 4 + i]) >>> 0;
  }
  return (BigInt(hi) << SHIFT_32) | BigInt(lo);
}

export function sha512(data: Uint8Array): Uint8Array {
  const len = data.length;
  const paddedLen = (((len + 17 + 127) >> 7) << 7);
  const buf = new Uint8Array(paddedLen);
  buf.set(data);
  buf[len] = 0x80;
  const bits = BigInt(len) * BigInt(8);
  const hi = (bits >> BigInt(64)) & MASK_64;
  const lo = bits & MASK_64;
  for (let i = 0; i < 8; i++) {
    const hiByte = Number((hi >> BigInt((7 - i) * 8)) & BigInt(255));
    const loByte = Number((lo >> BigInt((7 - i) * 8)) & BigInt(255));
    buf[paddedLen - 16 + i] = hiByte;
    buf[paddedLen - 8 + i] = loByte;
  }
  const k = kValues();
  const iv = ivValues();
  const h: bigint[] = [];
  for (const item of iv) {
    h.push(item);
  }
  const w: bigint[] = [];
  for (let i = 0; i < 80; i++) {
    w.push(ZERO_B);
  }
  for (let off = 0; off < paddedLen; off += 128) {
    for (let i = 0; i < 16; i++) {
      w[i] = readWord64(buf, off + i * 8);
    }
    for (let i = 16; i < 80; i++) {
      const s0 = rotr64(w[i - 15], 1) ^ rotr64(w[i - 15], 8) ^ (w[i - 15] >> SHIFT_7);
      const s1 = rotr64(w[i - 2], 19) ^ rotr64(w[i - 2], 61) ^ (w[i - 2] >> SHIFT_6);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & MASK_64;
    }
    let a = h[0];
    let b = h[1];
    let c = h[2];
    let d = h[3];
    let e = h[4];
    let f = h[5];
    let g = h[6];
    let hh = h[7];
    for (let i = 0; i < 80; i++) {
      const s1 = rotr64(e, 14) ^ rotr64(e, 18) ^ rotr64(e, 41);
      const ch = (e & f) ^ ((~e & MASK_64) & g);
      const temp1 = (hh + s1 + ch + k[i] + w[i]) & MASK_64;
      const s0 = rotr64(a, 28) ^ rotr64(a, 34) ^ rotr64(a, 39);
      const maj = (a & b) ^ (a & c) ^ (b & c);
      const temp2 = (s0 + maj) & MASK_64;
      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & MASK_64;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & MASK_64;
    }
    h[0] = (h[0] + a) & MASK_64;
    h[1] = (h[1] + b) & MASK_64;
    h[2] = (h[2] + c) & MASK_64;
    h[3] = (h[3] + d) & MASK_64;
    h[4] = (h[4] + e) & MASK_64;
    h[5] = (h[5] + f) & MASK_64;
    h[6] = (h[6] + g) & MASK_64;
    h[7] = (h[7] + hh) & MASK_64;
  }
  const out = new Uint8Array(64);
  for (let i = 0; i < 8; i++) {
    const value = h[i];
    for (let j = 0; j < 8; j++) {
      out[i * 8 + j] = Number((value >> BigInt((7 - j) * 8)) & BigInt(255));
    }
  }
  return out;
}
