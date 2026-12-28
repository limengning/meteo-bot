import { mobileT } from '../i18n/MobileI18n';
import { url } from '@kit.ArkTS';
import { J } from '../core/Json';

export class PickerOption {
  label: string = '';
  subtitle: string = '';
  value: string = '';
  section: string = '';

  constructor(label: string, value: string, subtitle: string = '', section: string = '') {
    this.label = label;
    this.value = value;
    this.subtitle = subtitle;
    this.section = section;
  }
}

export class TerminalKeyDef {
  id: string = '';
  label: string = '';
  title: string = '';
  bytes: string = '';

  constructor(id: string, label: string, bytes: string, title: string = '') {
    this.id = id;
    this.label = label;
    this.bytes = bytes;
    this.title = title.length > 0 ? title : label;
  }
}

export const TERMINAL_KEY_DEFS: TerminalKeyDef[] = [
  new TerminalKeyDef('escape', 'Esc', '\x1b', 'Escape'),
  new TerminalKeyDef('tab', 'Tab', '\t', 'Tab'),
  new TerminalKeyDef('enter', 'Enter', '\r', 'Enter'),
  new TerminalKeyDef('shiftTab', '⇧Tab', '\x1b[Z', 'Shift Tab'),
  new TerminalKeyDef('space', 'Space', ' ', 'Space'),
  new TerminalKeyDef('backspace', '⌫', '\x7f', 'Backspace'),
  new TerminalKeyDef('delete', 'Del', '\x1b[3~'),
  new TerminalKeyDef('arrowUp', '↑', '\x1b[A'),
  new TerminalKeyDef('arrowDown', '↓', '\x1b[B'),
  new TerminalKeyDef('arrowLeft', '←', '\x1b[D'),
  new TerminalKeyDef('arrowRight', '→', '\x1b[C'),
  new TerminalKeyDef('ctrlC', 'Ctrl+C', '\x03'),
  new TerminalKeyDef('ctrlD', 'Ctrl+D', '\x04'),
  new TerminalKeyDef('ctrlL', 'Ctrl+L', '\x0c'),
  new TerminalKeyDef('ctrlZ', 'Ctrl+Z', '\x1a'),
  new TerminalKeyDef('ctrlR', 'Ctrl+R', '\x12'),
  new TerminalKeyDef('ctrlA', 'Ctrl+A', '\x01'),
  new TerminalKeyDef('ctrlE', 'Ctrl+E', '\x05'),
  new TerminalKeyDef('ctrlW', 'Ctrl+W', '\x17'),
  new TerminalKeyDef('ctrlU', 'Ctrl+U', '\x15')
];

export const TERMINAL_RAIL_KEY_IDS: string[] = [
  'escape', 'tab', 'arrowUp', 'arrowDown', 'arrowLeft', 'arrowRight', 'backspace'
];

export const TOOLBAR_ACTION_IDS: string[] = ['dpad', 'shortcuts', 'paste', 'history'];
export const TOOLBAR_MODIFIER_IDS: string[] = ['ctrl', 'alt'];
export const DEFAULT_TOOLBAR_ITEM_IDS: string[] = [
  'ctrl', 'escape', 'tab', 'dpad', 'shortcuts', 'paste', 'enter'
];
export const CUSTOM_TOOLBAR_PREFIX: string = 'custom:';

export function terminalKeyDef(id: string): TerminalKeyDef | null {
  for (const def of TERMINAL_KEY_DEFS) {
    if (def.id === id) {
      return def;
    }
  }
  return null;
}

function plainKeyText(text: string): string {
  let out = '';
  for (let i = 0; i < text.length; i++) {
    const ch = text[i];
    if ((ch >= 'a' && ch <= 'z') || (ch >= 'A' && ch <= 'Z') || (ch >= '0' && ch <= '9')) {
      out += ch.toLowerCase();
    }
  }
  return out;
}

export function terminalKeyRowGlyph(def: TerminalKeyDef): string {
  return plainKeyText(def.title).startsWith(plainKeyText(def.label)) ? '' : def.label;
}

export class CustomKeyModel {
  id: string = '';
  label: string = '';
  bytes: string = '';
  enter: boolean = false;
  visible: boolean = true;
}

export function customKeyDisplayBytes(key: CustomKeyModel): string {
  return key.bytes.replace(/\r/g, ' ↵');
}

export function parseCustomKeys(raw: string): CustomKeyModel[] {
  const out: CustomKeyModel[] = [];
  const node = J.parse(raw);
  if (node === null || !node.isArr()) {
    return out;
  }
  for (const item of node.a) {
    if (!item.isObj()) {
      continue;
    }
    const id = item.str('id');
    const label = item.str('label');
    const bytes = item.str('bytes');
    const enter = item.bool('enter');
    if (id === null || label === null || bytes === null || enter === null) {
      continue;
    }
    const key = new CustomKeyModel();
    key.id = id;
    key.label = label;
    key.bytes = bytes;
    key.enter = enter;
    const visible = item.bool('visible');
    key.visible = visible === null ? true : visible;
    out.push(key);
  }
  return out;
}

export function serializeCustomKeys(keys: CustomKeyModel[]): string {
  const arr: J[] = [];
  for (const key of keys) {
    const map = new Map<string, J>();
    map.set('id', J.vStr(key.id));
    map.set('label', J.vStr(key.label));
    map.set('bytes', J.vStr(key.bytes));
    map.set('enter', J.vBool(key.enter));
    if (!key.visible) {
      map.set('visible', J.vBool(false));
    }
    arr.push(J.vObj(map));
  }
  return J.vArr(arr).text();
}

export class TerminalAccessoryLayoutState {
  orderedBuiltInIds: string[] = [];
  visibleBuiltInIds: string[] = [];
  directionPadEnabled: boolean = true;
  smartRail: boolean = true;
  toolbarItemIds: string[] | null = null;
}

