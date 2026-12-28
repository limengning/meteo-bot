// Durable review refs avoid FETCH_HEAD races and keep commits reachable through worktree creation; main/relay share these paths.

// Why: a remote beginning with "-" would be parsed as a git option.
export function isSafeReviewHeadFetchRemote(remote: string): boolean {
  return !remote.startsWith('-')
}
