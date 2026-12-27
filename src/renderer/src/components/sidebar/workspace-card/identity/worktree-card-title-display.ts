import type { Worktree } from '../../../../../../shared/worktree/types'

type WorktreeCardTitleDisplayInput = {
  storedDisplayName: string | null | undefined
  displayNameMode: Worktree['displayNameMode']
  branchName: string | null | undefined
}

function normalizeTitle(value: string | null | undefined): string | null {
  const trimmed = value?.trim()
  return trimmed ? trimmed : null
}

function isBranchTitle(
  normalizedDisplayName: string | null,
  normalizedBranchName: string | null
): boolean {
  return normalizedDisplayName !== null && normalizedDisplayName === normalizedBranchName
}

export function coerceWorktreeCardVisibleTitle(value: string | null | undefined): string {
  // Legacy paths can bypass title selection; normalize nullish persisted titles before trim/rename consumers.
  return typeof value === 'string' ? value : ''
}

export function getWorktreeCardTitleDisplay({
  storedDisplayName,
  displayNameMode,
  branchName
}: WorktreeCardTitleDisplayInput): string {
  const normalizedStoredDisplayName = normalizeTitle(storedDisplayName)
  const normalizedBranchName = normalizeTitle(branchName)
  const visibleStoredDisplayName = coerceWorktreeCardVisibleTitle(storedDisplayName)

  if (!normalizedBranchName) {
    return normalizedStoredDisplayName ? visibleStoredDisplayName : ''
  }

  // User-set names win even when they match the branch; mode is absent from older hosts.
  if (
    normalizedStoredDisplayName &&
    (displayNameMode === 'fixed' ||
      !isBranchTitle(normalizedStoredDisplayName, normalizedBranchName))
  ) {
    return visibleStoredDisplayName
  }

  return normalizedStoredDisplayName ? visibleStoredDisplayName : ''
}
