import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { J } from '../core/Json';
import { HostProfile, loadHosts, readHostPageStorage, writeHostPageStorage } from './HostStore';

const PREF_NAME: string = 'orca_app_preferences';
const APPEARANCE_KEY: string = 'orca:appearance';
const NOTIFICATIONS_KEY: string = 'orca:pushServiceNotificationsEnabled';
const USAGE_DISPLAY_KEY: string = 'orca:usagePercentageDisplay';
const COMPACT_FOLDERS_KEY: string = 'orca:fileExplorerCompactFolders';
const UI_LANGUAGE_KEY: string = 'orca:uiLanguage';
const LINK_OPEN_MODE_KEY: string = 'orca:terminalLinkOpenMode';
const TERMINAL_FONT_KEY: string = 'orca:terminalFontStyle';
const TERMINAL_TEXT_SCALE_KEY: string = 'orca:terminalTextScale';
const PREDICTIVE_ECHO_MODE_KEY: string = 'orca:terminalPredictiveEchoMode';
const PREDICTIVE_ECHO_STYLE_KEY: string = 'orca:terminalPredictiveEchoStyle';
const CHAT_TEXT_KEY: string = 'orca:nativeChatText';
const APP_UPDATE_LAST_CHECKED_KEY: string = 'orca:appUpdate:lastCheckedAt';
const DEFAULT_SESSION_VIEW_KEY: string = 'orca:defaultSessionView';
const NEW_AGENT_SURFACE_KEY: string = 'orca:newAgentSurface';
const ACCESSORY_LAYOUT_KEY: string = 'orca:terminal-accessory-layout';
const CUSTOM_ACCESSORY_KEYS_KEY: string = 'orca:custom-accessory-keys';
const CHAT_DEFAULT_SIZE: number = 14;

export const DEFAULT_SESSION_VIEW: string = 'terminal';

export const PREDICTIVE_ECHO_MODES: string[] = ['off', 'auto', 'always'];
export const PREDICTIVE_ECHO_MODE_NAMES: string[] = ['Off', 'Auto', 'Always'];
export const PREDICTIVE_ECHO_STYLES: string[] = ['underline', 'dim', 'none'];
export const PREDICTIVE_ECHO_STYLE_NAMES: string[] = ['Underline', 'Dim', 'None'];

export const APPEARANCE_SYSTEM: string = 'system';
export const APPEARANCE_LIGHT: string = 'light';
export const APPEARANCE_DARK: string = 'dark';

export const USAGE_DISPLAY_USED: string = 'used';
export const USAGE_DISPLAY_REMAINING: string = 'remaining';

export const LINK_OPEN_ASK: string = 'ask';
export const LINK_OPEN_ORCA_BROWSER: string = 'orca-browser';
export const LINK_OPEN_PHONE_BROWSER: string = 'phone-browser';

export const UI_LANGUAGES: string[] = [
  'system', 'en', 'zh', 'zh-Hant', 'ko', 'ja', 'es', 'fr', 'pt', 'ru', 'tr', 'de'
];

export const UI_LANGUAGE_NAMES: string[] = [
  'System', 'English', '中文（简体）', '繁體中文（台灣）', '한국어', '日本語',
  'Español', 'Français', 'Português (Brasil)', 'Русский', 'Türkçe', 'Deutsch'
];

export const TERMINAL_FONTS: string[] = [
  'system', 'courier-new', 'jetbrains-mono', 'fira-code', 'geist-mono'
];

export const TERMINAL_FONT_NAMES: string[] = [
  'System mono', 'Courier New', 'JetBrains Mono', 'Fira Code', 'Geist Mono'
];

export const TERMINAL_LINE_HEIGHTS: number[] = [1, 1.15, 1.3];
export const TERMINAL_WEIGHTS: number[] = [300, 400, 500];
export const TERMINAL_LINE_HEIGHT_NAMES: string[] = ['Tight', 'Normal', 'Roomy'];
export const TERMINAL_WEIGHT_NAMES: string[] = ['Light', 'Regular', 'Medium'];

