import { fileIo } from '@kit.CoreFileKit';
import {
  hexEncode,
  randomBytes,
  sha256,
  utf8Decode,
  utf8Encode
} from '../core/Bytes';
import { J } from '../core/Json';

export const BUNDLE_SCHEMA_VERSION: number = 1;
export const BUNDLE_PAGE_VERSION_FLOOR: number = 1;
export const BUNDLE_MAX_ASSETS: number = 256;
export const BUNDLE_MAX_TOTAL_BYTES: number = 32 * 1024 * 1024;
export const BUNDLE_MAX_ASSET_BYTES: number = 10 * 1024 * 1024;
export const BUNDLE_MAX_ROUTES: number = 64;
export const BUNDLE_MAX_ROUTE_GRANTS: number = 16;
export const BUNDLE_CHUNK_BYTES: number = 48 * 1024;
const BUNDLE_MAX_DATA_BASE64_LENGTH: number = Math.ceil(BUNDLE_CHUNK_BYTES / 3) * 4 + 8;
const BUNDLE_MANIFEST_NAME: string = 'manifest.json';
const BUNDLE_MAX_ASSET_PATH_LENGTH: number = 255;
const BUNDLE_MAX_CONTENT_TYPE_LENGTH: number = 128;
const SHA256_RE: RegExp = /^[a-f0-9]{64}$/;
const ASSET_PATH_RE: RegExp = /^[A-Za-z0-9._-]+(?:\/[A-Za-z0-9._-]+)*$/;
const WINDOWS_RESERVED_RE: RegExp = /^(?:con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\..*)?$/i;

export const MOBILE_WEB_BUNDLE_CAPABILITY: string = 'mobileWeb.bundle.v1';

export class BundleAssetDef {
  path: string = '';
  sha256: string = '';
  byteLength: number = 0;
  contentType: string = '';
  kind: string | null = null;
  brotliByteLength: number | null = null;
}

export class BundleRouteDef {
  pathname: string = '';
  grants: string[] = [];
  optionalGrants: string[] = [];
  canOwnHostArea: boolean = false;
  canOwnHostAreaAcrossLayouts: boolean = false;
}

export class BundleManifest {
  schemaVersion: number = 0;
  buildId: string = '';
  minCompatibleRuntimeProtocolVersion: number = 0;
  runtimeProtocolVersion: number = 0;
  pageVersion: number = 0;
  desktopVersion: string | null = null;
  entrypoint: string = '';
  totalBytes: number = 0;
  assets: BundleAssetDef[] = [];
  routes: BundleRouteDef[] | null = null;
}

export class BundleManifestReply {
  manifest: BundleManifest = new BundleManifest();
  chunkBytes: number = BUNDLE_CHUNK_BYTES;
}

export class BundleCompatStatus {
  protocolVersion: number | null = null;
  minCompatibleMobileVersion: number | null = null;
  capabilities: string[] = [];
}

export class BundleCompatVerdict {
  kind: string = 'blocked';
  reason: string = '';
  side: string = '';
  schemaVersion: number = 0;
  hostProtocolVersion: number = 0;
  requiredHostProtocolVersion: number = 0;
  pageVersion: number = 0;
  requiredPageVersion: number = 0;
  bundleRuntimeProtocolVersion: number = 0;
  requiredBundleRuntimeProtocolVersion: number = 0;
  manifestChecked: boolean = false;
}

export class BundleChunkReply {
  buildId: string = '';
  path: string = '';
  offset: number = 0;
  assetByteLength: number = 0;
  sha256: string = '';
  eof: boolean = false;
  dataBase64: string = '';
}

export class BundleFetchProgress {
  completedAssets: number = 0;
  totalAssets: number = 0;
  receivedBytes: number = 0;
  totalBytes: number = 0;
}

export class BundleFetchResult {
  manifest: BundleManifest = new BundleManifest();
  assets: Map<string, Uint8Array> = new Map<string, Uint8Array>();
  reused: string[] = [];
  totalBytes: number = 0;
  elapsedMs: number = 0;
}

export class BundleWindowError extends Error {
  code: string = 'asset-short';
  detail: string = '';

  constructor(code: string, message: string) {
    super(code + ': ' + message);
    this.name = 'BundleWindowError';
    this.code = code;
    this.detail = message;
  }
}

export function isObjectNode(node: J | null): boolean {
  return node !== null && node.kind === J.OBJ;
}

