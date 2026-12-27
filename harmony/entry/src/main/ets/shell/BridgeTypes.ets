import {
  base64UrlEncode,
  base64DecodeStrict,
  sha256,
  utf8Encode
} from '../core/Bytes';
import { J } from '../core/Json';
import { RpcClient, RpcError } from '../transport/RpcClient';
import {
  BRIDGE_CHAT_DISMISS_ZONE_GRANT,
  BRIDGE_MAX_DEPTH,
  BRIDGE_MAX_ERROR_MESSAGE_CHARS,
  BRIDGE_MAX_MESSAGE_BYTES,
  BRIDGE_MAX_METHOD_CHARS,
  BRIDGE_MAX_NODES,
  BRIDGE_MAX_REPLY_BYTES,
  BRIDGE_MAX_REPLY_PARTS,
  BRIDGE_MAX_ROUTE_HREF_CHARS,
  BRIDGE_MAX_ROUTE_PARAM_CHARS,
  BRIDGE_MAX_ROUTE_TRAIL_ENTRIES,
  BRIDGE_MAX_VIEWPORT_COLS,
  BRIDGE_MAX_VIEWPORT_ROWS,
  BRIDGE_PROTOCOL_VERSION,
  BRIDGE_ID_PATTERN,
  BRIDGE_ROUTE_HREF_PATTERN,
  BRIDGE_MAX_SAFE_AREA_INSET,
  isBridgeExternalLinkUrl,
  isPageStorageKey,
  readBridgeExternalLinkUrl,
  readBridgeRoute,
  routeToJ,
  RouteGrantEntry,
  RouteInfo
} from './BridgeRouting';

export const BRIDGE_MAX_ERROR_CODE_CHARS: number = 4 * 1024;
export const BRIDGE_TRUNCATION_MARK: string = ' [truncated]';
export const BRIDGE_UNREADABLE_ERROR_MESSAGE: string = 'error could not be read';
export const BRIDGE_MAX_CAUSE_DEPTH: number = 4;
export const BRIDGE_MAX_PAGE_STORAGE_VALUE_CHARS: number = 16 * 1024;
export const BRIDGE_MAX_PAGE_STORAGE_KEY_CHARS: number = 256;
export const BRIDGE_MAX_STORAGE_ENTRIES: number = 32;

export function utf8ByteLength(value: string): number {
  const firstNonAscii = value.search(/[\u0080-\uffff]/);
  if (firstNonAscii < 0) {
    return value.length;
  }
  return firstNonAscii + utf8Encode(value.substring(firstNonAscii)).byteLength;
}

export function isBridgeFrameWithinCap(raw: string): boolean {
  if (raw.length > BRIDGE_MAX_MESSAGE_BYTES) {
    return false;
  }
  if (raw.length * 3 <= BRIDGE_MAX_MESSAGE_BYTES) {
    return true;
  }
  return utf8ByteLength(raw) <= BRIDGE_MAX_MESSAGE_BYTES;
}

export class BridgeHostDisposedError extends Error {
  code: string = 'bridge_host_disposed';
  deliveryUnknown: boolean = false;

  constructor() {
    super('the page bridge was torn down before this request answered');
    this.name = 'BridgeHostDisposedError';
  }
}

export class BridgeCapExceededError extends Error {
  code: string = 'bridge_cap_exceeded';

  constructor(message: string) {
    super(message);
    this.name = 'BridgeCapExceededError';
  }
}

export class BridgeReplyUndeliverableError extends Error {
  code: string = 'reply-too-large';

  constructor(refusal: string) {
    super('the reply could not be delivered to the page (' + refusal + ')');
    this.name = 'BridgeReplyUndeliverableError';
    this.code = refusal;
  }
}

export class BridgeNativeVerbRefusedError extends Error {
  code: string = 'native_verb_failed';

  constructor(code: string, message: string) {
    super(message);
    this.name = 'BridgeNativeVerbRefusedError';
    this.code = code;
  }
}

export class BridgePageClientIdentityUnavailableError extends Error {
  code: string = 'bridge_client_identity_unavailable';

  constructor() {
    super('this shell cannot resolve the page client identity yet');
    this.name = 'BridgePageClientIdentityUnavailableError';
  }
}

export function isRpcDeliveryUnknown(error: Object | null | undefined): boolean {
  if (error instanceof RpcError) {
    return (error as RpcError).deliveryUnknown;
  }
  if (error instanceof BridgeHostDisposedError) {
    return (error as BridgeHostDisposedError).deliveryUnknown;
  }
  return false;
}

function errorCodeOf(error: Error): string | null {
  if (error instanceof BridgeHostDisposedError) {
    return (error as BridgeHostDisposedError).code;
  }
  if (error instanceof BridgeCapExceededError) {
    return (error as BridgeCapExceededError).code;
  }
  if (error instanceof BridgeReplyUndeliverableError) {
    return (error as BridgeReplyUndeliverableError).code;
  }
  if (error instanceof BridgeNativeVerbRefusedError) {
    return (error as BridgeNativeVerbRefusedError).code;
  }
  if (error instanceof BridgePageClientIdentityUnavailableError) {
    return (error as BridgePageClientIdentityUnavailableError).code;
  }
  return null;
}

function sliceAtCodeUnitLimit(value: string, limit: number): string {
  if (value.length <= limit) {
    return value;
  }
  const last = value.charCodeAt(limit - 1);
  const end = last >= 0xD800 && last <= 0xDBFF ? limit - 1 : limit;
  return value.substring(0, end);
}

function boundMessage(message: string): string {
  return message.length > BRIDGE_MAX_ERROR_MESSAGE_CHARS
    ? sliceAtCodeUnitLimit(message, BRIDGE_MAX_ERROR_MESSAGE_CHARS) + BRIDGE_TRUNCATION_MARK
    : message;
}

