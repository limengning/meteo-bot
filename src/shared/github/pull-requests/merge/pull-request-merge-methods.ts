import type { GitHubPRMergeMethod, GitHubPRMergeMethodSettings } from '../pull-request-types'

export const GITHUB_PR_MERGE_METHODS = ['squash', 'merge', 'rebase'] as const

// Shared by the mobile hosted-review surfaces, whose catalogs carry these keys.
export const GITHUB_PR_MERGE_METHOD_I18N_KEYS = {
  squash: 'pullRequest.prActionsState.methodSquash',
  merge: 'pullRequest.prActionsState.methodMerge',
  rebase: 'pullRequest.prActionsState.methodRebase'
} as const

export type GitHubPRMergeMethodPresentation = {
  defaultMethod: GitHubPRMergeMethod
  methods: GitHubPRMergeMethod[]
}

function allMethodsAllowed(): Record<GitHubPRMergeMethod, boolean> {
  return {
    squash: true,
    merge: true,
    rebase: true
  }
}

export function resolveGitHubPRMergeMethods(
  settings?: GitHubPRMergeMethodSettings | null
): GitHubPRMergeMethodPresentation {
  const allowedMethods = settings?.allowedMethods ?? allMethodsAllowed()
  const firstAllowedMethod = GITHUB_PR_MERGE_METHODS.find((method) => allowedMethods[method])
  const defaultMethod =
    settings?.defaultMethod && allowedMethods[settings.defaultMethod]
      ? settings.defaultMethod
      : (firstAllowedMethod ?? 'squash')
  const orderedMethods = [
    defaultMethod,
    ...GITHUB_PR_MERGE_METHODS.filter((method) => method !== defaultMethod)
  ].filter((method) => allowedMethods[method])
  return {
    defaultMethod,
    methods: orderedMethods.length > 0 ? orderedMethods : [...GITHUB_PR_MERGE_METHODS]
  }
}
