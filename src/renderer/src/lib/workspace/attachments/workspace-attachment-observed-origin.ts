import type { ExecutionHostId } from '../../../../../shared/execution-host/execution-host'

export type WorkspaceReferenceTerminalContext = {
  kind?: 'terminal'
  tabId: string
  paneKey: string
  ptyId?: string | null
  executionHostId?: ExecutionHostId
}

export type WorkspaceReferenceAgentSessionContext = { kind: 'agent-session'; tabId: string }

export type WorkspaceReferenceObservationContext =
  | WorkspaceReferenceTerminalContext
  | WorkspaceReferenceAgentSessionContext
