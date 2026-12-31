import { optionalSettingsRead } from '../../../settings/mobile-settings-read-operations'
import { useCallback, useEffect, useState } from 'react'
import type { PersistedTrustedOrcaHooks } from '../../../../../src/shared/workspace-setup/orca-yaml-hook-types'
import type { RpcClient } from '../../../transport/rpc/rpc-client-contract'
import { taskPreflightRead } from '../../../tasks/screen-state/mobile-task-runtime-operations'
import { normalizeVisibleTaskProviders } from '../../../../../src/shared/work-items/task-providers'
import type { NewWorktreeRuntimeSettings } from './new-worktree-agent-selection'
import { newWorkspaceUiStateRead } from './new-workspace-operations'
import {
  beginDefaultWorktreeHostRead,
  writeCachedDefaultWorktreeHost
} from './use-desktop-default-worktree-host'

type WorkspaceSourceProvider = 'github' | 'gitlab'

type OwnedRuntimeContext = {
  owner: { hostId: string | undefined; serverId: string | undefined }
  runtimeSettings: NewWorktreeRuntimeSettings | null
  defaultWorktreeHostId: NewWorktreeRuntimeSettings['defaultWorktreeHostId']
  defaultWorktreeHostAccepted: boolean
  trustedOrcaHooks: PersistedTrustedOrcaHooks
  availableProviders: WorkspaceSourceProvider[]
}

export function useNewWorkspaceRuntimeContext(
  client: RpcClient | null,
  visible: boolean,
  hostId: string | undefined,
  serverId: string | undefined,
  tasksSupported: boolean
): {
  runtimeSettings: NewWorktreeRuntimeSettings | null
  defaultWorktreeHostId: NewWorktreeRuntimeSettings['defaultWorktreeHostId']
  defaultWorktreeHostAccepted: boolean
  setRuntimeSettings: (settings: NewWorktreeRuntimeSettings) => void
  trustedOrcaHooks: PersistedTrustedOrcaHooks
  setTrustedOrcaHooks: (trust: PersistedTrustedOrcaHooks) => void
  availableProviders: WorkspaceSourceProvider[]
} {
  // Owned by the selected host, not the client object, which is rebuilt when any server's relay
  // changes. A fresh owner per selection keeps A -> B -> A from reviving the first A's callbacks.
  const [context, setContext] = useState<OwnedRuntimeContext>(() => ({
    owner: { hostId, serverId },
    runtimeSettings: null,
    defaultWorktreeHostId: null,
    defaultWorktreeHostAccepted: false,
    trustedOrcaHooks: {},
    availableProviders: []
  }))
  const { owner } = context
  const matchesOwner = owner.hostId === hostId && owner.serverId === serverId
  if (!matchesOwner) {
    setContext({
      owner: { hostId, serverId },
      runtimeSettings: null,
      defaultWorktreeHostId: null,
      defaultWorktreeHostAccepted: false,
      trustedOrcaHooks: {},
      availableProviders: []
    })
  }
  const runtimeSettings = matchesOwner ? context.runtimeSettings : null
  const defaultWorktreeHostId = matchesOwner ? context.defaultWorktreeHostId : null
  const defaultWorktreeHostAccepted = matchesOwner ? context.defaultWorktreeHostAccepted : false
  const trustedOrcaHooks = matchesOwner ? context.trustedOrcaHooks : {}
  const availableProviders = matchesOwner && tasksSupported ? context.availableProviders : []
  const publish = useCallback(
    (patch: Partial<Omit<OwnedRuntimeContext, 'owner'>>) => {
      setContext((current) => (current.owner === owner ? { ...current, ...patch } : current))
    },
    [owner]
  )
  const setRuntimeSettings = useCallback(
    (settings: NewWorktreeRuntimeSettings) => publish({ runtimeSettings: settings }),
    [publish]
  )
  const setTrustedOrcaHooks = useCallback(
    (trust: PersistedTrustedOrcaHooks) => publish({ trustedOrcaHooks: trust }),
    [publish]
  )
  useEffect(() => {
    if (!visible || !client) {
      return
    }
    let stale = false
    void (async () => {
      const preflight = tasksSupported
        ? taskPreflightRead
            .request(client)
            .then(taskPreflightRead.interpret)
            .catch(() => null)
        : null
      const defaultHostReadToken =
        !serverId && hostId ? beginDefaultWorktreeHostRead(hostId) : undefined
      // Publish an accepted defaultWorktreeHostId as soon as settings settles while keeping runtimeSettings batched with UI state.
      const settingsPromise = optionalSettingsRead
        .request(client)
        .then((reply) => {
          const settingsResult = optionalSettingsRead.interpret(reply)
          const value = settingsResult.accepted
            ? // oxlint-disable-next-line typescript/consistent-type-assertions -- SAFETY: Preserve the established response shape at this boundary.
              (settingsResult.value as NewWorktreeRuntimeSettings & {
                visibleTaskProviders?: unknown
              })
            : null
          // Refresh the per-host cache from an accepted desktop reply even if repoServer switched mid-open.
          if (!serverId && hostId && settingsResult.accepted) {
            writeCachedDefaultWorktreeHost(
              hostId,
              value?.defaultWorktreeHostId ?? null,
              defaultHostReadToken
            )
          }
          if (!stale && !serverId && !hostId && settingsResult.accepted) {
            publish({
              defaultWorktreeHostId: value?.defaultWorktreeHostId ?? null,
              defaultWorktreeHostAccepted: true
            })
          }
          return value
        })
        .catch(() => null)
      const [settingsValue, uiRes] = await Promise.all([
        settingsPromise,
        newWorkspaceUiStateRead.request(client).then(
          (value) => ({ status: 'fulfilled' as const, value }),
          (reason) => ({ status: 'rejected' as const, reason })
        )
      ])
      if (stale) {
        return
      }
      if (settingsValue) {
        setRuntimeSettings(settingsValue)
      }
      if (uiRes.status === 'fulfilled') {
        const ui = newWorkspaceUiStateRead.interpret(uiRes.value)
        if (ui.accepted) {
          setTrustedOrcaHooks(ui.value?.trustedOrcaHooks ?? {})
        }
      }

      const probe = await preflight
      if (stale) {
        return
      }
      const glabInstalled = probe?.accepted && probe.value.glab?.installed === true
      const visibleProviders = normalizeVisibleTaskProviders(settingsValue?.visibleTaskProviders)
      const availableProviders = visibleProviders.filter(
        (provider): provider is WorkspaceSourceProvider =>
          provider === 'github' || (provider === 'gitlab' && glabInstalled === true)
      )
      publish({ availableProviders })
    })()
    return () => {
      stale = true
    }
  }, [
    visible,
    client,
    hostId,
    serverId,
    tasksSupported,
    publish,
    setRuntimeSettings,
    setTrustedOrcaHooks
  ])

  return {
    runtimeSettings,
    defaultWorktreeHostId,
    defaultWorktreeHostAccepted,
    setRuntimeSettings,
    trustedOrcaHooks,
    setTrustedOrcaHooks,
    availableProviders
  }
}
