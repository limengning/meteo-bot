import { translate } from '@/i18n/i18n'
import { getSmartWorkspaceEmptyHint } from '../../../../../shared/new-workspace/smart-workspace-source-results'
import type { SmartNameMode } from '../../../../../shared/new-workspace/smart-workspace-source-results'

export function translateSmartWorkspaceEmptyHint(mode: SmartNameMode): string {
  return translate(
    `auto.components.new.workspace.smart.workspace.empty.hint.${mode}`,
    getSmartWorkspaceEmptyHint(mode)
  )
}
