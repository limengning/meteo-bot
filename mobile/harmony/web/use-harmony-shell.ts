import { useCallback, useEffect, useRef, useState, useSyncExternalStore } from 'react'
import { forgetHostPageStorage } from '../../src/mobile-web-shell/page-storage/removed-host-page-storage'
import type { ListedComputer } from '../../../src/shared/connector-computer-contract'
import {
  createImeteoUpdateSource,
  mobileDownloadUrl
} from '../../src/app-update/imeteo-update-source'
import { accountOn, phoneAccount, requestWebsite } from './account'
import { pairAccountComputer, useAccountComputers } from './account-computers'
import { accountScope, computerStorageKey, wipeDeviceRows } from './device-state'
import { textForLocale as t } from './locale'
import { native, onPushTap } from './native'
import {
  forgetComputer,
  pair,
  parseCode,
  readSavedComputer,
  readSavedComputers,
  wipeAccountPairings,
  type Computer,
  type ConnectionFailure
} from './pairing'
import { changePush, forgetPush, pushOptedIn, readPushTarget } from './push'
import { closeAccountAgents, sharedAgentsFor } from './shared-agents'

declare const IMETEO_MOBILE_VERSION: string

type Screen = 'home' | 'paste' | 'confirm' | 'forget' | 'notifications' | 'workspace'
type ShellFailure = ConnectionFailure | 'invalid' | 'scan' | 'account' | 'update'
const LAST_COMPUTER = 'orca:harmony-last-computer'
const LAST_ACCOUNT_SCOPE = 'imeteo:harmony-last-account'

type AccountPairings = { signIn: string; computers: readonly Computer[] }

