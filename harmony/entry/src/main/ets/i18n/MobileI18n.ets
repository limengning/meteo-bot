import { common } from '@kit.AbilityKit';
import { J } from '../core/Json';
import { utf8Decode } from '../core/Bytes';
import { resolveUiLocale } from '../settings/AppInfo';

type LocaleListener = () => void;

const listeners: LocaleListener[] = [];

let enRoot: J | null = null;
let activeRoot: J | null = null;
let activeLocale: string = 'en';
let initStarted = false;
let appContext: common.Context | null = null;

export function mobileT(key: string, fallback: string, params?: Map<string, string>): string {
  let value = lookup(activeRoot, key);
  if (value === null) {
    value = lookup(enRoot, key);
  }
  if (value === null) {
    value = fallback;
  }
  if (params === undefined) {
    return value;
  }
  return interpolate(value, params);
}

export function mobileUiLocale(): string {
  return activeLocale;
}

export function subscribeMobileUiLocale(listener: LocaleListener): () => void {
  listeners.push(listener);
  return (): void => {
    const at = listeners.indexOf(listener);
    if (at !== -1) {
      listeners.splice(at, 1);
    }
  };
}

export function notifyMobileUiLocaleChange(): void {
  for (const listener of listeners) {
    listener();
  }
}

export function mobileI18nReady(): boolean {
  return activeRoot !== null;
}

export function initMobileI18n(context: common.Context): void {
  if (initStarted) {
    return;
  }
  initStarted = true;
  appContext = context;
  const preferred = resolveUiLocale();
  loadCatalog('en').then((root: J): void => {
    enRoot = root;
    if (preferred === 'en') {
      finishActivation('en', root);
      return;
    }
    loadCatalog(preferred).then((localeRoot: J): void => {
      finishActivation(preferred, localeRoot);
    }, (): void => {
      finishActivation('en', enRoot);
    });
  }, (): void => {
  });
}

export function activateMobileUiLocale(locale: string): void {
  const target = locale === 'system' ? resolveUiLocale() : locale;
  if (target === activeLocale && activeRoot !== null) {
    return;
  }
  if (target === 'en') {
    finishActivation('en', enRoot);
    return;
  }
  loadCatalog(target).then((root: J): void => {
    finishActivation(target, root);
  }, (): void => {
    finishActivation('en', enRoot);
  });
}

function finishActivation(locale: string, root: J | null): void {
  if (root === null) {
    return;
  }
  activeLocale = locale;
  activeRoot = locale === 'en' ? enRoot : root;
  notifyMobileUiLocaleChange();
}

function loadCatalog(locale: string): Promise<J> {
  return new Promise<J>((resolve: (value: J) => void, reject: (error: Error) => void): void => {
    try {
      const manager = appContext !== null ? appContext.resourceManager : null;
      if (manager === null) {
        reject(new Error('no resource manager'));
        return;
      }
      manager.getRawFileContent('locales/' + locale + '.json')
        .then((bytes: Uint8Array): void => {
          const root = J.parse(utf8Decode(bytes));
          if (root === null || !root.isObj()) {
            reject(new Error('catalog parse failed: ' + locale));
            return;
          }
          resolve(root);
        })
        .catch((err: Object): void => {
          reject(err instanceof Error ? err : new Error('catalog load failed: ' + locale));
        });
    } catch (e) {
      reject(e instanceof Error ? e : new Error('catalog load failed: ' + locale));
    }
  });
}

function lookup(root: J | null, key: string): string | null {
  if (root === null) {
    return null;
  }
  let node: J | null = root;
  const parts = key.split('.');
  for (const part of parts) {
    if (node === null || !node.isObj()) {
      return null;
    }
    node = node.get(part);
  }
  if (node === null || node.kind !== J.STR) {
    return null;
  }
  return node.s;
}

function interpolate(value: string, params: Map<string, string>): string {
  let out = value;
  params.forEach((param: string, name: string): void => {
    let token = '{{' + name + '}}';
    while (out.indexOf(token) !== -1) {
      out = out.replace(token, param);
    }
  });
  return out;
}
