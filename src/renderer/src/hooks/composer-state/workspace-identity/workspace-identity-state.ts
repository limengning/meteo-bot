import type { ComposerGroups } from '../composer-groups'
import { resolveComposerAgentRows } from '../card-projection/composer-agent-rows-target'

import { useState, useMemo, useCallback, type SetStateAction } from 'react'
import type { CreateWorktreeArgs } from '../../../../../shared/worktree/create-types'
import { resolveComposerManualBranchNameChange } from '../../../../../shared/new-workspace/composer-branch-selection'
import type { SmartNameMode } from '../../../../../shared/new-workspace/smart-workspace-source-results'
import type { GitPushTarget } from '../../../../../shared/worktree/types'
import type { TuiAgent } from '../../../../../shared/agent-launch/catalog/tui-agent'
import {
  filterEnabledTuiAgents,
  isTuiAgentEnabled
} from '../../../../../shared/agent-launch/catalog/tui-agent-selection'
import { getAgentCatalog } from '@/lib/agent-catalog/agent-catalog'
import { useAppStoreFields } from '@/store/use-app-store-keys'
import { useAgentMenuLaunchFacts } from '@/lib/agent-session/launch/routing/agent-menu-launch-facts'
import { useHostAgentMenuSettings } from '@/runtime/agent-launch-settings/use-host-agent-launch-preferences'
import { appStoreActions } from '@/store/actions'
import { useComposerBaseBranch } from '../workspace-start-point/parent-branch-start-point'

/** Older drafts lack naming intent; restore baseBranch as the branch pick it represented when saved. */
export function resolveDraftBaseBranchNamesWorkspace(args: {
  persistDraft: boolean
  draftValue: boolean | undefined
}): boolean {
  return args.persistDraft ? (args.draftValue ?? true) : true
}

