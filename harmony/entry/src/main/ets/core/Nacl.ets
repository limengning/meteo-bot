import { timingSafeEqual } from './Bytes';

const SIGMA: Uint8Array = new Uint8Array([101, 120, 112, 97, 110, 100, 32, 51, 50, 45, 98, 121, 116, 101, 32, 107]);

function load32(b: Uint8Array, i: number): number {
  return (b[i] & 0xff) | ((b[i + 1] & 0xff) << 8) | ((b[i + 2] & 0xff) << 16) | ((b[i + 3] & 0xff) << 24);
}

function store32(b: Uint8Array, i: number, v: number): void {
  b[i] = v & 0xff;
  b[i + 1] = (v >>> 8) & 0xff;
  b[i + 2] = (v >>> 16) & 0xff;
  b[i + 3] = (v >>> 24) & 0xff;
}

function rotl(u: number, n: number): number {
  return (u << n) | (u >>> (32 - n));
}

function qr(x: Int32Array, a: number, b: number, c: number, d: number): void {
  let u = (x[a] + x[d]) | 0;
  x[b] = x[b] ^ rotl(u, 7);
  u = (x[b] + x[a]) | 0;
  x[c] = x[c] ^ rotl(u, 9);
  u = (x[c] + x[b]) | 0;
  x[d] = x[d] ^ rotl(u, 13);
  u = (x[d] + x[c]) | 0;
  x[a] = x[a] ^ rotl(u, 18);
}

function salsaRounds(x: Int32Array): void {
  for (let i = 0; i < 20; i += 2) {
    qr(x, 0, 4, 8, 12);
    qr(x, 5, 9, 13, 1);
    qr(x, 10, 14, 2, 6);
    qr(x, 15, 3, 7, 11);
    qr(x, 0, 1, 2, 3);
    qr(x, 5, 6, 7, 4);
    qr(x, 10, 11, 8, 9);
    qr(x, 15, 12, 13, 14);
  }
}

function buildState(p: Uint8Array, k: Uint8Array, c: Uint8Array): Int32Array {
  const j = new Int32Array(16);
  j[0] = load32(c, 0);
  j[1] = load32(k, 0);
  j[2] = load32(k, 4);
  j[3] = load32(k, 8);
  j[4] = load32(k, 12);
  j[5] = load32(c, 4);
  j[6] = load32(p, 0);
  j[7] = load32(p, 4);
  j[8] = load32(p, 8);
  j[9] = load32(p, 12);
  j[10] = load32(c, 8);
  j[11] = load32(k, 16);
  j[12] = load32(k, 20);
  j[13] = load32(k, 24);
  j[14] = load32(k, 28);
  j[15] = load32(c, 12);
  return j;
}

function coreSalsa20(out: Uint8Array, p: Uint8Array, k: Uint8Array, c: Uint8Array): void {
  const j = buildState(p, k, c);
  const x = new Int32Array(16);
  for (let i = 0; i < 16; i++) {
    x[i] = j[i];
  }
  salsaRounds(x);
  for (let i = 0; i < 16; i++) {
    store32(out, i * 4, (x[i] + j[i]) | 0);
  }
}

function coreHsalsa20(out: Uint8Array, p: Uint8Array, k: Uint8Array, c: Uint8Array): void {
  const j = buildState(p, k, c);
  const x = new Int32Array(16);
  for (let i = 0; i < 16; i++) {
    x[i] = j[i];
  }
  salsaRounds(x);
  const idx: number[] = [0, 5, 10, 15, 6, 7, 8, 9];
  for (let i = 0; i < 8; i++) {
    store32(out, i * 4, x[idx[i]]);
  }
}

