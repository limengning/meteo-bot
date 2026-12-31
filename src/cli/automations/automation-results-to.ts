import type { AutomationBotTarget } from '../../shared/automations/automation-definition'
import { readInjectedAgentSessionId } from '../../shared/agent-session/lifecycle/launch/agent-session-caller-env'

type ResultsTarget = Pick<AutomationBotTarget, 'runsIn' | 'chat' | 'resultsTo' | 'home'>

/** The Home Chat its "chat" runs and results use: a teammate's when Orca saved one for them. */
function homeChat(target: ResultsTarget): string {
  return target.home ? 'the Home Chat of the teammate it is for' : "the bot's Chat"
}

/** What a closed chat changes: Orca runs one it chose in the Home Chat; a chat a person chose fails. */
function closedChatText(
  chat: NonNullable<AutomationBotTarget['chat']>,
  named: string,
  home: string
): string {
  if (!chat.homeIfGone) {
    return `; if ${named} is closed, the run fails`
  }
  return `; if ${named} is closed, ${home}`
}

/** `results to: ...`: a wait made answering a conversation answers there. */
export function formatAutomationResultsTo(
  target: ResultsTarget,
  caller: string | undefined = readInjectedAgentSessionId()
): string {
  const { resultsTo, chat } = target
  const inChat = target.runsIn === 'chat' ? chat : undefined
  const thisChat = inChat?.sessionId === caller ? 'this chat' : 'that chat'
  const home = homeChat(target)
  if (inChat?.toConversation) {
    return `results to: the conversation ${thisChat} is replying in${closedChatText(inChat, thisChat, home)}`
  }
  if (resultsTo === 'thread') {
    return "results to: each event's thread, pull request or issue (a reply); its run's conversation when the event has none"
  }
  if (resultsTo === 'none') {
    const closed = inChat ? closedChatText(inChat, thisChat, home) : ''
    return `results to: none (it stays in the run's conversation)${closed}`
  }
  if (!inChat) {
    return `results to: ${home}`
  }
  return thisChat === 'this chat'
    ? `results to: this chat${closedChatText(inChat, 'this chat', home)}`
    : `results to: the chat it runs in${closedChatText(inChat, 'it', home)}`
}
