// Which agents a bot can run on a host, and whether each can start; the desktop's New bot and the
// host's own answer to a phone read it the same way.
import {
  agentMenuRowSupportsChat,
  type ChatUnavailableReason,
  type NewTabAgentMenuRow
} from '../../agent-launch/picker/agent-launch-picker-rows'
import { BOT_AGENTS, type BotAgent } from '../../bot-types'
import { WORKBENCH_AGENT } from '../../agent-launch/workbench-agent'

function chatAgentsIn(
  rows: readonly NewTabAgentMenuRow[],
  model: Extract<BotAgentMenuModel, { state: 'settled' }>
): BotNewChatAgent[] {
  return BOT_AGENTS.filter((agent) => rows.some((row) => row.agent === agent))
    .map((agent) => botAgentOnHost(agent, model))
    .filter((entry) => entry.unavailable !== 'not-installed')
}

/** What these choices read of a host's agent menu; `detectedIds` is null when the check failed. */
export type BotAgentMenuModel =
  | { state: 'loading' }
  | {
      state: 'settled'
      rows: readonly NewTabAgentMenuRow[]
      detection: { detectedIds: readonly string[] | null }
    }

export type BotNewChatAgent<Reason = ChatUnavailableReason, Agent extends string = BotAgent> = {
  agent: Agent
  /** Absent while it can start, or while the menu has not settled what this host offers. */
  unavailable?: Reason
}

/** Whether `agent`'s chat can start here, as its agent row says. */
function botAgentOnHost(
  agent: BotAgent,
  model: Extract<BotAgentMenuModel, { state: 'settled' }>
): BotNewChatAgent {
  const own = model.rows.filter((entry) => entry.agent === agent)
  if (own.length === 0) {
    // No row: the agent is not on this host, or the host could not be asked.
    return {
      agent,
      unavailable: model.detection.detectedIds === null ? 'check-failed' : 'not-installed'
    }
  }
  // A bot runs a chat, so an unavailable chat row wins over the agent's CLI row wherever it sits.
  const unavailable = own.find((entry) => entry.kind === 'chat-unavailable')
  return unavailable ? { agent, unavailable: unavailable.reason } : { agent }
}

/** The host's agent rows a bot chat can run: its agents with a chat, or a reason they have none.
 *  A chat that installs its agent first is left out, as a bot never starts one. An agent's CLI row
 *  stays only beside a chat or a CLI too old for chat, so the + menu's listing reads it the same. */
export function botChatRows(rows: readonly NewTabAgentMenuRow[]): NewTabAgentMenuRow[] {
  const installFirst = (row: NewTabAgentMenuRow) =>
    row.agent !== WORKBENCH_AGENT && row.kind === 'chat' && row.setup === true
  const noChat = new Set(
    rows.flatMap((row) =>
      row.kind === 'chat-unavailable' && row.reason !== 'too-old' ? [row.agent] : []
    )
  )
  const chats = new Set(
    rows
      .filter(
        (row) =>
          (agentMenuRowSupportsChat(row) && !installFirst(row)) || row.kind === 'chat-unavailable'
      )
      .map((row) => row.agent)
  )
  return rows.filter(
    (row) =>
      row.agent === WORKBENCH_AGENT &&
      chats.has(row.agent) &&
      !installFirst(row) &&
      !(row.kind === 'cli' && !row.chat && noChat.has(row.agent))
  )
}

/** Every agent a bot chat can run on a settled host or says why not, in catalog order: what its
 *  + menu finds for a new chat, before any bot's own agent is put first. */
export function hostNewChatAgents(
  model: Extract<BotAgentMenuModel, { state: 'settled' }>
): BotNewChatAgent[] {
  return chatAgentsIn(botChatRows(model.rows), model)
}

/** The agents a bot can be set to here: the installed ones, and `current` always; empty while the
 *  menu is still learning the host. `installedOnly` drops chats that would install their agent first,
 *  so a new bot's default (`newBotAgent`) is never an agent the host lacks. */
export function botAgentChoices(
  model: BotAgentMenuModel,
  current?: BotAgent,
  _installedOnly = false
): BotAgent[] {
  if (model.state === 'loading') {
    return current === WORKBENCH_AGENT ? [WORKBENCH_AGENT] : []
  }
  return current === WORKBENCH_AGENT ||
    model.rows.some((row) => row.agent === WORKBENCH_AGENT && agentMenuRowSupportsChat(row))
    ? [WORKBENCH_AGENT]
    : []
}

/** A new bot's agent among those a bot can start here as it is now, not by installing them first: the
 *  host's default agent, else the highest-priority one; none when the host runs none yet. So an
 *  install-first agent never beats a ready one. */
export function readyBotDefaultAgent(
  model: BotAgentMenuModel,
  defaultAgent: string | null | undefined
): BotAgent | undefined {
  return newBotAgent(botAgentChoices(model, undefined, true), defaultAgent)
}

/** A new bot's agent from `choices`: `defaultAgent` when among them (`readyBotDefaultAgent`, so a
 *  ready agent), else the highest-priority choice. */
export function newBotAgent(
  choices: readonly BotAgent[],
  _defaultAgent: string | null | undefined
): BotAgent | undefined {
  return choices.includes(WORKBENCH_AGENT) ? WORKBENCH_AGENT : undefined
}

/** Whether New bot on this host can make a bot on `agent` (it is among `choices`), and why not as its
 *  agent row says, or `off` when it is installed but turned off in Agent settings; checking while the
 *  menu learns the host. */
export function botAgentAvailability(
  agent: BotAgent,
  model: BotAgentMenuModel,
  choices: readonly BotAgent[]
):
  | { kind: 'checking' }
  | { kind: 'ready' }
  | { kind: 'unavailable'; reason: ChatUnavailableReason | 'off' } {
  if (model.state === 'loading') {
    return { kind: 'checking' }
  }
  if (choices.includes(agent)) {
    return { kind: 'ready' }
  }
  const off =
    !model.rows.some((row) => row.agent === agent) &&
    (model.detection.detectedIds?.includes(agent) ?? false)
  return {
    kind: 'unavailable',
    reason: off ? 'off' : (botAgentOnHost(agent, model).unavailable ?? 'not-installed')
  }
}

/** Each bot agent that can't run here as it is now, and why: New bot's reason, or `not-installed`
 *  for one it only offers to install first. */
export function botAgentsNotRunnable(
  model: BotAgentMenuModel
): Partial<Record<BotAgent, ChatUnavailableReason | 'off'>> {
  if (model.state === 'loading') {
    return {}
  }
  const runnable = botAgentChoices(model, undefined, true)
  const unavailable: Partial<Record<BotAgent, ChatUnavailableReason | 'off'>> = {}
  for (const agent of BOT_AGENTS) {
    if (!runnable.includes(agent)) {
      const check = botAgentAvailability(agent, model, runnable)
      unavailable[agent] = check.kind === 'unavailable' ? check.reason : 'not-installed'
    }
  }
  return unavailable
}