export class BridgeErrorCapture {
  category: string = 'Error';
  message: string = '';
  isRpcDeliveryUnknown: boolean = false;
  code: string | null = null;
  cause: BridgeErrorCapture | null = null;
}

export function captureBridgeError(error: Object | null | undefined, depth: number = 0): BridgeErrorCapture {
  const out = new BridgeErrorCapture();
  try {
    if (!(error instanceof Error)) {
      const err = error as Error;
      out.category = typeof error;
      out.message = boundMessage(error === null ? 'null' : (error === undefined ? 'undefined' :
        error.toString()));
      out.isRpcDeliveryUnknown = false;
      return out;
    }
    const err = error as Error;
    const name = err.name !== undefined && err.name.length > 0 ? err.name : 'Error';
    out.category = name;
    out.message = boundMessage(err.message === undefined ? '' : err.message);
    out.isRpcDeliveryUnknown = isRpcDeliveryUnknown(err);
    const code = errorCodeOf(err);
    if (code !== null && code.length <= BRIDGE_MAX_ERROR_CODE_CHARS) {
      out.code = code;
    }
  } catch (e) {
    out.category = 'Error';
    out.message = BRIDGE_UNREADABLE_ERROR_MESSAGE;
    out.isRpcDeliveryUnknown = false;
    out.code = null;
    out.cause = null;
  }
  return out;
}

export function errorCaptureToJ(capture: BridgeErrorCapture): J {
  const map = new Map<string, J>();
  map.set('category', J.vStr(capture.category));
  map.set('message', J.vStr(capture.message));
  map.set('isRpcDeliveryUnknown', J.vBool(capture.isRpcDeliveryUnknown));
  if (capture.code !== null) {
    map.set('code', J.vStr(capture.code));
  }
  if (capture.cause !== null) {
    map.set('cause', errorCaptureToJ(capture.cause));
  }
  return J.vObj(map);
}

function readErrorCapture(node: J | null, remainingCauses: number): BridgeErrorCapture | null {
  if (node === null || !node.isObj()) {
    return null;
  }
  const category = node.get('category');
  const message = node.get('message');
  const deliveryUnknown = node.get('isRpcDeliveryUnknown');
  if (category === null || category.kind !== J.STR || message === null || message.kind !== J.STR ||
    deliveryUnknown === null || deliveryUnknown.kind !== J.BOOL) {
    return null;
  }
  const capture = new BridgeErrorCapture();
  capture.category = category.s;
  capture.message = message.s;
  capture.isRpcDeliveryUnknown = deliveryUnknown.b;
  const codeNode = node.get('code');
  if (codeNode !== null && codeNode.kind === J.STR) {
    capture.code = codeNode.s;
  }
  if (remainingCauses > 0) {
    const causeNode = node.get('cause');
    if (causeNode !== null) {
      const cause = readErrorCapture(causeNode, remainingCauses - 1);
      if (cause === null) {
        return null;
      }
      capture.cause = cause;
    }
  }
  return capture;
}

/* Client to shell message parsing. */

export class BridgeRequestOptions {
  hasTimeoutMs: boolean = false;
  timeoutMs: number = 0;
  hasResponseTimeoutMs: boolean = false;
  responseTimeoutMs: number = 0;
  hasBudgetSpansConnect: boolean = false;
  budgetSpansConnect: boolean = false;
  hasFailWhenDisconnected: boolean = false;
  failWhenDisconnected: boolean = false;
}

export class BridgeClientMessage {
  type: string = '';
  storageKeys: string[] | null = null;
  connectionPathFrames: boolean = false;
  appInactiveFrames: boolean = false;
  appResumedFrames: boolean = false;
  botItemLinks: boolean = false;
  relayedGroupRooms: boolean = false;
  workspacePeerRoutes: boolean = false;
  connectorReturnFrames: boolean = false;
  id: string = '';
  method: string = '';
  hasParams: boolean = false;
  params: J | null = null;
  wantsBinary: boolean = false;
  envelope: J | null = null;
  options: BridgeRequestOptions | null = null;
  target: string = '';
  seq: number = 0;
  name: string = '';
  data: J = J.vObj();
}

export class BridgeClientRead {
  ok: boolean = false;
  refusal: string = '';
  message: BridgeClientMessage | null = null;
}

class WalkEntry {
  value: J;
  depth: number = 1;

  constructor(value: J, depth: number) {
    this.value = value;
    this.depth = depth;
  }
}

function inspectDocument(root: J): string | null {
  const pending: WalkEntry[] = [];
  pending.push(new WalkEntry(root, 1));
  let nodes = 1;
  while (pending.length > 0) {
    const entry = pending.pop();
    if (entry === undefined) {
      break;
    }
    if (entry.depth > BRIDGE_MAX_DEPTH) {
      return 'too-deep';
    }
    const children: J[] = [];
    if (entry.value.kind === J.ARR) {
      const arr = entry.value.asArray();
      if (arr !== null) {
        for (const item of arr) {
          children.push(item);
        }
      }
    } else if (entry.value.kind === J.OBJ) {
      const obj = entry.value.asObject();
      if (obj !== null) {
        obj.forEach((item: J) => {
          children.push(item);
        });
      }
    }
    nodes += children.length;
    if (nodes > BRIDGE_MAX_NODES) {
      return 'too-many-nodes';
    }
    for (const child of children) {
      pending.push(new WalkEntry(child, entry.depth + 1));
    }
  }
  return null;
}

export function parseBridgeMessageToJ(raw: string, pageToShell: boolean): J | null {
  if (!isBridgeFrameWithinCap(raw)) {
    return null;
  }
  const parsed = J.parse(raw);
  if (parsed === null) {
    return null;
  }
  if (pageToShell && inspectDocument(parsed) !== null) {
    return null;
  }
  return parsed;
}

