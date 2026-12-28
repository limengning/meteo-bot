// A failed Connect Slack's codes under Details, the same lines on the desktop and the phone.

export type SlackSetupProblem =
  | { kind: 'reconnecting' | 'offline'; code: string; environmentId: string }
  | { kind: 'other-user' | 'expired'; teamId: string }
  /** `mine`: this desktop's own token was refused, so the new one is saved here. */
  | { kind: 'token-rejected'; code: string; teamId?: string; mine?: true }

export function slackSetupProblemCode(problem: SlackSetupProblem): string {
  switch (problem.kind) {
    case 'other-user':
      return 'other_user'
    case 'expired':
      return 'link_expired'
    case 'reconnecting':
    case 'offline':
    case 'token-rejected':
      return problem.code || 'unknown'
  }
}