export function useWorkspaceIdentityState(
  groups: Pick<
    ComposerGroups,
    'composerTargetStore' | 'initialTargetState' | 'runtimeTargetSelection' | 'sourceContextState'
  >
) {
  const {
    initialBaseBranchStartPoint,
    initialParentWorktreeId,
    newWorkspaceDraft,
    persistDraft,
    settings
  } = groups.composerTargetStore
  const { selectedRepoConnectionId, selectedRepoRuntimeEnvironmentId } =
    groups.runtimeTargetSelection
  const { setName } = groups.sourceContextState

  const { baseBranch, setBaseBranch, parentBranchPrefill } = useComposerBaseBranch(groups)
  // Branch-as-name selections get source pills; checkout-base picks must not hide the typed name.
  const [baseBranchNamesWorkspace, setBaseBranchNamesWorkspace] = useState(
    () =>
      !initialBaseBranchStartPoint &&
      resolveDraftBaseBranchNamesWorkspace({
        persistDraft,
        draftValue: newWorkspaceDraft?.baseBranchNamesWorkspace
      })
  )

  const [compareBaseRef, setCompareBaseRef] = useState<string | undefined>(
    persistDraft ? newWorkspaceDraft?.compareBaseRef : undefined
  )

  const [branchNameOverride, updateBranchNameOverride] = useState<string | undefined>(undefined)
  const [branchIntent, setBranchIntent] = useState<CreateWorktreeArgs['branchIntent']>()
  const setBranchNameOverride = useCallback((value: SetStateAction<string | undefined>) => {
    setBranchIntent(undefined)
    updateBranchNameOverride(value)
  }, [])

  const [parentWorktreeId, setParentWorktreeId] = useState<string | null>(
    initialParentWorktreeId ?? null
  )

  const [branchNameOverridePreservesNameEdits, setBranchNameOverridePreservesNameEdits] =
    useState(false)

  const [smartNameMode, setSmartNameMode] = useState<SmartNameMode>('smart')

  const sourceIntentBlocksCreate = false

  const [reuseEligibleBranch, setReuseEligibleBranch] = useState<string | null>(null)

  const [reuseSelectedBranch, setReuseSelectedBranch] = useState(false)

  const [pushTarget, setPushTarget] = useState<GitPushTarget | undefined>(undefined)

  // Show invalidated checkout-source labels inline so repo-switch resets remain visible.
  const [startFromResetHint, setStartFromResetHint] = useState<string | null>(null)

  // Warn when fork PRs disable maintainer edits, before a rejected push surprises the user.
  const [forkPushWarning, setForkPushWarning] = useState<string | null>(null)

  const handleNameValueChange = useCallback(
    (nextName: string): void => {
      // Manual branch overrides stop following the name once the user edits it.
      if (branchNameOverride && !branchNameOverridePreservesNameEdits) {
        updateBranchNameOverride(undefined)
      }
      setName(nextName)
    },
    [branchNameOverride, branchNameOverridePreservesNameEdits, setName]
  )

  const handleBranchNameOverrideChange = useCallback(
    (value: SetStateAction<string | undefined>): void => {
      const requested = typeof value === 'function' ? value(branchNameOverride) : value
      const next = resolveComposerManualBranchNameChange({
        value: requested,
        pushTarget,
        forkPushWarning
      })
      updateBranchNameOverride(next.branchNameOverride)
      if (branchIntent === 'create-new') {
        setBranchIntent('create-new')
      }
      setBranchNameOverridePreservesNameEdits(Boolean(next.branchNameOverride))
      setPushTarget(next.pushTarget)
      setForkPushWarning(next.forkPushWarning)
      setReuseSelectedBranch(false)
    },
    [
      branchNameOverride,
      forkPushWarning,
      pushTarget,
      branchIntent,
      setBranchIntent,
      setBranchNameOverridePreservesNameEdits,
      setForkPushWarning,
      setPushTarget,
      setReuseSelectedBranch
    ]
  )

  // The agent runs on the picker rows' host, so submit accepts exactly what those rows offer.
  const hostFacts = useAgentMenuLaunchFacts(
    resolveComposerAgentRows(groups)?.target.workspace ?? { kind: 'floating' }
  )
  const launchSettings = useHostAgentMenuSettings(hostFacts, settings, true, false).settings

  const disabledTuiAgentKey = (launchSettings?.disabledTuiAgents ?? []).join('\u0000')

  const disabledTuiAgents = useMemo<TuiAgent[]>(
    () => launchSettings?.disabledTuiAgents ?? [],
    // Why: settings IPC clones arrays, so key on the disabled-agent content, not the array ref.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [disabledTuiAgentKey]
  )

  // Long-form requires a real agent; blank is quick-create-only and falls back to Claude here.
  const enabledCatalogAgents = useMemo(
    () =>
      filterEnabledTuiAgents(
        getAgentCatalog().map((agent) => agent.id),
        disabledTuiAgents
      ),
    [disabledTuiAgents]
  )

  const fallbackDefaultAgent: TuiAgent =
    settings?.defaultTuiAgent &&
    settings.defaultTuiAgent !== 'blank' &&
    isTuiAgentEnabled(settings.defaultTuiAgent, disabledTuiAgents)
      ? settings.defaultTuiAgent
      : (enabledCatalogAgents[0] ?? 'claude')

  const [tuiAgent, setTuiAgent] = useState<TuiAgent>(
    persistDraft ? (newWorkspaceDraft?.agent ?? fallbackDefaultAgent) : fallbackDefaultAgent
  )

  // Host-owned repos must show their host’s installed agents rather than the client’s inventory.
  const runtimeEnvironmentId = selectedRepoRuntimeEnvironmentId?.trim() || null

  // Kept as-is: uploads fence on the worktree's real host, which for a server repo is its target.
  const connectionId = selectedRepoConnectionId

  // Server-owned connection IDs name the server’s SSH target; ask that server to probe agents.
  const isRemote = typeof connectionId === 'string' && !runtimeEnvironmentId

  const detectedAgentList = useAppStoreFields(
    ['remoteDetectedAgentIds', 'runtimeDetectedAgentIds', 'detectedAgentIds'],
    (s) => {
      if (isRemote) {
        return s.remoteDetectedAgentIds[connectionId] ?? null
      }
      if (runtimeEnvironmentId) {
        return s.runtimeDetectedAgentIds[runtimeEnvironmentId] ?? null
      }
      return s.detectedAgentIds
    }
  )

  const ensureDetectedAgents = appStoreActions.ensureDetectedAgents

  const ensureRemoteDetectedAgents = appStoreActions.ensureRemoteDetectedAgents

  const ensureRuntimeDetectedAgents = appStoreActions.ensureRuntimeDetectedAgents

  const detectedAgentIds = useMemo<Set<TuiAgent> | null>(
    () => (detectedAgentList ? new Set(detectedAgentList) : null),
    [detectedAgentList]
  )

  return {
    baseBranch,
    setBaseBranch,
    parentBranchPrefill,
    baseBranchNamesWorkspace,
    setBaseBranchNamesWorkspace,
    compareBaseRef,
    setCompareBaseRef,
    branchNameOverride,
    branchIntent,
    setBranchIntent,
    setBranchNameOverride,
    parentWorktreeId,
    setParentWorktreeId,
    branchNameOverridePreservesNameEdits,
    setBranchNameOverridePreservesNameEdits,
    smartNameMode,
    setSmartNameMode,
    sourceIntentBlocksCreate,
    reuseEligibleBranch,
    setReuseEligibleBranch,
    reuseSelectedBranch,
    setReuseSelectedBranch,
    pushTarget,
    setPushTarget,
    startFromResetHint,
    setStartFromResetHint,
    forkPushWarning,
    setForkPushWarning,
    handleNameValueChange,
    handleBranchNameOverrideChange,
    disabledTuiAgents,
    fallbackDefaultAgent,
    tuiAgent,
    setTuiAgent,
    connectionId,
    isRemote,
    runtimeEnvironmentId,
    ensureDetectedAgents,
    ensureRemoteDetectedAgents,
    ensureRuntimeDetectedAgents,
    detectedAgentIds
  }
}