function isIntNumber(value: number): boolean {
  return isFinite(value) && Math.floor(value) === value;
}

function readIntNode(node: J | null, min: number, max: number): number | null {
  if (node === null || node.kind !== J.NUM) {
    return null;
  }
  if (!isIntNumber(node.n) || node.n < min || node.n > max) {
    return null;
  }
  return node.n;
}

function readStringNode(node: J | null, minLen: number, maxLen: number): string | null {
  if (node === null || node.kind !== J.STR) {
    return null;
  }
  const s = node.s;
  if (s.length < minLen || s.length > maxLen) {
    return null;
  }
  return s;
}

function readBoolNode(node: J | null): boolean | null {
  if (node === null || node.kind !== J.BOOL) {
    return null;
  }
  return node.b;
}

function readVersionOk(node: J): boolean {
  const v = node.get('v');
  return v !== null && v.kind === J.NUM && v.n === BRIDGE_PROTOCOL_VERSION;
}

function readIdField(node: J): string | null {
  const id = node.get('id');
  if (id === null || id.kind !== J.STR || !BRIDGE_ID_PATTERN.test(id.s)) {
    return null;
  }
  return id.s;
}

function readMethodField(node: J): string | null {
  return readStringNode(node.get('method'), 1, BRIDGE_MAX_METHOD_CHARS);
}

function readEnvelopeField(node: J): J | null | string {
  if (!node.has('envelope')) {
    return null;
  }
  const env = node.get('envelope');
  if (env === null || !env.isObj()) {
    return 'invalid';
  }
  return env;
}

function readOptionsField(node: J): BridgeRequestOptions | null | string {
  if (!node.has('options')) {
    return null;
  }
  const raw = node.get('options');
  if (raw === null || !raw.isObj()) {
    return 'invalid';
  }
  const options = new BridgeRequestOptions();
  const timeout = raw.get('timeoutMs');
  if (timeout !== undefined && raw.has('timeoutMs')) {
    if (timeout === null || timeout.kind !== J.NUM || !isIntNumber(timeout.n) || timeout.n <= 0) {
      return 'invalid';
    }
    options.hasTimeoutMs = true;
    options.timeoutMs = timeout.n;
  }
  if (raw.has('responseTimeoutMs')) {
    const responseTimeout = raw.get('responseTimeoutMs');
    if (responseTimeout === null || responseTimeout.kind !== J.NUM ||
      !isIntNumber(responseTimeout.n) || responseTimeout.n <= 0) {
      return 'invalid';
    }
    options.hasResponseTimeoutMs = true;
    options.responseTimeoutMs = responseTimeout.n;
  }
  if (raw.has('budgetSpansConnect')) {
    const value = readBoolNode(raw.get('budgetSpansConnect'));
    if (value === null) {
      return 'invalid';
    }
    options.hasBudgetSpansConnect = true;
    options.budgetSpansConnect = value;
  }
  if (raw.has('failWhenDisconnected')) {
    const value = readBoolNode(raw.get('failWhenDisconnected'));
    if (value === null) {
      return 'invalid';
    }
    options.hasFailWhenDisconnected = true;
    options.failWhenDisconnected = value;
  }
  return options;
}

function parseReady(node: J): BridgeClientMessage | null {
  if (!readVersionOk(node)) {
    return null;
  }
  const message = new BridgeClientMessage();
  message.type = 'ready';
  if (node.has('storageKeys')) {
    const raw = node.get('storageKeys');
    const arr = raw === null ? null : raw.asArray();
    if (arr !== null && arr.length <= BRIDGE_MAX_STORAGE_ENTRIES) {
      const keys: string[] = [];
      let valid = true;
      for (const item of arr) {
        if (item.kind !== J.STR || item.s.length < 1 ||
          item.s.length > BRIDGE_MAX_PAGE_STORAGE_KEY_CHARS) {
          valid = false;
          break;
        }
        keys.push(item.s);
      }
      if (valid) {
        message.storageKeys = keys;
      }
    }
  }
  const flags: string[] = [
    'connectionPathFrames', 'appInactiveFrames', 'appResumedFrames', 'botItemLinks',
    'relayedGroupRooms', 'workspacePeerRoutes', 'connectorReturnFrames'
  ];
  const bind = (flag: string, value: boolean): void => {
    if (flag === 'connectionPathFrames') {
      message.connectionPathFrames = value;
    } else if (flag === 'appInactiveFrames') {
      message.appInactiveFrames = value;
    } else if (flag === 'appResumedFrames') {
      message.appResumedFrames = value;
    } else if (flag === 'botItemLinks') {
      message.botItemLinks = value;
    } else if (flag === 'relayedGroupRooms') {
      message.relayedGroupRooms = value;
    } else if (flag === 'workspacePeerRoutes') {
      message.workspacePeerRoutes = value;
    } else if (flag === 'connectorReturnFrames') {
      message.connectorReturnFrames = value;
    }
  };
  for (const flag of flags) {
    if (node.has(flag)) {
      const value = node.get(flag);
      bind(flag, value !== null && value.kind === J.BOOL && value.b === true);
    }
  }
  return message;
}

function parseRequest(node: J): BridgeClientMessage | null {
  if (!readVersionOk(node)) {
    return null;
  }
  const id = readIdField(node);
  const method = readMethodField(node);
  if (id === null || method === null) {
    return null;
  }
  const message = new BridgeClientMessage();
  message.type = 'request';
  message.id = id;
  message.method = method;
  if (node.has('params')) {
    const params = node.get('params');
    message.hasParams = true;
    message.params = params === null ? J.vNull() : params;
  }
  const envelope = readEnvelopeField(node);
  if (envelope === 'invalid') {
    return null;
  }
  message.envelope = envelope as J | null;
  const options = readOptionsField(node);
  if (options === 'invalid') {
    return null;
  }
  message.options = options as BridgeRequestOptions | null;
  return message;
}