export const CHAT_FONTS: string[] = ['system', 'serif', 'mono'];
export const CHAT_FONT_NAMES: string[] = ['System', 'Serif', 'Monospace'];
export const CHAT_LINE_SPACINGS: string[] = ['compact', 'default', 'relaxed'];
export const CHAT_LINE_SPACING_NAMES: string[] = ['Compact', 'Default', 'Relaxed'];
export const CHAT_SIZE_MIN: number = 11;
export const CHAT_SIZE_MAX: number = 28;

let prefs: preferences.Preferences | null = null;
let appearance: string = APPEARANCE_SYSTEM;
let notificationsEnabled: boolean = false;
let usageDisplay: string = USAGE_DISPLAY_USED;
let compactFolders: boolean = false;
let uiLanguage: string = 'system';
let linkOpenMode: string = LINK_OPEN_ASK;
let terminalFont: string = 'system';
let terminalLineHeight: number = 1;
let terminalWeight: number = 300;
let terminalTextScale: number = 1;
let chatSize: number = CHAT_DEFAULT_SIZE;
let chatFont: string = 'system';
let chatLineSpacing: string = 'default';
let chatStored: boolean = false;
let predictiveEchoMode: string = 'off';
let predictiveEchoStyle: string = 'underline';
let appUpdateLastCheckedMs: number | null = null;
let defaultSessionView: string = DEFAULT_SESSION_VIEW;
let newAgentSurface: string | null = null;
let accessoryLayoutRaw: string = '';
let customAccessoryKeysRaw: string = '';

function readStoredString(key: string, fallback: string): string {
  if (prefs === null) {
    return fallback;
  }
  const value = prefs.getSync(key, fallback);
  return typeof value === 'string' ? value as string : fallback;
}

function readStoredBool(key: string, fallback: boolean): boolean {
  if (prefs === null) {
    return fallback;
  }
  const value = prefs.getSync(key, fallback);
  return typeof value === 'boolean' ? value as boolean : fallback;
}

function putStored(key: string, value: preferences.ValueType): void {
  if (prefs === null) {
    return;
  }
  try {
    prefs.putSync(key, value);
    const store = prefs;
    store.flush().catch((): void => {
    });
  } catch (e) {
    // The in-memory preference still applies for this launch.
  }
}

function includesString(list: string[], value: string): boolean {
  for (const item of list) {
    if (item === value) {
      return true;
    }
  }
  return false;
}

function includesNumber(list: number[], value: number): boolean {
  for (const item of list) {
    if (item === value) {
      return true;
    }
  }
  return false;
}

export function isAppearancePreference(value: string): boolean {
  return value === APPEARANCE_SYSTEM || value === APPEARANCE_LIGHT || value === APPEARANCE_DARK;
}

export function appearanceLabel(value: string): string {
  if (value === APPEARANCE_LIGHT) {
    return 'Light';
  }
  if (value === APPEARANCE_DARK) {
    return 'Dark';
  }
  return 'System';
}

function readTerminalFontStyle(raw: string): void {
  const node = J.parse(raw);
  if (node !== null && node.isObj()) {
    const font = node.str('font');
    if (font !== null && includesString(TERMINAL_FONTS, font)) {
      terminalFont = font;
    }
    const lineHeight = node.num('lineHeight');
    if (lineHeight !== null && includesNumber(TERMINAL_LINE_HEIGHTS, lineHeight)) {
      terminalLineHeight = lineHeight;
    }
    const weight = node.num('weight');
    if (weight !== null && includesNumber(TERMINAL_WEIGHTS, weight)) {
      terminalWeight = weight;
    }
  }
}

function readChatText(raw: string): void {
  const node = J.parse(raw);
  if (node === null || !node.isObj()) {
    return;
  }
  const size = node.num('size');
  if (size !== null) {
    chatSize = clampChatSize(size);
  }
  const font = node.str('font');
  if (font !== null && includesString(CHAT_FONTS, font)) {
    chatFont = font;
  }
  const spacing = node.str('lineSpacing');
  if (spacing !== null && includesString(CHAT_LINE_SPACINGS, spacing)) {
    chatLineSpacing = spacing;
  }
  chatStored = true;
}

export function clampChatSize(size: number): number {
  if (!Number.isFinite(size)) {
    return CHAT_DEFAULT_SIZE;
  }
  const rounded = Math.round(size);
  if (rounded < CHAT_SIZE_MIN) {
    return CHAT_SIZE_MIN;
  }
  if (rounded > CHAT_SIZE_MAX) {
    return CHAT_SIZE_MAX;
  }
  return rounded;
}

