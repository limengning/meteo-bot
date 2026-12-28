import { parseGitHubIssueOrPRLink, type RepoSlug } from '../../github/repositories/links'
import { parseGitLabIssueOrMRLink, type ProjectSlug } from '../../new-workspace/gitlab-links'
import type { NativeChatMessage } from '../native-chat-types'
import { shellHeredocs, withoutHeredocBodyLines } from './native-chat-shell-heredocs'
import { nativeChatToolCallScript } from './native-chat-tool-call-script'

export type NativeChatOpenedPullRequest =
  | { provider: 'github'; url: string; slug: RepoSlug; number: number }
  | { provider: 'gitlab'; url: string; slug: ProjectSlug; number: number }

type Provider = NativeChatOpenedPullRequest['provider']

const CREATE_COMMANDS: readonly { provider: Provider; command: RegExp }[] = [
  { provider: 'github', command: /\bgh\s+pr\s+create\b/u },
  { provider: 'gitlab', command: /\bglab\s+mr\s+create\b/u }
]

// Where a shell starts a command, past `NAME=value` assignments and wrappers like `timeout 60`.
// A create command anywhere else, as in `echo "gh pr create"`, is text, not a command that runs.
export const COMMAND_START =
  '(?:^|[;&|({`\\n]|\\b(?:do|then|else)\\s)\\s*(?:(?:\\w+=\\S*|env|time|nohup|timeout\\s+\\S+)\\s+)*'
const CREATE_RUNS = CREATE_COMMANDS.map(({ provider, command }) => ({
  provider,
  command,
  // The subcommand must end its shell word: `gh pr create#x` runs another one.
  run: new RegExp(`${COMMAND_START}${command.source}(?=$|[\\s;&|)])`, 'gu')
}))
// Quoted strings, comments and escaped characters (`\;`) are text a command carries, not commands
// it runs. Escapes count too: `printf x \; gh pr create` runs only printf.
const QUOTED_OR_COMMENT = /'[^']*'|"(?:\\[\s\S]|[^"\\])*"|(?<=^|[\s;&|(])#[^\n]*|\\\n|\\[\s\S]/gmu
const COMMAND_SEPARATOR = /&&|\|\||[;|\n]/u
// Commands that print other change requests' URLs, so output beside them proves nothing.
const LISTS_CHANGE_REQUESTS =
  /\b(?:gh\s+(?:pr\s+(?:list|status)|search\s+prs|api)|glab\s+(?:mr\s+list|api))\b/u
const URL_LINE = /^[ \t]*(https?:\/\/\S+)[ \t]*$/gmu
export function pullRequestCreateProviders(code: string) {
  return new Set(
    CREATE_RUNS.filter(({ run }) => code.match(run) !== null).map(({ provider }) => provider)
  )
}

function createCount(code: string): number {
  return CREATE_RUNS.reduce((count, { run }) => count + [...code.matchAll(run)].length, 0)
}

/** The commands a script runs, without the text it carries. */
export function shellCode(script: string): string {
  return withoutHeredocBodyLines(script).replace(QUOTED_OR_COMMENT, (text) =>
    // A line continuation (backslash-LF) joins lines, as the shell removes it; any other text,
    // including a backslash before CR, becomes one word.
    text === '\\\n' ? '' : "''"
  )
}

/** Where a script's commands sit between the separators outside quotes. */
function shellSegmentRanges(script: string): { start: number; end: number }[] {
  const segments: { start: number; end: number }[] = []
  let start = 0
  let quote: string | null = null
  for (let index = 0; index < script.length; index++) {
    const char = script[index]
    if (quote !== null) {
      if (char === '\\' && quote === '"') {
        index++
      } else if (char === quote) {
        quote = null
      }
      continue
    }
    if (char === "'" || char === '"') {
      quote = char
    }
    if (char === '\\') {
      index++
      continue
    }
    const pair = script.slice(index, index + 2)
    // `>|` is one redirection token, a clobbering write, not `>` before a pipe.
    if (pair === '>|') {
      index++
      continue
    }
    if (pair === '&&' || pair === '||' || char === ';' || char === '|' || char === '\n') {
      segments.push({ start, end: index })
      if (pair === '&&' || pair === '||') {
        index++
      }
      start = index + 1
    }
  }
  segments.push({ start, end: script.length })
  return segments
}