function isIntInRange(node: J | null, min: number, max: number): boolean {
  if (node === null || node.kind !== J.NUM || !isFinite(node.n)) {
    return false;
  }
  return Math.floor(node.n) === node.n && node.n >= min && node.n <= max;
}

export function isServableAssetPath(path: string): boolean {
  if (path.length === 0 || path.length > BUNDLE_MAX_ASSET_PATH_LENGTH) {
    return false;
  }
  if (!ASSET_PATH_RE.test(path)) {
    return false;
  }
  const segments = path.split('/');
  for (const segment of segments) {
    if (segment === '.' || segment === '..' || segment.endsWith('.')) {
      return false;
    }
    if (WINDOWS_RESERVED_RE.test(segment)) {
      return false;
    }
  }
  return true;
}

function isMimeToken(token: string): boolean {
  if (token.length === 0) {
    return false;
  }
  const first = token.charAt(0);
  if (!((first >= 'a' && first <= 'z') || (first >= '0' && first <= '9'))) {
    return false;
  }
  for (let i = 0; i < token.length; i++) {
    const ch = token.charAt(i);
    const ok = (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch === '.' || ch === '+' || ch === '-';
    if (!ok) {
      return false;
    }
  }
  return true;
}

export function isServableContentType(contentType: string): boolean {
  if (contentType.length === 0 || contentType.length > BUNDLE_MAX_CONTENT_TYPE_LENGTH) {
    return false;
  }
  let type = contentType;
  const separator = contentType.indexOf('; charset=');
  if (separator >= 0) {
    const charset = contentType.substring(separator + '; charset='.length);
    if (charset.length === 0) {
      return false;
    }
    for (let i = 0; i < charset.length; i++) {
      const ch = charset.charAt(i);
      const ok = (ch >= 'a' && ch <= 'z') || (ch >= '0' && ch <= '9') || ch === '-';
      if (!ok) {
        return false;
      }
    }
    type = contentType.substring(0, separator);
  }
  const halves = type.split('/');
  if (halves.length !== 2) {
    return false;
  }
  return isMimeToken(halves[0]) && isMimeToken(halves[1]);
}

export function splitContentType(contentType: string): string[] {
  const separator = contentType.indexOf('; charset=');
  if (separator < 0) {
    return [contentType, ''];
  }
  return [contentType.substring(0, separator), contentType.substring(separator + '; charset='.length)];
}

function compareCodeUnits(a: string, b: string): number {
  if (a < b) {
    return -1;
  }
  if (a > b) {
    return 1;
  }
  return 0;
}

export function serializeBundleAssetsForId(assets: BundleAssetDef[]): string {
  const sorted = assets.slice();
  sorted.sort((a: BundleAssetDef, b: BundleAssetDef): number => compareCodeUnits(a.path, b.path));
  const items: J[] = [];
  for (const asset of sorted) {
    const map = new Map<string, J>();
    map.set('path', J.vStr(asset.path));
    map.set('sha256', J.vStr(asset.sha256));
    map.set('byteLength', J.vNum(asset.byteLength));
    map.set('contentType', J.vStr(asset.contentType));
    items.push(J.vObj(map));
  }
  return J.vArr(items).text();
}

export function computeBundleId(assets: BundleAssetDef[]): string {
  return hexEncode(sha256(utf8Encode(serializeBundleAssetsForId(assets))));
}

export function shellDownloadedAssets(manifest: BundleManifest): BundleAssetDef[] {
  const out: BundleAssetDef[] = [];
  for (const asset of manifest.assets) {
    if (asset.kind !== 'catalog') {
      out.push(asset);
    }
  }
  return out;
}

class ManifestReadOutcome {
  manifest: BundleManifest | null = null;
  error: string = '';
}

function readStringArray(node: J | null, minLen: number, maxLen: number,
  maxCount: number): string[] | null {
  if (node === null || node.kind !== J.ARR || node.a.length > maxCount) {
    return null;
  }
  const out: string[] = [];
  for (const item of node.a) {
    if (item.kind !== J.STR || item.s.length < minLen || item.s.length > maxLen) {
      return null;
    }
    out.push(item.s);
  }
  return out;
}

function readAsset(node: J): BundleAssetDef | null {
  if (node.kind !== J.OBJ) {
    return null;
  }
  const path = node.str('path');
  const sha256Value = node.str('sha256');
  const byteLength = node.get('byteLength');
  const contentType = node.str('contentType');
  if (path === null || !isServableAssetPath(path)) {
    return null;
  }
  if (sha256Value === null || !SHA256_RE.test(sha256Value)) {
    return null;
  }
  if (!isIntInRange(byteLength, 0, BUNDLE_MAX_ASSET_BYTES)) {
    return null;
  }
  if (contentType === null || contentType.length < 1) {
    return null;
  }
  const asset = new BundleAssetDef();
  asset.path = path;
  asset.sha256 = sha256Value;
  asset.byteLength = byteLength === null ? 0 : byteLength.n;
  asset.contentType = contentType;
  const brotli = node.get('brotliByteLength');
  if (isIntInRange(brotli, 0, BUNDLE_MAX_ASSET_BYTES)) {
    asset.brotliByteLength = brotli === null ? null : brotli.n;
  }
  const kind = node.get('kind');
  if (kind !== null && kind.kind === J.STR) {
    asset.kind = kind.s;
  }
  return asset;
}

function readRoute(node: J): BundleRouteDef | null {
  if (node.kind !== J.OBJ) {
    return null;
  }
  const pathname = node.str('pathname');
  if (pathname === null || pathname.length < 1 || pathname.length > 255) {
    return null;
  }
  const grants = readStringArray(node.get('grants'), 1, 64, BUNDLE_MAX_ROUTE_GRANTS);
  if (grants === null) {
    return null;
  }
  const route = new BundleRouteDef();
  route.pathname = pathname;
  route.grants = grants;
  if (node.has('optionalGrants')) {
    const optional = readStringArray(node.get('optionalGrants'), 1, 64, BUNDLE_MAX_ROUTE_GRANTS);
    if (optional === null) {
      return null;
    }
    route.optionalGrants = optional;
  }
  const ownNode = node.get('canOwnHostArea');
  route.canOwnHostArea = ownNode !== null && ownNode.kind === J.BOOL && ownNode.b;
  const acrossNode = node.get('canOwnHostAreaAcrossLayouts');
  route.canOwnHostAreaAcrossLayouts = acrossNode !== null && acrossNode.kind === J.BOOL && acrossNode.b;
  return route;
}

function readManifestNode(node: J): ManifestReadOutcome {
  const outcome = new ManifestReadOutcome();
  if (node.kind !== J.OBJ) {
    outcome.error = 'manifest must be an object';
    return outcome;
  }
  const schemaVersion = node.get('schemaVersion');
  const buildId = node.str('buildId');
  const minHost = node.get('minCompatibleRuntimeProtocolVersion');
  const runtime = node.get('runtimeProtocolVersion');
  const entrypoint = node.str('entrypoint');
  const totalBytes = node.get('totalBytes');
  const assetsNode = node.get('assets');
  if (!isIntInRange(schemaVersion, -2147483648, 2147483647)) {
    outcome.error = 'schemaVersion must be an integer';
    return outcome;
  }
  if (buildId === null || !SHA256_RE.test(buildId)) {
    outcome.error = 'buildId must be a sha256';
    return outcome;
  }
  if (!isIntInRange(minHost, 0, 2147483647) || !isIntInRange(runtime, 0, 2147483647)) {
    outcome.error = 'runtime protocol versions must be non-negative integers';
    return outcome;
  }
  if (entrypoint === null || !isServableAssetPath(entrypoint)) {
    outcome.error = 'entrypoint is not a servable asset path';
    return outcome;
  }
  if (!isIntInRange(totalBytes, 0, BUNDLE_MAX_TOTAL_BYTES)) {
    outcome.error = 'totalBytes out of range';
    return outcome;
  }
  if (assetsNode === null || assetsNode.kind !== J.ARR || assetsNode.a.length < 1 ||
    assetsNode.a.length > BUNDLE_MAX_ASSETS) {
    outcome.error = 'assets must be a non-empty array within limits';
    return outcome;
  }
  const assets: BundleAssetDef[] = [];
  let sum = 0;
  for (const item of assetsNode.a) {
    const asset = readAsset(item);
    if (asset === null) {
      outcome.error = 'asset entry is invalid';
      return outcome;
    }
    sum += asset.byteLength;
    assets.push(asset);
  }
  if (sum > BUNDLE_MAX_TOTAL_BYTES) {
    outcome.error = 'assets sum to more than the contract total';
    return outcome;
  }
  if (buildId !== computeBundleId(assets)) {
    outcome.error = 'buildId must be the content hash of the asset list';
    return outcome;
  }
  const manifest = new BundleManifest();
  manifest.schemaVersion = schemaVersion === null ? 0 : schemaVersion.n;
  manifest.buildId = buildId;
  manifest.minCompatibleRuntimeProtocolVersion = minHost === null ? 0 : minHost.n;
  manifest.runtimeProtocolVersion = runtime === null ? 0 : runtime.n;
  const pageVersionNode = node.get('pageVersion');
  if (pageVersionNode !== null) {
    if (!isIntInRange(pageVersionNode, 0, 2147483647)) {
      outcome.error = 'pageVersion must be a non-negative integer';
      return outcome;
    }
    manifest.pageVersion = pageVersionNode.n;
  }
  const desktopVersion = node.get('desktopVersion');
  if (desktopVersion !== null && desktopVersion.kind === J.STR && desktopVersion.s.length >= 1 &&
    desktopVersion.s.length <= 64) {
    manifest.desktopVersion = desktopVersion.s;
  }
  manifest.entrypoint = entrypoint;
  manifest.totalBytes = totalBytes === null ? 0 : totalBytes.n;
  manifest.assets = assets;
  if (node.has('routes')) {
    const routesNode = node.get('routes');
    if (routesNode === null || routesNode.kind !== J.ARR || routesNode.a.length > BUNDLE_MAX_ROUTES) {
      outcome.error = 'routes must be an array within limits';
      return outcome;
    }
    const routes: BundleRouteDef[] = [];
    for (const item of routesNode.a) {
      const route = readRoute(item);
      if (route === null) {
        outcome.error = 'route entry is invalid';
        return outcome;
      }
      routes.push(route);
    }
    manifest.routes = routes;
  }
  outcome.manifest = manifest;
  return outcome;
}

export function readBundleManifestText(text: string): BundleManifest | null {
  const node = J.parse(text);
  if (node === null) {
    return null;
  }
  const outcome = readManifestNode(node);
  return outcome.error.length === 0 ? outcome.manifest : null;
}

export function readBundleManifestReply(result: J): BundleManifestReply | null {
  if (!result.isObj()) {
    return null;
  }
  const manifestNode = result.get('manifest');
  const chunkNode = result.get('chunkBytes');
  if (manifestNode === null || !manifestNode.isObj()) {
    return null;
  }
  if (!isIntInRange(chunkNode, 1, BUNDLE_CHUNK_BYTES)) {
    return null;
  }
  const outcome = readManifestNode(manifestNode);
  if (outcome.error.length > 0 || outcome.manifest === null) {
    return null;
  }
  const reply = new BundleManifestReply();
  reply.manifest = outcome.manifest;
  reply.chunkBytes = chunkNode === null ? BUNDLE_CHUNK_BYTES : chunkNode.n;
  return reply;
}

function readWindowHeader(node: J): BundleChunkReply | null {
  const buildId = node.str('buildId');
  const path = node.str('path');
  const offset = node.get('offset');
  const assetByteLength = node.get('assetByteLength');
  const sha = node.str('sha256');
  const eof = node.get('eof');
  const dataBase64 = node.str('dataBase64');
  if (buildId === null || !SHA256_RE.test(buildId)) {
    return null;
  }
  if (path === null || !isServableAssetPath(path)) {
    return null;
  }
  if (!isIntInRange(offset, 0, BUNDLE_MAX_ASSET_BYTES)) {
    return null;
  }
  if (!isIntInRange(assetByteLength, 0, BUNDLE_MAX_ASSET_BYTES)) {
    return null;
  }
  if (sha === null || !SHA256_RE.test(sha)) {
    return null;
  }
  if (eof === null || eof.kind !== J.BOOL) {
    return null;
  }
  if (dataBase64 === null || dataBase64.length > BUNDLE_MAX_DATA_BASE64_LENGTH) {
    return null;
  }
  const reply = new BundleChunkReply();
  reply.buildId = buildId;
  reply.path = path;
  reply.offset = offset === null ? 0 : offset.n;
  reply.assetByteLength = assetByteLength === null ? 0 : assetByteLength.n;
  reply.sha256 = sha;
  reply.eof = eof.b;
  reply.dataBase64 = dataBase64;
  return reply;
}

export function readBundleChunkReply(result: J, windowBytes: number): BundleChunkReply | null {
  if (!result.isObj()) {
    return null;
  }
  const reply = readWindowHeader(result);
  if (reply === null) {
    return null;
  }
  const maxBase64 = Math.ceil(windowBytes / 3) * 4;
  if (reply.dataBase64.length > maxBase64) {
    return null;
  }
  return reply;
}

export function evaluateBundleCompat(status: BundleCompatStatus,
  manifest: BundleManifest | null): BundleCompatVerdict {
  const verdict = new BundleCompatVerdict();
  if (!status.capabilities.includes(MOBILE_WEB_BUNDLE_CAPABILITY)) {
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-unavailable';
    return verdict;
  }
  if (manifest === null) {
    verdict.kind = 'ok';
    verdict.manifestChecked = false;
    return verdict;
  }
  if (manifest.schemaVersion !== BUNDLE_SCHEMA_VERSION) {
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-shell-too-old';
    verdict.schemaVersion = manifest.schemaVersion;
    return verdict;
  }
  if (manifest.pageVersion < BUNDLE_PAGE_VERSION_FLOOR) {
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-incompatible';
    verdict.side = 'desktop';
    verdict.pageVersion = manifest.pageVersion;
    verdict.requiredPageVersion = BUNDLE_PAGE_VERSION_FLOOR;
    return verdict;
  }
  const hostProtocolVersion = status.protocolVersion ?? 0;
  if (hostProtocolVersion < manifest.minCompatibleRuntimeProtocolVersion) {
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-incompatible';
    verdict.side = 'desktop';
    verdict.hostProtocolVersion = hostProtocolVersion;
    verdict.requiredHostProtocolVersion = manifest.minCompatibleRuntimeProtocolVersion;
    return verdict;
  }
  const requiredBundle = status.minCompatibleMobileVersion ?? 0;
  if (manifest.runtimeProtocolVersion < requiredBundle) {
    verdict.kind = 'blocked';
    verdict.reason = 'bundle-incompatible';
    verdict.side = 'mobile';
    verdict.bundleRuntimeProtocolVersion = manifest.runtimeProtocolVersion;
    verdict.requiredBundleRuntimeProtocolVersion = requiredBundle;
    return verdict;
  }
  verdict.kind = 'ok';
  verdict.manifestChecked = true;
  return verdict;
}

export class BundleStoreAsset {
  filePath: string = '';
  contentType: string = '';
}

export class BundleGeneration {
  buildId: string = '';
  directory: string = '';
  manifest: BundleManifest = new BundleManifest();
  entries: Map<string, BundleStoreAsset> = new Map<string, BundleStoreAsset>();
}

function ensureDir(path: string): void {
  try {
    if (!fileIo.accessSync(path)) {
      fileIo.mkdirSync(path, true);
    }
  } catch (e) {
    // Concurrent creation is fine; later writes still surface real failures.
  }
}

function writeFileBytes(path: string, bytes: Uint8Array): void {
  const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC |
    fileIo.OpenMode.WRITE_ONLY);
  try {
    let written = 0;
    const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    while (written < bytes.byteLength) {
      const n = fileIo.writeSync(file.fd, buffer, { offset: written, length: bytes.byteLength - written });
      if (n <= 0) {
        throw new Error('generation write failed');
      }
      written += n;
    }
  } finally {
    fileIo.closeSync(file);
  }
}

