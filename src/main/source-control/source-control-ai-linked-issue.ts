import { resolve } from 'node:path'
import type { Store } from '../persistence/loading-store/store'
import { isLinkedIssueNumber } from '../../shared/source-control/ai/recipes/source-control-ai-action-variables'
import { splitWorktreeIdForFilesystem } from '../../shared/worktree/id'

export type LinkedIssueLookupArgs = {
  worktreeId?: string
  worktreePath: string
  repoId?: string
  connectionId?: string
}

function trimTrailingSeparators(value: string): string {
  return value.replace(/[\\/]+$/g, '')
}

function comparableLocalPath(value: string): string {
  const normalized = resolve(value)
  return process.platform === 'win32' ? normalized.toLowerCase() : normalized
}

function matchesRequestPath(
  idWorktreePath: string,
  args: LinkedIssueLookupArgs,
  resolvedWorktreePath: string | undefined
): boolean {
  if (args.connectionId) {
    // Why: the SSH branch never resolves the path, so it is a remote POSIX string.
    // resolve()/case-folding it from a Windows host would rewrite it and never match.
    return trimTrailingSeparators(idWorktreePath) === trimTrailingSeparators(args.worktreePath)
  }
  const candidates = new Set(
    [args.worktreePath, resolvedWorktreePath ?? args.worktreePath].map(comparableLocalPath)
  )
  return candidates.has(comparableLocalPath(idWorktreePath))
}

/**
 * Resolve the workspace's linked issue number for Source Control AI generation.
 *
 * The renderer-supplied `worktreeId` is advisory — validated against the request's path
 * (and `repoId`) before the meta read, so a mismatched pair fails closed.
 */
export function resolveSourceControlAiLinkedIssue(
  store: Store,
  args: LinkedIssueLookupArgs,
  resolvedWorktreePath?: string
): number | null {
  if (typeof args.worktreeId !== 'string' || !args.worktreeId) {
    return null
  }
  if (typeof store.getWorktreeMeta !== 'function') {
    return null
  }
  const parsed = splitWorktreeIdForFilesystem(args.worktreeId)
  if (!parsed) {
    return null
  }
  // Why: `typeof` rather than truthiness, so an empty-string repoId fails closed
  // instead of silently disabling the cross-check.
  if (typeof args.repoId === 'string' && parsed.repoId !== args.repoId) {
    return null
  }
  if (!matchesRequestPath(parsed.worktreePath, args, resolvedWorktreePath)) {
    return null
  }
  const linkedIssue = store.getWorktreeMeta(args.worktreeId)?.linkedIssue
  return isLinkedIssueNumber(linkedIssue) ? linkedIssue : null
}
