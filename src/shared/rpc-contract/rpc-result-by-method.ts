import type { AccountRpcResults } from './accounts/account-rpc-results'
import type { ArtifactRpcResults } from './artifacts/artifact-rpc-results'
import type { BotRpcResults } from './bots-rpc-results'
import type { BrowserRpcResults } from './browser/browser-rpc-results'
import type { FileRpcResults } from './filesystem/file-rpc-results'
import type { GoogleRpcResults } from './google-rpc-results'
import type { ProjectRpcResults } from './projects/project-rpc-results'
import type { MarketCatalogPage, MarketConnector, MarketRelease } from './market/market-params'
import type { SkillInstallResult } from '../skills/installation/skill-install-contract'
import type { RepoRpcResults } from './repo-rpc-results'
import type { SkillRpcResults } from './skills/skill-rpc-results'
import type { GitRpcResults } from './source-control/git-rpc-results'
import type { SshRpcResults } from './ssh/ssh-rpc-results'
import type { AgentSessionRpcResults } from './structured-agent-session/agent-session-rpc-results'
import type { TerminalRpcResults } from './terminal/terminal-rpc-results'
import type { WorkspaceCleanupRpcResults } from './workspace-cleanup/workspace-cleanup-rpc-results'
import type { WorktreeRpcResults } from './workspaces/worktree-rpc-results'

/**
 * What this version's host answers, checked against its handlers in rpc-result-type-parity.ts.
 * Nothing parses a reply, so an older host may still answer an older shape.
 */
type MarketRpcResults = {
  'market.catalog': MarketCatalogPage
  'market.connector': MarketConnector
  'market.skill': MarketRelease
  'market.installSkill': SkillInstallResult
}

export type RpcResultByMethod = AccountRpcResults &
  AgentSessionRpcResults &
  ArtifactRpcResults &
  BotRpcResults &
  BrowserRpcResults &
  FileRpcResults &
  GitRpcResults &
  GoogleRpcResults &
  MarketRpcResults &
  ProjectRpcResults &
  RepoRpcResults &
  SkillRpcResults &
  SshRpcResults &
  TerminalRpcResults &
  WorkspaceCleanupRpcResults &
  WorktreeRpcResults
