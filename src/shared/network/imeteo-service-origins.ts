export const IMETEO_WEBSITE_ORIGIN = 'https://bot.6980.site'
export const IMETEO_RELAY_ORIGIN = 'https://relay.6980.site'
export const IMETEO_SOURCE_URL = 'https://github.com/limengning/meteo-bot'

export type MobilePlatform = 'android' | 'harmony' | 'ios'
export type MobileUpdateChannel = 'default' | 'play'

export function mobileDownloadUrl(
  platform: MobilePlatform,
  channel: MobileUpdateChannel = 'default'
): string {
  return `${IMETEO_WEBSITE_ORIGIN}/v1/mobile/downloads/${platform}?channel=${channel}`
}