function parseSubscribe(node: J): BridgeClientMessage | null {
  if (!readVersionOk(node)) {
    return null;
  }
  const id = readIdField(node);
  const method = readMethodField(node);
  if (id === null || method === null || !node.has('params')) {
    return null;
  }
  const message = new BridgeClientMessage();
  message.type = 'subscribe';
  message.id = id;
  message.method = method;
  const params = node.get('params');
  message.hasParams = true;
  message.params = params === null ? J.vNull() : params;
  if (node.has('wantsBinary')) {
    const wants = readBoolNode(node.get('wantsBinary'));
    if (wants === null) {
      return null;
    }
    message.wantsBinary = wants;
  }
  const envelope = readEnvelopeField(node);
  if (envelope === 'invalid') {
    return null;
  }
  message.envelope = envelope as J | null;
  return message;
}

function parseCancel(node: J): BridgeClientMessage | null {
  if (!readVersionOk(node)) {
    return null;
  }
  const id = readIdField(node);
  if (id === null) {
    return null;
  }
  const targetNode = node.get('target');
  if (targetNode === null || targetNode.kind !== J.STR ||
    (targetNode.s !== 'request' && targetNode.s !== 'subscription')) {
    return null;
  }
  const message = new BridgeClientMessage();
  message.type = 'cancel';
  message.id = id;
  message.target = targetNode.s;
  return message;
}

function parseAck(node: J): BridgeClientMessage | null {
  if (!readVersionOk(node)) {
    return null;
  }
  const id = readIdField(node);
  const seq = readIntNode(node.get('seq'), 0, Number.MAX_SAFE_INTEGER);
  if (id === null || seq === null) {
    return null;
  }
  const message = new BridgeClientMessage();
  message.type = 'ack';
  message.id = id;
  message.seq = seq;
  return message;
}

function parseClose(node: J): BridgeClientMessage | null {
  if (!readVersionOk(node)) {
    return null;
  }
  const message = new BridgeClientMessage();
  message.type = 'close';
  return message;
}

const FOREGROUND_REASONS: string[] = ['focus', 'app-resume', 'network-change'];
const HAPTICS_KINDS: string[] = ['mediumImpact', 'selection', 'success', 'error', 'edgeBump'];
const CLEARABLE_PARAMS: string[] = [
  'paneKey', 'botItem', 'homeDraft', 'expectedBotRuntimeId', 'paneIntent', 'open', 'openIntent'
];
const CONNECTOR_SOURCES: string[] = ['linear', 'github', 'slack', 'discord'];
const MODIFIER_STATES: string[] = ['off', 'once', 'locked'];

function parseToolbar(node: J): J | null {
  if (!node.isObj()) {
    return null;
  }
  const boolFields: string[] = [
    'canSend', 'canCompose', 'keyboardVisible', 'liveInputEnabled', 'phoneDisplayMode', 'runsAgent'
  ];
  const map = new Map<string, J>();
  for (const field of boolFields) {
    const value = readBoolNode(node.get(field));
    if (value === null) {
      return null;
    }
    map.set(field, J.vBool(value));
  }
  const modifiersNode = node.get('modifiers');
  if (modifiersNode === null || !modifiersNode.isObj()) {
    return null;
  }
  const modifierMap = new Map<string, J>();
  const modifierFields: string[] = ['ctrl', 'alt', 'shift'];
  for (const field of modifierFields) {
    const value = readStringNode(modifiersNode.get(field), 1, 16);
    if (value === null || !MODIFIER_STATES.includes(value)) {
      return null;
    }
    modifierMap.set(field, J.vStr(value));
  }
  map.set('modifiers', J.vObj(modifierMap));
  if (node.has('directionPadEnabled')) {
    const dir = readBoolNode(node.get('directionPadEnabled'));
    if (dir === null) {
      return null;
    }
    map.set('directionPadEnabled', J.vBool(dir));
  }
  return J.vObj(map);
}

function parseDismissZone(node: J | null): J | null | string {
  if (node === null) {
    return 'invalid';
  }
  if (node.kind === J.NULL) {
    return J.vNull();
  }
  if (!node.isObj()) {
    return 'invalid';
  }
  const fields: string[] = ['composerHeight', 'startBottom', 'startLeft', 'startRight'];
  const values: number[] = [];
  for (const field of fields) {
    const raw = node.get(field);
    if (raw === null || raw.kind !== J.NUM || !isFinite(raw.n) || raw.n < 0 ||
      raw.n > BRIDGE_MAX_SAFE_AREA_INSET) {
      return 'invalid';
    }
    values.push(raw.n);
  }
  const composerHeight = values[0];
  const startBottom = values[1];
  const startLeft = values[2];
  const startRight = values[3];
  if (!(composerHeight > 0 && startBottom > 0 && startRight > startLeft)) {
    return 'invalid';
  }
  const map = new Map<string, J>();
  map.set('composerHeight', J.vNum(composerHeight));
  map.set('startBottom', J.vNum(startBottom));
  map.set('startLeft', J.vNum(startLeft));
  map.set('startRight', J.vNum(startRight));
  return J.vObj(map);
}

