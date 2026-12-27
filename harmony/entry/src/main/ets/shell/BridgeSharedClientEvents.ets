import { J } from '../core/Json';
import { RpcClient } from '../transport/RpcClient';

class SharedWire {
  stop: (() => void) | null = null;
  ready: boolean = false;
  readyOn: string | null = null;
}

class SharedSubscription {
  listener: (event: J) => void;
  heardReady: boolean = false;
  active: boolean = true;

  constructor(listener: (event: J) => void) {
    this.listener = listener;
  }
}

class SharedStream {
  listeners: SharedSubscription[] = [];
  wire: SharedWire | null = null;
  stopWatching: () => void = (): void => {
  };
}

const sharedStreams: Map<RpcClient, SharedStream> = new Map<RpcClient, SharedStream>();

function deferTask(task: () => void): void {
  Promise.resolve().then((): void => {
    task();
  }).catch((): void => {
  });
}

function isSharedEvent(payload: J): boolean {
  if (!payload.isObj()) {
    return false;
  }
  const type = payload.get('type');
  return type !== null && type.kind === J.STR;
}

function sharedConnectionKey(client: RpcClient): string | null {
  if (client.getState() !== 'connected') {
    return null;
  }
  const last = client.getLastConnectedAt();
  return 'undefined:' + (last === null ? 'null' : String(last));
}

function readyJoinedEvent(): J {
  const map = new Map<string, J>();
  map.set('type', J.vStr('ready'));
  map.set('joined', J.vBool(true));
  return J.vObj(map);
}

function withReplayed(event: J): J {
  const map = new Map<string, J>();
  event.o.forEach((value: J, key: string) => {
    if (key !== 'replayed') {
      map.set(key, value);
    }
  });
  map.set('replayed', J.vBool(true));
  return J.vObj(map);
}

function openSharedWire(client: RpcClient, stream: SharedStream): void {
  const wire = new SharedWire();
  stream.wire = wire;
  let stop: (() => void) | null = null;
  try {
    stop = client.subscribe('runtime.clientEvents.subscribe', null, (payload: J): void => {
      deliverSharedWire(client, stream, wire, payload);
    });
  } catch (e) {
    if (stream.wire === wire) {
      stream.wire = null;
    }
    return;
  }
  if (stream.wire === wire) {
    wire.stop = stop;
  } else if (stop !== null) {
    stop();
  }
}

function deliverSharedWire(client: RpcClient, stream: SharedStream, wire: SharedWire,
  payload: J): void {
  if (stream.wire !== wire || !isSharedEvent(payload)) {
    return;
  }
  const type = payload.str('type') ?? '';
  let reopen = false;
  if (type === 'ready') {
    wire.ready = true;
    wire.readyOn = sharedConnectionKey(client);
  } else if (type === 'end' || type === 'error') {
    reopen = wire.ready;
    stream.wire = null;
    if (wire.stop !== null) {
      wire.stop();
    }
  }
  let failure: Error | null = null;
  const snapshot: SharedSubscription[] = stream.listeners.slice();
  for (const subscription of snapshot) {
    if (stream.listeners.indexOf(subscription) < 0) {
      continue;
    }
    try {
      if (type === 'ready') {
        const replayed = subscription.heardReady;
        subscription.heardReady = true;
        subscription.listener(replayed ? withReplayed(payload) : payload);
      } else {
        subscription.listener(payload);
      }
    } catch (e) {
      if (failure === null) {
        failure = e as Error;
      }
    }
  }
  if (reopen) {
    deferTask((): void => {
      if (sharedStreams.get(client) === stream && stream.listeners.length > 0 &&
        stream.wire === null) {
        openSharedWire(client, stream);
      }
    });
  }
  if (failure !== null) {
    throw failure;
  }
}

function createSharedStream(client: RpcClient): SharedStream {
  const stream = new SharedStream();
  stream.stopWatching = client.onStateChange((state: string): void => {
    if (state === 'connected' && stream.listeners.length > 0 && stream.wire === null) {
      openSharedWire(client, stream);
    }
  });
  sharedStreams.set(client, stream);
  return stream;
}

