import { useQueryClient } from '@tanstack/react-query'
import { useRouter } from 'expo-router'
import { useEffect, useRef, useState, useSyncExternalStore } from 'react'
import { AppState, View } from 'react-native'
import { ListGroup, ListRow, SectionHeader } from '../../components/list/ListGroup'
import type { HostCatalogEntry } from '../../host-catalog/host-profile'
import { useMobileTranslation } from '../../i18n/use-mobile-translation'
import { spacing } from '../../theme/mobile-theme'
import { AccountError } from '../screens/AccountError'
import { usePhoneAccountOn } from '../phone-account'
import { phoneComputers } from './phone-computers'

export function AccountComputersList({ hosts }: { hosts?: readonly HostCatalogEntry[] }) {
  const { computers, list } = useSyncExternalStore(
    phoneComputers.subscribe,
    phoneComputers.getState
  )
  const account = usePhoneAccountOn()?.account
  const router = useRouter()
  const query = useQueryClient()
  const t = useMobileTranslation()
  const [opening, setOpening] = useState<string | null>(null)
  const [problem, setProblem] = useState(false)
  const attempt = useRef<AbortController | null>(null)
  const email = account?.email

  useEffect(() => {
    if (!email) {
      return
    }
    const refresh = () => {
      if (AppState.currentState === 'active') {
        void phoneComputers.refresh()
      }
    }
    refresh()
    const timer = setInterval(refresh, 15_000)
    const foreground = AppState.addEventListener('change', refresh)
    return () => {
      clearInterval(timer)
      foreground.remove()
      attempt.current?.abort()
      attempt.current = null
    }
  }, [email])

  async function open(computer: (typeof computers)[number]): Promise<void> {
    attempt.current?.abort()
    const stop = new AbortController()
    attempt.current = stop
    setOpening(computer.computerId)
    setProblem(false)
    const result = await phoneComputers.open(computer, stop.signal)
    if (attempt.current !== stop) {
      return
    }
    attempt.current = null
    setOpening(null)
    if (result.status === 'opened') {
      void query.invalidateQueries({ queryKey: ['hosts'] })
      router.push(`/h/${result.hostId}`)
    } else if (result.status !== 'cancelled') {
      setProblem(true)
    }
  }

  const available = computers.filter(
    (computer) => !hosts?.some((host) => host.profile?.publicKeyB64 === computer.publicKey)
  )
  if (!email || (!available.length && list !== 'unreachable' && !problem)) {
    return null
  }
  return (
    <View style={{ paddingHorizontal: spacing.lg, gap: spacing.sm }}>
      <SectionHeader title={t('account.computers.title', 'My devices')} first />
      {list === 'unreachable' && (
        <ListRow
          title={t('account.computers.retry', 'Could not load devices. Retry')}
          onPress={() => void phoneComputers.refresh()}
        />
      )}
      {problem && (
        <AccountError
          message={t(
            'account.computers.openFailed',
            'Could not connect. Check that your computer is online and try again.'
          )}
        />
      )}
      <ListGroup>
        {available.map((computer) => (
          <ListRow
            key={computer.computerId}
            title={computer.name}
            value={!computer.online ? t('account.computers.offline', 'Offline') : computer.platform}
            busy={opening === computer.computerId}
            disabled={!!computer.unavailable || !computer.online || opening === computer.computerId}
            onPress={() => void open(computer)}
          />
        ))}
        {opening && (
          <ListRow
            title={t('common.cancel', 'Cancel')}
            onPress={() => {
              attempt.current?.abort()
              attempt.current = null
              setOpening(null)
            }}
          />
        )}
      </ListGroup>
    </View>
  )
}