function allBuiltInIds(): string[] {
  const ids: string[] = [];
  for (const def of TERMINAL_KEY_DEFS) {
    ids.push(def.id);
  }
  return ids;
}

export function defaultTerminalAccessoryLayout(): TerminalAccessoryLayoutState {
  const layout = new TerminalAccessoryLayoutState();
  layout.orderedBuiltInIds = allBuiltInIds();
  layout.visibleBuiltInIds = allBuiltInIds();
  layout.directionPadEnabled = true;
  layout.smartRail = true;
  layout.toolbarItemIds = null;
  return layout;
}

export function cloneTerminalLayout(src: TerminalAccessoryLayoutState): TerminalAccessoryLayoutState {
  const out = new TerminalAccessoryLayoutState();
  out.orderedBuiltInIds = src.orderedBuiltInIds.slice();
  out.visibleBuiltInIds = src.visibleBuiltInIds.slice();
  out.directionPadEnabled = src.directionPadEnabled;
  out.smartRail = src.smartRail;
  out.toolbarItemIds = src.toolbarItemIds === null ? null : src.toolbarItemIds.slice();
  return out;
}

function isKnownBuiltIn(id: string): boolean {
  return terminalKeyDef(id) !== null;
}

function stringArrayOf(node: J): string[] | null {
  if (!node.isArr()) {
    return null;
  }
  const out: string[] = [];
  for (const item of node.a) {
    if (!item.isStr()) {
      return null;
    }
    out.push(item.s);
  }
  return out;
}

function dedupeKnown(ids: string[]): string[] {
  const out: string[] = [];
  for (const id of ids) {
    if (isKnownBuiltIn(id) && out.indexOf(id) === -1) {
      out.push(id);
    }
  }
  return out;
}

function insertMissingBuiltIns(ordered: string[]): string[] {
  const out: string[] = [];
  for (const id of ordered) {
    out.push(id);
  }
  for (let i = 0; i < TERMINAL_KEY_DEFS.length; i++) {
    const id = TERMINAL_KEY_DEFS[i].id;
    if (out.indexOf(id) !== -1) {
      continue;
    }
    let insertAt = 0;
    for (let j = i - 1; j >= 0; j--) {
      const at = out.indexOf(TERMINAL_KEY_DEFS[j].id);
      if (at !== -1) {
        insertAt = at + 1;
        break;
      }
    }
    out.splice(insertAt, 0, id);
  }
  return out;
}

function knownToolbarId(id: string): boolean {
  if (TOOLBAR_ACTION_IDS.indexOf(id) !== -1 || TOOLBAR_MODIFIER_IDS.indexOf(id) !== -1) {
    return true;
  }
  if (id.startsWith(CUSTOM_TOOLBAR_PREFIX) && id.length > CUSTOM_TOOLBAR_PREFIX.length) {
    return true;
  }
  return isKnownBuiltIn(id);
}

function normalizeToolbarIdsInput(ids: string[]): string[] {
  const out: string[] = [];
  for (const id of ids) {
    if (knownToolbarId(id) && out.indexOf(id) === -1) {
      out.push(id);
    }
  }
  return out;
}

export function parseTerminalAccessoryLayout(raw: string): TerminalAccessoryLayoutState {
  const fallback = defaultTerminalAccessoryLayout();
  if (raw.length === 0) {
    return fallback;
  }
  const node = J.parse(raw);
  if (node === null || !node.isObj()) {
    return fallback;
  }
  const version = node.num('version');
  if (version !== 2) {
    return fallback;
  }
  const orderedNode = node.get('orderedBuiltInIds');
  const visibleNode = node.get('visibleBuiltInIds');
  if (orderedNode === null || visibleNode === null) {
    return fallback;
  }
  const orderedInput = stringArrayOf(orderedNode);
  const visibleInput = stringArrayOf(visibleNode);
  if (orderedInput === null || visibleInput === null) {
    return fallback;
  }
  const ordered = insertMissingBuiltIns(dedupeKnown(orderedInput));
  const visibleSet = dedupeKnown(visibleInput);
  const out = new TerminalAccessoryLayoutState();
  out.orderedBuiltInIds = ordered;
  const visibleOut: string[] = [];
  for (const id of ordered) {
    if (visibleSet.indexOf(id) !== -1) {
      visibleOut.push(id);
    }
  }
  out.visibleBuiltInIds = visibleOut;
  out.directionPadEnabled = node.bool('directionPadEnabled') !== false;
  out.smartRail = node.bool('agentKeys') !== false;
  const toolbarNode = node.get('toolbarItemIds');
  if (toolbarNode !== null) {
    const toolbarInput = stringArrayOf(toolbarNode);
    if (toolbarInput !== null && toolbarInput.length > 0) {
      out.toolbarItemIds = normalizeToolbarIdsInput(toolbarInput);
    }
  }
  return out;
}

export function serializeTerminalAccessoryLayout(layout: TerminalAccessoryLayoutState): string {
  const map = new Map<string, J>();
  map.set('version', J.vNum(2));
  map.set('directionPadEnabled', J.vBool(layout.directionPadEnabled));
  map.set('smartRail', J.vBool(layout.smartRail));
  map.set('agentKeys', J.vBool(layout.smartRail));
  const ordered: J[] = [];
  for (const id of layout.orderedBuiltInIds) {
    ordered.push(J.vStr(id));
  }
  map.set('orderedBuiltInIds', J.vArr(ordered));
  const visible: J[] = [];
  for (const id of layout.visibleBuiltInIds) {
    visible.push(J.vStr(id));
  }
  map.set('visibleBuiltInIds', J.vArr(visible));
  if (layout.toolbarItemIds !== null) {
    const toolbar: J[] = [];
    for (const id of layout.toolbarItemIds) {
      toolbar.push(J.vStr(id));
    }
    map.set('toolbarItemIds', J.vArr(toolbar));
  }
  return J.vObj(map).text();
}

