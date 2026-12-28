import type { FeatureInteractionId } from '#shared/feature-education/interactions/feature-interaction-catalog'
import type { PersistedUIState } from '#shared/orca-profiles/persisted-ui-state-types'
import type { PersistedTrustedOrcaHooks } from '#shared/workspace-setup/orca-yaml-hook-types'
import { HEADLESS_RUNTIME_WINDOW_ID } from '#shared/remote-runtime/session-graph/runtime-session-contracts'
// Keeps the host list's epoch following sign-ins while chat MCP launch code stays lazy.
import '../../mcp-servers/mcp-host-list-epoch-sync'
import { onMcpHostListSignInChanged } from '../../mcp-servers/mcp-host-list-sign-in'
import { RuntimeArtifactController } from '../artifacts/runtime-artifact-controller'
import { RuntimeClientUi } from '../client/runtime-client-ui'
import { RuntimeClientSettingsController } from '../client/settings/runtime-client-settings'
import { createRuntimeFileControls } from '../files/create-runtime-file-controls'
import type { MobileMarkdownTabs } from '../files/paths/runtime-markdown-tab-operations'
import type { RuntimeFileCommands } from '../files/runtime-file-commands'
import { AdvertisedRuntimeCapabilities } from '../hosts/advertised-runtime-capabilities'
import { createRuntimeAutomations } from '../integrations/automations/create-runtime-automations'
import type { RuntimeAutomationCommandSurface } from '../integrations/automations/runtime-automation-command-surface'
import type { RuntimeAutomationController } from '../integrations/automations/runtime-automation-controller'
import { createRuntimeGitCommands } from '../integrations/git/create-runtime-git-commands'
import type { RuntimeGitCommands } from '../integrations/git/orca-runtime-git'
import { createRuntimeSkillCommands } from '../integrations/skill/create-runtime-skill-commands'
import type { RuntimeSkillCommandOwner } from '../integrations/skill/runtime-skill-command-contract'
import { createRepositoryControls } from '../repositories/create-repository-controls'
import type { LazyRuntimeRepositoryHooksCommands } from '../repositories/lazy-runtime-repository-hooks-commands'
import type { LazyRuntimeRepositoryIssueCommand } from '../repositories/lazy-runtime-repository-issue-command'
import type { TabListFileOpen } from '../session-tabs/person/tab-list-file-open'
import { createLazyMobileSpeechOwners } from '../speech/lazy-mobile-speech-owners'
import {
  createKnownWorkspaceFileLookup,
  createWorkspaceFileTargets
} from '../workspaces/create-workspace-file-targets'
import type { RuntimeWorkspaceFileTargetLookup } from '../workspaces/known-workspace-file-target'
import { RuntimeWorkspacePortCommands } from '../workspaces/ports/runtime-workspace-port-commands'
import { createRuntimeFileWatcherRemoval } from '../workspaces/removal/runtime-file-watcher-removal'
import type { RuntimeWorkspaceFileTargets } from '../workspaces/workspace-file-session-targets'
import { LazyRuntimeAiVaultCommands } from './lazy-runtime-host-controllers'
import { agentCliAutoUpdate } from './runtime-agent-cli-auto-update'
import type { RuntimeCommands, RuntimeCommandsDeps } from './runtime-commands-contract'

export class RuntimeCommandsPart implements RuntimeCommands {
  readonly runtimeFileTargets: RuntimeWorkspaceFileTargets
  readonly workspaceFileTargets: RuntimeWorkspaceFileTargetLookup
  readonly files: RuntimeFileCommands
  readonly mobileMarkdownTabs: MobileMarkdownTabs
  readonly tabListFiles: TabListFileOpen
  readonly closeFileWatchersForRemoval: RuntimeCommands['closeFileWatchersForRemoval']
  readonly acquireFileWatcherRemoval: RuntimeCommands['acquireFileWatcherRemoval']

  readonly gitCommands: RuntimeGitCommands
  readonly repositoryHooks: LazyRuntimeRepositoryHooksCommands
  readonly repositoryIssueCommand: LazyRuntimeRepositoryIssueCommand