function salsa20Xor(src: Uint8Array | null, len: number, skip: number, n8: Uint8Array, key: Uint8Array): Uint8Array {
  const out = new Uint8Array(len);
  if (len === 0) {
    return out;
  }
  const z = new Uint8Array(16);
  for (let i = 0; i < 8; i++) {
    z[i] = n8[i];
  }
  let counter = Math.floor(skip / 64);
  let skipBytes = skip % 64;
  z[8] = counter & 0xff;
  z[9] = (counter >>> 8) & 0xff;
  z[10] = (counter >>> 16) & 0xff;
  z[11] = (counter >>> 24) & 0xff;
  const block = new Uint8Array(64);
  let at = 0;
  while (at < len) {
    coreSalsa20(block, z, key, SIGMA);
    let b = skipBytes;
    skipBytes = 0;
    while (b < 64 && at < len) {
      const sb = src === null ? 0 : src[at];
      out[at] = sb ^ block[b];
      at++;
      b++;
    }
    let u = 1;
    for (let i = 8; i < 16; i++) {
      u = (u + z[i]) | 0;
      z[i] = u & 0xff;
      u >>>= 8;
    }
  }
  return out;
}

class Poly1305 {
  buffer: Uint8Array = new Uint8Array(16);
  r: Uint16Array = new Uint16Array(10);
  h: Uint16Array = new Uint16Array(10);
  pad: Uint16Array = new Uint16Array(8);
  leftover: number = 0;
  fin: number = 0;

  constructor(key: Uint8Array) {
    const t0 = key[0] & 0xff | (key[1] & 0xff) << 8;
    this.r[0] = t0 & 0x1fff;
    const t1 = key[2] & 0xff | (key[3] & 0xff) << 8;
    this.r[1] = ((t0 >>> 13) | (t1 << 3)) & 0x1fff;
    const t2 = key[4] & 0xff | (key[5] & 0xff) << 8;
    this.r[2] = ((t1 >>> 10) | (t2 << 6)) & 0x1f03;
    const t3 = key[6] & 0xff | (key[7] & 0xff) << 8;
    this.r[3] = ((t2 >>> 7) | (t3 << 9)) & 0x1fff;
    const t4 = key[8] & 0xff | (key[9] & 0xff) << 8;
    this.r[4] = ((t3 >>> 4) | (t4 << 12)) & 0x00ff;
    this.r[5] = ((t4 >>> 1)) & 0x1ffe;
    const t5 = key[10] & 0xff | (key[11] & 0xff) << 8;
    this.r[6] = ((t4 >>> 14) | (t5 << 2)) & 0x1fff;
    const t6 = key[12] & 0xff | (key[13] & 0xff) << 8;
    this.r[7] = ((t5 >>> 11) | (t6 << 5)) & 0x1f81;
    const t7 = key[14] & 0xff | (key[15] & 0xff) << 8;
    this.r[8] = ((t6 >>> 8) | (t7 << 8)) & 0x1fff;
    this.r[9] = ((t7 >>> 5)) & 0x007f;
    this.pad[0] = key[16] & 0xff | (key[17] & 0xff) << 8;
    this.pad[1] = key[18] & 0xff | (key[19] & 0xff) << 8;
    this.pad[2] = key[20] & 0xff | (key[21] & 0xff) << 8;
    this.pad[3] = key[22] & 0xff | (key[23] & 0xff) << 8;
    this.pad[4] = key[24] & 0xff | (key[25] & 0xff) << 8;
    this.pad[5] = key[26] & 0xff | (key[27] & 0xff) << 8;
    this.pad[6] = key[28] & 0xff | (key[29] & 0xff) << 8;
    this.pad[7] = key[30] & 0xff | (key[31] & 0xff) << 8;
  }