export function setBuiltInVisible(layout: TerminalAccessoryLayoutState, id: string,
  visible: boolean): TerminalAccessoryLayoutState {
  const next = cloneTerminalLayout(layout);
  if (!isKnownBuiltIn(id)) {
    return next;
  }
  let list: string[] = [];
  for (const current of next.visibleBuiltInIds) {
    if (current !== id) {
      list.push(current);
    }
  }
  if (visible) {
    list = [];
    const set = next.visibleBuiltInIds.slice();
    if (set.indexOf(id) === -1) {
      set.push(id);
    }
    for (const orderedId of next.orderedBuiltInIds) {
      if (set.indexOf(orderedId) !== -1) {
        list.push(orderedId);
      }
    }
  }
  next.visibleBuiltInIds = list;
  return next;
}

export function moveVisibleBuiltIn(layout: TerminalAccessoryLayoutState, id: string,
  direction: number): TerminalAccessoryLayoutState {
  const next = cloneTerminalLayout(layout);
  const visibleOrder: string[] = [];
  for (const orderedId of next.orderedBuiltInIds) {
    if (next.visibleBuiltInIds.indexOf(orderedId) !== -1) {
      visibleOrder.push(orderedId);
    }
  }
  const at = visibleOrder.indexOf(id);
  const target = at + direction;
  if (at === -1 || target < 0 || target >= visibleOrder.length) {
    return next;
  }
  const swapped = visibleOrder[at];
  visibleOrder[at] = visibleOrder[target];
  visibleOrder[target] = swapped;
  let cursor = 0;
  const reordered: string[] = [];
  for (const orderedId of next.orderedBuiltInIds) {
    if (next.visibleBuiltInIds.indexOf(orderedId) !== -1) {
      reordered.push(visibleOrder[cursor]);
      cursor++;
    } else {
      reordered.push(orderedId);
    }
  }
  next.orderedBuiltInIds = reordered;
  return next;
}

export function effectiveToolbarIds(layout: TerminalAccessoryLayoutState,
  customKeys: CustomKeyModel[]): string[] {
  const source = layout.toolbarItemIds !== null ? layout.toolbarItemIds : DEFAULT_TOOLBAR_ITEM_IDS;
  const out: string[] = [];
  for (const id of source) {
    if (!knownToolbarId(id)) {
      continue;
    }
    if (id.startsWith(CUSTOM_TOOLBAR_PREFIX)) {
      const customId = id.slice(CUSTOM_TOOLBAR_PREFIX.length);
      let exists = false;
      for (const key of customKeys) {
        if (key.id === customId) {
          exists = true;
          break;
        }
      }
      if (!exists) {
        continue;
      }
    }
    if (out.indexOf(id) === -1) {
      out.push(id);
    }
  }
  return out;
}

export function setToolbarIds(layout: TerminalAccessoryLayoutState,
  ids: string[]): TerminalAccessoryLayoutState {
  const next = cloneTerminalLayout(layout);
  next.toolbarItemIds = normalizeToolbarIdsInput(ids);
  return next;
}

export function moveToolbarItem(layout: TerminalAccessoryLayoutState, customKeys: CustomKeyModel[],
  id: string, direction: number): TerminalAccessoryLayoutState {
  const ids = effectiveToolbarIds(layout, customKeys);
  const at = ids.indexOf(id);
  const target = at + direction;
  if (at === -1 || target < 0 || target >= ids.length) {
    return cloneTerminalLayout(layout);
  }
  const swapped = ids[at];
  ids[at] = ids[target];
  ids[target] = swapped;
  return setToolbarIds(layout, ids);
}

export function toolbarItemTitle(id: string, customKeys: CustomKeyModel[]): string {
  if (id === 'dpad') {
    return 'D-pad';
  }
  if (id === 'shortcuts') {
    return 'Shortcuts';
  }
  if (id === 'paste') {
    return 'Paste';
  }
  if (id === 'history') {
    return 'History';
  }
  if (id === 'ctrl') {
    return 'Ctrl';
  }
  if (id === 'alt') {
    return 'Alt';
  }
  if (id.startsWith(CUSTOM_TOOLBAR_PREFIX)) {
    const customId = id.slice(CUSTOM_TOOLBAR_PREFIX.length);
    for (const key of customKeys) {
      if (key.id === customId) {
        return key.label;
      }
    }
    return customId;
  }
  const def = terminalKeyDef(id);
  return def === null ? id : def.title;
}

export function toolbarItemDetail(id: string, customKeys: CustomKeyModel[]): string {
  if (id.startsWith(CUSTOM_TOOLBAR_PREFIX)) {
    const customId = id.slice(CUSTOM_TOOLBAR_PREFIX.length);
    for (const key of customKeys) {
      if (key.id === customId) {
        return customKeyDisplayBytes(key);
      }
    }
    return '';
  }
  const def = terminalKeyDef(id);
  return def === null ? '' : terminalKeyRowGlyph(def);
}

export function addableToolbarIds(layout: TerminalAccessoryLayoutState,
  customKeys: CustomKeyModel[]): string[] {
  const shown = effectiveToolbarIds(layout, customKeys);
  const candidates: string[] = [];
  for (const id of TOOLBAR_ACTION_IDS) {
    candidates.push(id);
  }
  for (const id of TOOLBAR_MODIFIER_IDS) {
    candidates.push(id);
  }
  for (const def of TERMINAL_KEY_DEFS) {
    candidates.push(def.id);
  }
  for (const key of customKeys) {
    candidates.push(CUSTOM_TOOLBAR_PREFIX + key.id);
  }
  const out: string[] = [];
  for (const id of candidates) {
    if (shown.indexOf(id) === -1) {
      out.push(id);
    }
  }
  return out;
}

