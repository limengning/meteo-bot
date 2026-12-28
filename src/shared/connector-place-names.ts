// A pasted link: <team>.slack.com/archives/C0123ABCD[/p...] or app.slack.com/client/T0123/C0123ABCD.
const SLACK_CHANNEL_LINK =
  /^https?:\/\/(?:[\w-]+\.)*slack\.com\/(?:archives|client\/[A-Z0-9]+)\/([CGD][A-Z0-9]+)(?:[/?#]|$)/i

/** The channel id a pasted Slack channel or message link names; anything else as written. */
export function slackChannelIdOf(place: string): string {
  return SLACK_CHANNEL_LINK.exec(place)?.[1] ?? place
}

/** Whether the value is already a ref of the source; past its prefix only the cloud reads it. */
export function isRefOf(source: string, value: string): boolean {
  return value.startsWith(`${source}:`)
}

// A whole workspace as a place (linear:<org>:workspace), which only a cloud listing `places` reads.
const WORKSPACE_REF = /^[a-z]+:[^:\s]+:workspace$/
export const isConnectorWorkspaceRef = (value: string): boolean => WORKSPACE_REF.test(value.trim())