  blocks(m: Uint8Array, mpos: number, bytes: number): void {
    const hibit = this.fin !== 0 ? 0 : (1 << 11);
    let h0 = this.h[0];
    let h1 = this.h[1];
    let h2 = this.h[2];
    let h3 = this.h[3];
    let h4 = this.h[4];
    let h5 = this.h[5];
    let h6 = this.h[6];
    let h7 = this.h[7];
    let h8 = this.h[8];
    let h9 = this.h[9];
    const r0 = this.r[0];
    const r1 = this.r[1];
    const r2 = this.r[2];
    const r3 = this.r[3];
    const r4 = this.r[4];
    const r5 = this.r[5];
    const r6 = this.r[6];
    const r7 = this.r[7];
    const r8 = this.r[8];
    const r9 = this.r[9];
    while (bytes >= 16) {
      const t0 = m[mpos] & 0xff | (m[mpos + 1] & 0xff) << 8;
      h0 += t0 & 0x1fff;
      const t1 = m[mpos + 2] & 0xff | (m[mpos + 3] & 0xff) << 8;
      h1 += ((t0 >>> 13) | (t1 << 3)) & 0x1fff;
      const t2 = m[mpos + 4] & 0xff | (m[mpos + 5] & 0xff) << 8;
      h2 += ((t1 >>> 10) | (t2 << 6)) & 0x1fff;
      const t3 = m[mpos + 6] & 0xff | (m[mpos + 7] & 0xff) << 8;
      h3 += ((t2 >>> 7) | (t3 << 9)) & 0x1fff;
      const t4 = m[mpos + 8] & 0xff | (m[mpos + 9] & 0xff) << 8;
      h4 += ((t3 >>> 4) | (t4 << 12)) & 0x1fff;
      h5 += ((t4 >>> 1)) & 0x1fff;
      const t5 = m[mpos + 10] & 0xff | (m[mpos + 11] & 0xff) << 8;
      h6 += ((t4 >>> 14) | (t5 << 2)) & 0x1fff;
      const t6 = m[mpos + 12] & 0xff | (m[mpos + 13] & 0xff) << 8;
      h7 += ((t5 >>> 11) | (t6 << 5)) & 0x1fff;
      const t7 = m[mpos + 14] & 0xff | (m[mpos + 15] & 0xff) << 8;
      h8 += ((t6 >>> 8) | (t7 << 8)) & 0x1fff;
      h9 += ((t7 >>> 5)) | hibit;

      let c = 0;
      let d0 = c;
      d0 += h0 * r0;
      d0 += h1 * (5 * r9);
      d0 += h2 * (5 * r8);
      d0 += h3 * (5 * r7);
      d0 += h4 * (5 * r6);
      c = (d0 >>> 13);
      d0 &= 0x1fff;
      d0 += h5 * (5 * r5);
      d0 += h6 * (5 * r4);
      d0 += h7 * (5 * r3);
      d0 += h8 * (5 * r2);
      d0 += h9 * (5 * r1);
      c += (d0 >>> 13);
      d0 &= 0x1fff;

      let d1 = c;
      d1 += h0 * r1;
      d1 += h1 * r0;
      d1 += h2 * (5 * r9);
      d1 += h3 * (5 * r8);
      d1 += h4 * (5 * r7);
      c = (d1 >>> 13);
      d1 &= 0x1fff;
      d1 += h5 * (5 * r6);
      d1 += h6 * (5 * r5);
      d1 += h7 * (5 * r4);
      d1 += h8 * (5 * r3);
      d1 += h9 * (5 * r2);
      c += (d1 >>> 13);
      d1 &= 0x1fff;

      let d2 = c;
      d2 += h0 * r2;
      d2 += h1 * r1;
      d2 += h2 * r0;
      d2 += h3 * (5 * r9);
      d2 += h4 * (5 * r8);
      c = (d2 >>> 13);
      d2 &= 0x1fff;
      d2 += h5 * (5 * r7);
      d2 += h6 * (5 * r6);
      d2 += h7 * (5 * r5);
      d2 += h8 * (5 * r4);
      d2 += h9 * (5 * r3);
      c += (d2 >>> 13);
      d2 &= 0x1fff;

      let d3 = c;
      d3 += h0 * r3;
      d3 += h1 * r2;
      d3 += h2 * r1;
      d3 += h3 * r0;
      d3 += h4 * (5 * r9);
      c = (d3 >>> 13);
      d3 &= 0x1fff;
      d3 += h5 * (5 * r8);
      d3 += h6 * (5 * r7);
      d3 += h7 * (5 * r6);
      d3 += h8 * (5 * r5);
      d3 += h9 * (5 * r4);
      c += (d3 >>> 13);
      d3 &= 0x1fff;

      let d4 = c;
      d4 += h0 * r4;
      d4 += h1 * r3;
      d4 += h2 * r2;
      d4 += h3 * r1;
      d4 += h4 * r0;
      c = (d4 >>> 13);
      d4 &= 0x1fff;
      d4 += h5 * (5 * r9);
      d4 += h6 * (5 * r8);
      d4 += h7 * (5 * r7);
      d4 += h8 * (5 * r6);
      d4 += h9 * (5 * r5);
      c += (d4 >>> 13);
      d4 &= 0x1fff;

      let d5 = c;
      d5 += h0 * r5;
      d5 += h1 * r4;
      d5 += h2 * r3;
      d5 += h3 * r2;
      d5 += h4 * r1;
      c = (d5 >>> 13);
      d5 &= 0x1fff;
      d5 += h5 * r0;
      d5 += h6 * (5 * r9);
      d5 += h7 * (5 * r8);
      d5 += h8 * (5 * r7);
      d5 += h9 * (5 * r6);
      c += (d5 >>> 13);
      d5 &= 0x1fff;

      let d6 = c;
      d6 += h0 * r6;
      d6 += h1 * r5;
      d6 += h2 * r4;
      d6 += h3 * r3;
      d6 += h4 * r2;
      c = (d6 >>> 13);
      d6 &= 0x1fff;
      d6 += h5 * r1;
      d6 += h6 * r0;
      d6 += h7 * (5 * r9);
      d6 += h8 * (5 * r8);
      d6 += h9 * (5 * r7);
      c += (d6 >>> 13);
      d6 &= 0x1fff;

      let d7 = c;
      d7 += h0 * r7;
      d7 += h1 * r6;
      d7 += h2 * r5;
      d7 += h3 * r4;
      d7 += h4 * r3;
      c = (d7 >>> 13);
      d7 &= 0x1fff;
      d7 += h5 * r2;
      d7 += h6 * r1;
      d7 += h7 * r0;
      d7 += h8 * (5 * r9);
      d7 += h9 * (5 * r8);
      c += (d7 >>> 13);
      d7 &= 0x1fff;

      let d8 = c;
      d8 += h0 * r8;
      d8 += h1 * r7;
      d8 += h2 * r6;
      d8 += h3 * r5;
      d8 += h4 * r4;
      c = (d8 >>> 13);
      d8 &= 0x1fff;
      d8 += h5 * r3;
      d8 += h6 * r2;
      d8 += h7 * r1;
      d8 += h8 * r0;
      d8 += h9 * (5 * r9);
      c += (d8 >>> 13);
      d8 &= 0x1fff;

      let d9 = c;
      d9 += h0 * r9;
      d9 += h1 * r8;
      d9 += h2 * r7;
      d9 += h3 * r6;
      d9 += h4 * r5;
      c = (d9 >>> 13);
      d9 &= 0x1fff;
      d9 += h5 * r4;
      d9 += h6 * r3;
      d9 += h7 * r2;
      d9 += h8 * r1;
      d9 += h9 * r0;
      c += (d9 >>> 13);
      d9 &= 0x1fff;

      c = (((c << 2) + c)) | 0;
      c = (c + d0) | 0;
      d0 = c & 0x1fff;
      c = (c >>> 13);
      d1 += c;

      h0 = d0;
      h1 = d1;
      h2 = d2;
      h3 = d3;
      h4 = d4;
      h5 = d5;
      h6 = d6;
      h7 = d7;
      h8 = d8;
      h9 = d9;

      mpos += 16;
      bytes -= 16;
    }
    this.h[0] = h0;
    this.h[1] = h1;
    this.h[2] = h2;
    this.h[3] = h3;
    this.h[4] = h4;
    this.h[5] = h5;
    this.h[6] = h6;
    this.h[7] = h7;
    this.h[8] = h8;
    this.h[9] = h9;
  }

