import { hexEncode, sha256, utf8Decode, utf8Encode } from '../core/Bytes';
import { BundleGeneration, readFileBytes, splitContentType } from './BundleStore';

export const MOBILE_WEB_SHELL_SCHEME: string = 'https';
export const MOBILE_WEB_SHELL_MAX_URL_LENGTH: number = 8 * 1024;
export const MOBILE_WEB_SHELL_NON_DOCUMENT_CSP: string = "sandbox; default-src 'none'";
export const MOBILE_WEB_SHELL_CHAT_VISUAL_FRAME_PATH: string = '/chat-visual-frame';
export const MOBILE_WEB_SHELL_NETWORK_API_BLOCKER_PATH: string = '/orca-network-api-blocker.js';
export const MOBILE_WEB_SHELL_MAX_DROPPED_NAVIGATION_URL_CHARS: number = 4096;
export const MOBILE_WEB_SHELL_BRIDGE_MAX_MESSAGE_BYTES: number = 640 * 1024;
export const MOBILE_WEB_SHELL_BRIDGE_PARKED_FRAME: string = '{"v":1,"type":"parked"}';

const ORIGIN_SUFFIX: string = '.orca-mobile-web.invalid';
const ORIGIN_LABEL_LENGTH: number = 32;
const MAX_SESSION_ID_LENGTH: number = 128;
const REFUSAL_STATUS: number = 403;
const REFUSAL_REASON: string = 'Forbidden';
const REFUSAL_MIME_TYPE: string = 'text/plain';
const REFUSAL_CHARSET: string = 'utf-8';

export const MOBILE_WEB_SHELL_CSP: string = [
  "default-src 'none'",
  "script-src 'self'",
  "style-src 'self' 'unsafe-inline'",
  "img-src 'self' data: blob: https:",
  "font-src 'self' data:",
  "connect-src 'self'",
  "media-src blob:",
  "object-src 'none'",
  "frame-src 'self'",
  "child-src 'none'",
  "worker-src 'none'",
  "base-uri about:",
  "form-action 'none'",
  "frame-ancestors 'none'"
].join('; ');

export const MOBILE_WEB_SHELL_CHAT_VISUAL_FRAME_CSP: string = [
  'sandbox allow-scripts',
  "default-src 'none'",
  "script-src 'unsafe-inline' data: blob:",
  "style-src 'unsafe-inline' data: blob:",
  'font-src data: blob:',
  'img-src data: blob:',
  "connect-src 'none'",
  "frame-src 'none'",
  "child-src 'none'",
  "worker-src 'none'",
  "object-src 'none'",
  "media-src 'none'",
  "manifest-src 'none'",
  "form-action 'none'",
  'base-uri about:'
].join('; ');

export const MOBILE_WEB_SHELL_NETWORK_API_BLOCKER: string = [
  '(function(){',
  "var deny=function(){throw new TypeError('Network access is disabled')};",
  "try{Object.defineProperty(globalThis,'WebSocket',{value:deny,configurable:false,writable:false})}catch(_){}",
  "try{Object.defineProperty(globalThis,'RTCPeerConnection',{value:deny,configurable:false,writable:false})}catch(_){}",
  "try{Object.defineProperty(globalThis,'webkitRTCPeerConnection',{value:deny,configurable:false,writable:false})}catch(_){}",
  "try{Object.defineProperty(globalThis,'mozRTCPeerConnection',{value:deny,configurable:false,writable:false})}catch(_){}",
  "try{Object.defineProperty(Navigator.prototype,'serviceWorker',{get:function(){return undefined},configurable:false})}catch(_){}",
  "try{Object.defineProperty(navigator,'serviceWorker',{value:undefined,configurable:false,writable:false})}catch(_){}",
  '})();'
].join('\n');

export const MOBILE_WEB_SHELL_CHAT_VISUAL_FRAME_DOCUMENT: string = [
  '<!doctype html>',
  '<html>',
  '<head>',
  '<meta charset="utf-8">',
  '<meta name="viewport" content="width=device-width, initial-scale=1">',
  '<style>html,body{margin:0;height:100%;overflow:hidden;background:transparent}iframe{display:block;border:0;width:100%;height:100%;background:transparent}</style>',
  '</head>',
  '<body>',
  '<script>',
  '(function () {',
  "'use strict'",
  'var host = window.parent',
  'var frame = null',
  "window.addEventListener('message', function (event) {",
  'if (event.source !== host) return',
  'if (frame) {',
  "if (frame.contentWindow) frame.contentWindow.postMessage(event.data, '*')",
  'return',
  '}',
  'var data = event.data',
  "if (!data || data.type !== 'orca-visual-document' || typeof data.html !== 'string') return",
  "frame = document.createElement('iframe')",
  "frame.setAttribute('sandbox', 'allow-scripts')",
  "frame.setAttribute('referrerpolicy', 'no-referrer')",
  "frame.setAttribute('allow', \"camera 'none'; microphone 'none'; geolocation 'none'; clipboard-read 'none'; clipboard-write 'none'; display-capture 'none'\")",
  "if (typeof data.title === 'string') frame.setAttribute('title', data.title)",
  'frame.srcdoc = data.html',
  'document.body.appendChild(frame)',
  '})',
  '})()',
  '</script>',
  '</body>',
  '</html>'
].join('\n');

