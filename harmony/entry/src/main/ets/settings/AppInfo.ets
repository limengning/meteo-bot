import { bundleManager, common, Want } from '@kit.AbilityKit';
import { url } from '@kit.ArkTS';
import { BusinessError, deviceInfo } from '@kit.BasicServicesKit';
import { i18n } from '@kit.LocalizationKit';
import { notificationManager } from '@kit.NotificationKit';
import { updateManager } from '@kit.AppGalleryKit';
import { http, webSocket } from '@kit.NetworkKit';
import {
  UI_LANGUAGE_NAMES,
  UI_LANGUAGES,
  uiLanguagePreference
} from '../storage/AppPreferences';

const SUPPORTED_UI_LOCALES: string[] = [
  'en', 'zh', 'zh-Hant', 'ko', 'ja', 'es', 'fr', 'pt', 'ru', 'tr', 'de'
];

export class AppUpdateCheck {
  status: string = 'failed';
  version: string = '';
}

export class PlatformInfo {
  name: string = '';
  version: string = '';
}

export function appVersionName(): string {
  try {
    const info = bundleManager.getBundleInfoForSelfSync(
      bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    return info.versionName;
  } catch (e) {
    return '';
  }
}

export function appVersionCode(): number {
  try {
    const info = bundleManager.getBundleInfoForSelfSync(
      bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    return info.versionCode;
  } catch (e) {
    return 0;
  }
}

export function appVersionLabel(): string {
  const name = appVersionName();
  const code = appVersionCode();
  if (name.length === 0) {
    return 'v?';
  }
  return 'v' + name + ' (' + String(code) + ')';
}

export function platformInfo(): PlatformInfo {
  const out = new PlatformInfo();
  out.name = 'HarmonyOS';
  try {
    out.version = deviceInfo.osFullName;
  } catch (e) {
    out.version = '';
  }
  return out;
}

export async function openExternalUrl(context: common.UIAbilityContext, value: string): Promise<void> {
  const trimmed = value.trim();
  if (trimmed.length === 0) {
    throw new Error('empty url');
  }
  const want: Want = {
    action: 'ohos.want.action.viewData',
    entities: ['entity.system.browsable'],
    uri: trimmed
  };
  await context.startAbility(want);
}

export function notificationPermissionGranted(): boolean {
  try {
    return notificationManager.isNotificationEnabledSync();
  } catch (e) {
    return false;
  }
}

export async function requestNotificationPermission(
  context: common.UIAbilityContext): Promise<boolean> {
  try {
    await notificationManager.requestEnableNotification(context);
  } catch (e) {
    // A refusal or an already-decided prompt both resolve to the current system state.
  }
  return notificationPermissionGranted();
}

export async function openNotificationSettingsPage(context: common.UIAbilityContext): Promise<void> {
  await notificationManager.openNotificationSettings(context);
}

export async function checkAppUpdate(context: common.UIAbilityContext): Promise<AppUpdateCheck> {
  const out = new AppUpdateCheck();
  try {
    const result: updateManager.CheckUpdateResult = await updateManager.checkAppUpdate(context);
    if (result.updateAvailable === updateManager.UpdateAvailableCode.LATER_VERSION_EXIST) {
      out.status = 'available';
      out.version = result.versionName !== undefined ? result.versionName : '';
    } else {
      out.status = 'up-to-date';
    }
  } catch (e) {
    out.status = 'failed';
  }
  return out;
}

export async function showAppUpdateDialog(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const code = await updateManager.showUpdateDialog(context);
    return code === updateManager.ShowUpdateResultCode.SHOW_DIALOG_SUCCESS;
  } catch (e) {
    return false;
  }
}

function supportedLocaleFromTag(tag: string): string {
  const clean = tag.trim().replace(/_/g, '-');
  if (clean.length === 0) {
    return 'en';
  }
  const parts = clean.split('-');
  const language = parts[0].toLowerCase();
  let script = '';
  let region = '';
  for (let i = 1; i < parts.length; i++) {
    const part = parts[i];
    if (part.length === 4 && script.length === 0) {
      script = part.toLowerCase();
    } else if ((part.length === 2 || part.length === 3) && region.length === 0) {
      region = part.toUpperCase();
    }
  }
  if (language === 'zh') {
    if (script === 'hant') {
      return 'zh-Hant';
    }
    if (script === 'hans') {
      return 'zh';
    }
    if (region === 'TW' || region === 'HK' || region === 'MO') {
      return 'zh-Hant';
    }
    return 'zh';
  }
  for (const supported of SUPPORTED_UI_LOCALES) {
    if (supported === language) {
      return supported;
    }
  }
  return 'en';
}

function systemLocaleTag(): string {
  try {
    const locale = i18n.System.getSystemLocaleInstance();
    const language = locale.language;
    const script = locale.script ?? '';
    const region = locale.region ?? '';
    let tag = language;
    if (script.length > 0) {
      tag += '-' + script;
    }
    if (region.length > 0) {
      tag += '-' + region;
    }
    if (tag.length > 0) {
      return tag;
    }
  } catch (e) {
    // Fall through to the plain language/region API.
  }
  try {
    const language = i18n.System.getSystemLanguage();
    if (language.length > 0) {
      const region = i18n.System.getSystemRegion();
      return region.length > 0 ? language + '-' + region : language;
    }
  } catch (e) {
    // Use the default locale below.
  }
  return 'en';
}

export function deviceUiLocale(): string {
  return supportedLocaleFromTag(systemLocaleTag());
}

export function deviceLocaleTag(): string {
  return systemLocaleTag();
}

export function resolveUiLocale(): string {
  const pref = uiLanguagePreference();
  if (pref !== 'system') {
    return pref;
  }
  return deviceUiLocale();
}

function languageNameFor(locale: string): string {
  for (let i = 0; i < UI_LANGUAGES.length; i++) {
    if (UI_LANGUAGES[i] === locale) {
      return UI_LANGUAGE_NAMES[i];
    }
  }
  return 'English';
}

export function uiLanguageOptionLabel(value: string): string {
  if (value === 'system') {
    return 'System (' + languageNameFor(deviceUiLocale()) + ')';
  }
  return languageNameFor(value);
}

export function testHostReachability(endpoint: string): Promise<boolean> {
  return new Promise<boolean>((resolve: (value: boolean) => void): void => {
    let ws: webSocket.WebSocket;
    try {
      ws = webSocket.createWebSocket();
    } catch (e) {
      resolve(false);
      return;
    }
    let settled = false;
    let timer = -1;
    const finish = (reachable: boolean): void => {
      if (settled) {
        return;
      }
      settled = true;
      if (timer !== -1) {
        clearTimeout(timer);
        timer = -1;
      }
      try {
        ws.close().catch((): void => {
        });
      } catch (e) {
        // The probe result is already decided.
      }
      resolve(reachable);
    };
    ws.on('open', (): void => {
      finish(true);
    });
    ws.on('error', (): void => {
      finish(false);
    });
    timer = setTimeout((): void => {
      finish(false);
    }, 4000);
    try {
      const options: webSocket.WebSocketRequestOptions = { supportOriginPort: true };
      ws.connect(endpoint, options).then((ok: boolean): void => {
        if (!ok) {
          finish(false);
        }
      }).catch((): void => {
        finish(false);
      });
    } catch (e) {
      finish(false);
    }
  });
}

export function checkInternetReachable(): Promise<string> {
  return new Promise<string>((resolve: (value: string) => void): void => {
    let settled = false;
    const finish = (status: string): void => {
      if (!settled) {
        settled = true;
        resolve(status);
      }
    };
    const timer = setTimeout((): void => {
      finish('fail');
    }, 5000);
    try {
      const client = http.createHttp();
      const options: http.HttpRequestOptions = {
        method: http.RequestMethod.GET,
        connectTimeout: 5000,
        readTimeout: 5000,
        expectDataType: http.HttpDataType.STRING
      };
      client.request('https://dns.google/resolve?name=example.com&type=A', options)
        .then((response: http.HttpResponse): void => {
          clearTimeout(timer);
          const code = response.responseCode;
          finish(code >= 200 && code < 300 ? 'pass' : 'warn');
          try {
            client.destroy();
          } catch (e) {
            // The probe result is already decided.
          }
        })
        .catch((err: BusinessError): void => {
          clearTimeout(timer);
          finish('fail');
          try {
            client.destroy();
          } catch (e) {
            // The probe result is already decided.
          }
        });
    } catch (e) {
      clearTimeout(timer);
      finish('fail');
    }
  });
}

export function formatEndpointHost(endpoint: string): string {
  try {
    const parsed = url.URL.parseURL(endpoint);
    return parsed.host.length > 0 ? parsed.host : 'invalid endpoint';
  } catch (e) {
    return 'invalid endpoint';
  }
}