export function clampTerminalTextPx(px: number): number {
  if (!Number.isFinite(px)) {
    return 13;
  }
  const rounded = Math.round(px);
  if (rounded < 8) {
    return 8;
  }
  if (rounded > 26) {
    return 26;
  }
  return rounded;
}

export function initAppPreferences(context: common.UIAbilityContext): void {
  try {
    const options: preferences.Options = { name: PREF_NAME };
    prefs = preferences.getPreferencesSync(context, options);
    const storedAppearance = readStoredString(APPEARANCE_KEY, APPEARANCE_SYSTEM);
    appearance = isAppearancePreference(storedAppearance) ? storedAppearance : APPEARANCE_SYSTEM;
    notificationsEnabled = readStoredBool(NOTIFICATIONS_KEY, false);
    const storedUsage = readStoredString(USAGE_DISPLAY_KEY, USAGE_DISPLAY_USED);
    usageDisplay = storedUsage === USAGE_DISPLAY_REMAINING ? USAGE_DISPLAY_REMAINING : USAGE_DISPLAY_USED;
    compactFolders = readStoredBool(COMPACT_FOLDERS_KEY, false);
    const storedLanguage = readStoredString(UI_LANGUAGE_KEY, 'system');
    uiLanguage = includesString(UI_LANGUAGES, storedLanguage) ? storedLanguage : 'system';
    const storedLinkMode = readStoredString(LINK_OPEN_MODE_KEY, LINK_OPEN_ASK);
    linkOpenMode = storedLinkMode === LINK_OPEN_ORCA_BROWSER || storedLinkMode === LINK_OPEN_PHONE_BROWSER
      ? storedLinkMode : LINK_OPEN_ASK;
    readTerminalFontStyle(readStoredString(TERMINAL_FONT_KEY, ''));
    const scaleRaw = readStoredString(TERMINAL_TEXT_SCALE_KEY, '');
    const scale = Number(scaleRaw);
    if (Number.isFinite(scale) && scale > 0) {
      terminalTextScale = clampTerminalTextPx(13 * scale) / 13;
    }
    const chatRaw = readStoredString(CHAT_TEXT_KEY, '');
    if (chatRaw.length > 0) {
      readChatText(chatRaw);
    }
    const echoMode = readStoredString(PREDICTIVE_ECHO_MODE_KEY, 'off');
    predictiveEchoMode = includesString(PREDICTIVE_ECHO_MODES, echoMode) ? echoMode : 'off';
    const echoStyle = readStoredString(PREDICTIVE_ECHO_STYLE_KEY, 'underline');
    predictiveEchoStyle = includesString(PREDICTIVE_ECHO_STYLES, echoStyle) ? echoStyle : 'underline';
    const lastChecked = Number(readStoredString(APP_UPDATE_LAST_CHECKED_KEY, ''));
    appUpdateLastCheckedMs = Number.isFinite(lastChecked) && lastChecked > 0 ? lastChecked : null;
    const storedSurface = readStoredString(NEW_AGENT_SURFACE_KEY, '');
    newAgentSurface = storedSurface === 'chat' || storedSurface === 'terminal' ? storedSurface : null;
    const storedDefaultView = readStoredString(DEFAULT_SESSION_VIEW_KEY, '');
    defaultSessionView = storedDefaultView === 'chat' || storedDefaultView === 'terminal'
      ? storedDefaultView : DEFAULT_SESSION_VIEW;
    accessoryLayoutRaw = readStoredString(ACCESSORY_LAYOUT_KEY, '');
    customAccessoryKeysRaw = readStoredString(CUSTOM_ACCESSORY_KEYS_KEY, '');
  } catch (e) {
    prefs = null;
  }
}

function mirrorToHosts(key: string, value: string | null): void {
  let hosts: HostProfile[] = [];
  try {
    hosts = loadHosts();
  } catch (e) {
    return;
  }
  for (const host of hosts) {
    try {
      const entries = readHostPageStorage(host.id);
      if (value === null) {
        entries.delete(key);
      } else {
        entries.set(key, value);
      }
      writeHostPageStorage(host.id, entries);
    } catch (e) {
      // A host's mirrored page storage is best effort.
    }
  }
}

