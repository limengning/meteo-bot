import { translate } from '@/i18n/i18n'
import type { Translate } from '@/i18n/use-translate'
import type { SmartNameMode } from '../../../../../shared/new-workspace/smart-workspace-source-results'

export function getSmartWorkspaceNameFieldCopy(
  {
    disabled,
    disabledPlaceholder,
    mode
  }: {
    disabled: boolean
    disabledPlaceholder?: string
    mode: SmartNameMode
  },
  t: Translate = translate
) {
  const placeholder = disabled
    ? (disabledPlaceholder ??
      t('auto.components.new.workspace.SmartWorkspaceNameField.unavailable', 'Unavailable'))
    : mode === 'smart'
      ? t(
          'auto.components.new.workspace.SmartWorkspaceNameField.placeholderWorkspaceName',
          'Type a workspace name'
        )
      : mode === 'branches'
        ? t(
            'auto.components.new.workspace.SmartWorkspaceNameField.searchBranches',
            'Search branches'
          )
        : t('auto.components.new.workspace.SmartWorkspaceNameField.workspaceName', 'Workspace name')

  return { placeholder }
}
