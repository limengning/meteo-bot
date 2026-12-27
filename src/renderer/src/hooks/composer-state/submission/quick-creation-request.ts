import {
  buildAgentLaunchRouteInput,
  type AgentLaunchRouteArgs,
  type AgentLaunchRouteStore
} from '@/lib/agent-session/launch/routing/agent-launch-route-input'
import {
  resolveAgentLaunchRoute,
  structuredAgentLaunchSupported,
  type AgentLaunchRoute
} from '@/lib/agent-session/launch/routing/agent-launch-routing'
import type { AgentStartedTelemetry } from '@/lib/workspace/creation/worktree-startup-payload'
import type { WorktreeCreationRequest } from '@/lib/workspace/creation/pending-worktree-creation'
import type { AgentStartupPlan } from '../../../../../shared/agent-launch/startup/tui-agent-startup'
import type { TuiAgent } from '../../../../../shared/agent-launch/catalog/tui-agent'
import type { AgentLaunchChoice } from '@/lib/agent-session/launch/routing/agent-menu-selection'
import type { GitPushTarget } from '../../../../../shared/worktree/types'
import type { WorkspaceCreationTargetResolution } from '@/lib/workspace/creation/project-host-workspace-target'
import type { OrcaVmRecipe } from '../../../../../shared/workspace-setup/orca-yaml-hook-types'
import type { SetupDecision } from '../../../../../shared/worktree/create-types'

export function quickLaunchRoutes(
  store: AgentLaunchRouteStore,
  {
    agent,
    choice,
    ...args
  }: Omit<AgentLaunchRouteArgs, 'agent'> & {
    agent: TuiAgent | null
    choice?: AgentLaunchChoice
  }
): Pick<AgentLaunchChoice, 'requestedSurface'> & {
  agentLaunchRoute: AgentLaunchRoute
  canSwitchToChat?: boolean
} {
  if (!agent) {
    return { agentLaunchRoute: 'terminal-tui' }
  }
  const input = buildAgentLaunchRouteInput(store, { ...args, agent })
  const agentLaunchRoute = choice?.route ?? resolveAgentLaunchRoute(input)
  return {
    agentLaunchRoute,
    requestedSurface: choice?.requestedSurface,
    canSwitchToChat: agentLaunchRoute === 'terminal-tui' && structuredAgentLaunchSupported(input)
  }
}

export function buildEphemeralVmRecipeRequest(
  sourceRepoId: string,
  recipeId: string | null,
  recipes: readonly OrcaVmRecipe[],
  workspaceTarget: WorkspaceCreationTargetResolution
): WorktreeCreationRequest['ephemeralVmRecipe'] {
  if (!recipeId || workspaceTarget.status !== 'ready') {
    return undefined
  }
  const checkoutMode = recipes.find((recipe) => recipe.id === recipeId)?.checkoutMode
  return {
    sourceRepoId,
    recipeId,
    projectId: workspaceTarget.target.projectId,
    ...(checkoutMode ? { checkoutMode } : {})
  }
}

export type QuickCreationRequestInput = {
  repoId: string
  ephemeralVmRecipe: WorktreeCreationRequest['ephemeralVmRecipe']
  indeterminateProgress: boolean
  workspaceRunContext: WorktreeCreationRequest['workspaceRunContext']
  workspaceName: string
  nameWasGenerated: boolean
  displayName: string | undefined
  displayNameKind?: 'generated' | 'user'
  selectedRepoIsGit: boolean
  baseBranch: string | undefined
  memberBaseBranches?: Record<string, string>
  selectedGitMemberIds?: string[]
  compareBaseRef: string | undefined
  setupDecision: SetupDecision
  sparseDirectories: string[] | null
  sparsePresetId: string | null
  telemetrySource: WorktreeCreationRequest['telemetrySource']
  pushTarget: GitPushTarget | undefined
  agent: TuiAgent | null
  agentLaunchRoute?: WorktreeCreationRequest['agentLaunchRoute']
  requestedSurface?: WorktreeCreationRequest['requestedSurface']
  canSwitchToChat?: boolean
  launchInputs?: WorktreeCreationRequest['launchInputs']
  legacyLaunchInputs?: WorktreeCreationRequest['legacyLaunchInputs']
  branchNameOverride: string | undefined
  branchIntent?: WorktreeCreationRequest['branchIntent']
  parentWorktreeId: string | null
  submittedActiveWorkspace: WorktreeCreationRequest['submittedActiveWorkspace']
  workspaceStatus: WorktreeCreationRequest['workspaceStatus']
  startup: WorktreeCreationRequest['startup']
  hookPreparation?: WorktreeCreationRequest['hookPreparation']
  pendingFirstAgentMessageRename: boolean
  note: string
  creationStartup?: WorktreeCreationRequest['creationStartup']
  startupPlan: AgentStartupPlan | null
  quickPrompt: string
  launchDraftPrompt: string | null | undefined
  promptDelivery: 'draft' | 'auto-submit'
  quickTelemetry: AgentStartedTelemetry | null
  suppressTerminalFocusOnCompletion: boolean
  setupOnly: boolean
}

