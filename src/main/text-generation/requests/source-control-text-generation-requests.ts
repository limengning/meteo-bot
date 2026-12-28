import {
  buildCommitMessagePrompt,
  splitGeneratedCommitMessage,
  type CommitMessageDraftContext
} from '../../../shared/source-control/ai/generation/commit-message-generation'
import {
  buildBranchNamePrompt,
  sanitizeBranchSlug,
  type BranchNameWorkContext
} from '../../../shared/source-control/ai/naming/branch-name-from-work'
import { STAGED_DIFF_BYTE_BUDGET } from '../../../shared/source-control/ai/generation/commit-message-prompt'
import { planCommitMessageGeneration } from '../../../shared/source-control/ai/generation/commit-message-plan'
import type { ResolvedSourceControlAiGenerationParams } from '../../../shared/source-control/ai/source-control-ai-operation-resolution'
import { formatLinkedIssueTemplateValue } from '../../../shared/source-control/ai/recipes/source-control-ai-action-variables'
import { renderSourceControlActionCommandTemplate } from '../../../shared/source-control/ai/recipes/source-control-ai-actions'
import {
  textGenerationFailure,
  textGenerationFailureCodeFields
} from '../../../shared/text-generation/text-generation-failure-copy'
import { captureAgentGenerationFailureOutput } from '../failures/agent-failure-output'
import { commandBackslashMode, runGenerationRequest } from '../agent-generation-request'
import { fitsLocalCommandLine } from '../execution/source-control-command-line-budget'
import type {
  CommitMessageGenerationTarget,
  GenerateBranchNameResult,
  GenerateCommitMessageResult,
  SpawnSourceControlAgent
} from '../source-control-text-generation-types'

type GenerateParams = ResolvedSourceControlAiGenerationParams

export function trimGeneratedCommitMessage(message: string): string {
  return message.replace(/\s+$/, '')
}

// Leaves room for retry plans' extra flags.
const COMMAND_LINE_FIT_HEADROOM = 1_000

/** Argv-delivered prompts must fit the local command line, so shrink only the patch to the largest budget that fits. */
function fitPromptToLocalCommandLine(
  params: GenerateParams,
  target: CommitMessageGenerationTarget,
  build: (diffBudget?: number) => string
): string {
  const prompt = build()
  // The WSL launcher re-wraps argv in a login-shell script, so this plan's size does not bound it; keep the guard's verdict.
  if (
    target.kind !== 'local' ||
    target.wslDistro ||
    (process.platform !== 'win32' && process.platform !== 'linux')
  ) {
    return prompt
  }
  const fits = (candidate: string): boolean => {
    const planned = planCommitMessageGeneration(
      { ...params, backslash: commandBackslashMode(target) },
      candidate
    )
    return !planned.ok || fitsLocalCommandLine(planned.plan, COMMAND_LINE_FIT_HEADROOM)
  }
  if (fits(prompt)) {
    return prompt
  }
  const minimum = build(0)
  if (!fits(minimum)) {
    return prompt
  }
  let best = minimum
  let low = 1
  let high = STAGED_DIFF_BYTE_BUDGET
  while (low <= high) {
    const budget = Math.floor((low + high) / 2)
    const candidate = build(budget)
    if (fits(candidate)) {
      best = candidate
      low = budget + 1
    } else {
      high = budget - 1
    }
  }
  return best
}

export async function generateCommitMessage(input: {
  context: CommitMessageDraftContext
  params: GenerateParams
  target: CommitMessageGenerationTarget
  spawnAgent: SpawnSourceControlAgent
}): Promise<GenerateCommitMessageResult> {
  const { context, params } = input
  const prompt = fitPromptToLocalCommandLine(params, input.target, (diffBudget) =>
    params.commandInputTemplate !== undefined
      ? renderSourceControlActionCommandTemplate(params.commandInputTemplate, {
          basePrompt: buildCommitMessagePrompt(context, '', diffBudget),
          branch: context.branch ?? '(detached)',
          stagedFiles: context.stagedSummary,
          stagedPatch: context.stagedPatch,
          linkedIssue: formatLinkedIssueTemplateValue(context.linkedIssue)
        })
      : buildCommitMessagePrompt(context, params.customPrompt ?? '', diffBudget)
  )
  const result = await runGenerationRequest({
    ...input,
    prompt,
    operation: 'commit-message'
  })
  if (!result.success) {
    return {
      success: false,
      error: result.error,
      canceled: result.canceled,
      ...textGenerationFailureCodeFields(result)
    }
  }
  try {
    return {
      success: true,
      message: trimGeneratedCommitMessage(splitGeneratedCommitMessage(result.rawOutput).message),
      agentLabel: result.agentLabel
    }
  } catch {
    return {
      success: false,
      ...textGenerationFailure('commitMessageUnparseable')
    }
  }
}

export async function generateBranchName(input: {
  context: BranchNameWorkContext
  params: GenerateParams
  target: CommitMessageGenerationTarget
  spawnAgent: SpawnSourceControlAgent
}): Promise<GenerateBranchNameResult> {
  const { context, params } = input
  const basePrompt = buildBranchNamePrompt(context)
  const prompt =
    params.commandInputTemplate !== undefined
      ? renderSourceControlActionCommandTemplate(params.commandInputTemplate, {
          basePrompt,
          firstPrompt: context.firstPrompt,
          assistantMessage: context.assistantMessage ?? ''
        })
      : buildBranchNamePrompt(context, params.customPrompt ?? '')
  const result = await runGenerationRequest({
    ...input,
    prompt,
    operation: 'branch-name'
  })
  if (!result.success) {
    return result
  }
  const slug = sanitizeBranchSlug(result.rawOutput)
  return slug
    ? { success: true, slug, rawOutput: result.rawOutput, agentLabel: result.agentLabel }
    : {
        success: false,
        ...textGenerationFailure('branchNameEmptyAfterSanitization'),
        failureOutput:
          captureAgentGenerationFailureOutput(
            result.agentLabel ?? params.agentId,
            0,
            result.rawOutput,
            ''
          ) ?? undefined
      }
}
