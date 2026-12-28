import { common, errorManager } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { deviceInfo } from '@kit.BasicServicesKit';
import { J } from '../core/Json';
import { randomUuid, utf8Decode, utf8Encode } from '../core/Bytes';
import { appVersionCode, appVersionName } from '../settings/AppInfo';
import { readFileBytes } from '../shell/BundleStore';

const MAX_REPORTS = 5;
const MAX_SEEN = 64;
const HELD_OFFER_WINDOW_MS = 2 * 60 * 1000;
const MAX_STRING_DETAIL_LENGTH = 240;
const MAX_STACK_DETAIL_LENGTH = 4000;
const MAX_LINE = 500;
const MAX_USER_NOTES_LENGTH = 8000;
const MAX_USER_NOTES_SANITIZE_LENGTH = 16000;
const MAX_FORMATTED_REPORT_LENGTH = 64000;
const FORMATTED_REPORT_TRUNCATION_SUFFIX =
  '\n\n[Crash report truncated to fit feedback endpoint limits.]';
const USER_NOTES_TRUNCATION_SUFFIX = '...';
const USER_NOTES_BEGIN = '--- begin user notes ---';
const USER_NOTES_END = '--- end user notes ---';
const WITHHELD_MESSAGE = '[message withheld: it may name a computer]';
const FEEDBACK_ENDPOINT = 'https://orca.dev/v1/feedback';
const FEEDBACK_TIMEOUT_MS = 10000;

export class CrashReport {
  id: string = '';
  createdAt: string = '';
  status: string = 'pending';
  source: string = 'mobile-app';
  processType: string = '';
  reason: string = '';
  appVersion: string = 'unknown';
  appBuild: string = 'unknown';
  platform: string = 'harmony';
  osRelease: string = 'unknown';
  device: string = 'unknown';
  desktopVersion: string = '';
  pageBuildId: string = '';
  signature: string | null = null;
  held: boolean = false;
  details: Map<string, J> = new Map<string, J>();
}

export class CrashReportInput {
  source: string = 'mobile-app';
  processType: string = '';
  reason: string = '';
  desktopVersion: string = '';
  pageBuildId: string = '';
  details: Map<string, J> = new Map<string, J>();
  hold: boolean = false;
}

export class PageCrashInput {
  category: string = '';
  message: string = '';
  stack: string = '';
  componentStack: string = '';
  route: string = 'unlisted';
  pageBuildId: string = '';
  desktopVersion: string = '';
}

export type CrashReportListener = (report: CrashReport) => void;

function isContained(report: CrashReport): boolean {
  return report.reason === 'react-error-boundary' || report.reason === 'page-fault';
}

function isHighSurrogate(code: number): boolean {
  return code >= 0xd800 && code <= 0xdbff;
}

function sliceAtCodeUnitLimit(value: string, limit: number): string {
  if (limit <= 0) {
    return '';
  }
  if (value.length <= limit) {
    return value;
  }
  const end = isHighSurrogate(value.charCodeAt(limit - 1)) ? limit - 1 : limit;
  return value.slice(0, end);
}

function includesString(list: string[], value: string): boolean {
  for (const item of list) {
    if (item === value) {
      return true;
    }
  }
  return false;
}

function imul32(a: number, b: number): number {
  const ah = (a >>> 16) & 0xffff;
  const al = a & 0xffff;
  const bh = (b >>> 16) & 0xffff;
  const bl = b & 0xffff;
  return ((al * bl) + (((ah * bl + al * bh) << 16) >>> 0)) | 0;
}

function fnv1a(text: string): string {
  let value = 0x811c9dc5;
  for (let i = 0; i < text.length; i++) {
    value ^= text.charCodeAt(i);
    value = imul32(value, 0x01000193);
  }
  const hex = (value >>> 0).toString(16);
  return ('00000000' + hex).slice(-8);
}

const PRIVATE_KEY_PATTERNS: RegExp[] = [
  /-----BEGIN [A-Z ]*PRIVATE KEY-----[\s\S]*?(?:-----END [A-Z ]*PRIVATE KEY-----|$)/g,
  /-----BEGIN PGP PRIVATE KEY BLOCK-----[\s\S]*?(?:-----END PGP PRIVATE KEY BLOCK-----|$)/g
];

const SECRET_PATTERNS: RegExp[] = [
  /\bgh[pousr]_[A-Za-z0-9_]{20,}\b/g,
  /\bgithub_pat_[A-Za-z0-9_]{20,}\b/g,
  /\bglpat-[A-Za-z0-9_-]{20,}\b/g,
  /\bsk-[A-Za-z0-9_-]{20,}\b/g,
  /\bxox[baprse]-[A-Za-z0-9-]{10,}/g,
  /\bAKIA[0-9A-Z]{16}\b/g,
  /\bBearer\s+[A-Za-z0-9._~+/-]{20,}/gi
];

const CREDENTIAL_URL_PATTERN = /\b[A-Za-z0-9._%+-]+:[A-Za-z0-9._%+-]+@(?=[^/\s]+)/g;

const SECRET_KEY_SRC: string =
  '(?:[A-Za-z0-9_]+_)?(?:token|access[_-]?token|refresh[_-]?token|api[_-]?key|client[_-]?secret|secret|password|account[_-]?key|access[_-]?key|private[_-]?key)';
