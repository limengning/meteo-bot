export class EntryWindowMetrics {
  topInsetPx: number = 0;
  bottomInsetPx: number = 0;
  leftInsetPx: number = 0;
  rightInsetPx: number = 0;
  keyboardPx: number = 0;
  widthPx: number = 0;
  heightPx: number = 0;
}

let pendingLink: string | null = null;
let linkListener: ((uri: string) => void) | null = null;
let foregroundListener: (() => void) | null = null;
let backgroundListener: (() => void) | null = null;
let metricsListener: ((metrics: EntryWindowMetrics) => void) | null = null;
let darkModeListener: ((dark: boolean) => void) | null = null;

function copyMetrics(source: EntryWindowMetrics): EntryWindowMetrics {
  const out = new EntryWindowMetrics();
  out.topInsetPx = source.topInsetPx;
  out.bottomInsetPx = source.bottomInsetPx;
  out.leftInsetPx = source.leftInsetPx;
  out.rightInsetPx = source.rightInsetPx;
  out.keyboardPx = source.keyboardPx;
  out.widthPx = source.widthPx;
  out.heightPx = source.heightPx;
  return out;
}

let currentMetrics: EntryWindowMetrics = new EntryWindowMetrics();
let currentDark: boolean = false;

export function deliverEntryLink(uri: string): void {
  if (linkListener !== null) {
    linkListener(uri);
    return;
  }
  pendingLink = uri;
}

export function setEntryLinkListener(listener: ((uri: string) => void) | null): void {
  linkListener = listener;
  if (listener !== null && pendingLink !== null) {
    const uri = pendingLink;
    pendingLink = null;
    listener(uri);
  }
}

export function setEntryForegroundListener(listener: (() => void) | null): void {
  foregroundListener = listener;
}

export function setEntryBackgroundListener(listener: (() => void) | null): void {
  backgroundListener = listener;
}

export function dispatchEntryForeground(): void {
  if (foregroundListener !== null) {
    foregroundListener();
  }
}

export function dispatchEntryBackground(): void {
  if (backgroundListener !== null) {
    backgroundListener();
  }
}

export function updateEntryWindowMetrics(metrics: EntryWindowMetrics): void {
  currentMetrics = copyMetrics(metrics);
  if (metricsListener !== null) {
    metricsListener(copyMetrics(metrics));
  }
}

export function currentEntryWindowMetrics(): EntryWindowMetrics {
  return copyMetrics(currentMetrics);
}

export function setEntryMetricsListener(listener: ((metrics: EntryWindowMetrics) => void) | null): void {
  metricsListener = listener;
  if (listener !== null && (currentMetrics.widthPx > 0 || currentMetrics.heightPx > 0)) {
    listener(copyMetrics(currentMetrics));
  }
}

export function setEntryDarkMode(dark: boolean): void {
  currentDark = dark;
  if (darkModeListener !== null) {
    darkModeListener(dark);
  }
}

export function currentEntryDarkMode(): boolean {
  return currentDark;
}

export function setEntryDarkModeListener(listener: ((dark: boolean) => void) | null): void {
  darkModeListener = listener;
  if (listener !== null) {
    listener(currentDark);
  }
}
