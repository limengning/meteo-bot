import type { GitCommandRunner } from './git-effective-upstream'

// Why: mirrors Git's remotes_remote_for_branch so ambiguous layouts surface Git's own error.
export async function resolveGitDefaultPushRemote(runGit: GitCommandRunner): Promise<string> {
  const remotes = (await runGit(['remote'])).stdout
    .split(/\r?\n/)
    .map((line) => line.trim())
    .filter(Boolean)
  return remotes.length === 1 ? remotes[0]! : 'origin'
}