  readonly clientSettings: RuntimeClientSettingsController
  readonly skillCommands: RuntimeSkillCommandOwner
  readonly automation: RuntimeAutomationController
  readonly automations: RuntimeAutomationCommandSurface

  readonly artifacts = new RuntimeArtifactController(() => this.deps.host.store?.getSettings?.())
  readonly mobileSpeechOwners = createLazyMobileSpeechOwners(() => this.deps.host.store)
  readonly aiVault = new LazyRuntimeAiVaultCommands(
    () => this.deps.host.inputs.prepareAiVaultSessionResume
  )
  readonly agentCliAutoUpdate = agentCliAutoUpdate
  readonly advertisedCapabilities = new AdvertisedRuntimeCapabilities()
  readonly clientUi = new RuntimeClientUi({
    getStore: () => this.deps.host.store,
    getWindowId: () => this.deps.window.authoritativeWindowId
  })
  readonly workspacePorts = new RuntimeWorkspacePortCommands({
    requireStore: () => this.deps.host.requireStore(),
    listResolvedWorktrees: () => this.deps.catalog.listResolvedWorktrees(),
    resolveRuntimeFileTarget: (selector) => this.resolveRuntimeFileTarget(selector)
  })
  // A sign-in finishing, failing to start or getting lost changes a row outside mcpServers.* calls.
  readonly stopMcpServerSignInWatch = onMcpHostListSignInChanged((meta) =>
    this.deps.events.notifyMcpServersChanged(meta)
  )

  constructor(private readonly deps: RuntimeCommandsDeps) {
    this.runtimeFileTargets = createWorkspaceFileTargets(deps)
    this.workspaceFileTargets = createKnownWorkspaceFileLookup(deps)
    const fileControls = createRuntimeFileControls(deps, this.runtimeFileTargets)
    this.files = fileControls.files
    this.mobileMarkdownTabs = fileControls.mobileMarkdownTabs
    this.tabListFiles = fileControls.tabListFiles
    const watcherRemoval = createRuntimeFileWatcherRemoval(this.files.watches)
    this.closeFileWatchersForRemoval = watcherRemoval.close
    this.acquireFileWatcherRemoval = watcherRemoval.acquire

    this.gitCommands = createRuntimeGitCommands(deps, this.runtimeFileTargets)
    const repositoryControls = createRepositoryControls(deps)
    this.repositoryHooks = repositoryControls.repositoryHooks
    this.repositoryIssueCommand = repositoryControls.repositoryIssueCommand

    this.skillCommands = createRuntimeSkillCommands(deps)
    this.clientSettings = new RuntimeClientSettingsController(
      deps.host.store,
      () => deps.events.notifyReposChanged(),
      {
        artifacts: () => this.artifacts.hasService(),
        skills: () => this.skillCommands.hasSkillCloudService()
      },
      () => deps.window.authoritativeWindowId === HEADLESS_RUNTIME_WINDOW_ID
    )
    const { automation, automations } = createRuntimeAutomations(deps)
    this.automation = automation
    this.automations = automations
  }

  resolveRuntimeGitTarget(
    worktreeSelector: string
  ): ReturnType<RuntimeWorkspaceFileTargets['resolveGitTarget']> {
    return this.runtimeFileTargets.resolveGitTarget(worktreeSelector)
  }

  resolveRuntimeFileTarget(
    worktreeSelector: string
  ): ReturnType<RuntimeWorkspaceFileTargets['resolveFileTarget']> {
    return this.runtimeFileTargets.resolveFileTarget(worktreeSelector)
  }

  getUIState(): PersistedUIState {
    return this.clientUi.read()
  }

  updateUIState(updates: Partial<PersistedUIState>): PersistedUIState {
    return this.clientUi.update(updates)
  }

  recordFeatureInteraction(id: FeatureInteractionId): PersistedUIState {
    return this.clientUi.recordFeatureInteraction(id)
  }

  getCommittedTrustedOrcaHooks(): PersistedTrustedOrcaHooks {
    return this.clientUi.readCommittedHookTrust()
  }
}
