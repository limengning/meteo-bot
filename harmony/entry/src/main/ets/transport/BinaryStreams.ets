import { subBytes, utf8Decode } from '../core/Bytes';
import { J } from '../core/Json';

const SCREENCAST_KIND: number = 0x62;
const TERMINAL_KIND: number = 0x74;
const HEADER_BYTES: number = 16;
const METADATA_KEYS: string[] = [
  'offsetTop', 'pageScaleFactor', 'deviceWidth', 'deviceHeight', 'imageWidth', 'imageHeight',
  'scrollOffsetX', 'scrollOffsetY', 'timestamp', 'zoomFactor'
];
const UNREADABLE_RESET_INTERVAL_MS: number = 30_000;

export class ScreencastFrame {
  seq: number = 0;
  format: string = 'jpeg';
  metadata: J = J.vObj();
  image: Uint8Array = new Uint8Array(0);
}

export function decodeScreencastFrame(bytes: Uint8Array): ScreencastFrame | null {
  if (bytes.length < HEADER_BYTES) {
    return null;
  }
  const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
  if (view.getUint8(0) !== SCREENCAST_KIND || view.getUint8(1) !== 1 || view.getUint8(2) !== 1) {
    return null;
  }
  const formatByte = view.getUint8(3);
  if (formatByte !== 1 && formatByte !== 2) {
    return null;
  }
  const seq = view.getUint32(4, true);
  const metadataLength = view.getUint32(8, true);
  if (view.getUint32(12, true) !== 0) {
    return null;
  }
  const imageStart = HEADER_BYTES + metadataLength;
  if (imageStart > bytes.length) {
    return null;
  }
  const parsed = J.parse(utf8Decode(subBytes(bytes, HEADER_BYTES, imageStart)));
  if (parsed === null || !parsed.isObj()) {
    return null;
  }
  const src = parsed.asObject();
  if (src === null) {
    return null;
  }
  const metaMap = new Map<string, J>();
  for (const key of METADATA_KEYS) {
    const v = src.get(key);
    if (v !== undefined && v.isNum() && isFinite(v.n)) {
      metaMap.set(key, J.vNum(v.n));
    }
  }
  const frame = new ScreencastFrame();
  frame.seq = seq;
  frame.format = formatByte === 1 ? 'jpeg' : 'png';
  frame.metadata = J.vObj(metaMap);
  frame.image = subBytes(bytes, imageStart, bytes.length);
  return frame;
}

class TerminalSnapshotState {
  streamId: number = 0;
  meta: J = J.vObj();
  chunks: string[] = [];
}

export class TerminalStreamRouter {
  private readonly listeners = new Map<number, (result: J) => void>();
  private readonly idsByRequest = new Map<string, number[]>();
  private readonly snapshots = new Map<number, TerminalSnapshotState>();
  private readonly handledStreamIds = new Set<number>();
  private readonly deferred = new Map<number, () => void>();
  private lastResetAt: number | null = null;
  private resetTimer: number = -1;

  register(requestId: string, streamId: number, listener: (result: J) => void): void {
    let ids = this.idsByRequest.get(requestId);
    if (ids === undefined) {
      ids = [];
      this.idsByRequest.set(requestId, ids);
    }
    if (!ids.includes(streamId)) {
      ids.push(streamId);
    }
    this.listeners.set(streamId, listener);
  }

  reset(requestId: string): void {
    const ids = this.idsByRequest.get(requestId);
    if (ids === undefined) {
      return;
    }
    for (const streamId of ids) {
      this.listeners.delete(streamId);
      this.snapshots.delete(streamId);
      this.forgetUnreadable(streamId);
    }
    this.idsByRequest.delete(requestId);
  }