export class ShortcutBuildResult {
  label: string = '';
  bytes: string = '';
}

const SHIFTED_PRINTABLE: Map<string, string> = new Map<string, string>([
  ['`', '~'], ['1', '!'], ['2', '@'], ['3', '#'], ['4', '$'], ['5', '%'], ['6', '^'],
  ['7', '&'], ['8', '*'], ['9', '('], ['0', ')'], ['-', '_'], ['=', '+'], ['[', '{'],
  [']', '}'], ['\\', '|'], [';', ':'], ["'", '"'], [',', '<'], ['.', '>'], ['/', '?']
]);

const CTRL_PRINTABLE_BYTES: Map<string, string> = new Map<string, string>([
  [' ', '\x00'], ['@', '\x00'], ['2', '\x00'], ['3', '\x1b'], ['4', '\x1c'], ['5', '\x1d'],
  ['6', '\x1e'], ['7', '\x1f'], ['8', '\x7f'], ['/', '\x1f'], ['`', '\x00'], ['[', '\x1b'],
  ['{', '\x1b'], ['\\', '\x1c'], ['|', '\x1c'], [']', '\x1d'], ['}', '\x1d'], ['^', '\x1e'],
  ['~', '\x1e'], ['_', '\x1f'], ['?', '\x7f']
]);

const CSI_FINAL_SPECIAL_KEYS: Map<string, string> = new Map<string, string>([
  ['arrowUp', 'A'], ['arrowDown', 'B'], ['arrowRight', 'C'], ['arrowLeft', 'D'],
  ['home', 'H'], ['end', 'F'], ['f1', 'P'], ['f2', 'Q'], ['f3', 'R'], ['f4', 'S']
]);

const CSI_TILDE_SPECIAL_KEYS: Map<string, number> = new Map<string, number>([
  ['insert', 2], ['delete', 3], ['pageUp', 5], ['pageDown', 6], ['f5', 15], ['f6', 17],
  ['f7', 18], ['f8', 19], ['f9', 20], ['f10', 21], ['f11', 23], ['f12', 24]
]);

const SPECIAL_KEY_LABELS: Map<string, string> = new Map<string, string>([
  ['escape', 'Esc'], ['tab', 'Tab'], ['enter', 'Enter'], ['backspace', '⌫'], ['delete', 'Del'],
  ['insert', 'Ins'], ['arrowUp', '↑'], ['arrowDown', '↓'], ['arrowLeft', '←'],
  ['arrowRight', '→'], ['home', 'Home'], ['end', 'End'], ['pageUp', 'PgUp'],
  ['pageDown', 'PgDn'], ['space', 'Space'], ['f1', 'F1'], ['f2', 'F2'], ['f3', 'F3'],
  ['f4', 'F4'], ['f5', 'F5'], ['f6', 'F6'], ['f7', 'F7'], ['f8', 'F8'], ['f9', 'F9'],
  ['f10', 'F10'], ['f11', 'F11'], ['f12', 'F12']
]);

const ESC = '\x1b';
const KITTY_SHIFT_ENTER_INPUT = '\x1b[13;2u';
const KITTY_ALT_ENTER_INPUT = '\x1b[13;3u';
const CSI_U_CTRL_ENTER_INPUT = '\x1b[13;5u';
const CTRL_BACKSPACE_INPUT = '\x17';

function isPrintableShortcutKey(key: string): boolean {
  return key.length === 1 && key >= ' ' && key <= '~';
}

function normalizeShortcutKey(key: string): string | null {
  if (SPECIAL_KEY_LABELS.has(key)) {
    return key;
  }
  if (key.length === 1 && isPrintableShortcutKey(key)) {
    return key >= 'A' && key <= 'Z' ? key.toLowerCase() : key;
  }
  return null;
}

export function normalizeShortcutKeyInput(value: string): string | null {
  for (let i = 0; i < value.length; i++) {
    const ch = value[i];
    if (ch === '\n' || ch === '\r' || ch === '\t') {
      continue;
    }
    return normalizeShortcutKey(ch);
  }
  return null;
}

function csiModifierParameter(modifiers: string[]): number {
  let parameter = 1;
  if (modifiers.indexOf('shift') !== -1) {
    parameter += 1;
  }
  if (modifiers.indexOf('alt') !== -1) {
    parameter += 2;
  }
  if (modifiers.indexOf('ctrl') !== -1) {
    parameter += 4;
  }
  return parameter;
}

function applyShift(key: string): string {
  if (key >= 'a' && key <= 'z') {
    return key.toUpperCase();
  }
  if (key >= 'A' && key <= 'Z') {
    return key;
  }
  const mapped = SHIFTED_PRINTABLE.get(key);
  return mapped !== undefined ? mapped : key;
}

function controlBytesForPrintable(key: string): string | null {
  const lower = key.toLowerCase();
  if (lower.length === 1 && lower >= 'a' && lower <= 'z') {
    return String.fromCharCode(lower.charCodeAt(0) - 96);
  }
  const mapped = CTRL_PRINTABLE_BYTES.get(key);
  return mapped !== undefined ? mapped : null;
}

function buildPrintableShortcutBytes(key: string, modifiers: string[]): string | null {
  const shifted = modifiers.indexOf('shift') !== -1 ? applyShift(key) : key;
  let bytes = shifted;
  if (modifiers.indexOf('ctrl') !== -1) {
    const ctrlBytes = controlBytesForPrintable(shifted);
    if (ctrlBytes === null) {
      return null;
    }
    bytes = ctrlBytes;
  }
  return modifiers.indexOf('alt') !== -1 ? ESC + bytes : bytes;
}

