import { sha256, hexEncode, base64DecodeStrict } from '../core/Bytes';
import { J } from '../core/Json';
import { RpcClient, RpcResponse, SendRequestOptions } from '../transport/RpcClient';
import {
  BundleAssetDef,
  BundleChunkReply,
  BundleFetchProgress,
  BundleFetchResult,
  BundleManifest,
  BundleManifestReply,
  BundleStore,
  BundleGeneration,
  BundleWindowError,
  readBundleChunkReply,
  readBundleManifestReply,
  shellDownloadedAssets
} from './BundleStore';

export const BUNDLE_STALL_MS: number = 30_000;
export const BUNDLE_WINDOW_READ_BACKSTOP_MS: number = 150_000;
const MAX_CONCURRENT_WINDOW_READS: number = 4;

class SlotWaiter {
  resolveFn: () => void = () => {
  };
  rejectFn: (e: Error) => void = (_e: Error) => {
  };
}

class SlotPool {
  private readonly max: number;
  private active: number = 0;
  private readonly waiters: SlotWaiter[] = [];

  constructor(max: number) {
    this.max = max;
  }

  acquire(stopped: () => boolean): Promise<void> {
    if (stopped()) {
      return Promise.reject(new Error('fetch-stopped: mobile web bundle fetch aborted'));
    }
    if (this.active < this.max) {
      this.active++;
      return Promise.resolve();
    }
    return new Promise<void>((resolve: () => void, reject: (e: Error) => void) => {
      const waiter = new SlotWaiter();
      waiter.resolveFn = (): void => {
        resolve();
      };
      waiter.rejectFn = (e: Error): void => {
        reject(e);
      };
      this.waiters.push(waiter);
    });
  }

  release(): void {
    const next = this.waiters.shift();
    if (next !== undefined) {
      next.resolveFn();
    } else {
      this.active--;
    }
  }

  abort(): void {
    const pending = this.waiters.slice();
    this.waiters.length = 0;
    for (const waiter of pending) {
      waiter.rejectFn(new Error('fetch-stopped: mobile web bundle fetch aborted'));
    }
  }
}

class ConnectionReads {
  readonly slots: SlotPool = new SlotPool(MAX_CONCURRENT_WINDOW_READS);
  lastWindowAt: number = Date.now();
}

class AssetStream {
  entry: BundleAssetDef;
  whole: Uint8Array | null = null;
  outstandingWindows: number = 0;
  nextOffset: number = 0;

  constructor(entry: BundleAssetDef, windows: number) {
    this.entry = entry;
    this.outstandingWindows = windows;
  }
}

export function assertWindowDescribesAsset(reply: BundleChunkReply, asset: BundleAssetDef,
  buildId: string, offset: number): void {
  if (reply.buildId !== buildId) {
    throw new BundleWindowError('build-changed-mid-fetch',
      `bundle build changed mid-fetch: asked ${buildId}, served ${reply.buildId}`);
  }
  if (reply.path !== asset.path || reply.offset !== offset) {
    throw new BundleWindowError('chunk-misrouted',
      `bundle window answered ${reply.path} at ${reply.offset}, not ${asset.path} at ${offset}`);
  }
  if (reply.sha256 !== asset.sha256 || reply.assetByteLength !== asset.byteLength) {
    throw new BundleWindowError('asset-entry-changed',
      `bundle asset ${asset.path} no longer matches the manifest entry`);
  }
}

export function assertWindowFillsItsSlot(entry: BundleAssetDef, offset: number, byteLength: number,
  eof: boolean, windowBytes: number): void {
  const declared = entry.byteLength;
  const slot = Math.min(windowBytes, declared - offset);
  if (byteLength === slot && eof === (offset + windowBytes >= declared)) {
    return;
  }
  if (byteLength > windowBytes) {
    throw new BundleWindowError('chunk-oversize',
      `bundle window for ${entry.path} at ${offset} is ${byteLength} bytes, over the ${windowBytes}-byte window`);
  }
  if (byteLength > slot || (byteLength > 0 && !eof && offset + byteLength >= declared)) {
    throw new BundleWindowError('asset-overlong',
      `bundle asset ${entry.path} is longer than the manifest declares`);
  }
  if (!eof && byteLength === 0) {
    throw new BundleWindowError('asset-no-progress',
      `bundle asset ${entry.path} made no progress at ${offset}`);
  }
  if (eof) {
    throw new BundleWindowError('asset-short',
      `bundle asset ${entry.path} ended at ${offset + byteLength} of ${declared} declared bytes`);
  }
  throw new BundleWindowError('asset-short',
    `bundle window for ${entry.path} at ${offset} carried ${byteLength} of ${slot} bytes without ending the asset`);
}