  handle(bytes: Uint8Array): void {
    if (bytes.length < HEADER_BYTES) {
      return;
    }
    const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
    if (view.getUint8(0) !== TERMINAL_KIND || view.getUint8(1) !== 1) {
      return;
    }
    const opcode = view.getUint8(2);
    const streamId = view.getUint32(4, true);
    if (opcode < 1 || opcode > 20) {
      this.reportUnreadable(streamId, opcode);
      return;
    }
    const listener = this.listeners.get(streamId);
    if (listener === undefined) {
      return;
    }
    const payload = subBytes(bytes, HEADER_BYTES, bytes.length);
    if (opcode === 1) {
      listener(this.dataEvent(streamId, utf8Decode(payload)));
    } else if (opcode === 15) {
      const span = J.parse(utf8Decode(payload));
      const data = span === null ? null : span.str('data');
      if (data === null) {
        this.reportUnreadable(streamId, opcode);
        return;
      }
      listener(this.dataEvent(streamId, data));
    } else if (opcode === 2) {
      const meta = J.parse(utf8Decode(payload));
      if (meta === null || !meta.isObj()) {
        return;
      }
      const snap = new TerminalSnapshotState();
      snap.streamId = streamId;
      snap.meta = meta;
      this.snapshots.set(streamId, snap);
    } else if (opcode === 3) {
      const snap = this.snapshots.get(streamId);
      if (snap !== undefined) {
        snap.chunks.push(utf8Decode(payload));
      }
    } else if (opcode === 4) {
      const snap = this.snapshots.get(streamId);
      if (snap === undefined) {
        return;
      }
      this.snapshots.delete(streamId);
      const kind = snap.meta.str('kind') === 'resized' ? 'resized' : 'scrollback';
      const map = this.copyMeta(snap.meta);
      map.set('type', J.vStr(kind));
      map.set('streamId', J.vNum(streamId));
      map.set('serialized', J.vStr(snap.chunks.join('')));
      listener(J.vObj(map));
    } else if (opcode === 5) {
      const meta = J.parse(utf8Decode(payload));
      if (meta === null || !meta.isObj()) {
        return;
      }
      listener(this.metaEvent(meta, 'resized', streamId));
    } else if (opcode === 12) {
      const meta = J.parse(utf8Decode(payload));
      if (meta === null || !meta.isObj()) {
        return;
      }
      listener(this.metaEvent(meta, 'metadata', streamId));
    } else if (opcode === 6) {
      const map = new Map<string, J>();
      map.set('type', J.vStr('error'));
      map.set('streamId', J.vNum(streamId));
      map.set('message', J.vStr(utf8Decode(payload)));
      listener(J.vObj(map));
    } else {
      this.reportUnreadable(streamId, opcode);
    }
  }

  private dataEvent(streamId: number, chunk: string): J {
    const map = new Map<string, J>();
    map.set('type', J.vStr('data'));
    map.set('streamId', J.vNum(streamId));
    map.set('chunk', J.vStr(chunk));
    return J.vObj(map);
  }

  private copyMeta(meta: J): Map<string, J> {
    const out = new Map<string, J>();
    const src = meta.asObject();
    if (src !== null) {
      src.forEach((v: J, k: string) => {
        out.set(k, v);
      });
    }
    return out;
  }

  private metaEvent(meta: J, type: string, streamId: number): J {
    const map = this.copyMeta(meta);
    map.set('type', J.vStr(type));
    map.set('streamId', J.vNum(streamId));
    return J.vObj(map);
  }

  private reportUnreadable(streamId: number, opcode: number): void {
    if (!this.listeners.has(streamId)) {
      return;
    }
    if (this.handledStreamIds.has(streamId) || this.deferred.has(streamId)) {
      return;
    }
    const now = Date.now();
    const waitMs = this.lastResetAt === null ? 0 : this.lastResetAt + UNREADABLE_RESET_INTERVAL_MS - now;
    if (waitMs <= 0) {
      this.lastResetAt = now;
      this.handledStreamIds.add(streamId);
      this.resetStream(streamId, opcode);
      return;
    }
    this.deferred.set(streamId, () => {
      this.handledStreamIds.add(streamId);
      this.resetStream(streamId, opcode);
    });
    if (this.resetTimer < 0) {
      this.resetTimer = setTimeout(() => {
        this.flushDeferred();
      }, waitMs);
    }
  }

  private flushDeferred(): void {
    this.resetTimer = -1;
    this.lastResetAt = Date.now();
    const resets: Array<() => void> = [];
    this.deferred.forEach((fn: () => void) => {
      resets.push(fn);
    });
    this.deferred.clear();
    for (const fn of resets) {
      fn();
    }
  }

  private resetStream(streamId: number, opcode: number): void {
    const listener = this.listeners.get(streamId);
    if (listener === undefined) {
      return;
    }
    this.snapshots.delete(streamId);
    const map = new Map<string, J>();
    map.set('type', J.vStr('error'));
    map.set('streamId', J.vNum(streamId));
    map.set('message', J.vStr(`Unsupported terminal stream frame (opcode ${opcode}).`));
    listener(J.vObj(map));
  }

  private forgetUnreadable(streamId: number): void {
    this.handledStreamIds.delete(streamId);
    this.deferred.delete(streamId);
    if (this.deferred.size === 0 && this.resetTimer >= 0) {
      clearTimeout(this.resetTimer);
      this.resetTimer = -1;
    }
  }
}