const SECRET_KEY_END: string = '(?:\\\\?["\'])?\\s*[:=]';
const NEXT_SECRET: string = '[\\s,;&{]{0,8}\\\\?["\']?\\b' + SECRET_KEY_SRC + SECRET_KEY_END;
const BEFORE_NEXT_SECRET: string = '(?!' + NEXT_SECRET + ')';
const BEFORE_NEXT_QUOTED_SECRET: string = '(?!' + NEXT_SECRET + '[ \\t]*")';
const QUOTED_VALUE_END: string = '(?=\\r|\\n|$)';
const SECRET_ASSIGNMENT_PATTERN = new RegExp(
  '\\b(' + SECRET_KEY_SRC + ')' + SECRET_KEY_END + '\\s*(?:\\\\"(?:' + BEFORE_NEXT_SECRET +
    '(?:\\\\[^"\\r\\n]|[^"\\\\\\r\\n]))*(?:\\\\"|\\\\?' + QUOTED_VALUE_END + '|(?=' +
    NEXT_SECRET + '))|"(?:' + BEFORE_NEXT_QUOTED_SECRET + '(?:\\\\.|[^"\\\\\\r\\n]))*"|"(?:' +
    BEFORE_NEXT_SECRET + '(?:\\\\.|[^"\\\\\\r\\n]))*(?:\\\\?' + QUOTED_VALUE_END + '|(?=' +
    NEXT_SECRET + '))|\'[^\'\\r\\n]*(?:\'|' + QUOTED_VALUE_END + ')|(?:Bearer[ \\t]+)?[^&\\s,;]+)',
  'gi'
);

