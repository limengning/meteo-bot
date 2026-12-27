import { J } from '../core/Json';
import { utf8ByteLength } from './BridgeTypes';
import { TerminalBacklogTimers } from './BridgeHostContract';

export const TERMINAL_STREAM_ACK_SILENCE_MS: number = 20_000;
export const TERMINAL_STREAM_MAX_PENDING_BYTES: number = 32 * 1024 * 1024;
export const TERMINAL_EMPTY_OUTPUT_FIXED_BYTES: number =
  '{"type":"data","streamId":0,"chunk":""}'.length - 1;

export function holdsTerminalOutput(method: string): boolean {
  return method === 'terminal.subscribe';
}

export function terminalEmptyOutputBytes(streamId: number): number {
  const idLen = String(isFinite(streamId) ? streamId : null).length;
  return TERMINAL_EMPTY_OUTPUT_FIXED_BYTES + idLen;
}

class HeldOutputUnit {
  hasStream: boolean = false;
  streamId: number = 0;
  chunk: string = '';
  payload: J | null = null;
  bytes: number = 0;
}

function readTerminalOutput(payload: J | null): HeldOutputUnit | null {
  if (payload === null || !payload.isObj()) {
    return null;
  }
  const typeNode = payload.get('type');
  const streamNode = payload.get('streamId');
  const chunkNode = payload.get('chunk');
  if (typeNode === null || typeNode.kind !== J.STR || typeNode.s !== 'data') {
    return null;
  }
  if (streamNode === null || streamNode.kind !== J.NUM) {
    return null;
  }
  if (chunkNode === null || chunkNode.kind !== J.STR) {
    return null;
  }
  const unit = new HeldOutputUnit();
  unit.hasStream = true;
  unit.streamId = streamNode.n;
  unit.chunk = chunkNode.s;
  unit.bytes = terminalEmptyOutputBytes(streamNode.n) + utf8ByteLength(J.quote(chunkNode.s)) - 2;
  return unit;
}

export class BridgeTerminalOutputBacklog {
  private queue: (HeldOutputUnit | undefined)[] = [];
  private head: number = 0;
  private pending: number = 0;
  private peak: number = 0;
  private merged: number = 0;
  private frames: number = 0;
  private silence: number = -1;
  private readonly onAckSilence: () => void;
  private readonly timers: TerminalBacklogTimers;

  constructor(onAckSilence: () => void, timers: TerminalBacklogTimers | null) {
    this.onAckSilence = onAckSilence;
    this.timers = timers === null ? new TerminalBacklogTimers() : timers;
  }

  get pendingBytes(): number {
    return this.pending;
  }

  get peakPendingBytes(): number {
    return this.peak;
  }

  get coalescedFrames(): number {
    return this.merged;
  }

  get deliveredFrames(): number {
    return this.frames;
  }

  get held(): boolean {
    return this.head < this.queue.length;
  }

  hold(payload: J): boolean {
    const output = readTerminalOutput(payload);
    if (output === null) {
      let serialized: string = '';
      try {
        serialized = payload.text();
      } catch (e) {
        return false;
      }
      const unit = new HeldOutputUnit();
      unit.hasStream = false;
      unit.payload = payload;
      unit.bytes = utf8ByteLength(serialized);
      this.queue.push(unit);
      this.add(unit.bytes);
    } else {
      this.queue.push(output);
      this.add(output.bytes);
    }
    this.syncSilence();
    return this.pending <= TERMINAL_STREAM_MAX_PENDING_BYTES;
  }

  next(allowedBytes: number, windowEmpty: boolean): J | null {
    const head = this.queue[this.head];
    if (head === undefined) {
      return null;
    }
    if (head.bytes > allowedBytes && !windowEmpty) {
      return null;
    }
    this.removeHead();
    this.take(head.bytes);
    this.frames += 1;
    if (!head.hasStream) {
      this.syncSilence();
      return head.payload;
    }
    const chunks: string[] = [head.chunk];
    let bytes = head.bytes;
    let lastUnit = head.chunk.length > 0 ? head.chunk.charCodeAt(head.chunk.length - 1) : 0;
    while (this.held) {
      const nextHeld = this.queue[this.head];
      if (nextHeld === undefined || !nextHeld.hasStream) {
        break;
      }
      const firstUnit = nextHeld.chunk.length > 0 ? nextHeld.chunk.charCodeAt(0) : 0;
      const joinedPair = lastUnit >= 0xd800 && lastUnit <= 0xdbff &&
        firstUnit >= 0xdc00 && firstUnit <= 0xdfff;
      const mergedBytes = bytes + nextHeld.bytes - terminalEmptyOutputBytes(nextHeld.streamId) -
        (joinedPair ? 8 : 0);
      if (mergedBytes > allowedBytes) {
        break;
      }
      this.removeHead();
      this.take(nextHeld.bytes);
      chunks.push(nextHeld.chunk);
      bytes = mergedBytes;
      if (nextHeld.chunk.length > 0) {
        lastUnit = nextHeld.chunk.charCodeAt(nextHeld.chunk.length - 1);
      }
      this.merged += 1;
    }
    this.syncSilence();
    const map = new Map<string, J>();
    map.set('type', J.vStr('data'));
    map.set('streamId', J.vNum(head.streamId));
    map.set('chunk', J.vStr(chunks.join('')));
    return J.vObj(map);
  }

  noteAck(): void {
    this.clearSilence();
    this.syncSilence();
  }

  dispose(): void {
    this.clearSilence();
    this.queue = [];
    this.head = 0;
    this.pending = 0;
  }

  private removeHead(): void {
    this.queue[this.head] = undefined;
    this.head += 1;
    if (this.head === this.queue.length ||
      (this.head >= 1024 && this.head * 2 >= this.queue.length)) {
      this.queue = this.queue.slice(this.head);
      this.head = 0;
    }
  }

  private add(bytes: number): void {
    this.pending += bytes;
    if (this.pending > this.peak) {
      this.peak = this.pending;
    }
  }

  private take(bytes: number): void {
    this.pending = Math.max(0, this.pending - bytes);
  }

  private syncSilence(): void {
    if (!this.held) {
      this.clearSilence();
      return;
    }
    this.armSilence();
  }

  private armSilence(): void {
    if (this.silence !== -1) {
      return;
    }
    this.silence = this.timers.set((): void => {
      this.silence = -1;
      this.onAckSilence();
    }, TERMINAL_STREAM_ACK_SILENCE_MS);
  }

  private clearSilence(): void {
    if (this.silence === -1) {
      return;
    }
    const handle = this.silence;
    this.silence = -1;
    this.timers.clear(handle);
  }
}

export function drainTerminalBacklog(backlog: BridgeTerminalOutputBacklog, maxPayloadBytes: number,
  windowHasRoom: () => boolean, availableWindowBytes: () => number, windowEmpty: () => boolean,
  send: (payload: J) => boolean): void {
  while (backlog.held && windowHasRoom()) {
    const available = Math.min(maxPayloadBytes, Math.max(0, availableWindowBytes()));
    const payload = backlog.next(available, windowEmpty());
    if (payload === null || send(payload)) {
      return;
    }
  }
}