/** One pull request however its URL was printed (`/pull/12` and `/pull/12/files`). */
export function nativeChatOpenedPullRequestKey(pullRequest: NativeChatOpenedPullRequest): string {
  const repo =
    pullRequest.provider === 'github'
      ? `${pullRequest.slug.host ?? 'github.com'}/${pullRequest.slug.owner}/${pullRequest.slug.repo}`
      : `${pullRequest.slug.host}/${pullRequest.slug.path}`
  return `${pullRequest.provider}:${repo.toLowerCase()}#${pullRequest.number}`
}

function parseChangeRequestUrl(url: string): NativeChatOpenedPullRequest | null {
  const github = parseGitHubIssueOrPRLink(url)
  if (github?.type === 'pr') {
    return { provider: 'github', url, slug: github.slug, number: github.number }
  }
  const gitlab = parseGitLabIssueOrMRLink(url)
  return gitlab?.type === 'mr'
    ? { provider: 'gitlab', url, slug: gitlab.slug, number: gitlab.number }
    : null
}

export function* changeRequestsInOutput(text: string): Generator<NativeChatOpenedPullRequest> {
  for (const [, url = ''] of text.matchAll(URL_LINE)) {
    const parsed = parseChangeRequestUrl(url)
    if (parsed) {
      yield parsed
    }
  }
}

/**
 * The pull requests a shell command opened: URLs on lines of their own in the output of a command
 * that runs a host's create command. One the command also names, as `gh pr view 12` does, existed
 * before it ran. More URLs than create commands means something else printed some, such as
 * `gh pr list`, so none are taken.
 */
export function pullRequestsOpenedBy(
  script: string,
  output: string
): NativeChatOpenedPullRequest[] {
  if (!isPullRequestCreateScript(script)) {
    return []
  }
  const code = shellCode(script)
  const creates = createCount(code)
  if (creates === 0) {
    return []
  }
  const otherCommands = code
    .split(COMMAND_SEPARATOR)
    .filter((part) => createCount(part) === 0)
    .join('\n')
  if (LISTS_CHANGE_REQUESTS.test(otherCommands)) {
    return []
  }
  const { code: bodyless, bodies } = shellHeredocs(script)
  const otherScript = shellSegmentRanges(bodyless)
    .flatMap(({ start, end }) => {
      const segment = bodyless.slice(start, end)
      if (createCount(shellCode(segment)) > 0) {
        return []
      }
      // A body goes with the command that declared it: what `cat <<EOF` prints, unlike a create's.
      const ownBodies = bodies.filter(({ operatorAt }) => operatorAt >= start && operatorAt < end)
      return [segment, ...ownBodies.map(({ text }) => text)]
    })
    .join('\n')
  const creators = pullRequestCreateProviders(code)
  const opened = new Map<string, NativeChatOpenedPullRequest>()
  for (const parsed of changeRequestsInOutput(output)) {
    // Only the host whose create command ran can have printed a new change request.
    if (!creators.has(parsed.provider)) {
      continue
    }
    const named = new RegExp(`(?:^|(?<=[\\s#/=("']))${parsed.number}(?=$|[\\s);&|/"'])`, 'u')
    // Quoted text in the other commands counts, as in `printf '.../pull/12'`.
    if (named.test(otherScript)) {
      continue
    }
    opened.set(nativeChatOpenedPullRequestKey(parsed), parsed)
  }
  return opened.size > creates ? [] : [...opened.values()]
}

/** Whether a row ran a host's create command, before its output (maybe clipped) says what opened. */
export function nativeChatRowRunsPullRequestCreate(message: NativeChatMessage): boolean {
  return message.blocks.some((block) => {
    if (block.type !== 'tool-call' || block.state === 'running') {
      return false
    }
    const script = nativeChatToolCallScript(block.name, block.input)
    return !!script && isPullRequestCreateScript(script) && createCount(shellCode(script)) > 0
  })
}

export function isPullRequestCreateScript(script: string): boolean {
  return CREATE_COMMANDS.some(({ command }) => command.test(script))
}
