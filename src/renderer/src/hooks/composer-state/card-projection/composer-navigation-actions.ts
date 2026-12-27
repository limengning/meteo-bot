import type { ComposerGroups } from '../composer-groups'

export function useComposerNavigationActions(
  groups: Pick<
    ComposerGroups,
    | 'composerTargetStore'
    | 'initialTargetState'
    | 'runtimeTargetSelection'
    | 'sourceContextState'
    | 'workspaceIdentityState'
    | 'asyncComposerState'
  >
) {
  const { selectedProjectGroup } = groups.initialTargetState
  const { folderPathStatusBlocksCreate, folderTargetRequiresConnection } =
    groups.runtimeTargetSelection
  const { sourceIntentBlocksCreate } = groups.workspaceIdentityState
  const { creating } = groups.asyncComposerState

  const folderCreateDisabled =
    creating ||
    sourceIntentBlocksCreate ||
    !selectedProjectGroup?.parentPath ||
    folderPathStatusBlocksCreate ||
    folderTargetRequiresConnection

  return {
    handleOpenJiraSettings: undefined as (() => void) | undefined,
    folderCreateDisabled
  }
}
