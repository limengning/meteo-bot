import { base64Encode } from '../core/Bytes';
import { J } from '../core/Json';
import { RpcClient, StreamSubscribeOptions } from '../transport/RpcClient';
import { ScreencastFrame } from '../transport/BinaryStreams';
import {
  BRIDGE_MAX_MESSAGE_BYTES,
  BRIDGE_MAX_UNACKED_BYTES,
  BRIDGE_MAX_UNACKED_FRAMES,
  BRIDGE_MAX_SUBSCRIPTIONS
} from './BridgeRouting';
import {
  terminalStreamMaxPayloadBytes,
  utf8ByteLength
} from './BridgeTypes';
import {
  TerminalBacklogTimers
} from './BridgeHostContract';
import {
  BridgeHoldReplayFn,
  BridgeSharedClientEventSubscription
} from './BridgeSharedClientEvents';
import {
  BridgeTerminalOutputBacklog,
  drainTerminalBacklog,
  holdsTerminalOutput
} from './BridgeTerminalBacklog';
import {
  BRIDGE_END_UNSUBSCRIBED,
  BRIDGE_END_CLOSED,
  BRIDGE_END_OVERFLOW
} from './BridgeHostSupport';

export class BridgeSubscriptionOpenArgs {
  id: string = '';
  method: string = '';
  params: J | null = null;
  client: RpcClient | null = null;
  isOpen: () => boolean = (): boolean => false;
  deliver: (payload: J) => void = (payload: J): void => {
  };
  onBinaryFrame: ((frame: ScreencastFrame) => void) | null = null;
  envelope: J | null = null;
  holdReplay: BridgeHoldReplayFn | null = null;
}

export function openBridgeHostSubscription(args: BridgeSubscriptionOpenArgs): () => void {
  const client = args.client;
  if (client === null) {
    return (): void => {
    };
  }
  const paramsNull = args.params === null ||
    (args.params !== null && args.params.kind === J.NULL);
  if (args.method === 'runtime.clientEvents.subscribe' && paramsNull &&
    args.onBinaryFrame === null && args.envelope === null) {
    const shared = new BridgeSharedClientEventSubscription(args.id, client, args.isOpen,
      args.deliver, args.holdReplay);
    return shared.start();
  }
  if (args.onBinaryFrame === null && args.envelope === null && args.holdReplay === null) {
    return client.subscribe(args.method, args.params, args.deliver);
  }
  const options = new StreamSubscribeOptions();
  options.onBinaryFrame = args.onBinaryFrame;
  options.envelope = args.envelope;
  const holdReplay = args.holdReplay;
  const id = args.id;
  if (holdReplay !== null) {
    options.holdReplay = (resend: () => void): boolean => holdReplay(id, resend);
  }
  return client.subscribe(args.method, args.params, args.deliver, options);
}

class UnackedFrame {
  seq: number = 0;
  bytes: number = 0;
}

class OpenSubscription {
  unsubscribe: () => void = (): void => {
  };
  seq: number = 0;
  unacked: UnackedFrame[] = [];
  unackedBytes: number = 0;
  droppedFrames: number = 0;
  backlog: BridgeTerminalOutputBacklog | null = null;
}

export class BridgeSubscriptionOptions {
  client: RpcClient | null = null;
  post: ((json: string) => void) | null = null;
  onBinaryFrameDropped: ((id: string, bytes: number, droppedOnStream: number) => void) | null = null;
  onTerminalBacklog: ((id: string, coalescedFrames: number, deliveredFrames: number,
    peakPendingBytes: number, ended: string | null) => void) | null = null;
  terminalTimers: TerminalBacklogTimers | null = null;
  holdReplay: BridgeHoldReplayFn | null = null;
}

function binaryFrameHeader(frame: ScreencastFrame, b64: string): J {
  const map = new Map<string, J>();
  map.set('b64', J.vStr(b64));
  map.set('format', J.vStr(frame.format));
  map.set('frameSeq', J.vNum(frame.seq));
  map.set('metadata', frame.metadata);
  return J.vObj(map);
}

export class BridgeHostSubscriptions {
  private readonly open: Map<string, OpenSubscription> = new Map<string, OpenSubscription>();
  private droppedTotal: number = 0;
  private readonly options: BridgeSubscriptionOptions;