export function appearancePreference(): string {
  return appearance;
}

export function saveAppearancePreference(value: string): void {
  if (!isAppearancePreference(value)) {
    return;
  }
  appearance = value;
  putStored(APPEARANCE_KEY, value);
}

export function notificationsEnabledPreference(): boolean {
  return notificationsEnabled;
}

export function saveNotificationsEnabledPreference(value: boolean): void {
  notificationsEnabled = value;
  putStored(NOTIFICATIONS_KEY, value);
}

export function usageDisplayPreference(): string {
  return usageDisplay;
}

export function saveUsageDisplayPreference(value: string): void {
  if (value !== USAGE_DISPLAY_USED && value !== USAGE_DISPLAY_REMAINING) {
    return;
  }
  usageDisplay = value;
  putStored(USAGE_DISPLAY_KEY, value);
  mirrorToHosts(USAGE_DISPLAY_KEY, value);
}

export function compactFoldersPreference(): boolean {
  return compactFolders;
}

export function saveCompactFoldersPreference(value: boolean): void {
  compactFolders = value;
  putStored(COMPACT_FOLDERS_KEY, value);
  mirrorToHosts(COMPACT_FOLDERS_KEY, value ? 'true' : 'false');
}

export function uiLanguagePreference(): string {
  return uiLanguage;
}

export function saveUiLanguagePreference(value: string): void {
  if (!includesString(UI_LANGUAGES, value)) {
    return;
  }
  uiLanguage = value;
  putStored(UI_LANGUAGE_KEY, value);
}

export function linkOpenModePreference(): string {
  return linkOpenMode;
}

export function saveLinkOpenModePreference(value: string): void {
  if (value !== LINK_OPEN_ASK && value !== LINK_OPEN_ORCA_BROWSER &&
    value !== LINK_OPEN_PHONE_BROWSER) {
    return;
  }
  linkOpenMode = value;
  putStored(LINK_OPEN_MODE_KEY, value);
  mirrorToHosts(LINK_OPEN_MODE_KEY, value);
}

export function terminalFontPreference(): string {
  return terminalFont;
}

export function terminalLineHeightPreference(): number {
  return terminalLineHeight;
}

export function terminalWeightPreference(): number {
  return terminalWeight;
}

export function terminalTextScalePreference(): number {
  return terminalTextScale;
}

export function terminalTextPxPreference(): number {
  return clampTerminalTextPx(13 * terminalTextScale);
}

function writeTerminalFontStyle(): void {
  const map = new Map<string, J>();
  map.set('font', J.vStr(terminalFont));
  map.set('lineHeight', J.vNum(terminalLineHeight));
  map.set('weight', J.vNum(terminalWeight));
  const text = J.vObj(map).text();
  putStored(TERMINAL_FONT_KEY, text);
  mirrorToHosts(TERMINAL_FONT_KEY, text);
}

export function saveTerminalFontPreference(value: string): void {
  if (!includesString(TERMINAL_FONTS, value)) {
    return;
  }
  terminalFont = value;
  writeTerminalFontStyle();
}

export function saveTerminalLineHeightPreference(value: number): void {
  if (!includesNumber(TERMINAL_LINE_HEIGHTS, value)) {
    return;
  }
  terminalLineHeight = value;
  writeTerminalFontStyle();
}

export function saveTerminalWeightPreference(value: number): void {
  if (!includesNumber(TERMINAL_WEIGHTS, value)) {
    return;
  }
  terminalWeight = value;
  writeTerminalFontStyle();
}

export function saveTerminalTextScalePreference(scale: number): void {
  if (!Number.isFinite(scale) || scale <= 0) {
    return;
  }
  terminalTextScale = clampTerminalTextPx(13 * scale) / 13;
  const text = String(terminalTextScale);
  putStored(TERMINAL_TEXT_SCALE_KEY, text);
  mirrorToHosts(TERMINAL_TEXT_SCALE_KEY, text);
}

export function saveTerminalTextPxPreference(px: number): void {
  saveTerminalTextScalePreference(clampTerminalTextPx(px) / 13);
}

