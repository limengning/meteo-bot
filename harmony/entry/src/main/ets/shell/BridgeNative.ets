import { J } from '../core/Json';
import {
  BRIDGE_MAX_EXTERNAL_LINK_CHARS,
  BRIDGE_NATIVE_VERB_NAMES,
  PAGE_STORAGE_MAX_KEY_CHARS
} from './BridgeRouting';
import { BridgeNativeVerbRefusedError } from './BridgeTypes';

export const BUNDLE_TEST_MEDIA_MAX_SOURCE_BYTES: number = 18_874_368;
export const BRIDGE_MEDIA_READ_MAX_BYTES: number = 393_216;
export const BRIDGE_CLIPBOARD_IMAGE_CHUNK_BASE64_CHARS: number = 524_288;
export const BRIDGE_AUDIO_RING_MAX_BYTES: number = 160_000;
export const BRIDGE_AUDIO_READ_MAX_BASE64_CHARS: number = 213_336;
export const BRIDGE_AUDIO_MIN_SAMPLE_RATE: number = 8_000;
export const BRIDGE_AUDIO_MAX_SAMPLE_RATE: number = 48_000;
export const BRIDGE_SPEECH_VERB: string = 'native.speech.act';
export const BRIDGE_STORE_VERB: string = 'native.store.rows';
export const BRIDGE_SHARED_AGENTS_VERB: string = 'native.sharedagents.act';
export const BRIDGE_DIRECT_PAIRINGS_VERB: string = 'native.pairings.installations';
export const BRIDGE_STORE_MAX_KEYS: number = 64;

export const BRIDGE_NATIVE_REFUSAL_CODES: string[] = [
  'native_verb_unknown',
  'native_verb_ungranted',
  'native_verb_params',
  'native_verb_result',
  'native_verb_out_of_scope',
  'native_verb_failed',
  'native_media_handle_unknown',
  'native_media_range',
  'native_media_handle_cap',
  'native_media_too_large',
  'native_media_permission_denied',
  'native_verb_not_a_stream',
  'native_audio_not_capturing',
  'native_pdf_no_viewer',
  'native_document_no_viewer',
  'native_pdf_host_outdated',
  'native_file_host_outdated',
  'native_image_permission_denied'
];