export async function readBundleManifest(client: RpcClient): Promise<BundleManifestReply> {
  const options = new SendRequestOptions();
  options.timeoutMs = BUNDLE_WINDOW_READ_BACKSTOP_MS;
  const response: RpcResponse = await client.sendRequest('mobileWeb.bundle.manifest', null, options);
  if (!response.ok) {
    throw new BundleWindowError('bundle-unavailable',
      'mobileWeb.bundle.manifest failed: ' + response.errorCode + ' ' + response.errorMessage);
  }
  const reply = readBundleManifestReply(response.result);
  if (reply === null) {
    throw new BundleWindowError('bundle-unreadable', 'mobileWeb.bundle.manifest reply was unreadable');
  }
  return reply;
}

export class BundleFetcher {
  private stopped: boolean = false;
  private stallReject: ((e: Error) => void) | null = null;
  private stallTimer: number = -1;
  private readonly reads: ConnectionReads = new ConnectionReads();
  private readonly client: RpcClient;
  private readonly buildId: string;
  private readonly windowBytes: number;
  private readonly progress: BundleFetchProgress = new BundleFetchProgress();
  private readonly onProgress: ((progress: BundleFetchProgress) => void) | null;
  private readonly queue: AssetStream[] = [];
  private readonly verified: Map<string, Uint8Array> = new Map<string, Uint8Array>();
  private readonly reusedNames: string[] = [];
  private readonly manifest: BundleManifest;
  private startedAt: number = 0;

  constructor(client: RpcClient, manifest: BundleManifest, windowBytes: number,
    onProgress: ((progress: BundleFetchProgress) => void) | null) {
    this.client = client;
    this.manifest = manifest;
    this.buildId = manifest.buildId;
    this.windowBytes = windowBytes;
    this.onProgress = onProgress;
    const downloaded = shellDownloadedAssets(manifest);
    let totalBytes = 0;
    for (const asset of downloaded) {
      totalBytes += asset.byteLength;
    }
    this.progress.totalAssets = downloaded.length;
    this.progress.totalBytes = totalBytes;
  }

  cancel(): void {
    this.stopped = true;
  }

  async fetch(store: BundleStore | null, hostId: string): Promise<BundleFetchResult> {
    this.startedAt = Date.now();
    const manifest = this.manifest;
    if (store !== null && store.verifyGeneration(hostId, manifest)) {
      const reused = new BundleFetchResult();
      reused.manifest = manifest;
      reused.totalBytes = this.progress.totalBytes;
      reused.elapsedMs = Date.now() - this.startedAt;
      return reused;
    }
    const downloaded = shellDownloadedAssets(manifest);
    const ordered = downloaded.slice();
    ordered.sort((a: BundleAssetDef, b: BundleAssetDef): number => b.byteLength - a.byteLength);
    for (const asset of ordered) {
      const windows = Math.max(1, Math.ceil(asset.byteLength / this.windowBytes));
      this.queue.push(new AssetStream(asset, windows));
    }
    this.armStallClock();
    const workers: Promise<void>[] = [];
    const count = Math.min(MAX_CONCURRENT_WINDOW_READS, this.queue.length);
    const stallPromise = new Promise<void>((_resolve: () => void, reject: (e: Error) => void) => {
      this.stallReject = reject;
    });
    for (let i = 0; i < count; i++) {
      workers.push(this.workerLoop());
    }
    try {
      await Promise.race([Promise.all(workers), stallPromise]);
    } catch (e) {
      this.stopped = true;
      this.reads.slots.abort();
      throw e as Error;
    } finally {
      this.disarmStallClock();
    }
    const result = new BundleFetchResult();
    result.manifest = manifest;
    result.assets = this.verified;
    result.reused = this.reusedNames;
    result.totalBytes = this.progress.receivedBytes;
    result.elapsedMs = Date.now() - this.startedAt;
    return result;
  }

  private armStallClock(): void {
    this.disarmStallClock();
    this.stallTimer = setTimeout((): void => {
      this.stallTimer = -1;
      const idleMs = Date.now() - this.reads.lastWindowAt;
      if (idleMs < BUNDLE_STALL_MS) {
        this.stallTimer = setTimeout((): void => {
          this.onStall();
        }, Math.max(1, BUNDLE_STALL_MS - idleMs));
        return;
      }
      this.onStall();
    }, BUNDLE_STALL_MS);
  }

  private onStall(): void {
    this.stallTimer = -1;
    if (this.stopped) {
      return;
    }
    this.stopped = true;
    this.reads.slots.abort();
    const error = new Error('mobile web bundle fetch stalled: no window arrived in ' +
      BUNDLE_STALL_MS + 'ms');
    if (this.stallReject !== null) {
      this.stallReject(error);
    }
  }

  private disarmStallClock(): void {
    if (this.stallTimer >= 0) {
      clearTimeout(this.stallTimer);
      this.stallTimer = -1;
    }
    this.stallReject = null;
  }

