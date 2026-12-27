import { webSocket } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';

export interface WebSocketEvents {
  onOpen: () => void;
  onText: (text: string) => void;
  onBinary: (bytes: Uint8Array) => void;
  onClose: (code: number) => void;
  onError: (message: string) => void;
}

export class WebSocketHandle {
  private readonly ws: webSocket.WebSocket;
  private readonly events: WebSocketEvents;
  private finished: boolean = false;
  private opened: boolean = false;

  constructor(url: string, events: WebSocketEvents) {
    this.events = events;
    this.ws = webSocket.createWebSocket();
    this.bind(url);
  }

  isOpen(): boolean {
    return this.opened && !this.finished;
  }

  send(text: string): void {
    if (this.finished || !this.opened) {
      throw new Error('WebSocket is not open');
    }
    this.ws.send(text).then((ok: boolean) => {
      if (!ok && !this.finished) {
        this.events.onError('WebSocket send failed');
        if (!this.finished) {
          this.finish(1006);
        }
      }
    }).catch((e: Error) => {
      if (!this.finished) {
        const msg = e !== null && e !== undefined && e.message !== undefined && e.message.length > 0
          ? e.message : 'WebSocket send failed';
        this.events.onError(msg);
        if (!this.finished) {
          this.finish(1006);
        }
      }
    });
  }

  close(): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    this.opened = false;
    try {
      this.ws.close().catch((e: Error) => {
      });
    } catch (e) {
    }
  }

  private bind(url: string): void {
    const ws = this.ws;
    ws.on('open', (err: BusinessError, value: Object) => {
      if (this.finished) {
        return;
      }
      this.opened = true;
      this.events.onOpen();
    });
    ws.on('message', (err: BusinessError, value: string | ArrayBuffer) => {
      if (this.finished) {
        return;
      }
      if (typeof value === 'string') {
        this.events.onText(value as string);
      } else if (value instanceof ArrayBuffer) {
        this.events.onBinary(new Uint8Array(value as ArrayBuffer));
      }
    });
    ws.on('close', (err: BusinessError, value: webSocket.CloseResult) => {
      if (this.finished) {
        return;
      }
      let code = 0;
      if (value !== null && value !== undefined && typeof value.code === 'number') {
        code = value.code;
      }
      this.finish(code);
    });
    ws.on('error', (err: BusinessError) => {
      if (this.finished) {
        return;
      }
      const msg = err !== null && err !== undefined && err.message !== undefined && err.message.length > 0
        ? err.message : 'WebSocket error';
      this.events.onError(msg);
      if (!this.finished) {
        this.finish(1006);
      }
    });
    const options: webSocket.WebSocketRequestOptions = {
      supportOriginPort: true
    };
    ws.connect(url, options).then((ok: boolean) => {
      if (!ok && !this.finished) {
        this.events.onError('WebSocket connect failed');
        if (!this.finished) {
          this.finish(1006);
        }
      }
    }).catch((e: Error) => {
      if (!this.finished) {
        const msg = e !== null && e !== undefined && e.message !== undefined && e.message.length > 0
          ? e.message : 'WebSocket connect failed';
        this.events.onError(msg);
        if (!this.finished) {
          this.finish(1006);
        }
      }
    });
  }

  private finish(code: number): void {
    if (this.finished) {
      return;
    }
    this.finished = true;
    this.opened = false;
    this.events.onClose(code);
  }
}
