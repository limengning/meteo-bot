type CliStatus = {
  installed?: boolean
  authenticated?: boolean
}

type ProviderStatusFacts = {
  preflightStatus: {
    gh?: CliStatus
    glab?: CliStatus
  } | null
  preflightStatusChecked: boolean
  preflightStatusContextKey: string | null
  preflightStatusError: string | null
  preflightStatusLoading: boolean
  expectedPreflightContextKey: string
  providerRuntimeContextKey: string
}

export type IntegrationConnectionStatus = {
  reviewConnected: boolean
  reviewProviderName: string | null
  codeHostTaskProviderName: string | null
  trackerConnected: boolean
  trackerProviderName: string | null
  taskSourceNames: string[]
  reviewChecking: boolean
  trackerChecking: boolean
  checking: boolean
}

export function deriveIntegrationConnectionStatus(
  facts: ProviderStatusFacts
): IntegrationConnectionStatus {
  const preflightCurrent = facts.preflightStatusContextKey === facts.expectedPreflightContextKey
  const reviewChecking =
    facts.preflightStatusLoading || !facts.preflightStatusChecked || !preflightCurrent
  const reviewReadyForConnection = !reviewChecking && facts.preflightStatusError === null
  const githubConnected =
    reviewReadyForConnection &&
    facts.preflightStatus?.gh?.installed === true &&
    facts.preflightStatus.gh.authenticated === true
  const gitlabConnected =
    reviewReadyForConnection &&
    facts.preflightStatus?.glab?.installed === true &&
    facts.preflightStatus.glab.authenticated === true

  const reviewProviderName = githubConnected ? 'GitHub' : gitlabConnected ? 'GitLab' : null
  return {
    reviewConnected: githubConnected || gitlabConnected,
    reviewProviderName,
    codeHostTaskProviderName: reviewProviderName,
    trackerConnected: false,
    trackerProviderName: null,
    taskSourceNames: [],
    reviewChecking,
    trackerChecking: false,
    checking: githubConnected || gitlabConnected ? false : reviewChecking
  }
}
