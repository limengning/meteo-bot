// The first group whose table has the flag wins, so a subgroup comes before its parent.
const COMMAND_GROUP_FLAG_HELP: readonly { group: string; flags: Record<string, string> }[] = [
  {
    group: 'orchestration',
    flags: {
      full: '--full                 Print the full record AICloud returned instead of the concise view',
      from: '--from <handle>        Caller handle (optional; defaults to the current chat session or ORCA_TERMINAL_HANDLE)'
    }
  },
  {
    group: 'account',
    flags: {
      agent:
        '--agent <id>           Account provider: claude, codex, opencode, devin, or antigravity'
    }
  }
]

export function formatCommandGroupFlagHelp(command: string, flag: string): string | undefined {
  return COMMAND_GROUP_FLAG_HELP.find(
    ({ group, flags }) => command.startsWith(`${group} `) && flags[flag] !== undefined
  )?.flags[flag]
}