  private reportProgress(): void {
    if (this.onProgress !== null) {
      const copy = new BundleFetchProgress();
      copy.completedAssets = this.progress.completedAssets;
      copy.totalAssets = this.progress.totalAssets;
      copy.receivedBytes = this.progress.receivedBytes;
      copy.totalBytes = this.progress.totalBytes;
      this.onProgress(copy);
    }
  }

  private async workerLoop(): Promise<void> {
    try {
      while (!this.stopped && this.queue.length > 0) {
        const stream = this.queue[0];
        const offset = stream.nextOffset;
        stream.nextOffset += this.windowBytes;
        if (stream.nextOffset >= stream.entry.byteLength) {
          this.queue.shift();
          stream.nextOffset = 0;
        }
        await this.reads.slots.acquire((): boolean => this.stopped);
        try {
          await this.readWindow(stream, offset);
        } finally {
          this.reads.slots.release();
        }
      }
    } catch (e) {
      this.stopped = true;
      throw e as Error;
    }
  }

  private async readWindow(stream: AssetStream, offset: number): Promise<void> {
    if (this.stopped) {
      throw new Error('fetch-stopped: mobile web bundle fetch aborted');
    }
    const entry = stream.entry;
    if (stream.whole === null) {
      stream.whole = new Uint8Array(entry.byteLength);
    }
    const whole = stream.whole;
    const params = new Map<string, J>();
    params.set('buildId', J.vStr(this.buildId));
    params.set('path', J.vStr(entry.path));
    params.set('offset', J.vNum(offset));
    const options = new SendRequestOptions();
    options.timeoutMs = BUNDLE_WINDOW_READ_BACKSTOP_MS;
    const response = await this.client.sendRequest('mobileWeb.bundle.chunk', J.vObj(params), options);
    this.reads.lastWindowAt = Date.now();
    if (this.stopped) {
      throw new Error('fetch-stopped: mobile web bundle fetch aborted');
    }
    if (!response.ok) {
      throw new BundleWindowError(response.errorCode.length > 0 ? response.errorCode : 'bundle-failed',
        'mobileWeb.bundle.chunk failed: ' + response.errorCode + ' ' + response.errorMessage);
    }
    const reply = readBundleChunkReply(response.result, this.windowBytes);
    if (reply === null) {
      throw new BundleWindowError('chunk-malformed', 'bundle chunk reply was unreadable');
    }
    assertWindowDescribesAsset(reply, entry, this.buildId, offset);
    const bytes = base64DecodeStrict(reply.dataBase64);
    if (bytes === null) {
      throw new BundleWindowError('chunk-malformed', 'bundle chunk reply carried invalid base64');
    }
    const slot = Math.min(this.windowBytes, entry.byteLength - offset);
    assertWindowFillsItsSlot(entry, offset, bytes.byteLength, reply.eof, this.windowBytes);
    whole.set(bytes, offset);
    stream.outstandingWindows--;
    if (stream.outstandingWindows === 0) {
      this.verifyAsset(entry, whole);
      this.verified.set(entry.path, whole);
      stream.whole = null;
      this.progress.completedAssets++;
    }
    this.progress.receivedBytes += bytes.byteLength;
    this.reportProgress();
  }

  private verifyAsset(entry: BundleAssetDef, whole: Uint8Array): void {
    if (whole.byteLength !== entry.byteLength) {
      throw new BundleWindowError(whole.byteLength > entry.byteLength ? 'asset-overlong' : 'asset-short',
        `bundle asset ${entry.path} inflated to ${whole.byteLength} of ${entry.byteLength} declared bytes`);
    }
    const hashed = hexEncode(sha256(whole));
    if (hashed !== entry.sha256) {
      throw new BundleWindowError('asset-checksum-mismatch',
        `bundle asset ${entry.path} hashed ${hashed}, not ${entry.sha256}`);
    }
  }
}

export class BundleAcquirer {
  private fetcher: BundleFetcher | null = null;

  cancel(): void {
    if (this.fetcher !== null) {
      this.fetcher.cancel();
    }
  }

  async acquire(client: RpcClient, store: BundleStore, hostId: string,
    onProgress: ((progress: BundleFetchProgress) => void) | null): Promise<BundleGeneration> {
    const reply = await readBundleManifest(client);
    const manifest = reply.manifest;
    if (store.verifyGeneration(hostId, manifest)) {
      const cached = store.loadGeneration(hostId, manifest.buildId);
      if (cached !== null) {
        const generation = cached;
        return generation;
      }
    }
    const fetcher = new BundleFetcher(client, manifest, reply.chunkBytes, onProgress);
    this.fetcher = fetcher;
    const fetched = await fetcher.fetch(store, hostId);
    const activated = store.activate(hostId, manifest, fetched.assets);
    if (activated === null) {
      throw new Error('mobile web bundle could not be stored');
    }
    return activated;
  }
}
