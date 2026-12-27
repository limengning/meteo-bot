import type { GhExecOptions } from './gh-exec-file'
import type { ResolvedCommand } from '../host-routing/wsl-command-resolution'
import type { GhCaptureLifetimeHooks } from './gh-capture-lifetime'

const GH_BOUND_ACCOUNT_ERROR_CODES = new Set([
  'gh_bound_account_unavailable',
  'gh_bound_account_host_mismatch',
  'gh_multi_account_unsupported'
])

/** True for the fail-closed errors raised while resolving a bound account, before any gh child ran. */
export function isGhBoundAccountError(error: unknown): boolean {
  return Boolean(
    error &&
    typeof error === 'object' &&
    'code' in error &&
    typeof error.code === 'string' &&
    GH_BOUND_ACCOUNT_ERROR_CODES.has(error.code)
  )
}

/** Pin the host and inject the bound account token into this child only. */
export async function resolveBoundGhExecEnv(
  options: GhExecOptions,
  _resolved: ResolvedCommand,
  _args: readonly string[],
  _hooks?: GhCaptureLifetimeHooks
): Promise<NodeJS.ProcessEnv | undefined> {
  // Token injection left with the removed GitHub accounts module; children run on ambient auth.
  return options.env
}