function hasOnlyModifier(modifiers: string[], modifier: string): boolean {
  return modifiers.length === 1 && modifiers[0] === modifier;
}

function buildShortcutBytes(key: string, modifiers: string[]): string | null {
  if (key === 'space') {
    return buildPrintableShortcutBytes(' ', modifiers);
  }
  const csiFinal = CSI_FINAL_SPECIAL_KEYS.get(key);
  if (csiFinal !== undefined) {
    const parameter = csiModifierParameter(modifiers);
    const isF = key === 'f1' || key === 'f2' || key === 'f3' || key === 'f4';
    if (isF && parameter === 1) {
      return ESC + 'O' + csiFinal;
    }
    return parameter === 1 ? ESC + '[' + csiFinal : ESC + '[1;' + String(parameter) + csiFinal;
  }
  const csiTilde = CSI_TILDE_SPECIAL_KEYS.get(key);
  if (csiTilde !== undefined) {
    const parameter = csiModifierParameter(modifiers);
    return parameter === 1 ? ESC + '[' + String(csiTilde) + '~'
      : ESC + '[' + String(csiTilde) + ';' + String(parameter) + '~';
  }
  if (key === 'tab') {
    if (modifiers.indexOf('shift') !== -1 && modifiers.indexOf('ctrl') === -1 &&
      modifiers.indexOf('alt') === -1) {
      return ESC + '[Z';
    }
    return modifiers.indexOf('alt') !== -1 ? ESC + '\t' : '\t';
  }
  if (key === 'escape') {
    return modifiers.indexOf('alt') !== -1 ? ESC + ESC : ESC;
  }
  if (key === 'enter') {
    if (hasOnlyModifier(modifiers, 'shift')) {
      return KITTY_SHIFT_ENTER_INPUT;
    }
    if (hasOnlyModifier(modifiers, 'ctrl')) {
      return CSI_U_CTRL_ENTER_INPUT;
    }
    if (hasOnlyModifier(modifiers, 'alt')) {
      return KITTY_ALT_ENTER_INPUT;
    }
    return modifiers.indexOf('alt') !== -1 ? ESC + '\r' : '\r';
  }
  if (key === 'backspace') {
    if (hasOnlyModifier(modifiers, 'ctrl')) {
      return CTRL_BACKSPACE_INPUT;
    }
    const bytes = modifiers.indexOf('ctrl') !== -1 ? '\b' : '\x7f';
    return modifiers.indexOf('alt') !== -1 ? ESC + bytes : bytes;
  }
  if (isPrintableShortcutKey(key)) {
    return buildPrintableShortcutBytes(key, modifiers);
  }
  return null;
}

function displayKeyLabel(key: string): string {
  const special = SPECIAL_KEY_LABELS.get(key);
  if (special !== undefined) {
    return special;
  }
  if (key === ' ') {
    return 'Space';
  }
  return key >= 'a' && key <= 'z' ? key.toUpperCase() : key;
}

export function buildTerminalShortcutKey(key: string, modifiers: string[]): ShortcutBuildResult | null {
  const normalizedKey = normalizeShortcutKey(key);
  if (normalizedKey === null) {
    return null;
  }
  const ordered: string[] = [];
  for (const modifier of ['ctrl', 'alt', 'shift']) {
    if (modifiers.indexOf(modifier) !== -1) {
      ordered.push(modifier);
    }
  }
  const bytes = buildShortcutBytes(normalizedKey, ordered);
  if (bytes === null) {
    return null;
  }
  const labels: string[] = [];
  for (const modifier of ordered) {
    labels.push(modifier === 'ctrl' ? 'Ctrl' : (modifier === 'alt' ? 'Alt' : 'Shift'));
  }
  labels.push(displayKeyLabel(normalizedKey));
  const out = new ShortcutBuildResult();
  out.label = labels.join('+');
  out.bytes = bytes;
  return out;
}

export const SPECIAL_KEY_IDS: string[] = [
  'escape', 'tab', 'enter', 'backspace', 'delete', 'insert', 'space',
  'arrowUp', 'arrowDown', 'arrowLeft', 'arrowRight', 'home', 'end', 'pageUp', 'pageDown',
  'f1', 'f2', 'f3', 'f4', 'f5', 'f6', 'f7', 'f8', 'f9', 'f10', 'f11', 'f12'
];

export function specialKeyLabel(id: string): string {
  const label = SPECIAL_KEY_LABELS.get(id);
  return label !== undefined ? label : id;
}

export class SpeechModel {
  id: string = '';
  label: string = '';
  provider: string = 'local';
  status: string = 'not-downloaded';
  hasSizeBytes: boolean = false;
  sizeBytes: number = 0;
  hasProgress: boolean = false;
  progress: number = 0;
  restoring: boolean = false;
  recommended: boolean = false;
}

export class SpeechSetup {
  enabled: boolean = false;
  selectedModelId: string = '';
  dictationMode: string = 'toggle';
  hasHoldToRecord: boolean = false;
  dictationHoldToRecord: boolean = false;
  models: SpeechModel[] = [];
}

