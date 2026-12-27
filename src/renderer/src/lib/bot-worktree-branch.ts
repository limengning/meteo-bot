// A worker's git branch, read from this window's worktree catalog by its workspace id.
import { selectWorktreesByRepo } from '@/store/workspaces/catalog/workspace-record-fields'
import type { AppState } from '@/store/types'

/** The worktree's branch, or null when this window doesn't list it. */
export function worktreeBranchById(
  state: Pick<AppState, 'worktreesByRepo'>,
  worktreeId: string
): string | null {
  for (const worktrees of Object.values(selectWorktreesByRepo(state) ?? {})) {
    const found = worktrees?.find((entry) => entry.id === worktreeId)
    if (found) {
      return found.branch ?? null
    }
  }
  return null
}
