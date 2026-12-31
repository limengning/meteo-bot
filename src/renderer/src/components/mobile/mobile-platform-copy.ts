import type { Platform } from './MobileHero'
import { translate } from '@/i18n/i18n'
import type { Translate } from '@/i18n/use-translate'
import { IMETEO_SOURCE_URL, mobileDownloadUrl } from '#shared/network/imeteo-service-origins'

export type InstallCopy = { ctaLabel: string; url: string }

export const ANDROID_INSTALL_GUIDE_URL = `${IMETEO_SOURCE_URL}/blob/main/mobile/README.md#android-release`

export function getInstallCopy(platform: Platform, t: Translate = translate): InstallCopy {
  const ctaLabel =
    platform === 'ios'
      ? t('auto.components.mobile.mobile.platform.copy.openAppStore', 'Open App Store')
      : platform === 'harmony'
        ? t('auto.components.mobile.MobileHero.downloadHap', 'Download HAP')
        : t('auto.components.mobile.mobile.platform.copy.downloadApk', 'Download APK')
  return { ctaLabel, url: mobileDownloadUrl(platform) }
}