const PATH_PATTERNS: RegExp[] = [
  /(["'`])file:\/\/(?:(?!\1)[^<>\n\r])+\1/gi,
  /\bfile:\/\/[^\s"'`<>)]+/gi,
  /(["'`])\/\/wsl(?:\$|\.localhost)?[\\/](?:(?!\1)[^<>\n\r])+\1/gi,
  /([^A-Za-z0-9._/-]|^)\/\/wsl(?:\$|\.localhost)?[\\/](?:\\ |[^\s"'`<>)]*)/gi,
  /(["'`])\/[A-Za-z0-9._-]+\/(?:(?!\1)[^<>\n\r])+\1/g,
  /(["'`])[A-Za-z]:\\(?:(?!\1)[^<>\n\r])+\1/gi,
  /(["'`])\\\\[^\\\s"'`<>\n\r)]+\\(?:(?!\1)[^<>\n\r])+\1/gi,
  /([^A-Za-z0-9./]|^)\/[A-Za-z0-9._-]+\/(?:\\ |[^\s"'`<>)]*)/g,
  /([^A-Za-z0-9]|^)[A-Za-z]:\\(?:\\ |[^\s"'`<>\n\r)]*)/gi,
  /\\\\[^\\\s"'`<>\n\r)]+\\(?:\\ |[^\s"'`<>\n\r)]*)/gi,
  /%(?:USERPROFILE|APPDATA|LOCALAPPDATA|HOMEDRIVE|HOMEPATH)%[^\s"'`<>)]*/gi
];

const PATH_PREFIX_PATTERNS: boolean[] = [
  false, false, false, true, false, false, false, true, true, false, false
];

function replacePathPatterns(value: string): string {
  let out = value;
  for (let i = 0; i < PATH_PATTERNS.length; i++) {
    if (PATH_PREFIX_PATTERNS[i]) {
      out = out.replace(PATH_PATTERNS[i], '$1[redacted-path]');
    } else {
      out = out.replace(PATH_PATTERNS[i], '[redacted-path]');
    }
  }
  return out;
}

function redactSecretAssignment(_match: string, key: string): string {
  return key + '=[redacted]';
}

function redactSecretLike(value: string): string {
  let redacted = value;
  for (const pattern of PRIVATE_KEY_PATTERNS) {
    redacted = redacted.replace(pattern, '[redacted-secret]');
  }
  redacted = redacted.replace(CREDENTIAL_URL_PATTERN, '[redacted-credential]@');
  redacted = redacted.replace(SECRET_ASSIGNMENT_PATTERN, redactSecretAssignment);
  for (const pattern of SECRET_PATTERNS) {
    redacted = redacted.replace(pattern, '[redacted-secret]');
  }
  return redacted;
}

export function sanitizeCrashReportString(value: string, maxLength: number): string {
  let sanitized = value;
  for (const pattern of PRIVATE_KEY_PATTERNS) {
    sanitized = sanitized.replace(pattern, '[redacted-secret]');
  }
  sanitized = replacePathPatterns(sanitized);
  sanitized = redactSecretLike(sanitized);
  return sanitized.length > maxLength
    ? sliceAtCodeUnitLimit(sanitized, maxLength) + '...'
    : sanitized;
}

function sanitizeCrashReportDetails(details: Map<string, J>): Map<string, J> {
  const out = new Map<string, J>();
  details.forEach((value: J, key: string) => {
    if (value.kind === J.STR) {
      const normalizedKey = key.replace(/([a-z0-9])([A-Z])/g, '$1_$2');
      if (/(?:^|_)path$/i.test(normalizedKey)) {
        out.set(key, J.vStr('[redacted-path]'));
      } else {
        const maxLength =
          /(?:^|_)(?:stack|component_stack|error_stack|minidump_check_message)$/i.test(normalizedKey)
            ? MAX_STACK_DETAIL_LENGTH : MAX_STRING_DETAIL_LENGTH;
        out.set(key, J.vStr(sanitizeCrashReportString(value.s, maxLength)));
      }
    } else if (value.kind === J.NUM) {
      if (Number.isFinite(value.n)) {
        out.set(key, J.vNum(value.n));
      }
    } else if (value.kind === J.BOOL) {
      out.set(key, J.vBool(value.b));
    } else if (value.kind === J.NULL) {
      out.set(key, J.vNull());
    }
  });
  return out;
}

const REACT_ERROR_LINK = /https:\/\/react\.dev\/errors\/(\d+)(?:\?\S*)?/g;
const ERROR_NAME = /^[\w$.]{1,80}$/;

const CONNECTION_FAILURE = new RegExp(
  [
    '\\b(?:getaddrinfo|ENOTFOUND|EAI_AGAIN|ESERVFAIL|ENODATA|ETIMEOUT|ECONNREFUSED|ECONNRESET|EHOSTUNREACH|ENETUNREACH|ETIMEDOUT)\\b',
    '\\b\\w*(?:Host|Connect|Socket|SSL|Certificate)\\w*Exception\\b',
    '\\b(?:NSURLErrorDomain|NSErrorFailingURL\\w*)\\b',
    '\\b(?:known hosts|host key|authenticity of host|route to host|no such host|not verified|pretending to be)\\b',
    '\\b(?:could not|couldn\'t|cannot|can\'t|unable to|failed to) (?:reach|connect|look ?up)\\b',
    '\\bresolv(?:e|ing) (?:the )?(?:host(?:name)?|server|address|proxy)\\b',
    '\\b(?:connect(?:ed|ing|ion)?|communication) (?:to|with)\\b',
    '\\b(?:host|server) \\S+ (?:is )?(?:not responding|unreachable|down)\\b',
    '\\bName or service not known\\b|\\bssh:|\\bPermission denied \\(|\\bpassword:'
  ].join('|'),
  'i'
);

const NETWORK_LOCATION = new RegExp(
  [
    '\\b[a-z][a-z0-9+.-]*:\\/\\/[^\\s"\')]',
    '(?:^|[^\\w.])[a-z0-9_][a-z0-9_.-]*@[\\w[]',
    '\\b\\d{1,3}(?:\\.\\d{1,3}){3}\\b',
    '\\[[0-9a-f]*:[0-9a-f:.%\\w]*\\]|(?:^|[^\\w:])(?:[0-9a-f]{0,4}:){2,}[0-9a-f]{0,4}',
    '(?:^|[^\\w.])[\\w-]+(?:\\.[\\w-]+)*\\.(?:local|lan|internal|ts\\.net)\\b(?!\\.?[(\\w])',
    '\\b[\\w-]+(?:\\.[\\w-]+)+(?=:\\d|\\/(?![\\d(]))',
    '\\b\\w[\\w-]*:\\d{2,5}\\b',
    '[“”„«»‘‚‹「『]\\s?[\\w.-]+\\s?[”“»«’›」』]',
    '(?:^|[^\\w.])(?:(?:remote_)?(?:host|hostname|server)=|["\'](?:remote_)?(?:host|hostname|server)["\']\\s*:)'
  ].join('|'),
  'i'
);

export function crashErrorName(name: string): string {
  return ERROR_NAME.test(name) ? name : 'Error';
}

class CrashMessageResult {
  present: boolean = false;
  value: string = '';
}

function crashMessageLine(message: string, errorName: string): CrashMessageResult {
  const out = new CrashMessageResult();
  if (message.length === 0) {
    return out;
  }
  const lines = message.split(/\r?\n/);
  let line = lines.length > 0 ? lines[0] : '';
  line = sliceAtCodeUnitLimit(line, MAX_LINE).replace(
    REACT_ERROR_LINK, 'https://react.dev/errors/$1');
  const namePart = sliceAtCodeUnitLimit(errorName, MAX_LINE);
  const combined = namePart + ' ' + line;
  const withoutLink = line.replace(REACT_ERROR_LINK, '');
  out.present = true;
  out.value = CONNECTION_FAILURE.test(combined) || NETWORK_LOCATION.test(withoutLink)
    ? WITHHELD_MESSAGE : line;
  return out;
}

export function crashRouteLabel(route: string): string {
  const parts: string[] = [];
  for (const part of route.split('/')) {
    if (part.length > 0) {
      parts.push(part);
    }
  }
  return parts.length > 0 ? parts.join(' > ') : 'index';
}

const AT_FRAME = /^at (?:(.*?) \()?(?:address at )?([^\s()]+?)(:\d+:\d+)\)?$/;
const WEBKIT_FRAME = /^([^\s@]*)@([^\s()]+?)(:\d+:\d+)$/;
const FUNCTION_NAME = /^(?:async |new )?[\w$.<>]{1,80}(?: \[as [\w$]{1,40}\])?$/;

function stackScriptName(location: string): string {
  let withoutQuery = location;
  const devIndex = withoutQuery.indexOf('//&');
  if (devIndex !== -1) {
    withoutQuery = withoutQuery.substring(0, devIndex);
  }
  let cut = withoutQuery.length;
  const q = withoutQuery.indexOf('?');
  const h = withoutQuery.indexOf('#');
  if (q !== -1 && q < cut) {
    cut = q;
  }
  if (h !== -1 && h < cut) {
    cut = h;
  }
  withoutQuery = withoutQuery.substring(0, cut);
  const path = withoutQuery.replace(/^[a-z][a-z0-9+.-]*:\/\/[^/]*/i, '/');
  const slash = path.lastIndexOf('/');
  const name = slash === -1 ? path : path.substring(slash + 1);
  return name.length > 0 ? name : 'unknown';
}

export function normalizeCrashStack(stack: string): string {
  if (stack.length === 0) {
    return '';
  }
  const frames: string[] = [];
  for (const raw of stack.split(/\r?\n/)) {
    const trimmed = raw.trim();
    let match = AT_FRAME.exec(trimmed);
    if (match === null) {
      match = WEBKIT_FRAME.exec(trimmed);
    }
    if (match === null) {
      continue;
    }
    const rawFn = match[1];
    const fn = rawFn !== undefined && rawFn.length > 0 && FUNCTION_NAME.test(rawFn)
      ? rawFn : '<anonymous>';
    const script = match[2];
    const loc = match[3];
    frames.push('at ' + fn + ' (' + stackScriptName(script) + loc + ')');
    if (frames.length === 40) {
      break;
    }
  }
  return frames.join('\n');
}

function desktopVersionValid(value: string): boolean {
  return /^[\w.+-]{1,64}$/.test(value);
}

function pageBuildIdValid(value: string): boolean {
  return /^[\w.+-]{1,128}$/.test(value);
}

function crashEnvironmentVersion(): string {
  const name = appVersionName();
  return name.length > 0 ? name : 'unknown';
}

function crashEnvironmentBuild(): string {
  const code = appVersionCode();
  return code > 0 ? String(code) : 'unknown';
}

function crashEnvironmentOs(): string {
  try {
    const version = deviceInfo.osFullName;
    return version !== undefined && version.length > 0 ? version : 'unknown';
  } catch (e) {
    return 'unknown';
  }
}

function crashEnvironmentDevice(): string {
  try {
    const model = deviceInfo.productModel;
    return model !== undefined && model.length > 0 ? model : 'unknown';
  } catch (e) {
    return 'unknown';
  }
}

function detailString(details: Map<string, J>, key: string): string {
  const value = details.get(key);
  return value !== undefined && value.kind === J.STR ? value.s : '';
}

function crashSignature(input: CrashReportInput, details: Map<string, J>): string | null {
  const name = detailString(details, 'error_name');
  const message = detailString(details, 'error_message');
  const parts: string[] = [input.processType, input.reason, name, message];
  if (input.source === 'mobile-native') {
    const nativeStack = detailString(details, 'native_stack');
    if (nativeStack.length === 0) {
      return null;
    }
    parts.push(nativeStack);
  } else {
    const stack = detailString(details, 'error_stack');
    const top = stack.split('\n').slice(0, 3).join('\n');
    parts.push(top);
  }
  return fnv1a(parts.join('\u0000'));
}

function crashBuild(report: CrashReport): string {
  if (report.pageBuildId.length > 0) {
    return report.pageBuildId;
  }
  return report.platform + '-' + report.appVersion + '-' + report.appBuild;
}

function seenKeyOf(report: CrashReport): string | null {
  return report.signature === null ? null : crashBuild(report) + ' ' + report.signature;
}

function reportToJ(report: CrashReport): J {
  const map = new Map<string, J>();
  map.set('id', J.vStr(report.id));
  map.set('createdAt', J.vStr(report.createdAt));
  map.set('status', J.vStr(report.status));
  map.set('source', J.vStr(report.source));
  map.set('processType', J.vStr(report.processType));
  map.set('reason', J.vStr(report.reason));
  map.set('appVersion', J.vStr(report.appVersion));
  map.set('appBuild', J.vStr(report.appBuild));
  map.set('platform', J.vStr(report.platform));
  map.set('osRelease', J.vStr(report.osRelease));
  map.set('device', J.vStr(report.device));
  if (report.desktopVersion.length > 0) {
    map.set('desktopVersion', J.vStr(report.desktopVersion));
  }
  if (report.pageBuildId.length > 0) {
    map.set('pageBuildId', J.vStr(report.pageBuildId));
  }
  map.set('signature', report.signature === null ? J.vNull() : J.vStr(report.signature));
  if (report.held) {
    map.set('held', J.vBool(true));
  }
  const details = new Map<string, J>();
  report.details.forEach((value: J, key: string) => {
    details.set(key, value.clone());
  });
  map.set('details', J.vObj(details));
  return J.vObj(map);
}

function readJString(node: J, key: string): string {
  const value = node.str(key);
  return value !== null ? value : '';
}

function reportFromJ(node: J): CrashReport | null {
  if (!node.isObj()) {
    return null;
  }
  const id = node.str('id');
  const status = node.str('status');
  const reason = node.str('reason');
  const details = node.obj('details');
  if (id === null || status === null || reason === null || details === null) {
    return null;
  }
  const out = new CrashReport();
  out.id = id;
  out.status = status;
  out.reason = reason;
  out.createdAt = readJString(node, 'createdAt');
  const source = node.str('source');
  if (source !== null) {
    out.source = source;
  }
  out.processType = readJString(node, 'processType');
  const appVersion = node.str('appVersion');
  out.appVersion = appVersion !== null ? appVersion : 'unknown';
  const appBuild = node.str('appBuild');
  out.appBuild = appBuild !== null ? appBuild : 'unknown';
  const platform = node.str('platform');
  out.platform = platform !== null ? platform : 'harmony';
  const osRelease = node.str('osRelease');
  out.osRelease = osRelease !== null ? osRelease : 'unknown';
  const device = node.str('device');
  out.device = device !== null ? device : 'unknown';
  const desktopVersion = node.str('desktopVersion');
  out.desktopVersion = desktopVersion !== null ? desktopVersion : '';
  const pageBuildId = node.str('pageBuildId');
  out.pageBuildId = pageBuildId !== null ? pageBuildId : '';
  const signature = node.get('signature');
  out.signature = signature !== null && signature.kind === J.STR ? signature.s : null;
  const held = node.bool('held');
  out.held = held === true;
  details.forEach((value: J, key: string) => {
    if (value.kind === J.STR || value.kind === J.NUM || value.kind === J.BOOL ||
      value.kind === J.NULL) {
      out.details.set(key, value.clone());
    }
  });
  return out;
}

class CrashFile {
  reports: CrashReport[] = [];
  seen: string[] = [];
}

class SavedCrashFile {
  revision: number = -1;
  text: string = '';
}

let cacheDirectory: string = '';
let abilityContext: common.UIAbilityContext | null = null;
let crashInitialized: boolean = false;
let lastHeldKey: string | null = null;
const listeners: CrashReportListener[] = [];

function reportFiles(): string[] {
  if (cacheDirectory.length === 0) {
    return [];
  }
  return [cacheDirectory + '/crash-reports.json', cacheDirectory + '/crash-reports.copy.json'];
}

function writeTextBytes(path: string, text: string): void {
  const bytes = utf8Encode(text);
  const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC |
    fileIo.OpenMode.WRITE_ONLY);
  try {
    let written = 0;
    const buffer = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
    while (written < bytes.byteLength) {
      const n = fileIo.writeSync(file.fd, buffer,
        { offset: written, length: bytes.byteLength - written });
      if (n <= 0) {
        throw new Error('crash store write failed');
      }
      written += n;
    }
  } finally {
    fileIo.closeSync(file);
  }
}

function savedRevision(path: string): SavedCrashFile | null {
  const bytes = readFileBytes(path);
  if (bytes === null) {
    return null;
  }
  const content = utf8Decode(bytes);
  const lineEnd = content.indexOf('\n');
  if (lineEnd <= 0) {
    return null;
  }
  const revision = Number(content.substring(0, lineEnd));
  if (!Number.isFinite(revision) || Math.floor(revision) !== revision) {
    return null;
  }
  const body = content.substring(lineEnd + 1);
  const parsed = J.parse(body);
  if (parsed === null || !parsed.isObj()) {
    return null;
  }
  const out = new SavedCrashFile();
  out.revision = revision;
  out.text = body;
  return out;
}

function readStoreText(): string | null {
  const files = reportFiles();
  if (files.length === 0) {
    return null;
  }
  const first = savedRevision(files[0]);
  const second = savedRevision(files[1]);
  if (first === null && second === null) {
    return null;
  }
  if (first === null) {
    return second !== null ? second.text : null;
  }
  if (second === null) {
    return first.text;
  }
  return second.revision > first.revision ? second.text : first.text;
}

function writeStoreText(text: string): void {
  const files = reportFiles();
  if (files.length === 0) {
    return;
  }
  const first = savedRevision(files[0]);
  const second = savedRevision(files[1]);
  const revFirst = first !== null ? first.revision : -1;
  const revSecond = second !== null ? second.revision : -1;
  const next = Math.max(revFirst, revSecond) + 1;
  const stalePath = revFirst <= revSecond ? files[0] : files[1];
  const freshPath = revFirst <= revSecond ? files[1] : files[0];
  writeTextBytes(stalePath, String(next) + '\n' + text);
  try {
    writeTextBytes(freshPath, String(next) + '\n' + text);
  } catch (e) {
    // One whole copy of the new revision is saved.
  }
}

function readCrashFile(): CrashFile {
  const out = new CrashFile();
  const text = readStoreText();
  if (text === null) {
    return out;
  }
  const root = J.parse(text);
  if (root === null || !root.isObj()) {
    return out;
  }
  const reports = root.arr('reports');
  if (reports !== null) {
    for (const item of reports) {
      if (out.reports.length >= MAX_REPORTS) {
        break;
      }
      const parsed = reportFromJ(item);
      if (parsed !== null) {
        out.reports.push(parsed);
      }
    }
  }
  const seen = root.arr('seen');
  if (seen !== null) {
    const keys: string[] = [];
    for (const item of seen) {
      if (item.kind === J.STR) {
        keys.push(item.s);
      }
    }
    const start = Math.max(0, keys.length - MAX_SEEN);
    for (let i = start; i < keys.length; i++) {
      out.seen.push(keys[i]);
    }
  }
  return out;
}

function writeCrashFile(file: CrashFile): void {
  const reports: J[] = [];
  for (const report of file.reports) {
    reports.push(reportToJ(report));
  }
  const seen: J[] = [];
  for (const key of file.seen) {
    seen.push(J.vStr(key));
  }
  const map = new Map<string, J>();
  map.set('reports', J.vArr(reports));
  map.set('seen', J.vArr(seen));
  writeStoreText(J.vObj(map).text());
}

function rankReport(report: CrashReport): number {
  if (report.status !== 'pending') {
    return 0;
  }
  return report.held ? 1 : 2;
}

function keepWithinCap(reports: CrashReport[]): CrashReport[] {
  const kept: CrashReport[] = [];
  for (const report of reports) {
    kept.push(report);
  }
  while (kept.length > MAX_REPORTS) {
    let drop = kept.length - 1;
    for (let i = kept.length - 1; i >= 0; i--) {
      if (rankReport(kept[i]) < rankReport(kept[drop])) {
        drop = i;
      }
    }
    kept.splice(drop, 1);
  }
  return kept;
}

function notifyListeners(report: CrashReport): void {
  const copy: CrashReportListener[] = [];
  for (const listener of listeners) {
    copy.push(listener);
  }
  for (const listener of copy) {
    try {
      listener(report);
    } catch (e) {
      // A prompt failing to open must not take the app with it.
    }
  }
}

export function recordCrash(input: CrashReportInput): CrashReport | null {
  try {
    const details = sanitizeCrashReportDetails(input.details);
    const report = new CrashReport();
    report.id = randomUuid();
    report.createdAt = new Date().toISOString();
    report.status = 'pending';
    report.source = input.source;
    report.processType = input.processType;
    report.reason = input.reason;
    report.appVersion = crashEnvironmentVersion();
    report.appBuild = crashEnvironmentBuild();
    report.platform = 'harmony';
    report.osRelease = crashEnvironmentOs();
    report.device = crashEnvironmentDevice();
    report.desktopVersion = input.desktopVersion.length > 0 &&
      desktopVersionValid(input.desktopVersion) ? input.desktopVersion : '';
    report.pageBuildId = input.pageBuildId.length > 0 &&
      pageBuildIdValid(input.pageBuildId) ? input.pageBuildId : '';
    report.details = details;
    report.signature = crashSignature(input, details);
    report.held = input.hold;
    const file = readCrashFile();
    const seenKey = seenKeyOf(report);
    if (input.hold) {
      lastHeldKey = seenKey;
    }
    if (seenKey !== null && includesString(file.seen, seenKey)) {
      let onHold: CrashReport | null = null;
      for (const saved of file.reports) {
        if (saved.held && seenKeyOf(saved) === seenKey) {
          onHold = saved;
          break;
        }
      }
      if (onHold !== null) {
        report.id = onHold.id;
        const nextReports: CrashReport[] = [report];
        for (const saved of file.reports) {
          if (saved !== onHold) {
            nextReports.push(saved);
          }
        }
        file.reports = nextReports;
        writeCrashFile(file);
      }
      return null;
    }
    const all: CrashReport[] = [report];
    for (const saved of file.reports) {
      all.push(saved);
    }
    const kept = keepWithinCap(all);
    const evictedKeys: string[] = [];
    for (const saved of all) {
      if (saved.held && kept.indexOf(saved) === -1) {
        const key = seenKeyOf(saved);
        if (key !== null) {
          evictedKeys.push(key);
        }
      }
    }
    const seen: string[] = [];
    for (const key of file.seen) {
      if (!includesString(evictedKeys, key)) {
        seen.push(key);
      }
    }
    if (seenKey !== null) {
      seen.push(seenKey);
    }
    const seenStart = Math.max(0, seen.length - MAX_SEEN);
    const nextSeen: string[] = [];
    for (let i = seenStart; i < seen.length; i++) {
      nextSeen.push(seen[i]);
    }
    const nextFile = new CrashFile();
    nextFile.reports = kept;
    nextFile.seen = nextSeen;
    writeCrashFile(nextFile);
    if (isContained(report) && !report.held) {
      notifyListeners(report);
    }
    return report;
  } catch (e) {
    return null;
  }
}

export function pendingCrashReports(): CrashReport[] {
  const out: CrashReport[] = [];
  try {
    for (const report of readCrashFile().reports) {
      if (report.status === 'pending' && !report.held) {
        out.push(report);
      }
    }
  } catch (e) {
    // Unreadable storage offers nothing.
  }
  return out;
}

export function settleHeldCrashReports(offer: boolean): void {
  try {
    const file = readCrashFile();
    const held: CrashReport[] = [];
    for (const report of file.reports) {
      if (report.held) {
        held.push(report);
      }
    }
    if (held.length === 0) {
      return;
    }
    const now = new Date().getTime();
    let failed: CrashReport | null = null;
    for (const report of held) {
      if (seenKeyOf(report) === lastHeldKey) {
        failed = report;
        break;
      }
    }
    const offered: CrashReport[] = [];
    if (offer && failed !== null) {
      const created = Date.parse(failed.createdAt);
      if (Number.isFinite(created) && now - created < HELD_OFFER_WINDOW_MS) {
        offered.push(failed);
      }
    }
    const forgotten: CrashReport[] = [];
    for (const report of held) {
      if (offered.indexOf(report) === -1) {
        forgotten.push(report);
      }
    }
    const forgottenKeys: string[] = [];
    for (const report of forgotten) {
      const key = seenKeyOf(report);
      if (key !== null) {
        forgottenKeys.push(key);
      }
    }
    for (const report of offered) {
      report.held = false;
    }
    const nextReports: CrashReport[] = [];
    for (const report of file.reports) {
      if (forgotten.indexOf(report) === -1) {
        nextReports.push(report);
      }
    }
    const nextSeen: string[] = [];
    for (const key of file.seen) {
      if (!includesString(forgottenKeys, key)) {
        nextSeen.push(key);
      }
    }
    const nextFile = new CrashFile();
    nextFile.reports = nextReports;
    nextFile.seen = nextSeen;
    writeCrashFile(nextFile);
    for (const report of offered) {
      notifyListeners(report);
    }
  } catch (e) {
    // Settling is best effort; the report stays saved either way.
  }
}

function setCrashStatus(id: string, status: string): void {
  try {
    const file = readCrashFile();
    let found = false;
    for (const report of file.reports) {
      if (report.id === id && report.status !== 'sent') {
        report.status = status;
        found = true;
        break;
      }
    }
    if (found) {
      writeCrashFile(file);
    }
  } catch (e) {
    // The caller is a prompt effect; storage trouble must not throw.
  }
}

export function dismissCrashReport(id: string): void {
  setCrashStatus(id, 'dismissed');
}

export function markCrashReportSent(id: string): void {
  setCrashStatus(id, 'sent');
}

export function subscribeCrashReports(listener: CrashReportListener): void {
  if (listeners.indexOf(listener) === -1) {
    listeners.push(listener);
  }
}

export function unsubscribeCrashReportListener(listener: CrashReportListener): void {
  const index = listeners.indexOf(listener);
  if (index !== -1) {
    listeners.splice(index, 1);
  }
}

export function recordPageCrash(input: PageCrashInput): CrashReport | null {
  const details = new Map<string, J>();
  details.set('error_name', J.vStr(crashErrorName(input.category)));
  const message = crashMessageLine(input.message, input.category);
  if (message.present) {
    details.set('error_message', J.vStr(message.value));
  }
  const stack = normalizeCrashStack(input.stack);
  if (stack.length > 0) {
    details.set('error_stack', J.vStr(stack));
  }
  const componentStack = normalizeCrashStack(input.componentStack);
  if (componentStack.length > 0) {
    details.set('component_stack', J.vStr(componentStack));
  }
  details.set('route', J.vStr(crashRouteLabel(input.route)));
  const reportInput = new CrashReportInput();
  reportInput.source = 'mobile-page';
  reportInput.processType = 'webview-page';
  reportInput.reason = 'page-fault';
  reportInput.desktopVersion = input.desktopVersion;
  reportInput.pageBuildId = input.pageBuildId;
  reportInput.details = details;
  reportInput.hold = true;
  return recordCrash(reportInput);
}

export function recordScreenCrash(errorName: string, message: string, stack: string,
  route: string): CrashReport | null {
  const details = new Map<string, J>();
  details.set('error_name', J.vStr(crashErrorName(errorName)));
  const line = crashMessageLine(message, errorName);
  if (line.present) {
    details.set('error_message', J.vStr(line.value));
  }
  details.set('error_stack', J.vStr(normalizeCrashStack(stack)));
  details.set('route', J.vStr(crashRouteLabel(route)));
  const input = new CrashReportInput();
  input.source = 'mobile-app';
  input.processType = 'react-render';
  input.reason = 'react-error-boundary';
  input.details = details;
  return recordCrash(input);
}

export function recordSimulatedContainedCrash(run: string): CrashReport | null {
  return recordScreenCrash('Error', 'AICloud crash test: screen render ' + run, '', 'about');
}

function recordFatalError(name: string, message: string, stack: string): void {
  try {
    const details = new Map<string, J>();
    details.set('error_name', J.vStr(crashErrorName(name)));
    const line = crashMessageLine(message, name);
    if (line.present) {
      details.set('error_message', J.vStr(line.value));
    }
    details.set('error_stack', J.vStr(normalizeCrashStack(stack)));
    const input = new CrashReportInput();
    input.source = 'mobile-app';
    input.processType = 'arkts';
    input.reason = 'fatal-js-error';
    input.details = details;
    recordCrash(input);
  } catch (e) {
    // Nothing may stand between a fatal error and exiting.
  }
}

function endAfterFatal(): void {
  const context = abilityContext;
  if (context !== null) {
    try {
      context.terminateSelf().catch((): void => {
      });
    } catch (e) {
      // Still kill the process below.
    }
    try {
      context.getApplicationContext().killAllProcesses().catch((): void => {
      });
    } catch (e) {
      // The ability has already been asked to terminate.
    }
  }
}

export function recordSimulatedFatalCrash(run: string): void {
  recordFatalError('Error', 'AICloud crash test: fatal JS error ' + run,
    'Error: AICloud crash test: fatal JS error ' + run + '\n    at crashTest (about.ets:1:1)');
  endAfterFatal();
}

class RawErrorParts {
  name: string = 'Error';
  message: string = '';
  stack: string = '';
}

function parseRawError(errMsg: string): RawErrorParts {
  const out = new RawErrorParts();
  const lines = errMsg.split(/\r?\n/);
  const first = lines.length > 0 ? lines[0] : errMsg;
  const colon = first.indexOf(':');
  if (colon > 0 && colon <= 80) {
    const candidate = first.substring(0, colon).trim();
    if (/^[\w$.]{1,80}$/.test(candidate)) {
      out.name = candidate;
      out.message = first.substring(colon + 1).trim();
    } else {
      out.message = first;
    }
  } else {
    out.message = first;
  }
  if (lines.length > 1) {
    const rest: string[] = [];
    for (let i = 1; i < lines.length; i++) {
      rest.push(lines[i]);
    }
    out.stack = rest.join('\n');
  }
  return out;
}

class OrcaCrashObserver {
  private handled: boolean = false;

  onUnhandledException(errMsg: string): void {
    if (!this.handled) {
      this.handled = true;
      const parts = parseRawError(errMsg);
      recordFatalError(parts.name, parts.message, parts.stack);
    }
    endAfterFatal();
  }

  onException(errObject: Error): void {
    if (this.handled) {
      return;
    }
    this.handled = true;
    let name = 'Error';
    let message = '';
    let stack = '';
    try {
      name = errObject.name;
      message = errObject.message;
      stack = errObject.stack !== undefined ? errObject.stack : '';
    } catch (e) {
      message = 'unreadable';
    }
    recordFatalError(name, message, stack);
  }
}

export function initCrashReporting(context: common.UIAbilityContext): void {
  if (crashInitialized) {
    return;
  }
  crashInitialized = true;
  abilityContext = context;
  try {
    const dir = context.cacheDir;
    if (dir.length > 0) {
      cacheDirectory = dir;
    }
  } catch (e) {
    cacheDirectory = '';
  }
  try {
    const observer: errorManager.ErrorObserver = new OrcaCrashObserver();
    errorManager.on('error', observer);
  } catch (e) {
    // The rest of crash reporting still works without the global observer.
  }
}

function formatDetailValue(value: J): string {
  if (value.kind === J.STR) {
    return value.s;
  }
  if (value.kind === J.NUM) {
    return String(value.n);
  }
  if (value.kind === J.BOOL) {
    return value.b ? 'true' : 'false';
  }
  return 'null';
}

export function formatMobileCrashReportText(report: CrashReport, notes: string): string {
  const lines: string[] = [
    '[Crash Report]',
    '',
    'Report ID: ' + report.id,
    'Created: ' + report.createdAt,
    'Status: ' + report.status,
    'Source: ' + report.source,
    'Process: ' + report.processType,
    'Reason: ' + report.reason,
    'App version: ' + report.appVersion + ' (' + report.appBuild + ')',
    'Platform: ' + report.platform + ' ' + report.osRelease + ' ' + report.device
  ];
  if (report.desktopVersion.length > 0) {
    lines.push('Desktop version: ' + report.desktopVersion);
  }
  if (report.pageBuildId.length > 0) {
    lines.push('Page build: ' + report.pageBuildId);
  }
  if (notes.length > 0) {
    const inputWasClamped = notes.length > MAX_USER_NOTES_SANITIZE_LENGTH;
    const boundedNotes = sliceAtCodeUnitLimit(notes, MAX_USER_NOTES_SANITIZE_LENGTH).trim();
    if (boundedNotes.length > 0) {
      const sanitized = sanitizeCrashReportString(boundedNotes, MAX_USER_NOTES_SANITIZE_LENGTH);
      const wasTruncated = inputWasClamped || sanitized.length > MAX_USER_NOTES_LENGTH;
      const formattedNotes = wasTruncated
        ? sliceAtCodeUnitLimit(sanitized,
          MAX_USER_NOTES_LENGTH - USER_NOTES_TRUNCATION_SUFFIX.length).trimEnd() +
          USER_NOTES_TRUNCATION_SUFFIX
        : sanitized;
      lines.push('', 'User notes:', USER_NOTES_BEGIN);
      for (const line of formattedNotes.split('\n')) {
        lines.push('  ' + line);
      }
      lines.push(USER_NOTES_END);
    }
  }
  if (report.details.size > 0) {
    lines.push('', 'Details:');
    report.details.forEach((value: J, key: string) => {
      lines.push('- ' + key + ': ' + formatDetailValue(value));
    });
  }
  let text = lines.join('\n');
  if (text.length > MAX_FORMATTED_REPORT_LENGTH) {
    const budget = MAX_FORMATTED_REPORT_LENGTH - FORMATTED_REPORT_TRUNCATION_SUFFIX.length;
    text = sliceAtCodeUnitLimit(text, budget).trimEnd() + FORMATTED_REPORT_TRUNCATION_SUFFIX;
  }
  return text;
}

export function submitCrashReport(report: CrashReport, notes: string): Promise<boolean> {
  return new Promise<boolean>((resolve: (value: boolean) => void): void => {
    const body = new Map<string, J>();
    body.set('feedback', J.vStr(formatMobileCrashReportText(report, notes)));
    body.set('submissionType', J.vStr('crash'));
    body.set('githubLogin', J.vNull());
    body.set('githubEmail', J.vNull());
    body.set('appVersion', J.vStr(report.appVersion));
    body.set('platform', J.vStr('mobile-' + report.platform));
    body.set('osRelease', J.vStr(report.osRelease.length > 0 ? report.osRelease : 'unknown'));
    body.set('arch', J.vStr(report.device.length > 0 ? report.device : 'unknown'));
    let settled = false;
    const finish = (ok: boolean): void => {
      if (!settled) {
        settled = true;
        resolve(ok);
      }
    };
    let client: http.HttpRequest;
    try {
      client = http.createHttp();
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.POST,
        extraData: J.vObj(body).text(),
        expectDataType: http.HttpDataType.STRING,
        connectTimeout: FEEDBACK_TIMEOUT_MS,
        readTimeout: FEEDBACK_TIMEOUT_MS
      };
      client.request(FEEDBACK_ENDPOINT, options)
        .then((response: http.HttpResponse): void => {
          const code = response.responseCode;
          try {
            client.destroy();
          } catch (e) {
            // The response code already decides the result.
          }
          finish(code >= 200 && code < 300);
        })
        .catch((): void => {
          try {
            client.destroy();
          } catch (e) {
            // The send already failed.
          }
          finish(false);
        });
    } catch (e) {
      finish(false);
    }
  });
}
