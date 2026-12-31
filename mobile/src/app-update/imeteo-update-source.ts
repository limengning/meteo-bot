import * as z from 'zod'
import {
  IMETEO_WEBSITE_ORIGIN,
  mobileDownloadUrl,
  type MobilePlatform,
  type MobileUpdateChannel
} from '../../../src/shared/network/imeteo-service-origins'
import { askService, type ServiceRequest } from '../account/service-request'
import { isNewerReleaseVersion, type AppUpdateSource } from './app-update-source'

const manifest = z.object({ update: z.object({ version: z.string() }).nullable() })

export { mobileDownloadUrl }

export function createImeteoUpdateSource(
  platform: MobilePlatform,
  channel: MobileUpdateChannel = 'default',
  request: ServiceRequest = askService
): AppUpdateSource {
  return {
    async check(installedVersion, signal) {
      const url = `${IMETEO_WEBSITE_ORIGIN}/v1/mobile/updates/${platform}?channel=${channel}`
      const { status, body } = await request(url, { signal })
      const answer = manifest.safeParse(body)
      if (status !== 200 || !answer.success) {
        throw new Error('Update manifest unavailable')
      }
      const version = answer.data.update?.version
      return version && isNewerReleaseVersion(version, installedVersion)
        ? { kind: 'available', version, url: mobileDownloadUrl(platform, channel) }
        : { kind: 'current' }
    }
  }
}
