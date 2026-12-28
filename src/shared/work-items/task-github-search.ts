import { getTaskPresetQuery } from './task-preset-query'
import { hasExplicitTaskScope, parseTaskQuery, withTaskScope } from './task-query'
import type { TaskViewPresetId } from '../ui-chrome/ui-chrome-types'
export type GitHubTaskKind = 'issues' | 'prs'

export function getDefaultPresetForGitHubTaskKind(kind: GitHubTaskKind): TaskViewPresetId {
  return kind === 'prs' ? 'prs' : 'issues'
}

export function scopeGitHubTaskSearch(query: string, kind: GitHubTaskKind): string {
  const trimmed = query.trim()
  if (!trimmed) {
    return getTaskPresetQuery(getDefaultPresetForGitHubTaskKind(kind))
  }
  const parsed = parseTaskQuery(trimmed)
  if (hasExplicitTaskScope(trimmed)) {
    // Naming both types reads both per repo, then truncates rows that never show; keep the selected type.
    return parsed.scope === 'all'
      ? withTaskScope(trimmed, kind === 'prs' ? 'pr' : 'issue')
      : trimmed
  }
  const inferredKind = parsed.scope === 'pr' ? 'prs' : parsed.scope === 'issue' ? 'issues' : kind
  return `${inferredKind === 'prs' ? 'is:pr' : 'is:issue'} ${trimmed}`
}
