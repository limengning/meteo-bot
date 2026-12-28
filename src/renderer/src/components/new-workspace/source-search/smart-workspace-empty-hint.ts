import { translate } from '@/i18n/i18n'
import { getSmartWorkspaceEmptyHint } from '../../../../../shared/new-workspace/smart-workspace-source-results'
import type { SmartNameMode } from '../../../../../shared/new-workspace/smart-workspace-source-results'

export function translateSmartWorkspaceEmptyHint(mode: SmartNameMode): string {
  switch (mode) {
    case 'smart':
      return translate(
        'auto.components.new.workspace.smart.workspace.empty.hint.smart',
        getSmartWorkspaceEmptyHint(mode)
      )
    case 'github':
      return translate(
        'auto.components.new.workspace.smart.workspace.empty.hint.github',
        getSmartWorkspaceEmptyHint(mode)
      )
    case 'gitlab':
      return translate(
        'auto.components.new.workspace.smart.workspace.empty.hint.gitlab',
        getSmartWorkspaceEmptyHint(mode)
      )
    case 'branches':
      return translate(
        'auto.components.new.workspace.smart.workspace.empty.hint.branches',
        getSmartWorkspaceEmptyHint(mode)
      )
    case 'text':
      return getSmartWorkspaceEmptyHint(mode)
  }
}