export function parseSpeechSetup(node: J | null): SpeechSetup | null {
  if (node === null || !node.isObj()) {
    return null;
  }
  const enabled = node.bool('enabled');
  if (enabled === null) {
    return null;
  }
  const selectedNode = node.get('selectedModelId');
  if (selectedNode === null ||
    (!selectedNode.isStr() && !selectedNode.isNull())) {
    return null;
  }
  const modelsNode = node.get('models');
  if (modelsNode === null || !modelsNode.isArr()) {
    return null;
  }
  const setup = new SpeechSetup();
  setup.enabled = enabled;
  setup.selectedModelId = selectedNode.isStr() ? selectedNode.s : '';
  const mode = node.str('dictationMode');
  setup.dictationMode = mode === 'hold' ? 'hold' : 'toggle';
  const hold = node.bool('dictationHoldToRecord');
  if (hold !== null) {
    setup.hasHoldToRecord = true;
    setup.dictationHoldToRecord = hold;
  }
  for (const item of modelsNode.a) {
    if (!item.isObj()) {
      continue;
    }
    const id = item.str('id');
    const provider = item.str('provider');
    const status = item.str('status');
    if (id === null || provider === null || status === null) {
      continue;
    }
    const model = new SpeechModel();
    model.id = id;
    const label = item.str('label');
    model.label = label === null ? '' : label;
    model.provider = provider;
    model.status = status;
    const size = item.num('sizeBytes');
    if (size !== null) {
      model.hasSizeBytes = true;
      model.sizeBytes = size;
    }
    const progress = item.num('progress');
    if (progress !== null) {
      model.hasProgress = true;
      model.progress = progress;
    }
    model.restoring = item.bool('restoring') === true;
    model.recommended = item.bool('recommended') === true;
    setup.models.push(model);
  }
  return setup;
}

export function speechModelLabel(model: SpeechModel): string {
  if (model.id === 'openai-compatible') {
    return 'OpenAI-compatible';
  }
  return model.label.length > 0 ? model.label : model.id;
}

export function speechModelInFlight(model: SpeechModel): boolean {
  return model.status === 'downloading' || model.status === 'extracting' ||
    (model.status === 'not-downloaded' && model.restoring);
}

export function speechModelRowAction(model: SpeechModel, selectedModelId: string): string {
  if (model.status === 'ready') {
    return model.id === selectedModelId ? 'in-use' : 'use';
  }
  if (model.provider === 'openai') {
    return 'needs-api-key';
  }
  return model.status !== 'not-downloaded' && speechModelInFlight(model) ? 'downloading' : 'download';
}

function speechModelSizeLabel(model: SpeechModel): string {
  if (!model.hasSizeBytes || model.sizeBytes <= 0) {
    return '';
  }
  return String(Math.round(model.sizeBytes / 1000000)) + ' MB';
}

function speechModelMeta(model: SpeechModel): string {
  if (model.provider === 'openai') {
    return 'OpenAI API';
  }
  if (speechModelInFlight(model) && model.hasProgress) {
    const left = speechModelSizeLabel(model);
    const progress = String(Math.round(model.progress * 100)) + '%';
    return left.length > 0 ? left + ' · ' + progress : progress;
  }
  if (model.status === 'extracting') {
    const left = speechModelSizeLabel(model);
    return left.length > 0 ? left + ' · extracting…' : 'extracting…';
  }
  return speechModelSizeLabel(model);
}

export function speechModelSubtitle(model: SpeechModel, needsKey: boolean): string {
  const parts: string[] = [];
  if (model.recommended) {
    parts.push('Recommended');
  }
  const meta = needsKey ? 'Needs an OpenAI key' : speechModelMeta(model);
  if (meta.length > 0) {
    parts.push(meta);
  }
  return parts.join(' · ');
}

export function speechCurrentMode(setup: SpeechSetup): string {
  if (setup.hasHoldToRecord) {
    if (setup.dictationMode === 'hold') {
      return 'hold';
    }
    return setup.dictationHoldToRecord ? 'auto' : 'toggle';
  }
  return setup.dictationMode === 'hold' ? 'hold' : 'toggle';
}

export function speechModeOptions(setup: SpeechSetup): PickerOption[] {
  if (setup.hasHoldToRecord) {
    return [
      new PickerOption('Auto', 'auto', 'Tap to start and stop; hold the shortcut on the computer'),
      new PickerOption('Hold', 'hold', 'Talk while you hold'),
      new PickerOption('Toggle', 'toggle', 'Tap to start, tap again to stop')
    ];
  }
  return [
    new PickerOption('Toggle', 'toggle', 'Tap to start, tap again to stop'),
    new PickerOption('Hold', 'hold', 'Talk while you hold')
  ];
}

export class SpeechModeSettings {
  dictationMode: string = 'toggle';
  dictationHoldToRecord: boolean = false;
}

export function speechModeSettings(mode: string): SpeechModeSettings {
  const out = new SpeechModeSettings();
  if (mode === 'hold') {
    out.dictationMode = 'hold';
    out.dictationHoldToRecord = false;
  } else {
    out.dictationMode = 'toggle';
    out.dictationHoldToRecord = mode === 'auto';
  }
  return out;
}

export function speechSetupParams(locale: string, hasEnabled: boolean, enabled: boolean,
  hasModelId: boolean, modelId: string, hasModeSettings: boolean,
  mode: string, holdToRecord: boolean): J {
  const map = new Map<string, J>();
  map.set('locale', J.vStr(locale));
  if (hasEnabled) {
    map.set('enabled', J.vBool(enabled));
  }
  if (hasModelId) {
    map.set('modelId', J.vStr(modelId));
  }
  if (hasModeSettings) {
    map.set('dictationMode', J.vStr(mode));
    map.set('dictationHoldToRecord', J.vBool(holdToRecord));
  }
  return J.vObj(map);
}

export function speechErrorMessage(code: string, message: string, fallback: string): string {
  if (code === 'voice_model_in_use') {
    return 'This speech model is busy. Wait a moment and try again.';
  }
  if (code === 'voice_model_not_downloadable') {
    return 'This speech model cannot be downloaded.';
  }
  if (code === 'voice_model_unknown') {
    return 'This speech model is no longer available.';
  }
  if (code === 'voice_model_not_deletable') {
    return 'This speech model cannot be deleted.';
  }
  if (code === 'voice_model_delete_failed') {
    return 'Failed to delete model';
  }
  if (code === 'voice_dictation_unavailable') {
    return 'Voice dictation is unavailable right now.';
  }
  return message.length > 0 ? message : fallback;
}