export type QuickSubmitOptions = {
  onLegacyPreparationFailure?: (error: unknown) => void
  setupOnly?: boolean
  launchChoice?: AgentLaunchChoice
  launchInputs?: WorktreeCreationRequest['launchInputs']
  legacyLaunchInputs?: WorktreeCreationRequest['legacyLaunchInputs']
}

export function buildQuickCreationRequest(
  input: QuickCreationRequestInput
): WorktreeCreationRequest {
  const selection = input.selectedGitMemberIds && new Set(input.selectedGitMemberIds)
  const memberBaseBranches =
    selection && input.memberBaseBranches
      ? Object.fromEntries(
          Object.entries(input.memberBaseBranches).filter(([id]) => selection.has(id))
        )
      : input.memberBaseBranches
  return {
    repoId: input.repoId,
    ...(input.ephemeralVmRecipe ? { ephemeralVmRecipe: input.ephemeralVmRecipe } : {}),
    worktreeCreateProgressMode: input.indeterminateProgress ? 'indeterminate' : 'stepped',
    ...(input.workspaceRunContext ? { workspaceRunContext: input.workspaceRunContext } : {}),
    name: input.workspaceName,
    ...(input.nameWasGenerated ? { nameWasGenerated: true } : {}),
    ...(input.displayName ? { displayName: input.displayName } : {}),
    ...(input.displayNameKind ? { displayNameKind: input.displayNameKind } : {}),
    ...(input.selectedRepoIsGit && input.baseBranch ? { baseBranch: input.baseBranch } : {}),
    ...(input.selectedGitMemberIds ? { selectedGitMemberIds: input.selectedGitMemberIds } : {}),
    ...(memberBaseBranches && Object.keys(memberBaseBranches).length > 0
      ? { memberBaseBranches }
      : {}),
    ...(input.selectedRepoIsGit && input.compareBaseRef
      ? { compareBaseRef: input.compareBaseRef }
      : {}),
    setupDecision: input.setupDecision,
    ...(input.selectedRepoIsGit && input.sparseDirectories
      ? {
          sparseCheckout: {
            directories: input.sparseDirectories,
            ...(input.sparsePresetId ? { presetId: input.sparsePresetId } : {})
          }
        }
      : {}),
    ...(input.telemetrySource ? { telemetrySource: input.telemetrySource } : {}),
    ...(input.pushTarget ? { pushTarget: input.pushTarget } : {}),
    agent: input.agent,
    ...(input.agentLaunchRoute ? { agentLaunchRoute: input.agentLaunchRoute } : {}),
    ...(input.requestedSurface ? { requestedSurface: input.requestedSurface } : {}),
    ...(input.canSwitchToChat && !input.ephemeralVmRecipe ? { canSwitchToChat: true } : {}),
    ...(input.launchInputs ? { launchInputs: input.launchInputs } : {}),
    ...(input.legacyLaunchInputs ? { legacyLaunchInputs: input.legacyLaunchInputs } : {}),
    ...(input.creationStartup ? { creationStartup: input.creationStartup } : {}),
    ...(input.branchNameOverride ? { branchNameOverride: input.branchNameOverride } : {}),
    ...(input.branchIntent ? { branchIntent: input.branchIntent } : {}),
    ...(input.parentWorktreeId ? { parentWorktreeId: input.parentWorktreeId } : {}),
    submittedActiveWorkspace: input.submittedActiveWorkspace,
    ...(input.workspaceStatus ? { workspaceStatus: input.workspaceStatus } : {}),
    ...(input.startup && input.agentLaunchRoute !== 'structured-native-chat'
      ? { startup: input.startup }
      : {}),
    ...(input.hookPreparation ? { hookPreparation: input.hookPreparation } : {}),
    pendingFirstAgentMessageRename: input.pendingFirstAgentMessageRename,
    note: input.note,
    startupPlan: input.startupPlan,
    quickPrompt: input.quickPrompt,
    ...(input.launchDraftPrompt ? { launchDraftPrompt: input.launchDraftPrompt } : {}),
    promptDelivery: input.promptDelivery,
    quickTelemetry: input.quickTelemetry,
    ...(input.suppressTerminalFocusOnCompletion ? { suppressTerminalFocusOnCompletion: true } : {}),
    ...(input.agent === null ? { setupOnly: input.setupOnly } : {})
  }
}