  constructor(options: BridgeSubscriptionOptions) {
    this.options = options;
  }

  get size(): number {
    return this.open.size;
  }

  get droppedBinaryFrames(): number {
    return this.droppedTotal;
  }

  has(id: string): boolean {
    return this.open.has(id);
  }

  start(id: string, method: string, params: J | null, wantsBinary: boolean = false,
    envelope: J | null = null): void {
    const record = new OpenSubscription();
    if (holdsTerminalOutput(method)) {
      record.backlog = new BridgeTerminalOutputBacklog((): void => {
        this.endHeldStream(id, 'ack-silence');
      }, this.options.terminalTimers);
    }
    this.open.set(id, record);
    const onBinaryFrame: ((frame: ScreencastFrame) => void) | null = wantsBinary
      ? (frame: ScreencastFrame): void => {
        this.deliverBinaryFrame(id, frame);
      }
      : null;
    const args = new BridgeSubscriptionOpenArgs();
    args.id = id;
    args.method = method;
    args.params = params;
    args.client = this.options.client;
    args.isOpen = (): boolean => this.open.get(id) === record;
    args.deliver = (payload: J): void => {
      this.deliver(id, payload);
    };
    args.onBinaryFrame = onBinaryFrame;
    args.envelope = envelope;
    args.holdReplay = this.options.holdReplay;
    let unsubscribe: () => void = (): void => {
    };
    try {
      unsubscribe = openBridgeHostSubscription(args);
    } catch (e) {
      this.open.delete(id);
      if (record.backlog !== null) {
        record.backlog.dispose();
      }
      if (e instanceof Error) {
        throw e;
      }
      throw new Error(String(e));
    }
    if (this.open.get(id) === record) {
      record.unsubscribe = unsubscribe;
    } else {
      unsubscribe();
    }
  }

  ack(id: string, seq: number): void {
    const record = this.open.get(id);
    if (record === undefined) {
      return;
    }
    let acked = 0;
    for (const frame of record.unacked) {
      if (frame.seq > seq) {
        break;
      }
      record.unackedBytes -= frame.bytes;
      acked += 1;
    }
    record.unacked.splice(0, acked);
    if (record.backlog !== null) {
      record.backlog.noteAck();
    }
    this.drainBacklog(id, record);
  }

  cancel(id: string, reason: string | null): void {
    const record = this.open.get(id);
    if (record === undefined) {
      return;
    }
    this.open.delete(id);
    this.reportBacklog(id, record, null);
    try {
      record.unsubscribe();
    } catch (e) {
      // A throwing unsubscribe must not keep the rest of the ledger open.
    }
    if (reason !== null) {
      this.postText('{"v":1,"type":"end","id":' + J.quote(id) + ',"reason":' +
        J.quote(reason) + '}');
    }
  }

  closeAll(reason: string | null): void {
    const ids: string[] = [];
    this.open.forEach((_record: OpenSubscription, id: string) => {
      ids.push(id);
    });
    for (const id of ids) {
      this.cancel(id, reason);
    }
  }

  private postText(json: string): void {
    if (this.options.post !== null) {
      this.options.post(json);
    }
  }

  private deliver(id: string, payload: J): void {
    const record = this.open.get(id);
    if (record === undefined) {
      return;
    }
    const backlog = record.backlog;
    if (backlog !== null && (backlog.held || !this.windowHasRoom(record))) {
      if (!backlog.hold(payload)) {
        this.endHeldStream(id, 'pending-ceiling');
      }
      return;
    }
    const seq = record.seq + 1;
    let json = '';
    try {
      const map = new Map<string, J>();
      map.set('v', J.vNum(1));
      map.set('type', J.vStr('event'));
      map.set('id', J.vStr(id));
      map.set('seq', J.vNum(seq));
      map.set('payload', payload);
      json = J.vObj(map).text();
    } catch (e) {
      this.cancel(id, BRIDGE_END_CLOSED);
      return;
    }
    this.sendEvent(id, record, seq, json, false, null);
  }

