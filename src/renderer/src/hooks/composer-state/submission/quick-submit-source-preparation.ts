import type { ComposerGroups } from '../composer-groups'
import { useCallback } from 'react'
import { isTuiAgentEnabled } from '../../../../../shared/agent-launch/catalog/tui-agent-selection'
import { isExplicitWorkspaceNameInput } from '../composer-decisions'
import type { TuiAgent } from '../../../../../shared/agent-launch/catalog/tui-agent'
import type { GitPushTarget } from '../../../../../shared/worktree/types'

export type PreparedQuickSubmitSource = {
  agent: TuiAgent | null
  nameIsAutoManaged: boolean
  workspaceName: string
  nameWasGenerated: boolean
  smartSubmitBaseBranch: string | undefined
  submitCompareBaseRef: string | undefined
  submitPushTarget: GitPushTarget | undefined
  submitBranchNameOverride: string | undefined
}

export function useQuickSubmitSourcePreparation(
  groups: Pick<
    ComposerGroups,
    'sourceContextState' | 'workspaceIdentityState' | 'asyncComposerState' | 'derivedComposerState'
  >
) {
  const { name } = groups.sourceContextState
  const { baseBranch, branchNameOverride, compareBaseRef, disabledTuiAgents, pushTarget } =
    groups.workspaceIdentityState
  const { lastAutoNameRef } = groups.asyncComposerState
  const { fallbackCreatureName } = groups.derivedComposerState

  const prepareQuickSubmitSource = useCallback(
    (requestedAgent: TuiAgent | null, workspaceNameSeed: string) => {
      const agent =
        requestedAgent && isTuiAgentEnabled(requestedAgent, disabledTuiAgents)
          ? requestedAgent
          : null

      const nameIsAutoManaged = !isExplicitWorkspaceNameInput({
        name,
        lastAutoName: lastAutoNameRef.current
      })

      const workspaceName = workspaceNameSeed

      if (!workspaceName) {
        return null
      }

      // Retire only Orca-generated names, not user-entered creature words.
      const nameWasGenerated = !name.trim() && workspaceName === fallbackCreatureName

      return {
        agent,
        nameIsAutoManaged,
        workspaceName,
        nameWasGenerated,
        smartSubmitBaseBranch: baseBranch,
        submitCompareBaseRef: compareBaseRef,
        submitPushTarget: pushTarget,
        submitBranchNameOverride: branchNameOverride
      }
    },
    [
      baseBranch,
      branchNameOverride,
      compareBaseRef,
      disabledTuiAgents,
      fallbackCreatureName,
      name,
      pushTarget,
      lastAutoNameRef
    ]
  )

  return {
    prepareQuickSubmitSource
  }
}