export function useHarmonyShell() {
  const [screen, setScreen] = useState<Screen>('home')
  const [busy, setBusy] = useState(true)
  const [failure, setFailure] = useState<ShellFailure>()
  const [computers, setComputers] = useState<Computer[]>([])
  const [accountPairings, setAccountPairings] = useState<AccountPairings>()
  const [active, setActive] = useState<Computer>()
  const [candidate, setCandidate] = useState<Computer>()
  const [code, setCode] = useState('')
  const [target, setTarget] = useState<{ href: string }>()
  const [pushResult, setPushResult] = useState<string>()
  const [checkedTap, setCheckedTap] = useState(false)
  const accountState = useSyncExternalStore(phoneAccount.subscribe, phoneAccount.getState)
  const accountLoading = accountState === 'unknown'
  const account = accountOn(accountState)
  const signInKey = phoneAccount.signInKey()
  const accountKnown = signInKey !== undefined
  const signedIn = account?.account ? (signInKey ?? null) : null
  const discovery = useAccountComputers(signedIn)
  const savedAccount = accountPairings?.signIn === signedIn ? accountPairings : undefined
  const [latest, setLatest] = useState<string | null>()
  const opening = useRef<AbortController | null>(null)
  const autoResumed = useRef(false)

  const home = useCallback((error?: ConnectionFailure): void => {
    autoResumed.current = true
    setCode('')
    setCandidate(undefined)
    setActive(undefined)
    setTarget(undefined)
    setFailure(error)
    setScreen('home')
  }, [])

  const connectTo = useCallback((computer: Computer, href?: string): void => {
    if (computer.openedBy && phoneAccount.signInKey() !== computer.openedBy) {
      return
    }
    autoResumed.current = true
    localStorage.setItem(computerStorageKey(computer, LAST_COMPUTER), computer.id)
    setActive((current) =>
      current?.id === computer.id &&
      current.openedBy === computer.openedBy &&
      current.deviceToken === computer.deviceToken
        ? current
        : computer
    )
    setTarget(href ? { href } : undefined)
    setFailure(undefined)
    setScreen('workspace')
  }, [])

  useEffect(() => phoneAccount.start(), [])

  useEffect(() => {
    void readSavedComputers()
      .then(setComputers)
      .catch(() => setFailure('storage'))
      .finally(() => setBusy(false))
  }, [])

  useEffect(() => {
    if (!accountKnown) {
      return
    }
    let current = true
    const load = async () => {
      const previous = localStorage.getItem(LAST_ACCOUNT_SCOPE)
      const next = signedIn ? accountScope(signedIn) : null
      if (previous && /^[A-Za-z0-9_-]{43}$/.test(previous) && previous !== next) {
        await closeAccountAgents(previous)
        await wipeAccountPairings(previous)
      }
      if (!current) {
        return
      }
      if (next && signedIn) {
        localStorage.setItem(LAST_ACCOUNT_SCOPE, next)
        const saved = await readSavedComputers(signedIn)
        if (current) {
          setAccountPairings({ signIn: signedIn, computers: saved })
        }
      } else {
        await native('account.host.forget')
        if (current) {
          localStorage.removeItem(LAST_ACCOUNT_SCOPE)
          setAccountPairings(undefined)
        }
      }
    }
    void load().catch(() => {
      if (current) {
        setFailure('storage')
        setAccountPairings(signedIn ? { signIn: signedIn, computers: [] } : undefined)
      }
    })
    return () => {
      current = false
      opening.current?.abort()
    }
  }, [accountKnown, signedIn])

  useEffect(() => {
    if (active?.openedBy && active.openedBy !== signedIn) {
      home()
    }
  }, [active, signedIn, home])

  useEffect(() => {
    if (busy || accountLoading || (signedIn && !savedAccount)) {
      return
    }
    let current = true
    const read = () => {
      void native('push.tap')
        .then(async (raw) => {
          if (!current) {
            return
          }
          const next = readPushTarget(raw, [...computers, ...(savedAccount?.computers ?? [])])
          if (!next) {
            return
          }
          const { id, openedBy } = next.computer
          const saved = await readSavedComputer(id, openedBy)
          if (saved && current) {
            connectTo(saved, next.href)
          }
        })
        .catch(() => {})
        .finally(() => {
          if (current) {
            setCheckedTap(true)
          }
        })
    }
    const stop = onPushTap(read)
    read()
    return () => {
      current = false
      stop()
    }
  }, [accountLoading, busy, computers, connectTo, savedAccount, signedIn])

  useEffect(() => {
    void native('back', screen === 'home' ? 'disabled' : 'enabled').catch(() =>
      setFailure('storage')
    )
    if (screen === 'workspace' || busy) {
      return
    }
    const back = () => home()
    window.addEventListener('orca-back', back)
    return () => window.removeEventListener('orca-back', back)
  }, [screen, busy, home])

  function confirm(value: string): void {
    const next = parseCode(value)
    setCode('')
    if (!next) {
      setFailure('invalid')
      return
    }
    setFailure(undefined)
    setCandidate(next)
    autoResumed.current = true
    setScreen('confirm')
  }

  function showPaste(): void {
    autoResumed.current = true
    setFailure(undefined)
    setScreen('paste')
  }

  async function scan(): Promise<void> {
    autoResumed.current = true
    setBusy(true)
    setFailure(undefined)
    try {
      const result = await native('scan')
      if (result) {
        confirm(result)
      }
    } catch {
      setFailure('scan')
    } finally {
      setBusy(false)
    }
  }

  async function accept(computer: Computer): Promise<void> {
    setBusy(true)
    setFailure(undefined)
    try {
      const result = await pair(computer)
      if (typeof result === 'string') {
        setFailure(result)
      } else {
        setCandidate(undefined)
        setComputers((current) => [...current.filter(({ id }) => id !== result.id), result])
        connectTo(result)
      }
    } catch {
      setFailure('unreachable')
    } finally {
      setBusy(false)
    }
  }

  async function forget(): Promise<void> {
    if (!active || active.openedBy) {
      return
    }
    const { id } = active
    setBusy(true)
    try {
      await forgetPush(active)
      await sharedAgentsFor().forgetComputer(id)
      await wipeDeviceRows(id)
      await forgetComputer(active)
      setComputers((current) => current.filter((computer) => computer.id !== id))
      if (localStorage.getItem(LAST_COMPUTER) === id) {
        localStorage.removeItem(LAST_COMPUTER)
      }
      home()
      await forgetHostPageStorage(id)
    } catch {
      setFailure('storage')
    } finally {
      setBusy(false)
    }
  }

  async function reconnect(computer: Computer): Promise<void> {
    setBusy(true)
    setFailure(undefined)
    try {
      const saved = await readSavedComputer(computer.id)
      if (saved) {
        connectTo(saved)
      } else {
        setComputers((current) => current.filter(({ id }) => id !== computer.id))
        setFailure('storage')
      }
    } catch {
      setFailure('storage')
    } finally {
      setBusy(false)
    }
  }

  const connectAccountComputer = useCallback(
    async (computer: ListedComputer): Promise<void> => {
      if (!signedIn) {
        return
      }
      opening.current?.abort()
      const stop = new AbortController()
      opening.current = stop
      setBusy(true)
      setFailure(undefined)
      try {
        const offer = (savedAccount?.computers ?? []).find(
          ({ publicKeyB64 }) => publicKeyB64 === computer.publicKey
        )
        const reused = offer && (await readSavedComputer(offer.id, signedIn))
        if (stop.signal.aborted || phoneAccount.signInKey() !== signedIn) {
          return
        }
        const result =
          reused?.relayState && reused.relayState.resume.expiresAt > Date.now()
            ? reused
            : await pairAccountComputer(computer, signedIn, stop.signal)
        if (!stop.signal.aborted && phoneAccount.signInKey() === signedIn) {
          if (typeof result === 'string') {
            setFailure(result)
          } else {
            setAccountPairings((previous) => ({
              signIn: signedIn,
              computers: [
                ...(previous?.signIn === signedIn ? previous.computers : []).filter(
                  ({ id }) => id !== result.id
                ),
                result
              ]
            }))
            connectTo(result)
          }
        }
      } catch {
        if (!stop.signal.aborted) {
          setFailure('unreachable')
        }
      } finally {
        if (opening.current === stop) {
          opening.current = null
          setBusy(false)
        }
      }
    },
    [connectTo, savedAccount, signedIn]
  )

  useEffect(() => {
    if (!checkedTap || busy || autoResumed.current || screen !== 'home') {
      return
    }
    if (signedIn) {
      if (!savedAccount || !discovery) {
        return
      }
      autoResumed.current = true
      const last = savedAccount.computers.find(
        (computer) =>
          localStorage.getItem(computerStorageKey(computer, LAST_COMPUTER)) === computer.id
      )
      const listed = discovery.computers?.find(
        ({ publicKey, online, unavailable }) =>
          publicKey === last?.publicKeyB64 && online && !unavailable
      )
      if (listed) {
        void connectAccountComputer(listed)
      }
    } else {
      autoResumed.current = true
      const lastId = localStorage.getItem(LAST_COMPUTER)
      const last =
        computers.find(({ id }) => id === lastId) ??
        (computers.length === 1 ? computers[0] : undefined)
      if (last) {
        connectTo(last)
      }
    }
  }, [
    busy,
    checkedTap,
    computers,
    connectAccountComputer,
    connectTo,
    discovery,
    savedAccount,
    screen,
    signedIn
  ])

  async function checkUpdate(): Promise<void> {
    setBusy(true)
    setFailure(undefined)
    try {
      const source = createImeteoUpdateSource('harmony', 'default', requestWebsite)
      const update = await source.check(IMETEO_MOBILE_VERSION, new AbortController().signal)
      setLatest(update.kind === 'available' ? update.version : null)
    } catch {
      setFailure('update')
    } finally {
      setBusy(false)
    }
  }

  function downloadUpdate(): void {
    void native('open', mobileDownloadUrl('harmony')).catch(() => setFailure('update'))
  }

  async function signIn(): Promise<void> {
    autoResumed.current = true
    setFailure(undefined)
    setBusy(true)
    try {
      const result = await phoneAccount.signIn({ method: 'email' })
      if (result !== 'cancelled' && result !== 'signed-in') {
        setFailure('account')
      }
    } catch {
      setFailure('account')
    } finally {
      setBusy(false)
    }
  }

  async function signOut(): Promise<void> {
    setBusy(true)
    opening.current?.abort()
    try {
      await Promise.allSettled((savedAccount?.computers ?? []).map(forgetPush))
      await phoneAccount.signOut()
      home()
    } catch {
      setFailure('storage')
    } finally {
      setBusy(false)
    }
  }

  const leaveWorkspace = useCallback(
    (error?: ConnectionFailure) => {
      home(error)
      if (error === 'refused' && active?.openedBy && active.openedBy === phoneAccount.signInKey()) {
        void forgetComputer(active).catch(() => setFailure('storage'))
      }
    },
    [active, home]
  )

  function showComputerSetting(computer: Computer, setting: 'notifications' | 'forget'): void {
    autoResumed.current = true
    setPushResult(undefined)
    setFailure(undefined)
    setActive(computer)
    setScreen(setting)
  }

  async function updatePush(computer: Computer): Promise<void> {
    const enabled = !pushOptedIn(computer)
    setBusy(true)
    setFailure(undefined)
    setPushResult(t('正在更新通知设置…', 'Updating notifications…'))
    try {
      const saved = await readSavedComputer(computer.id, computer.openedBy)
      if (!saved) {
        setPushResult(t('请先重新连接电脑。', 'Reconnect to this computer first.'))
        return
      }
      const outcome = await changePush(saved, enabled)
      setPushResult(
        outcome === 'done'
          ? enabled
            ? t('电脑已登记推送。', 'The computer registered for push.')
            : t('电脑已关闭推送。', 'The computer stopped push delivery.')
          : outcome === 'pending'
            ? t(
                '电脑未确认，下次连接时重试。',
                'Not confirmed. imeteo will retry when you reconnect.'
              )
            : t(
                '推送不可用，请检查系统通知权限。',
                'Push is unavailable. Check notification permissions.'
              )
      )
    } catch {
      setPushResult(undefined)
      setFailure('storage')
    } finally {
      setBusy(false)
    }
  }

  const currentComputer =
    active && (!active.openedBy || active.openedBy === signedIn) ? active : undefined
  return {
    screen,
    busy,
    failure,
    computers,
    savedAccount,
    currentComputer,
    candidate,
    code,
    target,
    pushResult,
    account,
    accountLoading,
    discovery,
    latest,
    actions: {
      home,
      leaveWorkspace,
      confirm,
      showPaste,
      setCode,
      scan,
      accept,
      reconnect,
      forget,
      updatePush,
      showComputerSetting,
      signIn,
      signOut,
      checkUpdate,
      downloadUpdate,
      connectAccountComputer,
      cancelConnection: opening.current && busy ? () => opening.current?.abort() : undefined
    }
  }
}
