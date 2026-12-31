import type { TuiAgent } from './tui-agent'
import type { GlobalSettings } from '../../settings/global-settings-types'
import { isTuiAgent } from './tui-agent-config'
import { WORKBENCH_AGENT, WORKBENCH_CHAT_UNAVAILABLE } from '../workbench-agent'

export function installedAgentRefusal(
  agent: TuiAgent,
  installed: readonly string[],
  disabled?: readonly TuiAgent[]
) {
  const enabled = isTuiAgentEnabled(agent, disabled)
  if (enabled && installed.includes(agent)) {
    return null
  }
  return {
    code: 'agent_unconfigured',
    message: WORKBENCH_CHAT_UNAVAILABLE,
    data: { agent, reason: enabled ? 'notInstalled' : 'disabled' }
  }
}

// Single source for launcher order everywhere; also the fallback priority without a selected default.
export const TUI_AGENT_AUTO_PICK_ORDER = [
  // Orca's bundled client, so hosts without a saved default launch Pi.
  'pi',
  'claude',
  'claude-agent-teams',
  'openclaude',
  'codex',
  'antigravity',
  'grok',
  'copilot',
  'opencode2',
  'opencode',
  'mimo-code',
  'minimax-code',
  'ante',
  'trae',
  'muse',
  'dsh',
  'reasonix',
  'qoder',
  'qoder-cn',
  'zcode',
  'omp',
  'prime-agent',
  'gemini',
  'aider',
  'goose',
  'amp',
  'kilo',
  'kiro',
  'crush',
  'aug',
  'autohand',
  'cline',
  'codebuff',
  'freebuff',
  'command-code',
  'continue',
  'cursor',
  'droid',
  'kimi',
  'mistral-vibe',
  'qwen-code',
  'rovo',
  'hermes',
  'devin',
  'openclaw',
  'codebuddy',
  'jcode'
] as const satisfies readonly TuiAgent[]

// Fresh installs show Agent Teams; the migration separately preserves legacy hidden defaults.
export const DEFAULT_DISABLED_TUI_AGENTS = [] as const satisfies readonly TuiAgent[]

export function pickTuiAgent(
  preferred: TuiAgent | 'blank' | null | undefined,
  detected: Iterable<TuiAgent>,
  _disabled?: Iterable<unknown> | null,
  chosenUsable?: (agent: TuiAgent) => boolean
): TuiAgent | null {
  if (preferred === 'blank') {
    return null
  }
  return new Set(detected).has(WORKBENCH_AGENT) || chosenUsable?.(WORKBENCH_AGENT)
    ? WORKBENCH_AGENT
    : null
}

export function normalizeDefaultTuiAgent(_value: unknown): TuiAgent | 'blank' | null {
  return WORKBENCH_AGENT
}

export function normalizeDisabledTuiAgents(value: unknown): TuiAgent[] {
  if (!Array.isArray(value)) {
    return []
  }
  const seen = new Set<TuiAgent>()
  for (const item of value) {
    if (isTuiAgent(item)) {
      seen.add(item)
    }
  }
  return [...seen]
}

export function haveSameDisabledTuiAgents(left: unknown, right: unknown): boolean {
  const leftSet = new Set(normalizeDisabledTuiAgents(left))
  const rightSet = new Set(normalizeDisabledTuiAgents(right))
  return leftSet.size === rightSet.size && [...leftSet].every((agent) => rightSet.has(agent))
}

export function isTuiAgentEnabled(agent: TuiAgent, _disabled?: Iterable<unknown> | null): boolean {
  return agent === WORKBENCH_AGENT
}

export function buildAgentAvailabilitySettingsUpdate(
  settings: Pick<GlobalSettings, 'defaultTuiAgent' | 'disabledTuiAgents'>,
  id: TuiAgent,
  enabled: boolean
): Pick<GlobalSettings, 'disabledTuiAgents'> & Partial<Pick<GlobalSettings, 'defaultTuiAgent'>> {
  const latestDisabled = normalizeDisabledTuiAgents(settings.disabledTuiAgents)
  const nextDisabled = enabled
    ? latestDisabled.filter((agent) => agent !== id)
    : latestDisabled.includes(id)
      ? latestDisabled
      : [...latestDisabled, id]

  return {
    disabledTuiAgents: nextDisabled,
    ...(settings.defaultTuiAgent === id && !enabled ? { defaultTuiAgent: null } : {})
  }
}

export function filterEnabledTuiAgents<T extends TuiAgent>(
  agents: Iterable<T>,
  _disabled?: Iterable<unknown> | null
): T[] {
  return [...agents].filter((agent) => isTuiAgentEnabled(agent))
}