export function readFileBytes(path: string): Uint8Array | null {
  try {
    const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
    try {
      const stat = fileIo.statSync(file.fd);
      const size = stat.size;
      const buffer = new ArrayBuffer(size);
      let read = 0;
      while (read < size) {
        const n = fileIo.readSync(file.fd, buffer, { offset: read, length: size - read });
        if (n <= 0) {
          break;
        }
        read += n;
      }
      return new Uint8Array(buffer, 0, read);
    } finally {
      fileIo.closeSync(file);
    }
  } catch (e) {
    return null;
  }
}

function writeTextFile(path: string, text: string): void {
  writeFileBytes(path, utf8Encode(text));
}

function removeTree(path: string): void {
  try {
    if (!fileIo.accessSync(path)) {
      return;
    }
    const stat = fileIo.statSync(path);
    if (stat.isDirectory()) {
      const names = fileIo.listFileSync(path);
      for (const name of names) {
        removeTree(path + '/' + name);
      }
      fileIo.rmdirSync(path);
    } else {
      fileIo.unlinkSync(path);
    }
  } catch (e) {
    // Pruning is best effort.
  }
}

function hostKey(hostId: string): string {
  return hexEncode(sha256(utf8Encode(hostId))).substring(0, 32);
}

export class BundleStore {
  private readonly root: string;