export class TroubleshootCheck {
  id: string = '';
  label: string = '';
  detail: string = '';
  status: string = '';

  constructor(id: string, label: string, detail: string, status: string) {
    this.id = id;
    this.label = label;
    this.detail = detail;
    this.status = status;
  }
}

export class CommonIssue {
  id: string = '';
  title: string = '';
  steps: string[] = [];
}

function isValidPort(value: string): boolean {
  if (value.length === 0) {
    return false;
  }
  for (let i = 0; i < value.length; i++) {
    const ch = value[i];
    if (ch < '0' || ch > '9') {
      return false;
    }
  }
  const port = Number(value);
  return Number.isFinite(port) && port >= 1 && port <= 65535;
}

function explicitPortFromEndpoint(endpoint: string): string {
  const withoutScheme = endpoint.replace(/^[a-zA-Z][a-zA-Z0-9+.-]*:\/\//, '');
  if (withoutScheme.startsWith('[')) {
    const close = withoutScheme.indexOf(']');
    if (close <= 1) {
      return '';
    }
    const rest = withoutScheme.slice(close + 1);
    const match = /^:(\d+)(?=[/?#]|$)/.exec(rest);
    return match !== null && isValidPort(match[1]) ? match[1] : '';
  }
  const end = withoutScheme.search(/[/?#]/);
  const authority = end === -1 ? withoutScheme : withoutScheme.slice(0, end);
  const at = authority.lastIndexOf('@');
  const hostPort = at === -1 ? authority : authority.slice(at + 1);
  const match = /:(\d+)$/.exec(hostPort);
  return match !== null && isValidPort(match[1]) ? match[1] : '';
}

export function endpointPort(endpoint: string): string {
  const explicit = explicitPortFromEndpoint(endpoint);
  try {
    const parsed = url.URL.parseURL(endpoint);
    const parsedPort = parsed.port;
    if (parsedPort.length > 0) {
      return isValidPort(parsedPort) ? parsedPort : '';
    }
  } catch (e) {
    // Unparseable endpoints fall back to the explicit authority port.
  }
  return explicit;
}

function endpointFirewallPort(endpoint: string): string {
  const port = endpointPort(endpoint);
  if (port.length > 0) {
    return port;
  }
  try {
    const parsed = url.URL.parseURL(endpoint);
    if (parsed.protocol === 'wss:') {
      return '443';
    }
    if (parsed.protocol === 'ws:') {
      return '80';
    }
  } catch (e) {
    // Unreadable legacy endpoints keep the default firewall advice.
  }
  return '6768';
}

export function commonIssues(endpoints: string[]): CommonIssue[] {
  const ports: string[] = [];
  for (const endpoint of endpoints) {
    const port = endpointFirewallPort(endpoint);
    if (ports.indexOf(port) === -1) {
      ports.push(port);
    }
  }
  if (ports.length === 0) {
    ports.push('6768');
  }
  const out: CommonIssue[] = [];
  const wifi = new CommonIssue();
  wifi.id = 'wifi';
  wifi.title = mobileT('diagnostics.troubleshootCommonIssues.wifiIssue', 'Not on the same Wi-Fi');
  wifi.steps = [
    mobileT('diagnostics.troubleshootCommonIssues.sameNetwork', 'Both devices must be on the same LAN (unless connected through Tailscale).'),
    mobileT('diagnostics.troubleshootCommonIssues.sameSubnet', 'Ethernet and WiFi must share the same subnet.'),
    mobileT('diagnostics.troubleshootCommonIssues.reconnectWifi', 'Try reconnecting WiFi on both devices.')
  ];
  out.push(wifi);
  for (const port of ports) {
    const firewall = new CommonIssue();
    firewall.id = 'firewall-' + port;
    firewall.title = mobileT('diagnostics.troubleshootCommonIssues.firewallIssue', 'Port {{port}} is blocked').replace('{{port}}', port);
    firewall.steps = [
      mobileT('diagnostics.troubleshootCommonIssues.macosFirewall', 'macOS: System Settings → Network → Firewall — allow AICloud.'),
      mobileT('diagnostics.troubleshootCommonIssues.windowsFirewall', 'Windows: Defender Firewall → Allow app — enable AICloud for Private networks.'),
      mobileT('diagnostics.troubleshootCommonIssues.linuxFirewall', 'Linux: sudo ufw allow {{port}}').replace('{{port}}', port),
      mobileT('diagnostics.troubleshootCommonIssues.restrictedNetwork', 'Corporate/school networks may block P2P — try a personal hotspot.')
    ];
    out.push(firewall);
  }
  const desktop = new CommonIssue();
  desktop.id = 'desktop';
  desktop.title = mobileT('diagnostics.troubleshootCommonIssues.desktopIssue', 'AICloud isn’t running on the computer');
  desktop.steps = [
    mobileT('diagnostics.troubleshootCommonIssues.openDesktop', 'AICloud must be open on your desktop to accept connections.'),
    mobileT('diagnostics.troubleshootCommonIssues.restartDesktop', 'Try restarting AICloud — the companion server starts on launch.'),
    mobileT('diagnostics.troubleshootCommonIssues.pairAfterUpdate', 'After an update, you may need to re-pair via QR code.')
  ];
  out.push(desktop);
  const timeout = new CommonIssue();
  timeout.id = 'timeout';
  timeout.title = mobileT('diagnostics.troubleshootCommonIssues.timeoutIssue', 'The connection times out');
  timeout.steps = [
    mobileT('diagnostics.troubleshootCommonIssues.wifiSignal', 'Check WiFi signal strength on your phone.'),
    mobileT('diagnostics.troubleshootCommonIssues.retryHost', 'Go back to the host list and tap your host to retry.'),
    mobileT('diagnostics.troubleshootCommonIssues.restartBothApps', 'Restart both apps if timeouts persist.')
  ];
  out.push(timeout);
  const tailscale = new CommonIssue();
  tailscale.id = 'tailscale';
  tailscale.title = mobileT('diagnostics.troubleshootCommonIssues.tailscaleIssue', 'Tailscale can’t reach it');
  tailscale.steps = [
    mobileT('diagnostics.troubleshootCommonIssues.keepTailscaleOn', 'Host addresses like 100.x.x.x or *.ts.net connect through Tailscale — keep it ON.'),
    mobileT('diagnostics.troubleshootCommonIssues.restartTailscale', 'iOS/Android can silently wedge the tunnel: toggle Tailscale off and back on in the Tailscale app.'),
    mobileT('diagnostics.troubleshootCommonIssues.checkTailnet', 'Check the desktop is awake and shows as connected in your tailnet.'),
    mobileT('diagnostics.troubleshootCommonIssues.updateTailscale', 'Update the Tailscale app — recent releases fix reconnect bugs.')
  ];
  out.push(tailscale);
  const vpn = new CommonIssue();
  vpn.id = 'vpn';
  vpn.title = mobileT('diagnostics.troubleshootCommonIssues.vpnIssue', 'Another VPN is on');
  vpn.steps = [
    mobileT('diagnostics.troubleshootCommonIssues.vpnRouting', 'Non-Tailscale VPNs can route local traffic through a remote server.'),
    mobileT('diagnostics.troubleshootCommonIssues.disableVpn', 'Disable that VPN or enable split tunneling / "Allow LAN".')
  ];
  out.push(vpn);
  const notifications = new CommonIssue();
  notifications.id = 'notifications';
  notifications.title = mobileT('diagnostics.troubleshootCommonIssues.notificationsIssue', 'Notifications don’t arrive');
  notifications.steps = [
    mobileT('diagnostics.troubleshootCommonIssues.allowNotifications', 'Check that system settings allow AICloud notifications and that Focus or Do Not Disturb is off.'),
    mobileT('diagnostics.troubleshootCommonIssues.notificationNetwork', 'Try cellular or another Wi-Fi network. If alerts arrive after switching, your network may be delaying delivery.')
  ];
  out.push(notifications);
  return out;
}

function tailscaleHostOfEndpoint(endpoint: string): string {
  let host = '';
  try {
    const parsed = url.URL.parseURL(endpoint);
    host = parsed.hostname;
  } catch (e) {
    host = '';
  }
  if (host.length === 0) {
    host = endpoint.replace(/^[a-z]+:\/\//i, '').split(/[/:?#]/, 1)[0];
  }
  if (host.length === 0) {
    return '';
  }
  host = host.replace(/^\[|\]$/g, '').replace(/\.$/, '');
  if (host.length === 0) {
    return '';
  }
  if (/(?:^|\.)ts\.net$/i.test(host)) {
    return host;
  }
  if (/^(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)(?:\.(?:25[0-5]|2[0-4]\d|1\d\d|[1-9]?\d)){3}$/.test(host) &&
    /^100\.(?:6[4-9]|[7-9]\d|1[01]\d|12[0-7])\./.test(host)) {
    return host;
  }
  if (/^fd7a:115c:a1e0:/i.test(host)) {
    return host;
  }
  return '';
}

export function isTailscaleEndpoint(endpoint: string): boolean {
  return tailscaleHostOfEndpoint(endpoint).length > 0;
}

export function unreachableHostDetail(endpoint: string, host: string): string {
  if (isTailscaleEndpoint(endpoint)) {
    return 'Cannot reach ' + host + ' — check Tailscale';
  }
  return 'Cannot reach ' + host;
}

export function appUpdateCheckedLabel(lastCheckedAt: number | null, now: number): string {
  if (lastCheckedAt === null || lastCheckedAt <= 0) {
    return 'Never';
  }
  const delta = now - lastCheckedAt;
  if (delta < 60000) {
    return 'Last checked just now';
  }
  const minutes = Math.max(0, Math.floor(delta / 60000));
  if (minutes < 60) {
    return 'Last checked ' + String(minutes) + 'm ago';
  }
  const hours = Math.floor(minutes / 60);
  if (hours < 24) {
    return 'Last checked ' + String(hours) + 'h ago';
  }
  return 'Last checked ' + String(Math.floor(hours / 24)) + 'd ago';
}

export const AUTO_RESTORE_OPTIONS: number[] = [60000, 300000, 1800000];

export function autoRestorePickerOptions(): PickerOption[] {
  return [
    new PickerOption('Phone size', 'null'),
    new PickerOption('After 1 minute', '60000'),
    new PickerOption('After 5 minutes', '300000'),
    new PickerOption('After 30 minutes', '1800000')
  ];
}

export function autoRestoreValueFromMs(ms: number | null): string {
  if (ms === null) {
    return 'null';
  }
  let best = 'null';
  let bestDelta = Number.MAX_VALUE;
  for (const option of AUTO_RESTORE_OPTIONS) {
    const delta = Math.abs(option - ms);
    if (delta < bestDelta) {
      bestDelta = delta;
      best = String(option);
    }
  }
  return best;
}

export function autoRestoreSummary(ms: number | null): string {
  if (ms === null) {
    return 'Phone size';
  }
  if (ms === 60000) {
    return 'After 1 minute';
  }
  if (ms === 300000) {
    return 'After 5 minutes';
  }
  if (ms === 1800000) {
    return 'After 30 minutes';
  }
  return 'After ' + String(Math.round(ms / 1000)) + 's';
}
