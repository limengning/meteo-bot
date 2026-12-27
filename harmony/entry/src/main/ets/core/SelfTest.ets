import { base64Encode, hexEncode, utf8Decode, utf8Encode } from './Bytes';
import { boxBeforenm, boxKeypairFromSecret, secretboxOpen, secretboxSeal } from './Nacl';

function fill(n: number, v: number): Uint8Array {
  const a = new Uint8Array(n);
  for (let i = 0; i < n; i++) {
    a[i] = v;
  }
  return a;
}

export function runSelfTest(): void {
  const sk = fill(32, 7);
  const pk = boxKeypairFromSecret(sk);
  const sk2 = new Uint8Array(32);
  for (let i = 0; i < 32; i++) {
    sk2[i] = i + 1;
  }
  const pk2 = boxKeypairFromSecret(sk2);
  const k = boxBeforenm(pk2, sk);
  console.info('OrcaSelfTest pk ' + hexEncode(pk));
  console.info('OrcaSelfTest pk2 ' + hexEncode(pk2));
  console.info('OrcaSelfTest beforenm ' + (k === null ? 'null' : hexEncode(k)));
  if (k === null) {
    return;
  }
  const nonce = fill(24, 3);
  const msg = utf8Encode('hello orca');
  const c = secretboxSeal(msg, nonce, k);
  console.info('OrcaSelfTest box ' + hexEncode(c));
  const opened = secretboxOpen(c, nonce, k);
  console.info('OrcaSelfTest open ' + (opened === null ? 'null' : utf8Decode(opened)));
  const long = new Uint8Array(300);
  for (let i = 0; i < 300; i++) {
    long[i] = (i * 7) & 0xff;
  }
  const cl = secretboxSeal(long, nonce, k);
  console.info('OrcaSelfTest longbox ' + hexEncode(cl));
  const b64 = base64Encode(c);
  console.info('OrcaSelfTest b64 ' + b64);
}
