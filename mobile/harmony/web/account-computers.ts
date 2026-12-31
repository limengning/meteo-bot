import { useEffect, useState } from 'react'
import type { ListedComputer } from '../../../src/shared/connector-computer-contract'
import { listAccountComputers, openAccountComputer, phoneAccount } from './account'
import { onAppState } from './native'
import { directComputer, pair } from './pairing'

type Discovery = {
  signIn: string
  computers: readonly ListedComputer[] | null
  listUnavailable: boolean
}

export function useAccountComputers(signIn: string | null | undefined) {
  const [discovery, setDiscovery] = useState<Discovery>()

  useEffect(() => {
    if (!signIn) {
      return
    }
    let current = true
    let pending = false
    const refresh = async () => {
      if (!current || pending) {
        return
      }
      pending = true
      try {
        const result = await listAccountComputers().catch(() => null)
        if (current && phoneAccount.signInKey() === signIn) {
          setDiscovery((previous) => ({
            signIn,
            computers: result ?? (previous?.signIn === signIn ? previous.computers : null),
            listUnavailable: result === null
          }))
        }
      } finally {
        pending = false
      }
    }
    void refresh()
    const timer = setInterval(() => {
      if (!document.hidden) {
        void refresh()
      }
    }, 15_000)
    const stop = onAppState((state) => {
      if (state === 'foreground') {
        void refresh()
      }
    })
    return () => {
      current = false
      clearInterval(timer)
      stop()
    }
  }, [signIn])

  return discovery?.signIn === signIn ? discovery : undefined
}

export async function pairAccountComputer(
  computer: ListedComputer,
  signIn: string,
  signal: AbortSignal
) {
  const offer = await openAccountComputer(computer.computerId, signal)
  if (
    typeof offer === 'string' ||
    offer.publicKeyB64 !== computer.publicKey ||
    !offer.relay ||
    signal.aborted ||
    phoneAccount.signInKey() !== signIn
  ) {
    return 'unreachable' as const
  }
  const next = directComputer(offer)
  return next ? pair({ ...next, openedBy: signIn }, signal) : ('refused' as const)
}
