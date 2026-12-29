---
name: orca-cli
description: >-
  Operate imeteo-managed worktrees, folder contexts, terminals, repos, automations, worktree
  comments, and imeteo's embedded browser through the `orca` CLI. Use when the user says
  "$orca-cli", "imeteo worktree", "child worktree", "spawn codex/claude in a worktree",
  "read/wait/send imeteo terminal", "handoff" / "handover" / "give this to another agent",
  "ask/tell/message another agent" (including an agent on a paired imeteo server), or
  "imeteo browser". Also use for opening, testing, screenshotting, or checking how a local or
  external web page renders while working in imeteo, unless the user or project names another
  browser tool; plain HTTP or API calls (curl, fetch) do not need it. Prefer it over raw git
  worktree, ad hoc PTYs, or Computer Use when imeteo state is involved. Use Computer Use only
  when a visible window needs GUI control that a CLI, filesystem, or API cannot do.
---

# imeteo CLI

This discovery stub loads the version-matched guide from the imeteo executable used for this session.

## Resolve the CLI for this session

Choose the executable once and reuse it for every later command:

- If the `ORCA_CLI_COMMAND` environment variable is set, use its value. imeteo exports it
  in sessions it starts when it knows their executable, such as WSL terminals and agent
  chats.
- Otherwise, in a dev checkout whose session exposes `ORCA_DEV_REPO_ROOT`, use `orca-dev`.
- Otherwise, on Linux outside an imeteo-managed terminal, use `orca-ide`. Never run bare
  `orca` there — outside imeteo's terminals it normally resolves to the
  GNOME Orca screen reader (`/usr/bin/orca`) and starts speech on the user's machine.
- Otherwise, use `orca`.

Below, `ORCA` is a placeholder for the executable you resolved. Substitute it before
running anything; do not create a shell variable or run `ORCA` literally. This works the
same way in POSIX shells, PowerShell, and cmd.exe.

If the selected executable cannot run, report its exact error and stop. Do not fall through
to another executable, which could silently target a different imeteo build. Exception: when
`ORCA_CLI_COMMAND` or `ORCA_TERMINAL_HANDLE` is set (imeteo supplied the executable), a
sandboxed shell that reports it as not found (`No such file or directory`, exit 127), not
recognized or access denied before imeteo itself runs cannot read imeteo's install. Re-run that
command, and later imeteo commands, with escalated permissions before giving up.

## Load the version-matched guide before running imeteo commands

```text
ORCA skills get orca-cli
```

Run `skills get` as shown, without `--json`: `--json` packs the guide into one escaped line.
If your tool cuts the middle out of the guide, read only the missing line range rather than
loading the whole guide again. Prefer `--json` for other commands. Use the selected
executable's `--help` for commands or flags the guide does not cover. A
`runtime_unavailable` error is usually transient while imeteo is busy or restarting: wait a
few seconds and retry the command. Before retrying a command that changes something, check
whether it already took effect, and reuse any request ID the error names. `ORCA open` can
bring imeteo's window to the front over the user's work, so never run it to retry a failed
command. Run it only when the user asks, or when imeteo is really not running:
`ORCA status --json` reports `result.app.running: false` and no `result.app.restarting`, or every command, `ORCA status`
included, still cannot connect after about 30 seconds of retries. If a command fails with
`runtime_access_denied`, your sandbox blocked the connection: re-run it with escalated
permissions, and do not run `ORCA open` or restart imeteo. If `skills get` is unknown, explain
that updating imeteo restores the guide; use `--help` for read-only discovery and do not guess
unsupported commands.
