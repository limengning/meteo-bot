import type { AutomationBotTarget } from '../../../../../shared/automations/automation-definition'
import type { AutomationSaveContext } from './automation-save-context'

/** Why the target cannot be saved yet, or null when it can. */
export function botTargetError(_target: AutomationBotTarget): string | null {
  // Results to channel/linear went away with those integrations; nothing left to miss.
  return null
}

export function showAutomationValidationError(
  local: AutomationSaveContext['local'],
  message: string
): void {
  local.setEditorNoticeHost(null)
  local.setEditorNotice({
    message,
    recovery: null,
    severity: 'failure',
    validationDraft: local.draft
  })
}
