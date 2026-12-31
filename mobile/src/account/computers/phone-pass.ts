import { subscribeConnectionRevival } from '../../diagnostics/connection/connection-revival-signal'
import type { HostProfile } from '../../host-catalog/host-profile'
import type { RpcClient } from '../../transport/rpc/rpc-client-contract'
import { showNewestPass, type Send, type ShowPass } from './send-phone-pass'
export type { ShowPass } from './send-phone-pass'

const CHECK_MS = 60_000
const TIMEOUT_MS = 5_000

/** What a computer opened by sign-in is shown before any other call; none for one paired by code. */
export function showPassOf({ openedBy }: HostProfile): ShowPass | undefined {
  return openedBy ? (send) => showNativePass(openedBy, send) : undefined
}

/** Shows a connected computer each newer pass, before the one it has runs out. Returns its stop. */
export function keepPassShown({ openedBy }: HostProfile, client: RpcClient): () => void {
  if (!openedBy) {
    return () => {}
  }
  let answered: string | null = null
  let checking = false
  const send: Send = (method, params) =>
    client.sendRequest(method, params, { failWhenDisconnected: true, timeoutMs: TIMEOUT_MS })
  const check = async () => {
    if (!checking && client.getState() === 'connected') {
      checking = true
      answered = await showNativePass(openedBy, send, answered)
      checking = false
    }
  }
  const timer = setInterval(check, CHECK_MS)
  // Timers stand still while the app is in the background.
  const stopRevival = subscribeConnectionRevival(() => void check())
  return () => {
    clearInterval(timer)
    stopRevival()
  }
}

async function showNativePass(
  openedBy: string,
  send: Send,
  answered: string | null = null
): Promise<string | null> {
  const { phoneAccount } = await import('../phone-account')
  return showNewestPass(phoneAccount, openedBy, send, answered)
}