  private deliverBinaryFrame(id: string, frame: ScreencastFrame): void {
    const record = this.open.get(id);
    if (record === undefined) {
      return;
    }
    const seq = record.seq + 1;
    const headerJson = this.binaryEventJson(id, seq, binaryFrameHeader(frame, ''));
    const bytes = utf8ByteLength(headerJson) +
      Math.ceil(frame.image.byteLength / 3) * 4;
    if (!this.canCarry(record, bytes)) {
      this.dropBinaryFrame(id, record, bytes);
      return;
    }
    const encodedJson = this.binaryEventJson(id, seq,
      binaryFrameHeader(frame, base64Encode(frame.image)));
    this.sendEvent(id, record, seq, encodedJson, true, bytes);
  }

  private binaryEventJson(id: string, seq: number, binary: J): string {
    const map = new Map<string, J>();
    map.set('v', J.vNum(1));
    map.set('type', J.vStr('event'));
    map.set('id', J.vStr(id));
    map.set('seq', J.vNum(seq));
    map.set('binary', binary);
    return J.vObj(map).text();
  }

  private windowHasRoom(record: OpenSubscription): boolean {
    return record.unacked.length < BRIDGE_MAX_UNACKED_FRAMES &&
      record.unackedBytes < BRIDGE_MAX_UNACKED_BYTES;
  }

  private drainBacklog(id: string, record: OpenSubscription): void {
    const backlog = record.backlog;
    if (backlog === null || !backlog.held) {
      return;
    }
    drainTerminalBacklog(backlog, terminalStreamMaxPayloadBytes(id),
      (): boolean => this.windowHasRoom(record),
      (): number => BRIDGE_MAX_UNACKED_BYTES - record.unackedBytes,
      (): boolean => record.unacked.length === 0,
      (payload: J): boolean => {
        const seq = record.seq + 1;
        let json = '';
        try {
          const map = new Map<string, J>();
          map.set('v', J.vNum(1));
          map.set('type', J.vStr('event'));
          map.set('id', J.vStr(id));
          map.set('seq', J.vNum(seq));
          map.set('payload', payload);
          json = J.vObj(map).text();
        } catch (e) {
          this.cancel(id, BRIDGE_END_CLOSED);
          return true;
        }
        this.sendEvent(id, record, seq, json, false, null);
        return this.open.get(id) !== record;
      });
  }

  private endHeldStream(id: string, why: string): void {
    const record = this.open.get(id);
    if (record === undefined) {
      return;
    }
    this.reportBacklog(id, record, why);
    this.cancel(id, BRIDGE_END_OVERFLOW);
  }

  private reportBacklog(id: string, record: OpenSubscription, ended: string | null): void {
    const backlog = record.backlog;
    if (backlog === null) {
      return;
    }
    record.backlog = null;
    if (backlog.peakPendingBytes > 0 && this.options.onTerminalBacklog !== null) {
      this.options.onTerminalBacklog(id, backlog.coalescedFrames, backlog.deliveredFrames,
        backlog.peakPendingBytes, ended);
    }
    backlog.dispose();
  }

  private canCarry(record: OpenSubscription, bytes: number): boolean {
    return bytes <= BRIDGE_MAX_MESSAGE_BYTES &&
      record.unacked.length < BRIDGE_MAX_UNACKED_FRAMES &&
      record.unackedBytes + bytes <= BRIDGE_MAX_UNACKED_BYTES;
  }

  private dropBinaryFrame(id: string, record: OpenSubscription, bytes: number): void {
    record.droppedFrames += 1;
    this.droppedTotal += 1;
    if (this.options.onBinaryFrameDropped !== null) {
      this.options.onBinaryFrameDropped(id, bytes, record.droppedFrames);
    }
  }

  private sendEvent(id: string, record: OpenSubscription, seq: number, json: string,
    binary: boolean, precomputedBytes: number | null): void {
    const bytes = precomputedBytes === null ? utf8ByteLength(json) : precomputedBytes;
    const heldStream = record.backlog !== null;
    if (heldStream ? bytes > BRIDGE_MAX_MESSAGE_BYTES : !this.canCarry(record, bytes)) {
      if (binary) {
        this.dropBinaryFrame(id, record, bytes);
        return;
      }
      this.cancel(id, BRIDGE_END_OVERFLOW);
      return;
    }
    record.seq = seq;
    const frame = new UnackedFrame();
    frame.seq = seq;
    frame.bytes = bytes;
    record.unacked.push(frame);
    record.unackedBytes += bytes;
    this.postText(json);
  }
}

export {
  BRIDGE_MAX_SUBSCRIPTIONS,
  BRIDGE_END_UNSUBSCRIBED
};