  finish(mac: Uint8Array): void {
    const g = new Uint16Array(10);
    let c = 0;
    let i = 0;

    if (this.leftover !== 0) {
      i = this.leftover;
      this.buffer[i++] = 1;
      for (; i < 16; i++) {
        this.buffer[i] = 0;
      }
      this.fin = 1;
      this.blocks(this.buffer, 0, 16);
    }

    c = this.h[1] >>> 13;
    this.h[1] &= 0x1fff;
    for (i = 2; i < 10; i++) {
      this.h[i] += c;
      c = this.h[i] >>> 13;
      this.h[i] &= 0x1fff;
    }
    this.h[0] += (c * 5);
    c = this.h[0] >>> 13;
    this.h[0] &= 0x1fff;
    this.h[1] += c;
    c = this.h[1] >>> 13;
    this.h[1] &= 0x1fff;
    this.h[2] += c;

    g[0] = this.h[0] + 5;
    c = g[0] >>> 13;
    g[0] &= 0x1fff;
    for (i = 1; i < 10; i++) {
      g[i] = this.h[i] + c;
      c = g[i] >>> 13;
      g[i] &= 0x1fff;
    }
    g[9] -= (1 << 13);

    let mask = (c ^ 1) - 1;
    for (i = 0; i < 10; i++) {
      g[i] &= mask;
    }
    mask = ~mask;
    for (i = 0; i < 10; i++) {
      this.h[i] = (this.h[i] & mask) | g[i];
    }

    this.h[0] = ((this.h[0]) | (this.h[1] << 13)) & 0xffff;
    this.h[1] = ((this.h[1] >>> 3) | (this.h[2] << 10)) & 0xffff;
    this.h[2] = ((this.h[2] >>> 6) | (this.h[3] << 7)) & 0xffff;
    this.h[3] = ((this.h[3] >>> 9) | (this.h[4] << 4)) & 0xffff;
    this.h[4] = ((this.h[4] >>> 12) | (this.h[5] << 1) | (this.h[6] << 14)) & 0xffff;
    this.h[5] = ((this.h[6] >>> 2) | (this.h[7] << 11)) & 0xffff;
    this.h[6] = ((this.h[7] >>> 5) | (this.h[8] << 8)) & 0xffff;
    this.h[7] = ((this.h[8] >>> 8) | (this.h[9] << 5)) & 0xffff;

    let f = this.h[0] + this.pad[0];
    this.h[0] = f & 0xffff;
    for (i = 1; i < 8; i++) {
      f = (((this.h[i] + this.pad[i]) | 0) + (f >>> 16)) | 0;
      this.h[i] = f & 0xffff;
    }

    for (i = 0; i < 8; i++) {
      mac[i * 2] = (this.h[i] >>> 0) & 0xff;
      mac[i * 2 + 1] = (this.h[i] >>> 8) & 0xff;
    }
  }

