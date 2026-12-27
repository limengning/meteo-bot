import type { ComposerGroups } from '../composer-groups'
import { useCallback } from 'react'
import { settleComposerSubmit } from '@/lib/workspace/creation/composer-submit-cancellation'
import { getSetupConfig } from '../../../../../shared/workspace-setup/hooks/orca-hook-setup-config'
import {
  deriveWorkspaceSetupState,
  readWorkspaceSetupInspection,
  getComposerSetupInspectionCommit
} from '@/lib/workspace/creation/setup/workspace-setup-preparation'
import type { SetupDecision } from '../../../../../shared/worktree/create-types'
import type { WorktreeCreationRequest } from '@/lib/workspace/creation/pending-worktree-creation'
import { resolveComposerBranchNameOverrideForCreate } from '../../../../../shared/new-workspace/composer-branch-selection'
import { resolveFolderSetupSupported } from '@/lib/workspace/creation/setup/folder-setup-support'
import { translate } from '@/i18n/i18n'
import { resolveWorktreeCreateBaseBranch } from '@/runtime/source-control/worktree-creation/worktree-create-base'
import { getRepoExecutionHostId } from '../../../../../shared/execution-host/execution-host'
import { resolveParentBranchBase } from '../workspace-start-point/parent-branch-start-point'
import type { TuiAgent } from '../../../../../shared/agent-launch/catalog/tui-agent'
import type { PreparedQuickSubmitSource } from './quick-submit-source-preparation'