function parseNotify(node: J): BridgeClientMessage | null {
  if (!readVersionOk(node)) {
    return null;
  }
  const nameNode = node.get('name');
  if (nameNode === null || nameNode.kind !== J.STR) {
    return null;
  }
  const name = nameNode.s;
  const map = new Map<string, J>();

  if (name === 'foreground') {
    if (node.has('reason')) {
      const reason = node.get('reason');
      if (reason === null || reason.kind !== J.STR || !FOREGROUND_REASONS.includes(reason.s)) {
        return null;
      }
      map.set('reason', J.vStr(reason.s));
    }
  } else if (name === 'navigate') {
    const href = node.get('href');
    if (href === null || href.kind !== J.STR || href.s.length < 1 ||
      href.s.length > BRIDGE_MAX_ROUTE_HREF_CHARS || !BRIDGE_ROUTE_HREF_PATTERN.test(href.s)) {
      return null;
    }
    map.set('href', J.vStr(href.s));
    if (node.has('replace')) {
      const replace = readBoolNode(node.get('replace'));
      if (replace !== true) {
        return null;
      }
      map.set('replace', J.vBool(true));
    }
  } else if (name === 'navigate-back' || name === 'liveness-probe' || name === 'painted') {
    // no fields
  } else if (name === 'externalLink') {
    const url = node.get('url');
    if (url === null || url.kind !== J.STR || url.s.length < 1 ||
      url.s.length > BRIDGE_MAX_EXTERNAL_LINK_CHARS_LOCAL || !isBridgeExternalLinkUrl(url.s)) {
      return null;
    }
    map.set('url', J.vStr(url.s));
  } else if (name === 'storage') {
    if (node.has('writeId')) {
      const writeId = readIntNode(node.get('writeId'), 1, Number.MAX_SAFE_INTEGER);
      if (writeId !== null) {
        map.set('writeId', J.vNum(writeId));
      }
    }
    const key = readStringNode(node.get('key'), 1, BRIDGE_MAX_PAGE_STORAGE_KEY_CHARS);
    if (key === null || !isPageStorageKey(key)) {
      return null;
    }
    if (!node.has('value')) {
      return null;
    }
    const value = node.get('value');
    if (value === null) {
      return null;
    }
    if (value.kind === J.NULL) {
      map.set('value', J.vNull());
    } else if (value.kind === J.STR && value.s.length <= BRIDGE_MAX_PAGE_STORAGE_VALUE_CHARS) {
      map.set('value', J.vStr(value.s));
    } else {
      return null;
    }
    map.set('key', J.vStr(key));
  } else if (name === 'terminalViewport') {
    const terminal = node.get('terminal');
    if (terminal === null || terminal.kind !== J.STR || terminal.s.length < 1) {
      return null;
    }
    const cols = readIntNode(node.get('cols'), 1, BRIDGE_MAX_VIEWPORT_COLS);
    const rows = readIntNode(node.get('rows'), 1, BRIDGE_MAX_VIEWPORT_ROWS);
    if (cols === null || rows === null) {
      return null;
    }
    map.set('terminal', J.vStr(terminal.s));
    map.set('cols', J.vNum(cols));
    map.set('rows', J.vNum(rows));
  } else if (name === 'fault') {
    const error = readErrorCapture(node.get('error'), BRIDGE_MAX_CAUSE_DEPTH);
    if (error === null) {
      return null;
    }
    map.set('error', errorCaptureToJ(error));
    const stacks: string[] = ['stack', 'componentStack'];
    for (const field of stacks) {
      if (node.has(field)) {
        const value = readStringNode(node.get(field), 0, 8000);
        if (value !== null) {
          map.set(field, J.vStr(value));
        }
      }
    }
  } else if (name === 'native.haptics.trigger') {
    const kind = readStringNode(node.get('kind'), 1, 64);
    if (kind === null || !HAPTICS_KINDS.includes(kind)) {
      return null;
    }
    map.set('kind', J.vStr(kind));
  } else if (name === 'route-param-clear') {
    const param = readStringNode(node.get('param'), 1, 64);
    if (param === null || !CLEARABLE_PARAMS.includes(param)) {
      return null;
    }
    const value = readStringNode(node.get('value'), 1, BRIDGE_MAX_ROUTE_PARAM_CHARS);
    if (value === null) {
      return null;
    }
    map.set('param', J.vStr(param));
    map.set('value', J.vStr(value));
  } else if (name === 'back-claim') {
    const claimed = readBoolNode(node.get('claimed'));
    if (claimed === null) {
      return null;
    }
    map.set('claimed', J.vBool(claimed));
  } else if (name === 'location') {
    const href = node.get('href');
    if (href === null || href.kind !== J.STR || href.s.length < 1 ||
      href.s.length > BRIDGE_MAX_ROUTE_HREF_CHARS || !BRIDGE_ROUTE_HREF_PATTERN.test(href.s)) {
      return null;
    }
    map.set('href', J.vStr(href.s));
    if (node.has('trail')) {
      const rawTrail = node.get('trail');
      const arr = rawTrail === null ? null : rawTrail.asArray();
      if (arr === null || arr.length < 2 || arr.length > BRIDGE_MAX_ROUTE_TRAIL_ENTRIES) {
        return null;
      }
      const trail: J[] = [];
      for (const item of arr) {
        if (item.kind !== J.STR || item.s.length < 1 ||
          item.s.length > BRIDGE_MAX_ROUTE_HREF_CHARS || !BRIDGE_ROUTE_HREF_PATTERN.test(item.s)) {
          return null;
        }
        trail.push(J.vStr(item.s));
      }
      map.set('trail', J.vArr(trail));
    }
  } else if (name === 'swapSafe') {
    const safe = readBoolNode(node.get('safe'));
    const round = readIntNode(node.get('round'), 0, Number.MAX_SAFE_INTEGER);
    if (safe === null || round === null) {
      return null;
    }
    map.set('safe', J.vBool(safe));
    map.set('round', J.vNum(round));
  } else if (name === 'terminal-key-rail-claim') {
    const claimed = readBoolNode(node.get('claimed'));
    if (claimed === null) {
      return null;
    }
    map.set('claimed', J.vBool(claimed));
    if (node.has('inputOwner')) {
      const owner = readStringNode(node.get('inputOwner'), 1, 128);
      if (owner === null) {
        return null;
      }
      map.set('inputOwner', J.vStr(owner));
    }
    if (node.has('toolbar')) {
      const toolbarNode = node.get('toolbar');
      const toolbar = toolbarNode === null ? null : parseToolbar(toolbarNode);
      if (toolbar === null) {
        return null;
      }
      map.set('toolbar', toolbar);
    }
  } else if (name === 'connectorReturnClaim') {
    const rawSources = node.get('sources');
    if (rawSources === null || rawSources.kind !== J.ARR) {
      return null;
    }
    const arr = rawSources.asArray();
    if (arr === null || arr.length > CONNECTOR_SOURCES.length) {
      return null;
    }
    const sources: J[] = [];
    for (const item of arr) {
      if (item.kind !== J.STR || !CONNECTOR_SOURCES.includes(item.s)) {
        return null;
      }
      sources.push(J.vStr(item.s));
    }
    map.set('sources', J.vArr(sources));
    if (node.has('reassert')) {
      const reassert = readBoolNode(node.get('reassert'));
      if (reassert !== true) {
        return null;
      }
      map.set('reassert', J.vBool(true));
    }
  } else if (name === 'chatDismissZone') {
    const rawZone = node.get('zone');
    if (rawZone === null) {
      return null;
    }
    const zone = parseDismissZone(rawZone);
    if (zone === 'invalid') {
      return null;
    }
    map.set('zone', zone as J);
  } else {
    return null;
  }

  const message = new BridgeClientMessage();
  message.type = 'notify';
  message.name = name;
  message.data = J.vObj(map);
  return message;
}