  constructor(filesDir: string) {
    this.root = filesDir + '/orca-mobile-web';
    ensureDir(this.root);
  }

  deleteHostCache(hostId: string): void {
    removeTree(this.hostDir(hostId));
  }

  hostDir(hostId: string): string {
    return this.root + '/hosts/' + hostKey(hostId);
  }

  generationDir(hostId: string, buildId: string): string {
    return this.hostDir(hostId) + '/generations/' + buildId;
  }

  loadGeneration(hostId: string, buildId?: string): BundleGeneration | null {
    if (buildId !== undefined) {
      const dir = this.generationDir(hostId, buildId);
      return this.loadGenerationFromDir(dir);
    }
    const generationsDir = this.hostDir(hostId) + '/generations';
    let names: string[] = [];
    try {
      if (!fileIo.accessSync(generationsDir)) {
        return null;
      }
      names = fileIo.listFileSync(generationsDir);
    } catch (e) {
      return null;
    }
    names.sort((a: string, b: string): number => compareCodeUnits(b, a));
    for (const name of names) {
      if (!SHA256_RE.test(name)) {
        continue;
      }
      const generation = this.loadGenerationFromDir(generationsDir + '/' + name);
      if (generation !== null) {
        return generation;
      }
    }
    return null;
  }

  loadGenerationFromDir(dir: string): BundleGeneration | null {
    const manifestBytes = readFileBytes(dir + '/' + BUNDLE_MANIFEST_NAME);
    if (manifestBytes === null) {
      return null;
    }
    const manifest = readBundleManifestText(utf8Decode(manifestBytes));
    if (manifest === null) {
      return null;
    }
    const generation = new BundleGeneration();
    generation.buildId = manifest.buildId;
    generation.directory = dir;
    generation.manifest = manifest;
    for (const asset of manifest.assets) {
      if (!isServableAssetPath(asset.path) || !isServableContentType(asset.contentType)) {
        return null;
      }
      if (asset.path === BUNDLE_MANIFEST_NAME) {
        return null;
      }
      const entry = new BundleStoreAsset();
      entry.filePath = dir + '/' + asset.path;
      entry.contentType = asset.contentType;
      generation.entries.set('/' + asset.path, entry);
    }
    const document = generation.entries.get('/' + manifest.entrypoint);
    if (document === undefined) {
      return null;
    }
    generation.entries.delete('/' + manifest.entrypoint);
    generation.entries.set('/', document);
    const manifestAsset = new BundleStoreAsset();
    manifestAsset.filePath = dir + '/' + BUNDLE_MANIFEST_NAME;
    manifestAsset.contentType = 'application/json';
    generation.entries.set('/' + BUNDLE_MANIFEST_NAME, manifestAsset);
    return generation;
  }