  update(m: Uint8Array, mpos: number, bytes: number): void {
    let i = 0;
    let want = 0;
    if (this.leftover !== 0) {
      want = 16 - this.leftover;
      if (want > bytes) {
        want = bytes;
      }
      for (i = 0; i < want; i++) {
        this.buffer[this.leftover + i] = m[mpos + i];
      }
      bytes -= want;
      mpos += want;
      this.leftover += want;
      if (this.leftover < 16) {
        return;
      }
      this.blocks(this.buffer, 0, 16);
      this.leftover = 0;
    }
    if (bytes >= 16) {
      want = bytes - (bytes % 16);
      this.blocks(m, mpos, want);
      mpos += want;
      bytes -= want;
    }
    if (bytes !== 0) {
      for (i = 0; i < bytes; i++) {
        this.buffer[this.leftover + i] = m[mpos + i];
      }
      this.leftover += bytes;
    }
  }
}

function poly1305(key: Uint8Array, msg: Uint8Array): Uint8Array {
  const s = new Poly1305(key);
  s.update(msg, 0, msg.length);
  const mac = new Uint8Array(16);
  s.finish(mac);
  return mac;
}

export function hsalsa20(key: Uint8Array, nonce16: Uint8Array): Uint8Array {
  const out = new Uint8Array(32);
  coreHsalsa20(out, nonce16, key, SIGMA);
  return out;
}