export function readBridgeClientMessage(raw: string): BridgeClientRead {
  const result = new BridgeClientRead();
  if (!isBridgeFrameWithinCap(raw)) {
    result.refusal = 'oversized';
    return result;
  }
  const parsed = J.parse(raw);
  if (parsed === null) {
    result.refusal = 'malformed-json';
    return result;
  }
  const documentIssue = inspectDocument(parsed);
  if (documentIssue !== null) {
    result.refusal = documentIssue;
    return result;
  }
  if (!parsed.isObj()) {
    result.refusal = 'unrecognised-message';
    return result;
  }
  const typeNode = parsed.get('type');
  if (typeNode === null || typeNode.kind !== J.STR) {
    result.refusal = 'unrecognised-message';
    return result;
  }
  let message: BridgeClientMessage | null = null;
  if (typeNode.s === 'ready') {
    message = parseReady(parsed);
  } else if (typeNode.s === 'request') {
    message = parseRequest(parsed);
  } else if (typeNode.s === 'subscribe') {
    message = parseSubscribe(parsed);
  } else if (typeNode.s === 'cancel') {
    message = parseCancel(parsed);
  } else if (typeNode.s === 'ack') {
    message = parseAck(parsed);
  } else if (typeNode.s === 'notify') {
    message = parseNotify(parsed);
  } else if (typeNode.s === 'close') {
    message = parseClose(parsed);
  }
  if (message === null) {
    result.refusal = 'unrecognised-message';
    return result;
  }
  result.ok = true;
  result.message = message;
  return result;
}

export function readRefusedBridgeFrameId(raw: string): string | null {
  if (!isBridgeFrameWithinCap(raw)) {
    return null;
  }
  const parsed = J.parse(raw);
  if (parsed === null || !parsed.isObj()) {
    return null;
  }
  const id = parsed.get('id');
  if (id !== null && id.kind === J.STR && BRIDGE_ID_PATTERN.test(id.s)) {
    return id.s;
  }
  return null;
}

export function isRpcResponseJ(result: J | null): boolean {
  if (result === null || !result.isObj()) {
    return false;
  }
  const id = result.get('id');
  if (id === null || id.kind !== J.STR) {
    return false;
  }
  const ok = result.get('ok');
  if (ok === null || ok.kind !== J.BOOL) {
    return false;
  }
  if (ok.b) {
    return result.has('result');
  }
  const error = result.get('error');
  if (error === null || !error.isObj()) {
    return false;
  }
  const code = error.get('code');
  const message = error.get('message');
  return code !== null && code.kind === J.STR && message !== null && message.kind === J.STR;
}

/* Reply chunking. */

export class BridgeReplySplit {
  ok: boolean = false;
  refusal: string = '';
  frames: string[] = [];
}

function partHead(head: string, index: number, of: number): string {
  return head + '"part":{"i":' + index + ',"of":' + of + '},"chunk":';
}

function splitsASurrogatePair(value: string, end: number): boolean {
  if (end >= value.length || end <= 0) {
    return false;
  }
  const before = value.charCodeAt(end - 1);
  const after = value.charCodeAt(end);
  return before >= 0xD800 && before <= 0xDBFF && after >= 0xDC00 && after <= 0xDFFF;
}

