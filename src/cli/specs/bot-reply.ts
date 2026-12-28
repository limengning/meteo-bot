import {
  CONNECTOR_REPLY_CHOICE_MAX_CHARS,
  CONNECTOR_REPLY_MAX_CHOICES,
  CONNECTOR_REPLY_MAX_FILES
} from '#shared/connectors/connector-action-metadata'
import type { CommandSpec } from '../discovery/command-spec'
import { CLI_GLOBAL_FLAGS as GLOBAL_FLAGS } from '#shared/cli/cli-argument-boundary'
import { CHAT_TEXT_FILE_NOTE } from '../chat-apps/chat-app-spec'

export const BOT_REPLY_COMMAND_SPEC: CommandSpec = {
  path: ['bot', 'reply'],
  summary: 'Answer, as this bot, in the thread that woke this run',
  rootHelp: { section: 'Bots', summary: 'Answer, as the bot, where this run was woken' },
  usage:
    'orca bot reply [--text <text> | --text-file <path|->] [--note <path:line:text>]... [--file <path>]... [--choice <label>]... [--react <emoji>] [--json]\n       orca bot reply --leave-thread [--json]',
  allowedFlags: [
    ...GLOBAL_FLAGS,
    'text',
    'text-file',
    'note',
    'file',
    'choice',
    'react',
    'leave-thread'
  ],
  booleanFlags: ['leave-thread'],
  repeatableFlags: ['note', 'file', 'choice'],
  notes: [
    'For a progress note, a question or line notes before your final message, which AICloud posts there for you.',
    'Notes follow the text as path:line lines.',
    `--file attaches a file (up to ${CONNECTOR_REPLY_MAX_FILES} files, within the service's limit) in the chat that woke you. Repeat it to send several, with optional --text in the same call. Services that take no files refuse --file without posting.`,
    `--choice puts a button under your --text (up to ${CONNECTOR_REPLY_MAX_CHOICES}, each up to ${CONNECTOR_REPLY_CHOICE_MAX_CHARS} characters). Repeat it for each option. When someone who can ask you presses one, it comes back to you as their next message in the thread, with the label as its text; the first press is the answer and the buttons close. Services that take no buttons refuse --choice without posting.`,
    'Use `--react` only when a reaction such as 👍 is your whole response, and then make your final message only NO_REPLY.',
    '--leave-thread stops AICloud waking you in the thread that woke you, until someone @mentions you there (or replies directly to you on Telegram). Only you and only that thread; AICloud posts the confirmation. Use it alone, when the person asking wants you to leave.',
    CHAT_TEXT_FILE_NOTE
  ]
}