export function secretboxSeal(m: Uint8Array, nonce24: Uint8Array, key32: Uint8Array): Uint8Array {
  const n16 = new Uint8Array(16);
  const n8 = new Uint8Array(8);
  for (let i = 0; i < 16; i++) {
    n16[i] = nonce24[i];
  }
  for (let i = 0; i < 8; i++) {
    n8[i] = nonce24[i + 16];
  }
  const subkey = new Uint8Array(32);
  coreHsalsa20(subkey, n16, key32, SIGMA);
  const polyKey = salsa20Xor(null, 32, 0, n8, subkey);
  const ct = salsa20Xor(m, m.length, 32, n8, subkey);
  const tag = poly1305(polyKey, ct);
  const out = new Uint8Array(16 + ct.length);
  out.set(tag, 0);
  out.set(ct, 16);
  return out;
}

export function secretboxOpen(box: Uint8Array, nonce24: Uint8Array, key32: Uint8Array): Uint8Array | null {
  if (box.length < 16) {
    return null;
  }
  const n16 = new Uint8Array(16);
  const n8 = new Uint8Array(8);
  for (let i = 0; i < 16; i++) {
    n16[i] = nonce24[i];
  }
  for (let i = 0; i < 8; i++) {
    n8[i] = nonce24[i + 16];
  }
  const subkey = new Uint8Array(32);
  coreHsalsa20(subkey, n16, key32, SIGMA);
  const polyKey = salsa20Xor(null, 32, 0, n8, subkey);
  const tag = new Uint8Array(16);
  for (let i = 0; i < 16; i++) {
    tag[i] = box[i];
  }
  const boxBody = new Uint8Array(box.length - 16);
  for (let i = 16; i < box.length; i++) {
    boxBody[i - 16] = box[i];
  }
  const expected = poly1305(polyKey, boxBody);
  if (!timingSafeEqual(tag, expected)) {
    return null;
  }
  return salsa20Xor(boxBody, boxBody.length, 32, n8, subkey);
}

function makeGf(vals: number[]): Float64Array {
  const r = new Float64Array(16);
  for (let i = 0; i < vals.length; i++) {
    r[i] = vals[i];
  }
  return r;
}

const GF_121665: Float64Array = makeGf([0xdb41, 1]);
const GF_9: Uint8Array = (() => {
  const a = new Uint8Array(32);
  a[0] = 9;
  return a;
})();

function car25519(o: Float64Array): void {
  let c = 1;
  for (let i = 0; i < 16; i++) {
    const v = o[i] + c + 65535;
    c = Math.floor(v / 65536);
    o[i] = v - c * 65536;
  }
  o[0] += c - 1 + 37 * (c - 1);
}

function sel25519(p: Float64Array, q: Float64Array, b: number): void {
  const c = ~(b - 1);
  for (let i = 0; i < 16; i++) {
    const t = c & (p[i] ^ q[i]);
    p[i] ^= t;
    q[i] ^= t;
  }
}

function pack25519(o: Uint8Array, n: Float64Array): void {
  const m = new Float64Array(16);
  const t = new Float64Array(16);
  for (let i = 0; i < 16; i++) {
    t[i] = n[i];
  }
  car25519(t);
  car25519(t);
  car25519(t);
  for (let j = 0; j < 2; j++) {
    m[0] = t[0] - 0xffed;
    for (let i = 1; i < 15; i++) {
      m[i] = t[i] - 0xffff - ((m[i - 1] >> 16) & 1);
      m[i - 1] &= 0xffff;
    }
    m[15] = t[15] - 0x7fff - ((m[14] >> 16) & 1);
    const b = (m[15] >> 16) & 1;
    m[14] &= 0xffff;
    sel25519(t, m, 1 - b);
  }
  for (let i = 0; i < 16; i++) {
    o[2 * i] = t[i] & 0xff;
    o[2 * i + 1] = t[i] >> 8;
  }
}

function unpack25519(o: Float64Array, n: Uint8Array): void {
  for (let i = 0; i < 16; i++) {
    o[i] = n[2 * i] + (n[2 * i + 1] << 8);
  }
  o[15] &= 0x7fff;
}

