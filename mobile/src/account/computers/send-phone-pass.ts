import { withTimeout } from '../../../../src/shared/concurrency/promise-timeout-fallback'
import {
  RENEW_PHONE_PASS_METHOD,
  RenewPhonePassResultSchema
} from '../../../../src/shared/phone-pass-contract'
import type { RpcResponse } from '../../transport/rpc/rpc-wire-types'
import type { PhoneAccount } from '../phone-account'

export const RENEWABLE: readonly string[] = ['bad_pass', 'pass_expired', 'phone_removed']
const RENEWAL_WAIT_MS = 3_000

export type Send = (method: string, params: unknown) => Promise<RpcResponse>
export type ShowPass = (send: Send) => Promise<unknown>

export async function showNewestPass(
  account: Pick<PhoneAccount, 'freshToken' | 'heldSession'>,
  openedBy: string,
  send: Send,
  answered: string | null = null
): Promise<string | null> {
  const waitUntil = performance.now() + RENEWAL_WAIT_MS
  let refusedToken: string | undefined
  for (;;) {
    const renewal = account.freshToken(refusedToken).catch(() => null)
    await withTimeout<unknown>(renewal, Math.max(0, waitUntil - performance.now()), null)
    const held = account.heldSession()
    const phonePass = held?.phonePass?.token
    if (!phonePass || held.phoneKey.publicKeyB64 !== openedBy) {
      return null
    }
    if (phonePass === answered) {
      return answered
    }
    const response = await send(RENEW_PHONE_PASS_METHOD, { phonePass }).catch(() => null)
    const result = response?.ok
      ? RenewPhonePassResultSchema.safeParse(response.result).data
      : undefined
    if (!result || (result.state === 'refused' && result.reason === 'try_again')) {
      return null
    }
    answered = phonePass
    if (result.state === 'ok' || refusedToken || !RENEWABLE.includes(result.reason)) {
      return answered
    }
    refusedToken = held.accessToken
  }
}