const MAX_SAFE_INTEGER_VALUE: number = 9_007_199_254_740_991;
const MAX_INT: number = MAX_SAFE_INTEGER_VALUE;
const MIME_PATTERN: RegExp = /^[a-z0-9][a-z0-9!#$&^_.+-]*\/[a-z0-9][a-z0-9!#$&^_.+-]*$/i;
const BASE64_PATTERN: RegExp = /^[A-Za-z0-9+/]*={0,2}$/;
const CHAT_ATTACHMENT_PATH_PATTERN: RegExp =
  /^(?:\/|[a-z]:[\\/]|\\\\)/i;
const CHAT_ATTACHMENT_DIR_PATTERN: RegExp =
  /(?:^|[\\/])agent-session-attachments[\\/][0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}[\\/][^\\/]+$/i;
const EXECUTION_HOST_PATTERN: RegExp = /^runtime:.+$/s;
const HTTPS_URL_PATTERN: RegExp = /^https:\/\/[^\s/?#]+[^\s]*$/i;

const MEDIA_MIME_MAP: Map<string, string> = new Map<string, string>([
  ['.mp3', 'audio/mpeg'],
  ['.wav', 'audio/wav'],
  ['.m4a', 'audio/mp4'],
  ['.aac', 'audio/aac'],
  ['.ogg', 'audio/ogg'],
  ['.oga', 'audio/ogg'],
  ['.flac', 'audio/flac'],
  ['.opus', 'audio/ogg'],
  ['.mp4', 'video/mp4'],
  ['.m4v', 'video/mp4'],
  ['.mov', 'video/quicktime'],
  ['.webm', 'video/webm'],
  ['.pdf', 'application/pdf'],
  ['.doc', 'application/msword'],
  ['.docx', 'application/vnd.openxmlformats-officedocument.wordprocessingml.document'],
  ['.ppt', 'application/vnd.ms-powerpoint'],
  ['.pptx', 'application/vnd.openxmlformats-officedocument.presentationml.presentation'],
  ['.xls', 'application/vnd.ms-excel'],
  ['.xlsx', 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet']
]);

const OFFICE_MIMES: string[] = [
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'
];

const RASTER_IMAGE_MIMES: string[] = [
  'image/apng',
  'image/bmp',
  'image/gif',
  'image/ico',
  'image/jpeg',
  'image/jpg',
  'image/pjpeg',
  'image/png',
  'image/vnd.microsoft.icon',
  'image/webp',
  'image/x-bmp',
  'image/x-icon',
  'image/x-ms-bmp'
];

const MEDIA_SOURCES: string[] = ['library', 'files', 'clipboard'];
const AUDIO_PERMISSIONS: string[] = ['granted', 'denied', 'undetermined'];
const AUDIO_INTERRUPTIONS: string[] = ['began', 'ended', 'blocked'];
const SPEECH_STATUSES: string[] = ['ready', 'needs-download', 'busy', 'unsupported'];
const SPEECH_FAILURES: string[] = ['unsupported', 'needs-download', 'permission-denied', 'busy', 'failed'];
const DICTATION_PREFERENCES: string[] = ['automatic', 'phone', 'computer'];
const IMAGE_OPERATIONS: string[] = ['copy', 'save', 'share'];
const STORE_TABLES: string[] = ['cache', 'draft'];
const STORE_WRITE_REFUSALS: string[] = ['too-large', 'over-cap', 'unavailable'];
const MEDIA_SKIP_REASONS: string[] = ['native_media_too_large', 'unreadable'];
const DESKTOP_BOUND_VERBS: string[] = [
  'native.pdf.view',
  'native.document.view',
  'native.file.share',
  'native.video.save'
];

export function mobileFileMediaMime(path: string): string | null {
  const parts = path.split(/[\\/]/);
  const name = parts.length > 0 ? parts[parts.length - 1] : '';
  const dot = name.lastIndexOf('.');
  if (dot <= 0) {
    return null;
  }
  const mime = MEDIA_MIME_MAP.get(name.substring(dot).toLowerCase());
  return mime === undefined ? null : mime;
}

export function isSafeBridgeRelativePath(relativePath: string): boolean {
  if (relativePath.length === 0 || relativePath.includes('\0') ||
    relativePath.startsWith('/') || /^[a-zA-Z]:[\\/]/.test(relativePath)) {
    return false;
  }
  const parts = relativePath.split('\\').join('/').split('/');
  for (let i = 0; i < parts.length; i++) {
    const part = parts[i];
    if (part === '' || part === '.' || part === '..') {
      return false;
    }
  }
  return true;
}

export function isChatAttachmentStorePath(path: string): boolean {
  if (!CHAT_ATTACHMENT_PATH_PATTERN.test(path) || !CHAT_ATTACHMENT_DIR_PATTERN.test(path)) {
    return false;
  }
  const parts = path.split(/[\\/]/);
  return parts.length > 0 && parts[parts.length - 1] !== '.upload.part';
}

export function isBridgeNativeMethod(method: string): boolean {
  return method.startsWith('native.');
}

export function readBridgeNativeVerb(method: string): string | null {
  return BRIDGE_NATIVE_VERB_NAMES.includes(method) ? method : null;
}

export function isPhoneOnlyNativeVerb(method: string): boolean {
  const verb = readBridgeNativeVerb(method);
  return verb !== null && !DESKTOP_BOUND_VERBS.includes(verb);
}

export function readShellRefusalCode(error: Object | null | undefined): string | null {
  if (error instanceof BridgeNativeVerbRefusedError) {
    return BRIDGE_NATIVE_REFUSAL_CODES.includes(error.code) ? error.code : null;
  }
  return null;
}

function onlyKeys(v: J | null, allowed: string[]): boolean {
  if (v === null || v.kind !== J.OBJ) {
    return false;
  }
  let ok = true;
  v.o.forEach((_value: J, key: string) => {
    if (!allowed.includes(key)) {
      ok = false;
    }
  });
  return ok;
}

function isStrIn(v: J | null, min: number, max: number): boolean {
  return v !== null && v.kind === J.STR && v.s.length >= min && v.s.length <= max;
}

function isBool(v: J | null): boolean {
  return v !== null && v.kind === J.BOOL;
}

function isIntBetween(v: J | null, min: number, max: number): boolean {
  if (v === null || v.kind !== J.NUM) {
    return false;
  }
  const n = v.n;
  if (!isFinite(n) || Math.floor(n) !== n || Math.abs(n) > MAX_SAFE_INTEGER_VALUE) {
    return false;
  }
  return n >= min && n <= max;
}

function isNonNegativeInt(v: J | null): boolean {
  return isIntBetween(v, 0, MAX_INT);
}

function isEnumStr(v: J | null, values: string[]): boolean {
  return v !== null && v.kind === J.STR && values.includes(v.s);
}

function isNullableStrIn(v: J | null, min: number, max: number): boolean {
  return v !== null && (v.kind === J.NULL || isStrIn(v, min, max));
}

function isNullableEnum(v: J | null, values: string[]): boolean {
  return v !== null && (v.kind === J.NULL || isEnumStr(v, values));
}

function hasValidOptional(v: J, key: string, check: (field: J | null) => boolean): boolean {
  if (!v.has(key)) {
    return true;
  }
  return check(v.get(key));
}

function isBase64Text(v: J | null, maxChars: number): boolean {
  return v !== null && v.kind === J.STR && v.s.length <= maxChars && BASE64_PATTERN.test(v.s);
}

function isMediaHandle(v: J | null): boolean {
  return isStrIn(v, 1, 64);
}

function isStrictMime(v: J | null): boolean {
  return v !== null && v.kind === J.STR && v.s.length <= 128 && MIME_PATTERN.test(v.s);
}

function normalizeRasterMime(mime: string): string {
  const semi = mime.indexOf(';');
  const head = semi >= 0 ? mime.substring(0, semi) : mime;
  const normalized = head.trim().toLowerCase();
  return normalized.length > 0 ? normalized : '';
}

function isKnownRasterMime(v: J | null): boolean {
  if (v === null || v.kind !== J.STR || v.s.length > 128) {
    return false;
  }
  return RASTER_IMAGE_MIMES.includes(normalizeRasterMime(v.s));
}

function isExecutionHost(v: J | null): boolean {
  return v !== null && v.kind === J.STR && EXECUTION_HOST_PATTERN.test(v.s);
}

function isOfficeDocumentMime(mime: string | null): boolean {
  return mime !== null && OFFICE_MIMES.includes(mime);
}

function isClipboardWriteParams(p: J): boolean {
  if (!onlyKeys(p, ['mime', 'value']) || p.str('mime') !== 'text') {
    return false;
  }
  const value = p.get('value');
  return value !== null && value.kind === J.STR;
}

function isClipboardReadParams(p: J): boolean {
  return onlyKeys(p, ['mime']) && p.str('mime') === 'text';
}

function isMediaItem(v: J | null): boolean {
  if (!onlyKeys(v, ['handle', 'mime', 'byteLength', 'width', 'height'])) {
    return false;
  }
  const item = v as J;
  if (!isMediaHandle(item.get('handle')) || !isStrictMime(item.get('mime')) ||
    !isIntBetween(item.get('byteLength'), 0, BUNDLE_TEST_MEDIA_MAX_SOURCE_BYTES)) {
    return false;
  }
  if (!hasValidOptional(item, 'width', (f: J | null): boolean => isIntBetween(f, 1, MAX_INT))) {
    return false;
  }
  return hasValidOptional(item, 'height', (f: J | null): boolean => isIntBetween(f, 1, MAX_INT));
}

function isMediaPickParams(p: J): boolean {
  return onlyKeys(p, ['source', 'multiple']) && isEnumStr(p.get('source'), MEDIA_SOURCES) &&
    isBool(p.get('multiple'));
}

function isMediaReadParams(p: J): boolean {
  return onlyKeys(p, ['handle', 'offset', 'length']) && isMediaHandle(p.get('handle')) &&
    isIntBetween(p.get('offset'), 0, BUNDLE_TEST_MEDIA_MAX_SOURCE_BYTES) &&
    isIntBetween(p.get('length'), 1, BRIDGE_MEDIA_READ_MAX_BYTES);
}

function isMediaReleaseParams(p: J): boolean {
  return onlyKeys(p, ['handle']) && isMediaHandle(p.get('handle'));
}

function isMediaSkippedParams(p: J): boolean {
  return onlyKeys(p, []);
}

function isAudioStartParams(p: J): boolean {
  return onlyKeys(p, ['sampleRate']) &&
    isIntBetween(p.get('sampleRate'), BRIDGE_AUDIO_MIN_SAMPLE_RATE, BRIDGE_AUDIO_MAX_SAMPLE_RATE);
}

function isAudioReadParams(p: J): boolean {
  return onlyKeys(p, ['maxBytes']) && isIntBetween(p.get('maxBytes'), 1, BRIDGE_AUDIO_RING_MAX_BYTES);
}

function isAudioStopParams(p: J): boolean {
  return onlyKeys(p, []);
}

function isStorageReadParams(p: J): boolean {
  return onlyKeys(p, ['key']) && isStrIn(p.get('key'), 1, PAGE_STORAGE_MAX_KEY_CHARS);
}

function isOpenAttachmentParams(p: J, kind: string): boolean {
  if (!onlyKeys(p, ['action', 'attachmentPath', 'executionHost']) || p.str('action') !== 'open') {
    return false;
  }
  const path = p.get('attachmentPath');
  if (path === null || path.kind !== J.STR || !isChatAttachmentStorePath(path.s)) {
    return false;
  }
  const mime = mobileFileMediaMime(path.s);
  const typeOk = kind === 'pdf' ? mime === 'application/pdf' : isOfficeDocumentMime(mime);
  if (!typeOk) {
    return false;
  }
  return hasValidOptional(p, 'executionHost', isExecutionHost);
}

function isPdfViewParams(p: J): boolean {
  if (p.str('action') === 'cancel') {
    return onlyKeys(p, ['action']);
  }
  if (p.str('action') !== 'open') {
    return false;
  }
  if (p.has('attachmentPath')) {
    return isOpenAttachmentParams(p, 'pdf');
  }
  if (!onlyKeys(p, ['action', 'worktreeId', 'relativePath', 'executionHost'])) {
    return false;
  }
  const rel = p.get('relativePath');
  if (!isStrIn(p.get('worktreeId'), 1, MAX_INT) || rel === null || rel.kind !== J.STR) {
    return false;
  }
  if (mobileFileMediaMime(rel.s) !== 'application/pdf') {
    return false;
  }
  return hasValidOptional(p, 'executionHost', isExecutionHost);
}

function isDocumentViewParams(p: J): boolean {
  if (p.str('action') === 'cancel') {
    return onlyKeys(p, ['action']);
  }
  if (p.str('action') !== 'open') {
    return false;
  }
  if (p.has('attachmentPath')) {
    return isOpenAttachmentParams(p, 'office');
  }
  if (!onlyKeys(p, ['action', 'worktreeId', 'relativePath', 'executionHost'])) {
    return false;
  }
  const rel = p.get('relativePath');
  if (!isStrIn(p.get('worktreeId'), 1, MAX_INT) || rel === null || rel.kind !== J.STR) {
    return false;
  }
  if (!isSafeBridgeRelativePath(rel.s) || !isOfficeDocumentMime(mobileFileMediaMime(rel.s))) {
    return false;
  }
  return hasValidOptional(p, 'executionHost', isExecutionHost);
}

function isFileShareParams(p: J): boolean {
  if (p.str('action') === 'cancel') {
    return onlyKeys(p, ['action']);
  }
  if (p.str('action') !== 'open') {
    return false;
  }
  if (!onlyKeys(p, ['action', 'worktreeId', 'relativePath', 'executionHost'])) {
    return false;
  }
  if (!isStrIn(p.get('worktreeId'), 1, MAX_INT) || !isStrIn(p.get('relativePath'), 1, MAX_INT)) {
    return false;
  }
  return hasValidOptional(p, 'executionHost', isExecutionHost);
}

function isVideoSaveParams(p: J): boolean {
  if (p.str('action') === 'cancel') {
    return onlyKeys(p, ['action']);
  }
  if (p.str('action') !== 'open') {
    return false;
  }
  if (!onlyKeys(p, ['action', 'worktreeId', 'relativePath', 'executionHost'])) {
    return false;
  }
  const rel = p.get('relativePath');
  if (!isStrIn(p.get('worktreeId'), 1, MAX_INT) || rel === null || rel.kind !== J.STR) {
    return false;
  }
  if (!isSafeBridgeRelativePath(rel.s)) {
    return false;
  }
  const mime = mobileFileMediaMime(rel.s);
  if (mime === null || !mime.startsWith('video/')) {
    return false;
  }
  return hasValidOptional(p, 'executionHost', isExecutionHost);
}

function isImageStageParams(p: J): boolean {
  if (!onlyKeys(p, ['action', 'offset', 'base64'])) {
    return false;
  }
  const base64 = p.get('base64');
  if (base64 === null || base64.kind !== J.STR) {
    return false;
  }
  return isIntBetween(p.get('offset'), 0, BUNDLE_TEST_MEDIA_MAX_SOURCE_BYTES) &&
    base64.s.length >= 1 && base64.s.length <= BRIDGE_CLIPBOARD_IMAGE_CHUNK_BASE64_CHARS &&
    BASE64_PATTERN.test(base64.s);
}

function isImageSource(v: J | null): boolean {
  if (v === null || v.kind !== J.OBJ) {
    return false;
  }
  const kind = v.str('kind');
  if (kind === 'staged') {
    return onlyKeys(v, ['kind', 'mime', 'byteLength']) && isKnownRasterMime(v.get('mime')) &&
      isIntBetween(v.get('byteLength'), 1, BUNDLE_TEST_MEDIA_MAX_SOURCE_BYTES);
  }
  if (kind === 'url') {
    if (!onlyKeys(v, ['kind', 'url'])) {
      return false;
    }
    const url = v.get('url');
    return url !== null && url.kind === J.STR && HTTPS_URL_PATTERN.test(url.s);
  }
  return false;
}

function isImageRunParams(p: J): boolean {
  return onlyKeys(p, ['action', 'operation', 'source']) &&
    isEnumStr(p.get('operation'), IMAGE_OPERATIONS) && isImageSource(p.get('source'));
}

function isImageParams(p: J): boolean {
  const action = p.str('action');
  if (action === 'stage') {
    return isImageStageParams(p);
  }
  if (action === 'run') {
    return isImageRunParams(p);
  }
  return false;
}

function isSpeechParams(p: J): boolean {
  const action = p.str('action');
  if (action === 'status' || action === 'start') {
    return onlyKeys(p, ['action', 'locale']) && isStrIn(p.get('locale'), 1, 35);
  }
  if (action === 'read' || action === 'finish' || action === 'cancel') {
    return onlyKeys(p, ['action']);
  }
  return false;
}

function isStoreKey(v: J | null): boolean {
  return isStrIn(v, 1, 512);
}

function isStoreRowOp(v: J | null): boolean {
  if (!onlyKeys(v, ['key', 'value'])) {
    return false;
  }
  const op = v as J;
  if (!isStoreKey(op.get('key'))) {
    return false;
  }
  const value = op.get('value');
  return value !== null && (value.kind === J.NULL || value.kind === J.STR);
}

function isStoreParams(p: J): boolean {
  const action = p.str('action');
  if (action === 'read') {
    if (!onlyKeys(p, ['action', 'table', 'keys']) || !isEnumStr(p.get('table'), STORE_TABLES)) {
      return false;
    }
    const keys = p.get('keys');
    if (keys === null || keys.kind !== J.ARR || keys.a.length < 1 || keys.a.length > BRIDGE_STORE_MAX_KEYS) {
      return false;
    }
    for (let i = 0; i < keys.a.length; i++) {
      if (!isStoreKey(keys.a[i])) {
        return false;
      }
    }
    return true;
  }
  if (action === 'write') {
    if (!onlyKeys(p, ['action', 'table', 'ops']) || !isEnumStr(p.get('table'), STORE_TABLES)) {
      return false;
    }
    const ops = p.get('ops');
    if (ops === null || ops.kind !== J.ARR || ops.a.length < 1 || ops.a.length > BRIDGE_STORE_MAX_KEYS) {
      return false;
    }
    for (let i = 0; i < ops.a.length; i++) {
      if (!isStoreRowOp(ops.a[i])) {
        return false;
      }
    }
    return true;
  }
  return false;
}

function isSharedAgentsParams(p: J): boolean {
  return onlyKeys(p, ['action', 'environmentId', 'clientMessageId']) &&
    p.str('action') === 'sendAgain' && isStrIn(p.get('environmentId'), 1, 128) &&
    isStrIn(p.get('clientMessageId'), 1, 128);
}

function isDirectPairingsParams(p: J): boolean {
  return onlyKeys(p, []);
}

function isA11yAnnounceParams(p: J): boolean {
  return onlyKeys(p, ['message']) && isStrIn(p.get('message'), 1, 500);
}

function isLinkOpenParams(p: J): boolean {
  return onlyKeys(p, ['url']) && isStrIn(p.get('url'), 1, BRIDGE_MAX_EXTERNAL_LINK_CHARS);
}

export function isValidBridgeNativeParams(verb: string, params: J): boolean {
  if (params.kind !== J.OBJ) {
    return false;
  }
  if (verb === 'native.clipboard.write') {
    return isClipboardWriteParams(params);
  }
  if (verb === 'native.clipboard.read') {
    return isClipboardReadParams(params);
  }
  if (verb === 'native.media.pick') {
    return isMediaPickParams(params);
  }
  if (verb === 'native.media.read') {
    return isMediaReadParams(params);
  }
  if (verb === 'native.media.release' || verb === 'native.media.name') {
    return isMediaReleaseParams(params);
  }
  if (verb === 'native.media.skipped') {
    return isMediaSkippedParams(params);
  }
  if (verb === 'native.audio.start') {
    return isAudioStartParams(params);
  }
  if (verb === 'native.audio.read') {
    return isAudioReadParams(params);
  }
  if (verb === 'native.audio.stop') {
    return isAudioStopParams(params);
  }
  if (verb === 'native.storage.read') {
    return isStorageReadParams(params);
  }
  if (verb === 'native.pdf.view') {
    return isPdfViewParams(params);
  }
  if (verb === 'native.document.view') {
    return isDocumentViewParams(params);
  }
  if (verb === 'native.file.share') {
    return isFileShareParams(params);
  }
  if (verb === 'native.video.save') {
    return isVideoSaveParams(params);
  }
  if (verb === 'native.image.act') {
    return isImageParams(params);
  }
  if (verb === BRIDGE_SPEECH_VERB) {
    return isSpeechParams(params);
  }
  if (verb === BRIDGE_STORE_VERB) {
    return isStoreParams(params);
  }
  if (verb === 'native.a11y.announce') {
    return isA11yAnnounceParams(params);
  }
  if (verb === 'native.link.open') {
    return isLinkOpenParams(params);
  }
  if (verb === BRIDGE_SHARED_AGENTS_VERB) {
    return isSharedAgentsParams(params);
  }
  if (verb === BRIDGE_DIRECT_PAIRINGS_VERB) {
    return isDirectPairingsParams(params);
  }
  return false;
}

function asJ(v: J | null): J {
  return v as J;
}

function isClipboardWriteResult(v: J | null): boolean {
  return onlyKeys(v, ['written']) && isBool(asJ(v).get('written'));
}

function isClipboardReadResult(v: J | null): boolean {
  if (!onlyKeys(v, ['value'])) {
    return false;
  }
  const value = asJ(v).get('value');
  return value !== null && value.kind === J.STR;
}

function isMediaPickResult(v: J | null): boolean {
  if (!onlyKeys(v, ['items'])) {
    return false;
  }
  const items = asJ(v).get('items');
  if (items === null || items.kind !== J.ARR || items.a.length > 8) {
    return false;
  }
  for (let i = 0; i < items.a.length; i++) {
    if (!isMediaItem(items.a[i])) {
      return false;
    }
  }
  return true;
}

function isMediaReadResult(v: J | null): boolean {
  return onlyKeys(v, ['base64', 'eof']) &&
    isBase64Text(asJ(v).get('base64'), BRIDGE_CLIPBOARD_IMAGE_CHUNK_BASE64_CHARS) &&
    isBool(asJ(v).get('eof'));
}

function isMediaReleaseResult(v: J | null): boolean {
  return onlyKeys(v, ['released']) && isBool(asJ(v).get('released'));
}

function isMediaNameResult(v: J | null): boolean {
  return onlyKeys(v, ['name']) && isNullableStrIn(asJ(v).get('name'), 1, 255);
}

function isMediaSkippedResult(v: J | null): boolean {
  return onlyKeys(v, ['count', 'reason']) && isIntBetween(asJ(v).get('count'), 0, 8) &&
    isNullableEnum(asJ(v).get('reason'), MEDIA_SKIP_REASONS);
}

function isAudioStartResult(v: J | null): boolean {
  return onlyKeys(v, ['started', 'sampleRate', 'permission']) && isBool(asJ(v).get('started')) &&
    isIntBetween(asJ(v).get('sampleRate'), BRIDGE_AUDIO_MIN_SAMPLE_RATE, BRIDGE_AUDIO_MAX_SAMPLE_RATE) &&
    isEnumStr(asJ(v).get('permission'), AUDIO_PERMISSIONS);
}

function isAudioReadResult(v: J | null): boolean {
  return onlyKeys(v, ['base64', 'droppedBytes', 'recording', 'interruption']) &&
    isBase64Text(asJ(v).get('base64'), BRIDGE_AUDIO_READ_MAX_BASE64_CHARS) &&
    isNonNegativeInt(asJ(v).get('droppedBytes')) && isBool(asJ(v).get('recording')) &&
    isNullableEnum(asJ(v).get('interruption'), AUDIO_INTERRUPTIONS);
}

function isStorageReadResult(v: J | null): boolean {
  if (!onlyKeys(v, ['value'])) {
    return false;
  }
  const value = asJ(v).get('value');
  return value !== null && (value.kind === J.NULL || value.kind === J.STR);
}

function isEmptyObjectResult(v: J | null): boolean {
  return onlyKeys(v, []);
}

function isSpeechStatusResult(v: J | null): boolean {
  return onlyKeys(v, ['status', 'locale', 'preference']) &&
    isEnumStr(asJ(v).get('status'), SPEECH_STATUSES) &&
    isNullableStrIn(asJ(v).get('locale'), 1, 35) &&
    isEnumStr(asJ(v).get('preference'), DICTATION_PREFERENCES);
}

function isSpeechStartResult(v: J | null): boolean {
  return onlyKeys(v, ['started', 'locale', 'reason']) && isBool(asJ(v).get('started')) &&
    isNullableStrIn(asJ(v).get('locale'), 1, 35) &&
    isNullableEnum(asJ(v).get('reason'), SPEECH_FAILURES);
}

function isSpeechReadResult(v: J | null): boolean {
  return onlyKeys(v, ['revision', 'committed', 'tentative', 'failure']) &&
    isNonNegativeInt(asJ(v).get('revision')) && isStrIn(asJ(v).get('committed'), 0, 64_000) &&
    isStrIn(asJ(v).get('tentative'), 0, 64_000) &&
    isNullableEnum(asJ(v).get('failure'), SPEECH_FAILURES);
}

function isSpeechFinishResult(v: J | null): boolean {
  return onlyKeys(v, ['text', 'failure']) && isNullableStrIn(asJ(v).get('text'), 0, 64_000) &&
    isNullableEnum(asJ(v).get('failure'), SPEECH_FAILURES);
}

function isSpeechResult(v: J | null): boolean {
  return isSpeechStatusResult(v) || isSpeechStartResult(v) || isSpeechReadResult(v) ||
    isSpeechFinishResult(v) || isEmptyObjectResult(v);
}

function isStoreReadResult(v: J | null): boolean {
  if (onlyKeys(v, ['refusal']) && asJ(v).str('refusal') === 'unavailable') {
    return true;
  }
  if (!onlyKeys(v, ['values', 'deferred'])) {
    return false;
  }
  const values = asJ(v).get('values');
  const deferred = asJ(v).get('deferred');
  if (values === null || values.kind !== J.ARR || deferred === null || deferred.kind !== J.ARR) {
    return false;
  }
  for (let i = 0; i < values.a.length; i++) {
    const item = values.a[i];
    if (item.kind !== J.NULL && item.kind !== J.STR) {
      return false;
    }
  }
  for (let i = 0; i < deferred.a.length; i++) {
    if (!isNonNegativeInt(deferred.a[i])) {
      return false;
    }
  }
  return true;
}

function isStoreWriteResult(v: J | null): boolean {
  if (onlyKeys(v, ['written']) && asJ(v).bool('written') === true) {
    return true;
  }
  return onlyKeys(v, ['written', 'refusal']) && asJ(v).bool('written') === false &&
    isEnumStr(asJ(v).get('refusal'), STORE_WRITE_REFUSALS);
}

function isStoreResult(v: J | null): boolean {
  return isStoreReadResult(v) || isStoreWriteResult(v);
}

function isSharedAgentsResult(v: J | null): boolean {
  return onlyKeys(v, ['sent']) && isBool(asJ(v).get('sent'));
}

function isDirectPairingsResult(v: J | null): boolean {
  if (!onlyKeys(v, ['installationIds'])) {
    return false;
  }
  const ids = asJ(v).get('installationIds');
  if (ids === null || ids.kind !== J.ARR || ids.a.length > 256) {
    return false;
  }
  for (let i = 0; i < ids.a.length; i++) {
    if (!isStrIn(ids.a[i], 1, 256)) {
      return false;
    }
  }
  return true;
}

function isA11yAnnounceResult(v: J | null): boolean {
  return onlyKeys(v, ['announced']) && isBool(asJ(v).get('announced'));
}

function isLinkOpenResult(v: J | null): boolean {
  return onlyKeys(v, ['opened']) && isBool(asJ(v).get('opened'));
}

export function normalizeBridgeNativeResult(verb: string, result: J | null): J | null {
  if (result === null || result.kind !== J.OBJ) {
    return null;
  }
  if (verb === 'native.clipboard.write') {
    return isClipboardWriteResult(result) ? result : null;
  }
  if (verb === 'native.clipboard.read') {
    return isClipboardReadResult(result) ? result : null;
  }
  if (verb === 'native.media.pick') {
    return isMediaPickResult(result) ? result : null;
  }
  if (verb === 'native.media.read') {
    return isMediaReadResult(result) ? result : null;
  }
  if (verb === 'native.media.release') {
    return isMediaReleaseResult(result) ? result : null;
  }
  if (verb === 'native.media.name') {
    return isMediaNameResult(result) ? result : null;
  }
  if (verb === 'native.media.skipped') {
    return isMediaSkippedResult(result) ? result : null;
  }
  if (verb === 'native.audio.start') {
    return isAudioStartResult(result) ? result : null;
  }
  if (verb === 'native.audio.read') {
    return isAudioReadResult(result) ? result : null;
  }
  if (verb === 'native.audio.stop') {
    return normalizeAudioStopResult(result);
  }
  if (verb === 'native.storage.read') {
    return isStorageReadResult(result) ? result : null;
  }
  if (verb === 'native.pdf.view' || verb === 'native.document.view' ||
    verb === 'native.file.share' || verb === 'native.video.save') {
    return isEmptyObjectResult(result) ? result : null;
  }
  if (verb === 'native.image.act') {
    return isEmptyObjectResult(result) ? result : null;
  }
  if (verb === BRIDGE_SPEECH_VERB) {
    return isSpeechResult(result) ? result : null;
  }
  if (verb === BRIDGE_STORE_VERB) {
    return isStoreResult(result) ? result : null;
  }
  if (verb === 'native.a11y.announce') {
    return isA11yAnnounceResult(result) ? result : null;
  }
  if (verb === 'native.link.open') {
    return isLinkOpenResult(result) ? result : null;
  }
  if (verb === BRIDGE_SHARED_AGENTS_VERB) {
    return isSharedAgentsResult(result) ? result : null;
  }
  if (verb === BRIDGE_DIRECT_PAIRINGS_VERB) {
    return isDirectPairingsResult(result) ? result : null;
  }
  return null;
}

function normalizeAudioStopResult(result: J): J | null {
  if (!onlyKeys(result, ['stopped', 'base64', 'droppedBytes']) || !isBool(result.get('stopped'))) {
    return null;
  }
  let base64Text = '';
  if (result.has('base64')) {
    const base64 = result.get('base64');
    if (!isBase64Text(base64, BRIDGE_AUDIO_READ_MAX_BASE64_CHARS)) {
      return null;
    }
    base64Text = (base64 as J).s;
  }
  let dropped = 0;
  if (result.has('droppedBytes')) {
    const droppedValue = result.get('droppedBytes');
    if (!isNonNegativeInt(droppedValue)) {
      return null;
    }
    dropped = (droppedValue as J).n;
  }
  const out = new Map<string, J>();
  out.set('stopped', J.vBool((result.get('stopped') as J).b));
  out.set('base64', J.vStr(base64Text));
  out.set('droppedBytes', J.vNum(dropped));
  return J.vObj(out);
}

export class BridgeNativeVerbCall {
  ok: boolean = false;
  verb: string = '';
  refusal: string = '';
  detail: string = '';
  params: J = J.vNull();
}

export function readBridgeNativeVerbCall(method: string, granted: string[], params: J): BridgeNativeVerbCall {
  const call = new BridgeNativeVerbCall();
  const verb = readBridgeNativeVerb(method);
  if (verb === null) {
    call.refusal = 'unknown-verb';
    call.detail = 'this build serves no verb named ' + method;
    return call;
  }
  if (!granted.includes(verb)) {
    call.refusal = 'ungranted';
    call.detail = 'the page was not granted ' + verb;
    return call;
  }
  if (!isValidBridgeNativeParams(verb, params)) {
    call.refusal = 'invalid-params';
    call.detail = verb + ' was called with params it does not take';
    return call;
  }
  call.ok = true;
  call.verb = verb;
  call.params = params;
  return call;
}

export function bridgeNativeRefusalCode(kind: string): string {
  if (kind === 'unknown-verb') {
    return 'native_verb_unknown';
  }
  if (kind === 'ungranted') {
    return 'native_verb_ungranted';
  }
  return 'native_verb_params';
}

export type BridgeNativeServeFn = (verb: string, params: J) => Promise<J>;

export class BridgeNativeVerbServer {
  private readonly granted: string[];
  private readonly serveVerb: BridgeNativeServeFn;

  constructor(granted: string[], serveVerb: BridgeNativeServeFn) {
    this.granted = granted;
    this.serveVerb = serveVerb;
  }

  async serve(id: string, method: string, params: J): Promise<J> {
    const call = readBridgeNativeVerbCall(method, this.granted, params);
    if (!call.ok) {
      throw new BridgeNativeVerbRefusedError(bridgeNativeRefusalCode(call.refusal), call.detail);
    }
    let answered: J = J.vNull();
    try {
      answered = await this.serveVerb(call.verb, call.params);
    } catch (error) {
      console.warn('OrcaBridge native verb failed verb=' + call.verb + ' ' +
        (error instanceof Error ? (error as Error).message : 'unknown'));
      const code = readShellRefusalCode(error instanceof Error ? error : null);
      throw new BridgeNativeVerbRefusedError(code === null ? 'native_verb_failed' : code,
        call.verb + ' could not be served on this device');
    }
    const result = normalizeBridgeNativeResult(call.verb, answered);
    if (result === null) {
      throw new BridgeNativeVerbRefusedError('native_verb_result',
        call.verb + ' answered a result it does not declare');
    }
    const out = new Map<string, J>();
    out.set('id', J.vStr(id));
    out.set('ok', J.vBool(true));
    out.set('result', result);
    return J.vObj(out);
  }
}