export function useQuickSubmitPreparation(
  groups: Pick<
    ComposerGroups,
    | 'composerTargetStore'
    | 'runtimeTargetSelection'
    | 'sourceContextState'
    | 'workspaceIdentityState'
    | 'asyncComposerState'
    | 'providerRuntimeSync'
    | 'derivedComposerState'
    | 'quickSubmitSourcePreparation'
  >
) {
  const { isSubmissionCancelled, settings } = groups.composerTargetStore
  const {
    repoId,
    selectedRepo,
    selectedRepoExecutionHostId,
    selectedRepoHookContextKey,
    selectedRepoIsGit
  } = groups.runtimeTargetSelection
  const { name, note } = groups.sourceContextState
  const { branchIntent, branchNameOverridePreservesNameEdits, parentBranchPrefill, smartNameMode } =
    groups.workspaceIdentityState
  const { branchAutoNameRef, checkedHooksContextKey, revealSetupChoice, setupDecision } =
    groups.asyncComposerState
  const { commitHookCheckIfCurrent, loadHookCheckForRepo } = groups.providerRuntimeSync
  const { resolvedSetupDecision, setupConfig, setupSupport, setupPolicy } =
    groups.derivedComposerState
  const { prepareQuickSubmitSource } = groups.quickSubmitSourcePreparation

  const prepareQuickSubmit = useCallback(
    async (
      requestedAgent: TuiAgent | null,
      workspaceNameSeed: string
    ): Promise<
      | (PreparedQuickSubmitSource & {
          effectiveSetupDecision: SetupDecision
          hookPreparation: WorktreeCreationRequest['hookPreparation']
          effectiveBranchNameOverride: string | undefined
          branchIntent: WorktreeCreationRequest['branchIntent']
          submitBaseBranch: string | undefined
          createDisplayName: string | undefined
          pendingFirstAgentMessageRename: boolean
          trimmedNote: string
        })
      | null
    > => {
      const source = prepareQuickSubmitSource(requestedAgent, workspaceNameSeed)
      if (!source) {
        return null
      }
      const {
        agent,
        nameIsAutoManaged,
        workspaceName,
        nameWasGenerated,
        smartSubmitBaseBranch,
        submitBranchNameOverride
      } = source

      let submitSetupConfig = setupConfig

      let submitResolvedSetupDecision = resolvedSetupDecision

      // Create re-asks the host so a pending or stale answer can't drop an ask-policy prompt.
      const supportSettlement = await settleComposerSubmit(
        resolveFolderSetupSupported(selectedRepo).catch(() => {
          throw new Error(
            translate(
              'auto.hooks.useComposerState.folderSetupSupportCheckFailed',
              "Couldn't confirm whether this host runs folder setup scripts. Try again."
            )
          )
        }),
        isSubmissionCancelled
      )
      if (supportSettlement.status === 'cancelled') {
        return null
      }
      const submitSetupSupported = supportSettlement.value
      if (!submitSetupSupported) {
        submitSetupConfig = null
      }

      if (
        submitSetupSupported &&
        (setupSupport !== 'supported' || setupPolicy === 'ask') &&
        selectedRepoHookContextKey &&
        (setupSupport !== 'supported' || checkedHooksContextKey !== selectedRepoHookContextKey)
      ) {
        const outcome = await readWorkspaceSetupInspection(
          () => loadHookCheckForRepo(repoId),
          isSubmissionCancelled
        )
        const commit = getComposerSetupInspectionCommit(outcome, 'submit')
        if (!commit || !commitHookCheckIfCurrent(selectedRepoHookContextKey, commit.hooks)) {
          return null
        }
        const submitSetup = deriveWorkspaceSetupState(
          selectedRepo,
          getSetupConfig(selectedRepo, commit.hooks),
          setupDecision
        )
        submitSetupConfig = submitSetup.setupConfig
        submitResolvedSetupDecision = submitSetup.resolvedSetupDecision
      }

      if (submitSetupConfig && setupPolicy === 'ask' && !setupDecision) {
        revealSetupChoice()
        return null
      }

      // Hosts that predate folder setup ignore the decision for folders.
      const effectiveSetupDecision: SetupDecision = submitResolvedSetupDecision ?? 'inherit'
      const hookPreparation: WorktreeCreationRequest['hookPreparation'] = {
        executionHostId: selectedRepoExecutionHostId ?? undefined
      }

      const effectiveBranchNameOverride = resolveComposerBranchNameOverrideForCreate({
        branchNameOverride: submitBranchNameOverride,
        branchAutoName: branchAutoNameRef.current,
        workspaceName,
        preserveWorkspaceNameEdits: branchNameOverridePreservesNameEdits,
        createBranchFromWorkspaceName: smartNameMode === 'branches'
      })

      const settleSubmitBaseBranch = async (): Promise<string | undefined> => {
        if (!selectedRepoIsGit) {
          return undefined
        }
        if (parentBranchPrefill === 'undecided' && smartSubmitBaseBranch && selectedRepo) {
          const decided = await resolveParentBranchBase(
            smartSubmitBaseBranch,
            {
              hostId: getRepoExecutionHostId(selectedRepo),
              repoId: selectedRepo.id,
              pinnedBase: selectedRepo.worktreeBaseRef
            },
            { wakeWslDistro: true }
          )
          return decided.branch
        }
        return resolveWorktreeCreateBaseBranch({ explicitBaseBranch: smartSubmitBaseBranch })
      }
      const baseBranchSettlement = await settleComposerSubmit(
        settleSubmitBaseBranch(),
        isSubmissionCancelled
      )

      if (baseBranchSettlement.status === 'cancelled') {
        return null
      }

      const submitBaseBranch = baseBranchSettlement.value

      const createDisplayName = !nameIsAutoManaged ? workspaceName : undefined

      // Why: quick create shares the blank-name flow; the card needs an explicit marker, not a guess from the title.
      const pendingFirstAgentMessageRename =
        selectedRepoIsGit &&
        settings?.autoRenameBranchFromWork === true &&
        !name.trim() &&
        Boolean(agent) &&
        !effectiveBranchNameOverride &&
        !createDisplayName

      const trimmedNote = note.trim()

      return Object.assign(source, {
        effectiveSetupDecision,
        hookPreparation,
        effectiveBranchNameOverride,
        branchIntent:
          effectiveBranchNameOverride || branchIntent === 'create-new' ? branchIntent : undefined,
        submitBaseBranch,
        createDisplayName: nameWasGenerated ? undefined : createDisplayName,
        pendingFirstAgentMessageRename,
        trimmedNote
      })
    },
    [
      branchNameOverridePreservesNameEdits,
      branchIntent,
      checkedHooksContextKey,
      commitHookCheckIfCurrent,
      isSubmissionCancelled,
      loadHookCheckForRepo,
      name,
      note,
      parentBranchPrefill,
      prepareQuickSubmitSource,
      repoId,
      resolvedSetupDecision,
      selectedRepo,
      selectedRepoExecutionHostId,
      selectedRepoHookContextKey,
      selectedRepoIsGit,
      revealSetupChoice,
      settings,
      setupConfig,
      setupSupport,
      setupDecision,
      setupPolicy,
      smartNameMode,
      branchAutoNameRef
    ]
  )

  return {
    prepareQuickSubmit
  }
}
