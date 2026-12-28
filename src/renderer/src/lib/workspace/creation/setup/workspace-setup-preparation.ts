import type { HookCheckResult } from '../../../../../../shared/rpc-contract/repo-rpc-results'
import type {
  OrcaHooks,
  RepoHookSettings
} from '../../../../../../shared/workspace-setup/orca-yaml-hook-types'
import {
  getDefaultSetupDecision,
  type SetupConfig
} from '../../../../../../shared/workspace-setup/hooks/orca-hook-setup-config'
import { settleComposerSubmit } from '../composer-submit-cancellation'

type SetupRepo = { hookSettings?: RepoHookSettings }
type SetupReadOutcome =
  | { status: 'completed'; value: HookCheckResult }
  | { status: 'failed' }
  | { status: 'cancelled' }

export async function readWorkspaceSetupInspection(
  loadHooks: () => Promise<HookCheckResult>,
  isCancelled: () => boolean
): Promise<SetupReadOutcome> {
  try {
    return await settleComposerSubmit(loadHooks(), isCancelled)
  } catch {
    return isCancelled() ? { status: 'cancelled' } : { status: 'failed' }
  }
}

/** Preserve the composer's background refusal and submit-time hook-free error fallback. */
export function getComposerSetupInspectionCommit(
  outcome: SetupReadOutcome,
  phase: 'background' | 'submit'
): { hooks: OrcaHooks | null } | null {
  if (outcome.status === 'cancelled') {
    return null
  }
  if (outcome.status === 'failed') {
    return { hooks: null }
  }
  if (phase === 'background' && outcome.value.unavailable) {
    return null
  }
  return { hooks: outcome.value.hooks }
}

export function deriveWorkspaceSetupState(
  repo: SetupRepo | undefined,
  setupConfig: SetupConfig | null,
  decision: 'run' | 'skip' | null,
  isGit = true,
  isSetupCheckPending = false
) {
  const setupPolicy = repo?.hookSettings?.setupRunPolicy ?? 'run-by-default'
  return {
    setupConfig,
    setupPolicy,
    requiresExplicitSetupChoice: Boolean(setupConfig) && setupPolicy === 'ask',
    resolvedSetupDecision: decision ?? getDefaultSetupDecision(Boolean(setupConfig), setupPolicy),
    shouldWaitForSetupCheck: Boolean(repo) && isGit && isSetupCheckPending
  }
}
