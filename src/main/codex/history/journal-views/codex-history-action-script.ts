import { isDeepStrictEqual } from 'node:util'
import { readRecord } from '../../app-server/codex-item-field-readers'
import type { CodexThreadItem } from '../../structured/items/codex-thread-item-identity'

const MAX_SCRIPT = 8192
function bounded(value: unknown) {
  if (!Array.isArray(value)) {
    return value == null || (typeof value === 'string' && value.length <= MAX_SCRIPT)
  }
  let remaining = MAX_SCRIPT
  for (const part of value) {
    if (typeof part !== 'string' || part.length > remaining) {
      return false
    }
    remaining -= part.length + 1
  }
  return true
}

function same(a: unknown, b: unknown) {
  return bounded(a) && bounded(b) && isDeepStrictEqual(a, b)
}

// Keep the invocation across status-only observations. A conflict needs both evidence channels.
export function actionHint(previous: unknown, item: Record<string, unknown>): unknown {
  const value = item.type === 'commandExecution' ? item : readRecord(item.arguments)
  if (value.command == null && value.cmd == null) {
    return previous
  }
  const prior = readRecord(previous)
  const old = prior.type === 'commandExecution' ? prior : readRecord(prior.arguments)
  return previous === undefined ||
    (prior.type === item.type && same(old.command, value.command) && same(old.cmd, value.cmd))
    ? item
    : null
}

export function collectHistoryActions(_defer: boolean, minimum: number, item: CodexThreadItem) {
  // A reused helper ID can name a shorter invocation in a different turn.
  const command = item.type === 'commandExecution'
  const reusedMcp = item.type === 'mcpToolCall' && minimum === 0
  return {
    current: null,
    minimum: command || reusedMcp ? minimum : Infinity,
    async finish(): Promise<null> {
      return null
    }
  }
}
