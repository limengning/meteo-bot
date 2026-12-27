import type { useComposerAsyncState } from './async-composer-state'
import type { useComposerNavigationActions } from './card-projection/composer-navigation-actions'
import type { useDerivedComposerState } from './derived-composer-state'
import type { useFolderSubmitOrchestration } from './submission/folder-submit-orchestration'
import type { useMultipleCreateReset } from './submission/multiple-create-reset'
import type { useQuickCreationExecution } from './submission/quick-creation-execution'
import type { useQuickSubmitAction } from './submission/quick-submit-action'
import type { useQuickSubmitPreparation } from './submission/quick-submit-preparation'
import type { useQuickSubmitSourcePreparation } from './submission/quick-submit-source-preparation'
import type { useWorkspaceIdentityState } from './workspace-identity/workspace-identity-state'
import type { useComposerProviderRuntimeSync } from './workspace-setup/provider-runtime-sync'
import type { useBranchStartPointActions } from './workspace-start-point/branch-start-point-actions'
import type { useWorkItemSourceActions } from './workspace-start-point/work-item-source-actions'
import type { useComposerTargetStore } from './workspace-target/composer-target-store'
import type { useHostRuntimeEffects } from './workspace-target/host-runtime-effects'
import type { useComposerInitialTargetState } from './workspace-target/initial-target-state'
import type { useProjectTargetActions } from './workspace-target/project-target-actions'
import type { useComposerRuntimeTargetSelection } from './workspace-target/runtime-target-selection'
import type { useTargetChangeActions } from './workspace-target/target-change-actions'
import type { useComposerSourceContextState } from './linked-work-items/source-context-state'

/** Everything the composer hooks share, one named group per hook; each hook picks the groups it reads. */
export type ComposerGroups = {
  composerTargetStore: ReturnType<typeof useComposerTargetStore>
  initialTargetState: ReturnType<typeof useComposerInitialTargetState>
  runtimeTargetSelection: ReturnType<typeof useComposerRuntimeTargetSelection>
  sourceContextState: ReturnType<typeof useComposerSourceContextState>
  workspaceIdentityState: ReturnType<typeof useWorkspaceIdentityState>
  asyncComposerState: ReturnType<typeof useComposerAsyncState>
  providerRuntimeSync: ReturnType<typeof useComposerProviderRuntimeSync>
  derivedComposerState: ReturnType<typeof useDerivedComposerState>
  hostRuntimeEffects: ReturnType<typeof useHostRuntimeEffects>
  targetChangeActions: ReturnType<typeof useTargetChangeActions>
  projectTargetActions: ReturnType<typeof useProjectTargetActions>
  branchStartPointActions: ReturnType<typeof useBranchStartPointActions>
  workItemSourceActions: ReturnType<typeof useWorkItemSourceActions>
  composerNavigationActions: ReturnType<typeof useComposerNavigationActions>
  folderSubmitOrchestration: ReturnType<typeof useFolderSubmitOrchestration>
  multipleCreateReset: ReturnType<typeof useMultipleCreateReset>
  quickSubmitSourcePreparation: ReturnType<typeof useQuickSubmitSourcePreparation>
  quickSubmitPreparation: ReturnType<typeof useQuickSubmitPreparation>
  quickCreationExecution: ReturnType<typeof useQuickCreationExecution>
  quickSubmitAction: ReturnType<typeof useQuickSubmitAction>
}
