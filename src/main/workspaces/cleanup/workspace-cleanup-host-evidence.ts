// Host-level workspace filtering, Git-scan gating, and local editor/activity blockers for cleanup.
import type { Repo } from '../../../shared/repository/repo-types'
import { LOCAL_EXECUTION_HOST_ID } from '../../../shared/execution-host/execution-host'
import type { RuntimeWorktreePsSummary } from '../../../shared/worktree/catalog/runtime-worktree-contracts'
import type { AgentStatusState } from '../../../shared/agent-status/contracts/agent-status-types'
import {
  getPersistedWorkspaceCleanupActivityAt,
  type WorkspaceCleanupBlocker
} from '../../../shared/workspace-cleanup/workspace-cleanup'
import type {
  ResolvedWorkspaceCleanupPolicy,
  WorkspaceCleanupRules
} from '../../../shared/workspace-cleanup/workspace-cleanup-policy'
import {
  evaluateWorkspaceCleanup,
  type WorkspaceCleanupEvaluation,
  type WorkspaceCleanupEvaluationInput
} from '../../../shared/workspace-cleanup/workspace-cleanup-evaluation'
import { summaryHostId } from './workspace-cleanup-folder-membership'
import type { CleanupSessionEvidence } from './workspace-cleanup-session-evidence'

export { listWorkspaceCleanupOwnedRepos } from './workspace-cleanup-rules-state'

const DAY_MS = 24 * 60 * 60 * 1000

export function isOwnedCleanupSummary(
  summary: RuntimeWorktreePsSummary,
  repos: Map<string, Repo>
): boolean {
  return (
    repos.has(summary.repoId) &&
    summaryHostId(summary) === LOCAL_EXECUTION_HOST_ID &&
    summary.workspaceKind !== 'folder-workspace'
  )
}

function summaryActivityAt(summary: RuntimeWorktreePsSummary): number {
  return getPersistedWorkspaceCleanupActivityAt({
    lastActivityAt: summary.lastActivityAt ?? 0,
    createdAt: summary.createdAt
  })
}

/** Git evidence costs a status and merge proof per checkout; skip it where no enabled rule can fire. */
export function needsCleanupGitEvidence(
  summary: RuntimeWorktreePsSummary,
  rules: WorkspaceCleanupRules,
  now: number,
  potentialBot: boolean
): boolean {
  if (summary.isMainWorktree || summary.isPinned) {
    return false
  }
  // These reasons come only from the scan's Git and run/worker evidence.
  if (
    rules.merged.enabled ||
    rules.unchanged.enabled ||
    rules.automationRuns.enabled ||
    rules.orchestrationWorkers.enabled ||
    (rules.botWorkspaces.enabled && potentialBot)
  ) {
    return true
  }
  // Filesystem activity can only make a workspace newer, so the persisted stamp bounds the inactive rule.
  return (
    rules.inactive.enabled && now - summaryActivityAt(summary) >= rules.inactive.afterDays * DAY_MS
  )
}

export function cleanupInputWithoutGit(
  summary: RuntimeWorktreePsSummary
): WorkspaceCleanupEvaluationInput {
  const blockers: WorkspaceCleanupBlocker[] = []
  if (summary.isMainWorktree) {
    blockers.push('main-worktree')
  }
  if (summary.isPinned) {
    blockers.push('pinned')
  }
  return {
    reasons: [],
    blockers,
    lastActivityAt: summaryActivityAt(summary),
    git: { clean: null, upstreamAhead: null, upstreamBehind: null, checkedAt: null }
  }
}

const LIVE_AGENT_STATES: ReadonlySet<AgentStatusState> = new Set(['working', 'blocked', 'waiting'])

export function withCleanupHostBlockers(
  input: WorkspaceCleanupEvaluationInput,
  summary: RuntimeWorktreePsSummary,
  { dirtyEditor, savedAgentTurnAt }: CleanupSessionEvidence
): WorkspaceCleanupEvaluationInput {
  const blockers = [...input.blockers]
  if (summary.agents.some((agent) => LIVE_AGENT_STATES.has(agent.state))) {
    blockers.push('live-agent')
  }
  // The workspace a window or phone has open; removing it would pull it out from under the user.
  if (summary.isActive) {
    blockers.push('active-workspace')
  }
  // Old hosts omit the count; current ones send zero, so absence is unknown liveness.
  if (summary.unverifiableTerminalCount !== 0) {
    blockers.push('terminal-liveness-unknown')
  }
  if (dirtyEditor) {
    blockers.push('dirty-editor-buffer')
  }
  // The persisted stamp misses a turn that just ended, such as an agent asking its user something.
  const lastActivityAt = Math.max(
    input.lastActivityAt,
    savedAgentTurnAt ?? 0,
    ...summary.agents.map((agent) => agent.stateStartedAt)
  )
  return { ...input, blockers, lastActivityAt }
}

/** The evaluator's verdict once a live check adds its blocker; it still ranks the causes. */
export function evaluateWithCleanupBlocker(
  input: WorkspaceCleanupEvaluationInput,
  blocker: WorkspaceCleanupBlocker | null,
  policy: ResolvedWorkspaceCleanupPolicy,
  now: number
): WorkspaceCleanupEvaluation {
  return evaluateWorkspaceCleanup(
    blocker ? { ...input, blockers: [...input.blockers, blocker] } : input,
    policy,
    now
  )
}
