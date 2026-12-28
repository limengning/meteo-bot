import { JIRA_ISSUE_KEY_PATTERN } from './jira-issue-url'
import { escapeRegex } from '../text/regex-escaping'

export function prefixJiraReviewTitle(
  title: string,
  jiraIssueKey: string | null | undefined
): string {
  const key = jiraIssueKey?.trim().toUpperCase()
  if (!key || !JIRA_ISSUE_KEY_PATTERN.test(key)) {
    return title
  }
  const prefix = new RegExp(
    `^\\[?${escapeRegex(key)}\\]?(?=$|[\\s:\\uff1a-])(?:[\\s:\\uff1a-]+)?`,
    'i'
  )
  let subject = title.trim()
  // Generated text can repeat or decorate the key; retain one exact canonical prefix.
  while (prefix.test(subject)) {
    subject = subject.replace(prefix, '').trimStart()
  }
  return [key, subject].filter(Boolean).join(' ')
}
