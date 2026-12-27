import type { WorktreeSlice } from '../worktree-slice-contract'
import type { AppStoreGet } from '../../../types'

/**
 * PR-link confirmation is retired with the GitHub integration; the slice action stays so terminal
 * and session observers keep calling it harmlessly.
 */
export function createObserveTerminalGitHubPullRequestLink(
  _get: AppStoreGet
): WorktreeSlice['observeTerminalGitHubPullRequestLink'] {
  return () => {}
}
