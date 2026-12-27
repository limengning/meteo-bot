import type { ComposerGroups } from '../composer-groups'
import type { ComposerAgentRows } from './composer-agent-rows-target'

export type ComposerCardSourceProps = Pick<ComposerGroups['composerTargetStore'], 'eligibleRepos'> &
  Pick<ComposerGroups['initialTargetState'], 'projectError'> &
  Pick<
    ComposerGroups['runtimeTargetSelection'],
    | 'repoId'
    | 'projectOptions'
    | 'selectedProjectId'
    | 'selectedRepoIsGit'
    | 'projectHostSetupOptions'
    | 'selectedProjectHostSetupId'
    | 'ephemeralVmRecipes'
    | 'selectedEphemeralVmRecipeId'
    | 'ephemeralVmRecipeError'
    | 'selectedRepoExecutionHostId'
    | 'selectedRepoProjectId'
    | 'selectedRepoConnectionId'
    | 'selectedRepoSshStatus'
    | 'selectedRepoRequiresConnection'
    | 'selectedRepoConnectInProgress'
  > &
  Pick<ComposerGroups['sourceContextState'], 'name' | 'note'> &
  Pick<
    ComposerGroups['workspaceIdentityState'],
    | 'branchNameOverride'
    | 'parentWorktreeId'
    | 'smartNameMode'
    | 'reuseSelectedBranch'
    | 'detectedAgentIds'
    | 'baseBranch'
    | 'startFromResetHint'
    | 'forkPushWarning'
  > &
  Pick<
    ComposerGroups['asyncComposerState'],
    | 'createMultiple'
    | 'advancedOpen'
    | 'setupChoiceRevealRequest'
    | 'creating'
    | 'setupDecision'
    | 'setupAgentStartupPolicy'
    | 'createError'
    | 'sparseSelectedPresetId'
  > &
  Pick<
    ComposerGroups['derivedComposerState'],
    | 'setupConfig'
    | 'requiresExplicitSetupChoice'
    | 'shouldWaitForSetupCheck'
    | 'resolvedSetupDecision'
    | 'sparsePresets'
  > &
  Pick<ComposerGroups['hostRuntimeEffects'], 'onConnectSelectedRepo'>

export type ComposerCardActionProps = {
  agentRows?: ComposerAgentRows | null
  selectedRepo?: ComposerGroups['runtimeTargetSelection']['selectedRepo'] | null
  onRepoChange: ComposerGroups['targetChangeActions']['handleRepoChange']
  onProjectChange: ComposerGroups['projectTargetActions']['handleProjectChange']
  onProjectHostSetupChange: ComposerGroups['targetChangeActions']['handleProjectHostSetupChange']
  onEphemeralVmRecipeChange: ComposerGroups['runtimeTargetSelection']['setSelectedEphemeralVmRecipeId']
  repoBackedSearchRepos?: ComposerGroups['composerTargetStore']['eligibleRepos']
  repoBackedSourcesDisabled?: boolean
  allowSmartNameAddProject?: boolean
  onNameValueChange: (value: string) => void
  onBranchNameOverrideChange: ComposerGroups['workspaceIdentityState']['setBranchNameOverride']
  onParentWorktreeIdChange: ComposerGroups['workspaceIdentityState']['setParentWorktreeId']
  onSmartBranchSelect: ComposerGroups['workItemSourceActions']['handleSmartBranchSelect']
  onSmartNameModeChange?: ComposerGroups['workspaceIdentityState']['setSmartNameMode']
  reuseEligibleBranch?: ComposerGroups['workspaceIdentityState']['reuseEligibleBranch']
  canReuseSelectedBranch: boolean
  onOpenSelectedBranchWorkspace?: () => void
  onReuseSelectedBranchChange: ComposerGroups['workItemSourceActions']['handleReuseSelectedBranchChange']
  showCreateMultiple: boolean
  onCreateMultipleChange: ComposerGroups['asyncComposerState']['setCreateMultiple']
  onToggleAdvanced: () => void
  onSetupChoiceRevealed: () => void
  createDisabled: boolean
  onNoteChange: ComposerGroups['sourceContextState']['setNote']
  onBaseBranchChange: ComposerGroups['branchStartPointActions']['handleBaseBranchChange']
  branchesEnabled?: boolean
  setupControlsEnabled?: boolean
  defaultSetupDecision?: 'run' | 'skip' | null
  onSetupDecisionChange: ComposerGroups['asyncComposerState']['setSetupDecision']
  onSetupAgentStartupPolicyChange: ComposerGroups['providerRuntimeSync']['handleSetupAgentStartupPolicyChange']
  canUseSparseCheckout: boolean
  onSparseSelectPreset: ComposerGroups['branchStartPointActions']['handleSparseSelectPreset']
  sparseControlsEnabled?: boolean
}
