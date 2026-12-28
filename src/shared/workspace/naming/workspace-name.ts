import { foldWorkspaceNameWhitespaceToHyphen } from './workspace-name-text-scanner'
import { foldLatinAccents } from '../../text/latin-accent-folding'
import { escapeRegex } from '../../text/regex-escaping'
import type { JiraIssueKeyCasing } from '../../ui-chrome/ui-chrome-types'
const JIRA_ISSUE_KEY_PATTERN = /^[A-Z][A-Z0-9]+-\d+$/

function normalizeApostrophes(input: string): string {
  return input.replace(/[\u2018\u2019]/g, "'")
}

// Keep contractions/possessives from creating stray t/s words or branch segments.
function removeIntraWordApostrophes(input: string): string {
  return normalizeApostrophes(input).replace(/([\p{L}\p{N}])'(?=[\p{L}\p{N}])/gu, '$1')
}

export function slugifyForWorkspaceName(input: string): string {
  const normalized = removeIntraWordApostrophes(foldLatinAccents(input))
    .trim()
    .toLowerCase()
    .replace(/[\\/]+/g, '-')
  return (
    foldWorkspaceNameWhitespaceToHyphen(normalized)
      .replace(/[^a-z0-9._-]+/g, '-')
      .replace(/-+/g, '-')
      // Match main’s sanitizer: git check-ref-format rejects repeated dots.
      .replace(/\.{2,}/g, '.')
      .replace(/^[.-]+|[.-]+$/g, '')
      .slice(0, 48)
      .replace(/[-._]+$/g, '')
  )
}

type LinkedWorkItemTitle = {
  title: string
  number?: number
  type?: WorkspaceIntentWorkItem['type']
}

export function getLinkedWorkItemSuggestedName(item: LinkedWorkItemTitle): string {
  const subject = getLinkedWorkItemTitleSubject(item)
  const seed = slugifyForWorkspaceName(subject)
  return !seed && subject !== item.title ? slugifyForWorkspaceName(item.title) : seed
}

export type WorkspaceIntentWorkItem = {
  type: 'issue' | 'pr' | 'mr'
  number: number
  title: string
  provider?: 'github' | 'gitlab' | 'linear' | 'jira'
  linearIdentifier?: string
  jiraIdentifier?: string
}

export type WorkspaceIntentName = {
  displayName: string
  seedName: string
}

export type WorkspaceSeedNameOptions = {
  jiraIssueKeyCasing?: JiraIssueKeyCasing
}

// Restore casing only for the leading Jira key in generated seeds.
export function applyJiraIssueKeyCasing(
  seedName: string,
  jiraIdentifier: string | undefined,
  casing: JiraIssueKeyCasing | undefined
): string {
  const key = jiraIdentifier?.trim().toUpperCase()
  if (casing !== 'preserve' || !key || !JIRA_ISSUE_KEY_PATTERN.test(key)) {
    return seedName
  }
  // Slugification preserves key characters, so restoring leading-key casing is lossless.
  const lowerKey = key.toLowerCase()
  return seedName === lowerKey || seedName.startsWith(`${lowerKey}-`)
    ? `${key}${seedName.slice(key.length)}`
    : seedName
}

const WORK_ITEM_REFERENCE_KEYWORDS = '(?:issue|pr|pull request|mr|merge request)'
const LEADING_WORK_ITEM_REFERENCE = new RegExp(
  `^${WORK_ITEM_REFERENCE_KEYWORDS}\\s*[#!]?\\d+\\s*[:-]\\s*`,
  'i'
)

function getLinkedWorkItemTitleSubject(item: LinkedWorkItemTitle): string {
  const title = item.title
    .trim()
    .replace(LEADING_WORK_ITEM_REFERENCE, '')
    .replace(/^#\d+\s*[:-]\s*/, '')
  // GitLab merge requests use !N, so #N can refer to a separate issue.
  const ownReference = item.number && item.type !== 'mr' ? `#${item.number}` : null
  const ownParenthesized = item.number ? `(${item.number})` : null
  const subject = title.replace(/\([#!]?\d+\)|(?<!\S)#\d+(?!\S)/g, (reference) =>
    /^\([#!]/.test(reference) || reference === ownReference || reference === ownParenthesized
      ? ''
      : reference
  )
  return subject === title ? title : subject.replace(/\s+/g, ' ').trim()
}

function workItemIdentity(item: WorkspaceIntentWorkItem): string {
  if (item.linearIdentifier) {
    return item.linearIdentifier.toUpperCase()
  }
  if (item.jiraIdentifier) {
    return item.jiraIdentifier.toUpperCase()
  }
  if (item.type === 'pr') {
    return `PR ${item.number}`
  }
  if (item.type === 'mr') {
    return `MR ${item.number}`
  }
  return `Issue ${item.number}`
}

export function getLinkedWorkItemWorkspaceName(
  item: WorkspaceIntentWorkItem,
  options: WorkspaceSeedNameOptions = {}
): WorkspaceIntentName {
  const identifier = item.linearIdentifier ?? item.jiraIdentifier
  let subject = getLinkedWorkItemTitleSubject(item) || item.title.trim()
  if (identifier) {
    subject = subject
      .replace(new RegExp(`^${escapeRegex(identifier)}\\s*[:-]?\\s*`, 'i'), '')
      .trim()
  }
  const displayName = [identifier, subject].filter(Boolean).join(' ') || workItemIdentity(item)
  const seedName = applyJiraIssueKeyCasing(
    slugifyForWorkspaceName(displayName),
    item.provider === 'jira' || (!item.provider && !item.linearIdentifier)
      ? item.jiraIdentifier
      : undefined,
    options.jiraIssueKeyCasing
  )
  // Non-ASCII titles whose letters all drop out of the slug fall back to the item identity.
  const lostLetters = !/[a-z]/i.test(seedName) && /\p{L}/u.test(displayName)
  return {
    displayName,
    seedName: seedName && !lostLetters ? seedName : slugifyForWorkspaceName(workItemIdentity(item))
  }
}

export function getLinearIssueWorkspaceName(issue: { identifier: string; title: string }): string {
  const key = slugifyForWorkspaceName(issue.identifier)
  const titleSlug = getLinkedWorkItemSuggestedName(issue)
  if (!key) {
    return titleSlug
  }
  let dedupedTitleSlug = titleSlug
  if (titleSlug === key) {
    dedupedTitleSlug = ''
  } else if (titleSlug.startsWith(`${key}-`)) {
    dedupedTitleSlug = titleSlug.slice(key.length + 1)
  }
  return slugifyForWorkspaceName([key, dedupedTitleSlug].filter(Boolean).join('-'))
}

export function resolveWorkspaceCreateName(args: {
  draft: string | undefined
  fallback: string
}): string {
  return args.draft?.trim() || args.fallback
}