function fAdd(o: Float64Array, a: Float64Array, b: Float64Array): void {
  for (let i = 0; i < 16; i++) {
    o[i] = a[i] + b[i];
  }
}

function fSub(o: Float64Array, a: Float64Array, b: Float64Array): void {
  for (let i = 0; i < 16; i++) {
    o[i] = a[i] - b[i];
  }
}

function fMul(o: Float64Array, a: Float64Array, b: Float64Array): void {
  const t = new Float64Array(31);
  for (let i = 0; i < 16; i++) {
    const ai = a[i];
    for (let j = 0; j < 16; j++) {
      t[i + j] += ai * b[j];
    }
  }
  for (let i = 0; i < 15; i++) {
    t[i] += 38 * t[i + 16];
  }
  let c = 1;
  for (let i = 0; i < 16; i++) {
    const v = t[i] + c + 65535;
    c = Math.floor(v / 65536);
    t[i] = v - c * 65536;
  }
  t[0] += c - 1 + 37 * (c - 1);
  c = 1;
  for (let i = 0; i < 16; i++) {
    const v = t[i] + c + 65535;
    c = Math.floor(v / 65536);
    t[i] = v - c * 65536;
  }
  t[0] += c - 1 + 37 * (c - 1);
  for (let i = 0; i < 16; i++) {
    o[i] = t[i];
  }
}

function fSq(o: Float64Array, a: Float64Array): void {
  fMul(o, a, a);
}

function inv25519(o: Float64Array, i: Float64Array): void {
  const c = new Float64Array(16);
  for (let a = 0; a < 16; a++) {
    c[a] = i[a];
  }
  for (let a = 253; a >= 0; a--) {
    fSq(c, c);
    if (a !== 2 && a !== 4) {
      fMul(c, c, i);
    }
  }
  for (let a = 0; a < 16; a++) {
    o[a] = c[a];
  }
}

function scalarmult(q: Uint8Array, n: Uint8Array, p: Uint8Array): void {
  const z = new Uint8Array(32);
  const x = new Float64Array(16);
  for (let i = 0; i < 31; i++) {
    z[i] = n[i];
  }
  z[31] = (n[31] & 127) | 64;
  z[0] = z[0] & 248;
  unpack25519(x, p);
  const a = new Float64Array(16);
  const b = new Float64Array(16);
  const c = new Float64Array(16);
  const d = new Float64Array(16);
  const e = new Float64Array(16);
  const f = new Float64Array(16);
  for (let i = 0; i < 16; i++) {
    b[i] = x[i];
  }
  a[0] = 1;
  d[0] = 1;
  for (let i = 254; i >= 0; --i) {
    const r = (z[i >>> 3] >>> (i & 7)) & 1;
    sel25519(a, b, r);
    sel25519(c, d, r);
    fAdd(e, a, c);
    fSub(a, a, c);
    fAdd(c, b, d);
    fSub(b, b, d);
    fSq(d, e);
    fSq(f, a);
    fMul(a, c, a);
    fMul(c, b, e);
    fAdd(e, a, c);
    fSub(a, a, c);
    fSq(b, a);
    fSub(c, d, f);
    fMul(a, c, GF_121665);
    fAdd(a, a, d);
    fMul(c, c, a);
    fMul(a, d, f);
    fMul(d, b, x);
    fSq(b, e);
    sel25519(a, b, r);
    sel25519(c, d, r);
  }
  inv25519(c, c);
  fMul(a, a, c);
  pack25519(q, a);
}

export function boxKeypairFromSecret(secret: Uint8Array): Uint8Array {
  const pub = new Uint8Array(32);
  scalarmult(pub, secret, GF_9);
  return pub;
}

export function boxBeforenm(peerPub: Uint8Array, mySecret: Uint8Array): Uint8Array | null {
  const s = new Uint8Array(32);
  scalarmult(s, mySecret, peerPub);
  let acc = 0;
  for (let i = 0; i < 32; i++) {
    acc |= s[i];
  }
  if (acc === 0) {
    return null;
  }
  const zero16 = new Uint8Array(16);
  return hsalsa20(s, zero16);
}