  verifyGeneration(hostId: string, manifest: BundleManifest): boolean {
    const dir = this.generationDir(hostId, manifest.buildId);
    const generation = this.loadGenerationFromDir(dir);
    if (generation === null || generation.manifest.buildId !== manifest.buildId) {
      return false;
    }
    const wanted = shellDownloadedAssets(manifest);
    for (const asset of wanted) {
      const entry = generation.entries.get('/' + asset.path);
      if (entry === undefined) {
        return false;
      }
      const bytes = readFileBytes(entry.filePath);
      if (bytes === null || bytes.byteLength !== asset.byteLength) {
        return false;
      }
      if (hexEncode(sha256(bytes)) !== asset.sha256) {
        return false;
      }
    }
    return true;
  }

  activate(hostId: string, manifest: BundleManifest, assets: Map<string, Uint8Array>): BundleGeneration | null {
    const hostDir = this.hostDir(hostId);
    const generationsDir = hostDir + '/generations';
    ensureDir(hostDir);
    ensureDir(generationsDir);
    const target = generationsDir + '/' + manifest.buildId;
    const staging = generationsDir + '/staging-' + manifest.buildId + '-' +
      hexEncode(randomBytes(6));
    removeTree(staging);
    ensureDir(staging);
    try {
      for (const asset of shellDownloadedAssets(manifest)) {
        const bytes = assets.get(asset.path);
        if (bytes === undefined) {
          removeTree(staging);
          return null;
        }
        const targetPath = staging + '/' + asset.path;
        const lastSlash = targetPath.lastIndexOf('/');
        if (lastSlash > 0) {
          ensureDir(targetPath.substring(0, lastSlash));
        }
        writeFileBytes(targetPath, bytes);
      }
      const manifestAssets: J[] = [];
      for (const asset of manifest.assets) {
        const map = new Map<string, J>();
        map.set('path', J.vStr(asset.path));
        map.set('sha256', J.vStr(asset.sha256));
        map.set('byteLength', J.vNum(asset.byteLength));
        map.set('contentType', J.vStr(asset.contentType));
        if (asset.brotliByteLength !== null) {
          map.set('brotliByteLength', J.vNum(asset.brotliByteLength));
        }
        if (asset.kind !== null) {
          map.set('kind', J.vStr(asset.kind));
        }
        manifestAssets.push(J.vObj(map));
      }
      const manifestMap = new Map<string, J>();
      manifestMap.set('schemaVersion', J.vNum(manifest.schemaVersion));
      manifestMap.set('buildId', J.vStr(manifest.buildId));
      manifestMap.set('minCompatibleRuntimeProtocolVersion',
        J.vNum(manifest.minCompatibleRuntimeProtocolVersion));
      manifestMap.set('runtimeProtocolVersion', J.vNum(manifest.runtimeProtocolVersion));
      manifestMap.set('pageVersion', J.vNum(manifest.pageVersion));
      if (manifest.desktopVersion !== null) {
        manifestMap.set('desktopVersion', J.vStr(manifest.desktopVersion));
      }
      manifestMap.set('entrypoint', J.vStr(manifest.entrypoint));
      manifestMap.set('totalBytes', J.vNum(manifest.totalBytes));
      manifestMap.set('assets', J.vArr(manifestAssets));
      if (manifest.routes !== null) {
        const routeItems: J[] = [];
        for (const route of manifest.routes) {
          const routeMap = new Map<string, J>();
          routeMap.set('pathname', J.vStr(route.pathname));
          routeMap.set('grants', J.vArr(route.grants.map((g: string): J => J.vStr(g))));
          if (route.optionalGrants.length > 0) {
            routeMap.set('optionalGrants',
              J.vArr(route.optionalGrants.map((g: string): J => J.vStr(g))));
          }
          if (route.canOwnHostArea) {
            routeMap.set('canOwnHostArea', J.vBool(true));
          }
          if (route.canOwnHostAreaAcrossLayouts) {
            routeMap.set('canOwnHostAreaAcrossLayouts', J.vBool(true));
          }
          routeItems.push(J.vObj(routeMap));
        }
        manifestMap.set('routes', J.vArr(routeItems));
      }
      writeTextFile(staging + '/' + BUNDLE_MANIFEST_NAME, J.vObj(manifestMap).text());
      if (fileIo.accessSync(target)) {
        removeTree(staging);
      } else {
        try {
          fileIo.renameSync(staging, target);
        } catch (e) {
          removeTree(staging);
          if (!fileIo.accessSync(target)) {
            return null;
          }
        }
      }
      this.prune(generationsDir, manifest.buildId);
      return this.loadGenerationFromDir(target);
    } catch (e) {
      removeTree(staging);
      return null;
    }
  }

  private prune(generationsDir: string, keepBuildId: string): void {
    const names = oldestFirst(generationsDir);
    const removable: string[] = [];
    for (const name of names) {
      if (name === keepBuildId) {
        continue;
      }
      if (name.startsWith('staging-')) {
        removeTree(generationsDir + '/' + name);
        continue;
      }
      if (!SHA256_RE.test(name)) {
        continue;
      }
      removable.push(name);
    }
    // Keep exactly one activated generation so the active build is unambiguous.
    while (removable.length > 0) {
      const victim = removable.shift();
      if (victim !== undefined) {
        removeTree(generationsDir + '/' + victim);
      }
    }
  }
}

function oldestFirst(generationsDir: string): string[] {
  try {
    return fileIo.listFileSync(generationsDir);
  } catch (e) {
    return [];
  }
}