export function splitBridgeReply(id: string, payload: J): BridgeReplySplit {
  const result = new BridgeReplySplit();
  let serialized: string;
  try {
    serialized = payload.text();
  } catch (e) {
    result.refusal = 'malformed-json';
    return result;
  }
  const payloadBytes = utf8ByteLength(serialized);
  if (payloadBytes > BRIDGE_MAX_REPLY_BYTES) {
    result.refusal = 'reply-too-large';
    return result;
  }
  const head = '{"v":1,"type":"reply","id":' + J.quote(id) + ',';
  const wholeHead = head + '"payload":';
  if (utf8ByteLength(wholeHead) + payloadBytes + 1 <= BRIDGE_MAX_MESSAGE_BYTES) {
    result.ok = true;
    result.frames.push(wholeHead + serialized + '}');
    return result;
  }
  const envelopeBytes = utf8ByteLength(partHead(head, BRIDGE_MAX_REPLY_PARTS,
    BRIDGE_MAX_REPLY_PARTS)) + 1;
  const chunks: string[] = [];
  let start = 0;
  while (start < serialized.length) {
    let end = Math.min(serialized.length, start + BRIDGE_MAX_MESSAGE_BYTES);
    let escaped = '';
    while (true) {
      const candidate = J.quote(serialized.substring(start, end));
      const bytes = envelopeBytes + utf8ByteLength(candidate);
      if (end - start <= 1 || bytes <= BRIDGE_MAX_MESSAGE_BYTES) {
        if (end - start > 1 && splitsASurrogatePair(serialized, end)) {
          end = end - 1;
          escaped = J.quote(serialized.substring(start, end));
        } else {
          escaped = candidate;
        }
        break;
      }
      const scaled = Math.floor((end - start) * (BRIDGE_MAX_MESSAGE_BYTES / bytes));
      end = start + Math.max(1, Math.min(scaled, end - start - 1));
    }
    chunks.push(escaped);
    start = end;
  }
  for (let i = 0; i < chunks.length; i++) {
    result.frames.push(partHead(head, i, chunks.length) + chunks[i] + '}');
  }
  result.ok = true;
  return result;
}

/* Connection snapshot. */

export class BridgeConnectionSnapshot {
  state: string = 'disconnected';
  reconnectAttempt: number = 0;
  lastConnectedAt: number | null = null;
  lastInboundAt: number | null = null;
  generation: number | null = null;
}

export function readBridgeConnectionSnapshot(client: RpcClient,
  state: string | null = null): BridgeConnectionSnapshot {
  const snapshot = new BridgeConnectionSnapshot();
  snapshot.state = state === null ? client.getState() : state;
  snapshot.reconnectAttempt = client.getReconnectAttempt();
  snapshot.lastConnectedAt = client.getLastConnectedAt();
  const inbound = client.getLastInboundAt();
  snapshot.lastInboundAt = inbound === null ? null : inbound;
  snapshot.generation = null;
  return snapshot;
}

export function connectionSnapshotToJ(snapshot: BridgeConnectionSnapshot): J {
  const map = new Map<string, J>();
  map.set('state', J.vStr(snapshot.state));
  map.set('reconnectAttempt', J.vNum(snapshot.reconnectAttempt));
  map.set('lastConnectedAt', snapshot.lastConnectedAt === null ? J.vNull() :
    J.vNum(snapshot.lastConnectedAt));
  map.set('lastInboundAt', snapshot.lastInboundAt === null ? J.vNull() :
    J.vNum(snapshot.lastInboundAt));
  map.set('generation', snapshot.generation === null ? J.vNull() : J.vNum(snapshot.generation));
  return J.vObj(map);
}

/* Init frame. */

export class BridgeSafeAreaInsets {
  top: number = 0;
  left: number = 0;
  right: number = 0;
  bottom: number = 0;
}

export function safeAreaIsZero(insets: BridgeSafeAreaInsets): boolean {
  return insets.top === 0 && insets.left === 0 && insets.right === 0 && insets.bottom === 0;
}

export class BridgeInitHost {
  pairedPeerFingerprint: string | null = null;
  id: string = '';
  name: string = '';
  personalName: string | null = null;
  lastKnownMachineName: string | null = null;
  lastKnownHostPlatform: string | null = null;
  endpoint: string = '';
  lastConnected: number = 0;
}

export class BridgeInitArgs {
  sessionId: string = '';
  buildId: string = '';
  connection: J = J.vNull();
  granted: string[] = [];
  route: RouteInfo = new RouteInfo();
  safeAreaInsets: BridgeSafeAreaInsets | null = null;
  keyboardInset: number = 0;
  pageGeometry: J | null = null;
  foldDivision: J | null = null;
  refreshTerminalShortcuts: boolean = false;
  terminalKeyRail: J | null = null;
  colorScheme: string | null = null;
  uiLocale: string | null = null;
  pageRoutes: string[] = [];
  pageRouteGrants: RouteGrantEntry[] | null = null;
  host: BridgeInitHost = new BridgeInitHost();
  storage: Map<string, string> = new Map<string, string>();
  storageWriteId: number | null = null;
  storageOversize: string[] | null = null;
  ownsHostArea: boolean = false;
  hostStatus: J | null = null;
  hostStatusComplete: boolean = false;
  hostStatusValue: J | null = null;
}

function isEmptyPageGeometryJ(node: J): boolean {
  if (!node.isObj()) {
    return false;
  }
  const occlusions = node.get('occlusions');
  if (occlusions === null || !occlusions.isArr() || occlusions.a.length !== 0) {
    return false;
  }
  const sideRail = node.get('sideRail');
  if (sideRail === null || sideRail.kind !== J.BOOL || sideRail.b) {
    return false;
  }
  return !node.has('directionPadAvailable');
}