export function predictiveEchoModePreference(): string {
  return predictiveEchoMode;
}

export function predictiveEchoStylePreference(): string {
  return predictiveEchoStyle;
}

export function savePredictiveEchoModePreference(value: string): void {
  if (!includesString(PREDICTIVE_ECHO_MODES, value)) {
    return;
  }
  predictiveEchoMode = value;
  putStored(PREDICTIVE_ECHO_MODE_KEY, value);
  mirrorToHosts(PREDICTIVE_ECHO_MODE_KEY, value);
}

export function savePredictiveEchoStylePreference(value: string): void {
  if (!includesString(PREDICTIVE_ECHO_STYLES, value)) {
    return;
  }
  predictiveEchoStyle = value;
  putStored(PREDICTIVE_ECHO_STYLE_KEY, value);
  mirrorToHosts(PREDICTIVE_ECHO_STYLE_KEY, value);
}

export function appUpdateLastCheckedAt(): number | null {
  return appUpdateLastCheckedMs;
}

export function saveAppUpdateLastCheckedAt(at: number): void {
  appUpdateLastCheckedMs = at;
  putStored(APP_UPDATE_LAST_CHECKED_KEY, String(at));
}

export function chatSizePreference(): number {
  return chatSize;
}

export function chatFontPreference(): string {
  return chatFont;
}

export function chatLineSpacingPreference(): string {
  return chatLineSpacing;
}

export function chatStoredPreference(): boolean {
  return chatStored;
}

function writeChatText(): void {
  const map = new Map<string, J>();
  map.set('size', J.vNum(chatSize));
  map.set('font', J.vStr(chatFont));
  map.set('lineSpacing', J.vStr(chatLineSpacing));
  map.set('v', J.vNum(2));
  const text = J.vObj(map).text();
  putStored(CHAT_TEXT_KEY, text);
  mirrorToHosts(CHAT_TEXT_KEY, text);
}

export function saveChatTextPreference(size: number, font: string, spacing: string): void {
  chatSize = clampChatSize(size);
  if (includesString(CHAT_FONTS, font)) {
    chatFont = font;
  }
  if (includesString(CHAT_LINE_SPACINGS, spacing)) {
    chatLineSpacing = spacing;
  }
  chatStored = true;
  writeChatText();
}

export function defaultSessionViewPreference(): string {
  return newAgentSurface !== null ? newAgentSurface : defaultSessionView;
}

export function saveDefaultSessionViewPreference(view: string): void {
  if (view !== 'chat' && view !== 'terminal') {
    return;
  }
  newAgentSurface = view;
  defaultSessionView = view;
  putStored(NEW_AGENT_SURFACE_KEY, view);
  putStored(DEFAULT_SESSION_VIEW_KEY, view);
  mirrorToHosts(NEW_AGENT_SURFACE_KEY, view);
  mirrorToHosts(DEFAULT_SESSION_VIEW_KEY, view);
}

export function terminalAccessoryLayoutPreference(): string {
  return accessoryLayoutRaw;
}

export function saveTerminalAccessoryLayoutPreference(raw: string): void {
  accessoryLayoutRaw = raw;
  putStored(ACCESSORY_LAYOUT_KEY, raw);
  mirrorToHosts(ACCESSORY_LAYOUT_KEY, raw);
}

export function customAccessoryKeysPreference(): string {
  return customAccessoryKeysRaw;
}

export function saveCustomAccessoryKeysPreference(raw: string): void {
  customAccessoryKeysRaw = raw;
  putStored(CUSTOM_ACCESSORY_KEYS_KEY, raw);
  mirrorToHosts(CUSTOM_ACCESSORY_KEYS_KEY, raw);
}

export function resetChatTextPreference(): void {
  chatSize = CHAT_DEFAULT_SIZE;
  chatFont = 'system';
  chatLineSpacing = 'default';
  chatStored = false;
  if (prefs !== null) {
    try {
      prefs.deleteSync(CHAT_TEXT_KEY);
      const store = prefs;
      store.flush().catch((): void => {
      });
    } catch (e) {
      // In-memory reset still applies.
    }
  }
  mirrorToHosts(CHAT_TEXT_KEY, null);
}
