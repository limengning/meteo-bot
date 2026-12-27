// Per-bot chat app tool lines rendered outside the shared bot-preamble rules cache.
import { CHAT_APPS, type ChatAppSource } from '../../../shared/connectors/chat-app-registry'

const LEAVE_APPS: Partial<Record<ChatAppSource, string>> = {
  lark: 'Lark',
  telegram: 'Telegram',
  discord: 'Discord'
}

function leaveThreadAppsPhrase(chatApps: readonly ChatAppSource[]): string | null {
  const labels = [...new Set(chatApps.flatMap((s) => (LEAVE_APPS[s] ? [LEAVE_APPS[s]] : [])))]
  return labels.length < 2
    ? (labels[0] ?? null)
    : `${labels.slice(0, -1).join(', ')} or ${labels.at(-1)}`
}

// Agents know Slack's tags already; these read like them, and the ids come beside each name.
const TAG_LINES: Partial<Record<ChatAppSource, string>> = {
  discord:
    '- On Discord, writing `<@id>` notifies that person: use it only when they need to see it.',
  lark: '- On Feishu / Lark, writing `<@ou_…>` notifies that person or bot in the chat: use it only when they need to see it.'
}

/** Short lines for connected chat apps with an available entry point, built per bot outside the shared cache. */
export function buildChatAppLines(
  cli: string,
  chatApps: readonly ChatAppSource[] | undefined
): string[] {
  if (!chatApps?.length) {
    return []
  }
  const seen = new Set<ChatAppSource>()
  const lines: string[] = []
  let availableCount = 0
  for (const source of chatApps) {
    if (seen.has(source)) {
      continue
    }
    seen.add(source)
    const app = CHAT_APPS[source]
    if (app.command !== null) {
      const verbs = app.verbs ?? ['find', 'read', 'post', 'react']
      const verbList = verbs
        .map((verb, i) => `\`${i === 0 ? `${cli} ${app.command} ${verb}` : verb}\``)
        .join(', ')
      const readOnly = verbs.every((verb) => verb === 'read')
      if (!readOnly) {
        availableCount += 1
      }
      lines.push(
        readOnly
          ? `- ${app.label}: ${verbList} (\`${cli} ${app.command} --help\`).`
          : `- ${app.label}, as yourself: ${verbList} (\`${cli} ${app.command} --help\`; never use it in the waking thread — use \`${cli} bot reply\`).`
      )
    } else if (app.ownerOnly) {
      availableCount += 1
      lines.push(
        `- ${app.label}: paired owner only via \`${cli} bot post --to owner\` when routed there.`
      )
    }
    const tagLine = TAG_LINES[source]
    if (tagLine) {
      lines.push(tagLine)
    }
  }
  if (availableCount >= 2) {
    lines.push(
      '- Multiple chat apps are connected: if a request does not name which app, ask your owner which one before posting; never guess.'
    )
  }
  return lines
}

export function renderBotBlockWithChatApps(
  sections: Readonly<{ delegation: string; rules: string; guides: string; block: string }>,
  chatApps: readonly ChatAppSource[] | undefined,
  options: Readonly<{
    cliAlias: string
    hasWakeConnection: boolean
    wokenLine: string
    workLine: string
    afterLines: readonly string[]
    leaveThreadRule: string
  }>
): string {
  if (!chatApps) {
    return sections.block
  }
  const leaveApps = leaveThreadAppsPhrase(chatApps)
  const extraLines = buildChatAppLines('orca', chatApps)
  if (extraLines.length === 0) {
    return sections.block
  }
  const identityLines = [
    ...(options.hasWakeConnection ? [options.wokenLine] : []),
    options.workLine,
    ...extraLines,
    ...options.afterLines
  ]
  const identity = `## Who you act as\n\n${identityLines.join('\n')}`
  const rules = sections.rules
    .split('\n')
    .flatMap((line) =>
      line !== options.leaveThreadRule
        ? [line]
        : leaveApps
          ? [line.replace('- Leave a thread ', `- Leave a ${leaveApps} thread `)]
          : []
    )
    .join('\n')
  return [
    ...(options.cliAlias ? [options.cliAlias] : []),
    sections.delegation,
    identity,
    rules,
    sections.guides
  ].join('\n\n')
}