export function subscribeSharedClientEvents(client: RpcClient,
  listener: (event: J) => void): () => void {
  const subscription = new SharedSubscription(listener);
  let stream = sharedStreams.get(client);
  if (stream === undefined) {
    stream = createSharedStream(client);
  }
  const joined = stream;
  joined.listeners.push(subscription);
  if (joined.wire !== null) {
    const wireRef = joined.wire;
    deferTask((): void => {
      const readyOn = wireRef.readyOn;
      if (joined.listeners.indexOf(subscription) >= 0 && readyOn !== null &&
        readyOn === sharedConnectionKey(client)) {
        subscription.heardReady = true;
        listener(readyJoinedEvent());
      }
    });
  } else {
    openSharedWire(client, joined);
  }
  return (): void => {
    const index = joined.listeners.indexOf(subscription);
    if (index < 0) {
      return;
    }
    subscription.active = false;
    joined.listeners.splice(index, 1);
    if (joined.listeners.length > 0) {
      return;
    }
    deferTask((): void => {
      if (joined.listeners.length > 0) {
        return;
      }
      if (sharedStreams.get(client) === joined) {
        sharedStreams.delete(client);
      }
      joined.stopWatching();
      const wire = joined.wire;
      joined.wire = null;
      if (wire !== null && wire.stop !== null) {
        wire.stop();
      }
    });
  };
}

/* Bridge-side per-subscription wrapper. */

function toPageClientEvent(event: J): J {
  if (event.str('type') !== 'ready') {
    return event;
  }
  if (event.has('joined')) {
    const map = new Map<string, J>();
    map.set('type', J.vStr('ready'));
    return J.vObj(map);
  }
  if (event.has('replayed')) {
    const map = new Map<string, J>();
    event.o.forEach((value: J, key: string) => {
      if (key !== 'replayed') {
        map.set(key, value);
      }
    });
    return J.vObj(map);
  }
  return event;
}

function bareReadyEvent(): J {
  const map = new Map<string, J>();
  map.set('type', J.vStr('ready'));
  return J.vObj(map);
}

export type BridgeHoldReplayFn = (id: string, resend: () => void) => boolean;

export class BridgeSharedClientEventSubscription {
  private readonly id: string;
  private readonly client: RpcClient;
  private readonly isOpen: () => boolean;
  private readonly deliver: (payload: J) => void;
  private readonly holdReplay: BridgeHoldReplayFn | null;
  private finished: boolean = false;
  private held: boolean = false;
  private sawLiveWhileHeld: boolean = false;
  private heldReadyPayload: J | null = null;
  private heldTerminalEvent: J | null = null;
  private stopShared: (() => void) | null = null;

  constructor(id: string, client: RpcClient, isOpen: () => boolean, deliver: (payload: J) => void,
    holdReplay: BridgeHoldReplayFn | null) {
    this.id = id;
    this.client = client;
    this.isOpen = isOpen;
    this.deliver = deliver;
    this.holdReplay = holdReplay;
  }

  start(): () => void {
    const releaseFn = (): void => {
      this.release();
    };
    const stop = subscribeSharedClientEvents(this.client, (event: J): void => {
      this.onSharedEvent(event, releaseFn);
    });
    if (this.finished) {
      stop();
      return (): void => {
      };
    }
    this.stopShared = stop;
    return (): void => {
      this.finish();
    };
  }

  private finish(): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    this.held = false;
    this.sawLiveWhileHeld = false;
    this.heldReadyPayload = null;
    this.heldTerminalEvent = null;
    const stop = this.stopShared;
    this.stopShared = null;
    if (stop !== null) {
      stop();
    }
  }

  private recordHeldEvent(event: J, terminal: boolean): void {
    if (terminal) {
      this.sawLiveWhileHeld = false;
      this.heldReadyPayload = null;
      this.heldTerminalEvent = event;
    } else if (event.str('type') === 'ready') {
      this.sawLiveWhileHeld = true;
      this.heldReadyPayload = toPageClientEvent(event);
      this.heldTerminalEvent = null;
    } else {
      this.sawLiveWhileHeld = true;
      this.heldReadyPayload = bareReadyEvent();
      this.heldTerminalEvent = null;
    }
  }

  private release(): void {
    if (this.finished || !this.held || !this.isOpen()) {
      return;
    }
    this.held = false;
    if (this.sawLiveWhileHeld) {
      const readyPayload = this.heldReadyPayload === null ? bareReadyEvent() : this.heldReadyPayload;
      this.sawLiveWhileHeld = false;
      this.heldReadyPayload = null;
      this.heldTerminalEvent = null;
      this.deliver(readyPayload);
    } else if (this.heldTerminalEvent !== null) {
      const terminalEvent = this.heldTerminalEvent;
      this.finish();
      this.deliver(terminalEvent);
    }
  }

  private onSharedEvent(event: J, releaseFn: () => void): void {
    if (this.finished || !this.isOpen()) {
      return;
    }
    const type = event.str('type') ?? '';
    const terminal = type === 'end' || type === 'error';
    if (this.held) {
      this.recordHeldEvent(event, terminal);
      return;
    }
    if (this.holdReplay !== null && this.holdReplay(this.id, releaseFn)) {
      this.held = true;
      this.recordHeldEvent(event, terminal);
      return;
    }
    if (terminal) {
      this.finish();
    }
    this.deliver(toPageClientEvent(event));
  }
}
