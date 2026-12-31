import { IMETEO_WEBSITE_ORIGIN } from '../../../src/shared/network/imeteo-service-origins'
import { askForCode, listComputers } from '../../src/account/computers/computers-service'
import { showNewestPass, type Send } from '../../src/account/computers/send-phone-pass'
import { createServicePhoneAccount } from '../../src/account/service-phone-account'
import type { PhoneAccountState } from '../../src/account/phone-account'
import type { ServiceAnswer, ServiceRequest } from '../../src/account/service-request'
import { native, onAccountReturn, onAppState } from './native'

const LABEL = 'HarmonyOS'

type WebsiteResponse = { status: number; body?: string; date?: string }

function isWebsiteResponse(value: unknown): value is WebsiteResponse {
  return (
    typeof value === 'object' &&
    value !== null &&
    'status' in value &&
    typeof value.status === 'number' &&
    (!('body' in value) || typeof value.body === 'string' || value.body === undefined) &&
    (!('date' in value) || typeof value.date === 'string' || value.date === undefined)
  )
}

export const accountOn = (state: PhoneAccountState) => (typeof state === 'string' ? null : state)

export const requestWebsite: ServiceRequest = async (url, options = {}) => {
  const { body, signal, accessToken, timeoutMs } = options
  const missing: ServiceAnswer = { status: null }
  if (signal?.aborted) {
    return missing
  }
  try {
    const parsed: unknown = JSON.parse(
      await native(
        'website.request',
        JSON.stringify({
          url,
          accessToken,
          timeoutMs,
          body: body && JSON.stringify(body)
        })
      )
    )
    if (!isWebsiteResponse(parsed)) {
      return missing
    }
    const result = parsed
    if (signal?.aborted || (result.status >= 300 && result.status < 400)) {
      return missing
    }
    return {
      status: result.status,
      date: result.date,
      body: result.body ? JSON.parse(result.body) : undefined
    }
  } catch {
    return missing
  }
}

export const phoneAccount = createServicePhoneAccount(IMETEO_WEBSITE_ORIGIN, {
  storage: {
    read: async () => (await native('account.read')) || null,
    write: async (raw) => {
      await native('account.write', raw ?? '')
    }
  },
  deviceName: () => LABEL,
  request: requestWebsite,
  openSignIn: async (url) => {
    await native('account.signin', url)
    return { type: 'external' }
  },
  onForeground: (wake) =>
    onAppState((state) => {
      if (state === 'foreground') {
        wake()
      }
    })
})

onAccountReturn((url) => {
  void phoneAccount.takeReturn(url)
})

export const listAccountComputers = () =>
  listComputers(IMETEO_WEBSITE_ORIGIN, phoneAccount, requestWebsite)

export const openAccountComputer = (id: string, signal: AbortSignal) =>
  askForCode(IMETEO_WEBSITE_ORIGIN, phoneAccount, id, signal, LABEL, requestWebsite)

export function sendAccountPass(openedBy: string | undefined, send: Send): Promise<string | null> {
  return openedBy ? showNewestPass(phoneAccount, openedBy, send) : Promise.resolve(null)
}