export class WebShellHeader {
  headerKey: string = '';
  headerValue: string = '';

  constructor(headerKey: string, headerValue: string) {
    this.headerKey = headerKey;
    this.headerValue = headerValue;
  }
}

export class WebShellRequestParts {
  method: string = 'GET';
  hasRangeHeader: boolean = false;
  scheme: string | null = null;
  host: string | null = null;
  port: number = -1;
  userInfo: string | null = null;
  query: string | null = null;
  fragment: string | null = null;
  encodedPath: string | null = null;
  urlLength: number = 0;
}

export class WebShellResponse {
  status: number = 200;
  reason: string = 'OK';
  mimeType: string = '';
  charset: string = '';
  headers: WebShellHeader[] = [];
  data: Uint8Array = new Uint8Array(0);
  refusal: boolean = false;
}

export function isMobileWebShellSessionId(sessionId: string): boolean {
  if (sessionId.length === 0 || sessionId.length > MAX_SESSION_ID_LENGTH) {
    return false;
  }
  for (let i = 0; i < sessionId.length; i++) {
    const ch = sessionId.charAt(i);
    const ok = (ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') ||
      (ch >= '0' && ch <= '9') || ch === '-' || ch === '_';
    if (!ok) {
      return false;
    }
  }
  return true;
}

export function mobileWebShellOriginHost(sessionId: string): string | null {
  if (!isMobileWebShellSessionId(sessionId)) {
    return null;
  }
  const digest = hexEncode(sha256(utf8Encode(sessionId)));
  return digest.substring(0, ORIGIN_LABEL_LENGTH) + ORIGIN_SUFFIX;
}

export function mobileWebShellOrigin(sessionId: string): string | null {
  const host = mobileWebShellOriginHost(sessionId);
  return host === null ? null : MOBILE_WEB_SHELL_SCHEME + '://' + host;
}

function findIndexInRange(value: string, ch: string, start: number): number {
  const index = value.indexOf(ch, start);
  return index < 0 ? value.length : index;
}

export function parseWebShellRequestUrl(urlText: string): WebShellRequestParts {
  const parts = new WebShellRequestParts();
  parts.urlLength = urlText.length;
  const schemeEnd = urlText.indexOf('://');
  if (schemeEnd <= 0) {
    return parts;
  }
  parts.scheme = urlText.substring(0, schemeEnd);
  const authorityStart = schemeEnd + 3;
  const pathStart = findIndexInRange(urlText, '/', authorityStart);
  const queryStart = findIndexInRange(urlText, '?', authorityStart);
  const hashStart = findIndexInRange(urlText, '#', authorityStart);
  let authorityEnd = pathStart;
  if (queryStart < authorityEnd) {
    authorityEnd = queryStart;
  }
  if (hashStart < authorityEnd) {
    authorityEnd = hashStart;
  }
  const authority = urlText.substring(authorityStart, authorityEnd);
  if (authority.length === 0) {
    return parts;
  }
  let hostPort = authority;
  const at = authority.lastIndexOf('@');
  if (at >= 0) {
    parts.userInfo = authority.substring(0, at);
    hostPort = authority.substring(at + 1);
  }
  const colon = hostPort.indexOf(':');
  if (colon >= 0) {
    parts.port = Number.parseInt(hostPort.substring(colon + 1), 10);
    if (!isFinite(parts.port)) {
      parts.port = 0;
    }
    parts.host = hostPort.substring(0, colon);
  } else {
    parts.host = hostPort;
  }
  const pathEnd = Math.min(queryStart, hashStart, urlText.length);
  parts.encodedPath = pathStart < pathEnd ? urlText.substring(pathStart, pathEnd) : '';
  if (urlText.indexOf('?') >= 0) {
    parts.query = '';
  }
  if (urlText.indexOf('#') >= 0) {
    parts.fragment = '';
  }
  return parts;
}

export function requestPartsForUrl(urlText: string, method: string = 'GET',
  hasRangeHeader: boolean = false): WebShellRequestParts {
  const parts = parseWebShellRequestUrl(urlText);
  parts.method = method;
  parts.hasRangeHeader = hasRangeHeader;
  return parts;
}

export function resolveMobileWebShellRequestPath(parts: WebShellRequestParts,
  originHost: string): string | null {
  const path = parts.encodedPath;
  if (path === null) {
    return null;
  }
  if (parts.method !== 'GET' || parts.hasRangeHeader) {
    return null;
  }
  if (parts.scheme !== MOBILE_WEB_SHELL_SCHEME) {
    return null;
  }
  if (parts.host === null || parts.host.toLowerCase() !== originHost.toLowerCase()) {
    return null;
  }
  if (parts.port !== -1 || parts.userInfo !== null) {
    return null;
  }
  if (parts.query !== null || parts.fragment !== null) {
    return null;
  }
  if (parts.urlLength > MOBILE_WEB_SHELL_MAX_URL_LENGTH || path.includes('%')) {
    return null;
  }
  if (path.length === 0 || path === '/') {
    return '/';
  }
  if (!path.startsWith('/')) {
    return null;
  }
  return path;
}

export function mobileWebShellDropsNavigation(parts: WebShellRequestParts,
  originHost: string | null, isForMainFrame: boolean): boolean {
  if (!isForMainFrame || originHost === null) {
    return true;
  }
  return resolveMobileWebShellRequestPath(parts, originHost) !== '/';
}

export function mobileWebShellOfferableUrl(url: string | null): string | null {
  if (url === null || url.length === 0) {
    return null;
  }
  return url.length > MOBILE_WEB_SHELL_MAX_DROPPED_NAVIGATION_URL_CHARS ? null : url;
}

export function mobileWebShellResponseHeaders(path: string,
  byteCount: number, contentType?: string): WebShellHeader[] {
  const headers: WebShellHeader[] = [];
  headers.push(new WebShellHeader('Content-Length', byteCount.toString()));
  if (contentType !== undefined) {
    headers.push(new WebShellHeader('Content-Type', contentType));
  }
  headers.push(new WebShellHeader('Cache-Control', 'no-store'));
  headers.push(new WebShellHeader('X-Content-Type-Options', 'nosniff'));
  if (path === '/') {
    headers.push(new WebShellHeader('Content-Security-Policy', MOBILE_WEB_SHELL_CSP));
    headers.push(new WebShellHeader('Referrer-Policy', 'no-referrer'));
  } else if (path === MOBILE_WEB_SHELL_CHAT_VISUAL_FRAME_PATH) {
    headers.push(new WebShellHeader('Content-Security-Policy', MOBILE_WEB_SHELL_CHAT_VISUAL_FRAME_CSP));
    headers.push(new WebShellHeader('Referrer-Policy', 'no-referrer'));
  } else {
    headers.push(new WebShellHeader('Content-Security-Policy', MOBILE_WEB_SHELL_NON_DOCUMENT_CSP));
  }
  return headers;
}

const LEADING_DOCTYPE: RegExp = /^\uFEFF?\s*<!doctype[^>]*>/i;
const BLOCKER_TAG: string = '<script src="' + MOBILE_WEB_SHELL_NETWORK_API_BLOCKER_PATH + '"></script>';

export function withMobileWebShellNetworkApiBlockerScript(document: Uint8Array): Uint8Array {
  const html = utf8Decode(document);
  const match = LEADING_DOCTYPE.exec(html);
  const insertAt = match !== null ? match[0].length : 0;
  return utf8Encode(html.substring(0, insertAt) + BLOCKER_TAG + html.substring(insertAt));
}

export function shellBridgeInstallerScript(originHost: string, proxyName: string,
  token: string): string {
  const hostLiteral = JSON.stringify(originHost);
  const proxyLiteral = JSON.stringify(proxyName);
  const tokenLiteral = JSON.stringify(token);
  return [
    '(function(){',
    'try{',
    'if(globalThis.top!==globalThis)return;',
    "if(location.protocol!=='https:')return;",
    'if(String(location.host).toLowerCase()!==' + hostLiteral + ')return;',
    'var native=globalThis[' + proxyLiteral + '];',
    "if(!native||typeof native.postMessage!=='function')return;",
    'var post=native.postMessage.bind(native);',
    'try{delete globalThis[' + proxyLiteral + ']}catch(_){}',
    'var handler=null;',
    'var bridge={};',
    "Object.defineProperty(bridge,'postMessage',{value:function(json){",
    "if(typeof json!=='string'){throw new TypeError('orcaBridge.postMessage expects a string')}",
    'post(' + tokenLiteral + ',json)},configurable:false,writable:false,enumerable:true});',
    "Object.defineProperty(bridge,'onmessage',{get:function(){return handler},",
    "set:function(value){handler=typeof value==='function'?value:null},configurable:false,enumerable:true});",
    "Object.defineProperty(bridge,'__deliver',{value:function(json){if(handler){handler({data:json})}},",
    'configurable:false,writable:false,enumerable:false});',
    "Object.defineProperty(globalThis,'orcaBridge',{value:bridge,configurable:false,writable:false,enumerable:true});",
    '}catch(_){}',
    '})();'
  ].join('\n');
}

export class WebShellRefusal {
  static create(): WebShellResponse {
    const response = new WebShellResponse();
    response.status = REFUSAL_STATUS;
    response.reason = REFUSAL_REASON;
    response.mimeType = REFUSAL_MIME_TYPE;
    response.charset = REFUSAL_CHARSET;
    response.headers = [
      new WebShellHeader('Cache-Control', 'no-store'),
      new WebShellHeader('Content-Security-Policy', MOBILE_WEB_SHELL_NON_DOCUMENT_CSP)
    ];
    response.data = new Uint8Array(0);
    response.refusal = true;
    return response;
  }
}

export class WebShellDocumentServer {
  generation: BundleGeneration | null = null;
  originHost: string | null = null;
  sessionId: string = '';
  blockerInDocument: boolean = false;

  configure(generation: BundleGeneration, sessionId: string, blockerInDocument: boolean): void {
    this.generation = generation;
    this.sessionId = sessionId;
    this.originHost = mobileWebShellOriginHost(sessionId);
    this.blockerInDocument = blockerInDocument;
  }

  clear(): void {
    this.generation = null;
    this.originHost = null;
    this.sessionId = '';
    this.blockerInDocument = false;
  }

  pathForUrl(urlText: string): string | null {
    const host = this.originHost;
    if (host === null) {
      return null;
    }
    return resolveMobileWebShellRequestPath(parseWebShellRequestUrl(urlText), host);
  }

  isDocumentUrl(urlText: string): boolean {
    return this.pathForUrl(urlText) === '/';
  }

  isNavigationAllowed(urlText: string, isForMainFrame: boolean): boolean {
    return !mobileWebShellDropsNavigation(parseWebShellRequestUrl(urlText), this.originHost,
      isForMainFrame);
  }

  private serveBytes(path: string, mimeType: string, charset: string,
    bytes: Uint8Array): WebShellResponse {
    const response = new WebShellResponse();
    response.status = 200;
    response.reason = 'OK';
    response.mimeType = mimeType;
    response.charset = charset;
    const contentType = charset.length > 0 ? mimeType + '; charset=' + charset : mimeType;
    response.headers = mobileWebShellResponseHeaders(path, bytes.byteLength, contentType);
    response.data = bytes;
    return response;
  }

  serveRequest(urlText: string, method: string, hasRangeHeader: boolean): WebShellResponse | null {
    const current = this.generation;
    const host = this.originHost;
    if (current === null || host === null) {
      return null;
    }
    const parts = requestPartsForUrl(urlText, method, hasRangeHeader);
    const path = resolveMobileWebShellRequestPath(parts, host);
    if (path === null) {
      return null;
    }
    if (path === MOBILE_WEB_SHELL_CHAT_VISUAL_FRAME_PATH) {
      return this.serveBytes(path, 'text/html', 'utf-8',
        utf8Encode(MOBILE_WEB_SHELL_CHAT_VISUAL_FRAME_DOCUMENT));
    }
    if (path === MOBILE_WEB_SHELL_NETWORK_API_BLOCKER_PATH) {
      return this.serveBytes(path, 'text/javascript', 'utf-8',
        utf8Encode(MOBILE_WEB_SHELL_NETWORK_API_BLOCKER));
    }
    const asset = current.entries.get(path);
    if (asset === undefined) {
      return null;
    }
    const stored = readFileBytes(asset.filePath);
    if (stored === null) {
      return null;
    }
    const bytes = path === '/' && this.blockerInDocument
      ? withMobileWebShellNetworkApiBlockerScript(stored) : stored;
    const split = splitContentType(asset.contentType);
    const mimeType = split.length > 0 ? split[0] : 'application/octet-stream';
    const charset = split.length > 1 ? split[1] : '';
    return this.serveBytes(path, mimeType, charset, bytes);
  }
}
