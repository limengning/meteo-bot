import { LOCAL_EXECUTION_HOST_ID } from '../../../../shared/execution-host/execution-host'
import { parseWslUncPath } from '../../../../shared/file-access/wsl-paths'
import type { GlobalSettings } from '../../../../shared/settings/global-settings-types'
import { mergeLegacyCommitMessageAiIntoSourceControlAi } from '../../../../shared/source-control/ai/settings/source-control-ai-legacy-reconciliation'
import type {
  SourceControlAiSettingsInput,
  ResolvedSourceControlAiGenerationParams
} from '../../../../shared/source-control/ai/source-control-ai-operation-resolution'
import type { SourceControlAiOperation } from '../../../../shared/source-control/ai/settings/source-control-ai-settings-types'
import type { CommitMessageAgentRuntimeTarget } from '../../../text-generation/execution/commit-message-agent-environment'
import type { CommitMessageGenerationTarget } from '../../../text-generation/source-control-text-generation-types'
import {
  localGitOptionsForTarget,
  type RuntimeGitCommandHost,
  type RuntimeGitTarget
} from './runtime-git-command-target'

export type RuntimeCommitMessageSettingsOverride = Partial<
  Pick<
    GlobalSettings,
    'commitMessageAi' | 'sourceControlAi' | 'agentCmdOverrides' | 'defaultTuiAgent'
  >
> & {
  commitMessageDiscoveryHostKey?: string
  sourceControlAiResolvedParams?: ResolvedSourceControlAiGenerationParams
}

export function getRuntimeGitGenerationSettings(
  settings: SourceControlAiSettingsInput,
  settingsOverride: RuntimeCommitMessageSettingsOverride | undefined,
  operation: SourceControlAiOperation
): SourceControlAiSettingsInput {
  const mergedSettings = { ...settings, ...settingsOverride }
  if (
    settingsOverride?.commitMessageAi !== undefined &&
    settingsOverride.sourceControlAi === undefined
  ) {
    mergedSettings.sourceControlAi = mergeLegacyCommitMessageAiIntoSourceControlAi(
      settings.sourceControlAi,
      settingsOverride.commitMessageAi,
      { pullRequestInstructionsFromLegacy: operation === 'pullRequest' }
    )
  }
  return mergedSettings
}

/** Discovery accepts folder workspaces that lack a repo row, so also detect Windows WSL UNC paths. */
export function localWslDistroForModelDiscovery(target: RuntimeGitTarget): string | undefined {
  if (target.executionHostId !== LOCAL_EXECUTION_HOST_ID) {
    return undefined
  }
  return (
    localGitOptionsForTarget(target).wslDistro ??
    (process.platform === 'win32' ? parseWslUncPath(target.worktree.path)?.distro : undefined)
  )
}

export function localAgentRuntimeTargetForTarget(
  target: RuntimeGitTarget
): CommitMessageAgentRuntimeTarget {
  const wslDistro = localGitOptionsForTarget(target).wslDistro
  return wslDistro ? { runtime: 'wsl', wslDistro } : { runtime: 'host' }
}

export function localTextGenerationTargetForTarget(
  target: RuntimeGitTarget,
  env?: NodeJS.ProcessEnv
): Extract<CommitMessageGenerationTarget, { kind: 'local' }> {
  const wslDistro = localGitOptionsForTarget(target).wslDistro
  return {
    kind: 'local',
    cwd: target.worktree.path,
    ...(wslDistro ? { wslDistro } : {}),
    ...(env ? { env } : {})
  }
}

/** Why: `undefined` means the host could not answer, not "unlinked". */
export function linkedIssueForTarget(
  host: RuntimeGitCommandHost,
  target: RuntimeGitTarget
): number | null | undefined {
  const live = host.getWorktreeLinkedIssue?.(target.worktree.id)
  return live === undefined ? target.worktree.linkedIssue : live
}