export function buildBridgeInitFrame(args: BridgeInitArgs): J {
  const map = new Map<string, J>();
  map.set('v', J.vNum(BRIDGE_PROTOCOL_VERSION));
  map.set('type', J.vStr('init'));
  map.set('sessionId', J.vStr(args.sessionId));
  map.set('buildId', J.vStr(args.buildId));
  map.set('connection', args.connection);
  const grantsMap = new Map<string, J>();
  const rpcMap = new Map<string, J>();
  rpcMap.set('maxPendingRequests', J.vNum(64));
  rpcMap.set('maxSubscriptions', J.vNum(32));
  grantsMap.set('rpc', J.vObj(rpcMap));
  const native: J[] = [];
  for (const grant of args.granted) {
    native.push(J.vStr(grant));
  }
  grantsMap.set('native', J.vArr(native));
  map.set('grants', J.vObj(grantsMap));
  map.set('route', routeToJ(args.route));
  if (args.safeAreaInsets !== null && !safeAreaIsZero(args.safeAreaInsets)) {
    const insetsMap = new Map<string, J>();
    insetsMap.set('top', J.vNum(args.safeAreaInsets.top));
    insetsMap.set('left', J.vNum(args.safeAreaInsets.left));
    insetsMap.set('right', J.vNum(args.safeAreaInsets.right));
    insetsMap.set('bottom', J.vNum(args.safeAreaInsets.bottom));
    map.set('safeAreaInsets', J.vObj(insetsMap));
  }
  if (args.keyboardInset !== 0) {
    map.set('keyboardInset', J.vNum(args.keyboardInset));
  }
  if (args.pageGeometry !== null && !isEmptyPageGeometryJ(args.pageGeometry)) {
    map.set('pageGeometry', args.pageGeometry);
  }
  if (args.foldDivision !== null) {
    map.set('foldDivision', args.foldDivision);
  }
  if (args.refreshTerminalShortcuts) {
    map.set('refreshTerminalShortcuts', J.vBool(true));
  }
  if (args.terminalKeyRail !== null) {
    const railArr = args.terminalKeyRail.asArray();
    if (railArr !== null && railArr.length > 0) {
      map.set('terminalKeyRail', args.terminalKeyRail);
    }
  }
  if (args.colorScheme === 'light') {
    map.set('colorScheme', J.vStr('light'));
  }
  if (args.uiLocale !== null) {
    map.set('uiLocale', J.vStr(args.uiLocale));
  }
  const routes: J[] = [];
  for (const route of args.pageRoutes) {
    routes.push(J.vStr(route));
  }
  map.set('pageRoutes', J.vArr(routes));
  if (args.pageRouteGrants !== null) {
    const pairs: J[] = [];
    for (const entry of args.pageRouteGrants) {
      const pairMap = new Map<string, J>();
      pairMap.set('pathname', J.vStr(entry.pathname));
      const grantArr: J[] = [];
      for (const grant of entry.grants) {
        grantArr.push(J.vStr(grant));
      }
      pairMap.set('grants', J.vArr(grantArr));
      pairs.push(J.vObj(pairMap));
    }
    map.set('pageRouteGrants', J.vArr(pairs));
  }
  map.set('host', initHostToJ(args.host));
  const storageMap = new Map<string, J>();
  args.storage.forEach((value: string, key: string) => {
    storageMap.set(key, J.vStr(value));
  });
  map.set('storage', J.vObj(storageMap));
  if (args.storageWriteId !== null) {
    map.set('storageWriteId', J.vNum(args.storageWriteId));
  }
  if (args.storageOversize !== null && args.storageOversize.length > 0) {
    const oversize: J[] = [];
    for (const key of args.storageOversize) {
      oversize.push(J.vStr(key));
    }
    map.set('storageOversize', J.vArr(oversize));
  }
  if (args.ownsHostArea) {
    map.set('ownsHostArea', J.vBool(true));
  }
  if (args.hostStatus !== null) {
    map.set('hostStatus', args.hostStatus);
  }
  if (args.hostStatusComplete) {
    map.set('hostStatusComplete', J.vBool(true));
  }
  return J.vObj(map);
}

function initHostToJ(host: BridgeInitHost): J {
  const map = new Map<string, J>();
  if (host.pairedPeerFingerprint !== null &&
    /^[A-Za-z0-9_-]{43}$/.test(host.pairedPeerFingerprint)) {
    map.set('pairedPeerFingerprint', J.vStr(host.pairedPeerFingerprint));
  }
  map.set('id', J.vStr(host.id));
  map.set('name', J.vStr(host.name));
  if (host.personalName !== null && host.personalName.length >= 1 &&
    host.personalName.length <= 1024) {
    map.set('personalName', J.vStr(host.personalName));
  }
  if (host.lastKnownMachineName !== null && host.lastKnownMachineName.length >= 1 &&
    host.lastKnownMachineName.length <= 1024) {
    map.set('lastKnownMachineName', J.vStr(host.lastKnownMachineName));
  }
  if (host.lastKnownHostPlatform !== null && host.lastKnownHostPlatform.length > 0) {
    map.set('lastKnownHostPlatform', J.vStr(host.lastKnownHostPlatform));
  }
  map.set('endpoint', J.vStr(host.endpoint));
  map.set('lastConnected', J.vNum(host.lastConnected));
  return J.vObj(map);
}

export function pairedPeerFingerprint(publicKeyB64: string): string | null {
  const bytes = base64DecodeStrict(publicKeyB64);
  if (bytes === null || bytes.byteLength !== 32) {
    return null;
  }
  const hash = sha256(bytes);
  return base64UrlEncode(hash);
}

export function bridgeEventEnvelopeBytes(id: string): number {
  const text = '{"v":1,"type":"event","id":"' + id + '","seq":9007199254740991,"payload":0}';
  return text.length;
}

export function terminalStreamMaxPayloadBytes(id: string): number {
  return BRIDGE_MAX_MESSAGE_BYTES - bridgeEventEnvelopeBytes(id);
}

export const BRIDGE_MAX_EXTERNAL_LINK_CHARS_LOCAL: number = 16_384;

export function isDesktopGrant(grant: string): boolean {
  return grant.length > 0;
}

export const BRIDGE_CHAT_DISMISS_ZONE_GRANT_NAME: string = BRIDGE_CHAT_DISMISS_ZONE_GRANT;
