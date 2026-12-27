import type { RuntimeAutomationCommandSurface } from '../integrations/automations/runtime-automation-command-surface'
import type { RuntimeEdgeCommandSurface } from './runtime-edge-command-controller'
import type { RuntimeFileCommandSurface } from './runtime-file-command-surface'
import type { RuntimeGitCommandSurface } from '../integrations/git/runtime-git-command-surface'
import type { RuntimeRepositoryCommandSurface } from '../repositories/runtime-repository-command-surface'
import type { RuntimeServiceCommandSurface } from './runtime-service-command-surface'
import type { RuntimeSkillCommandSurface } from '../integrations/skill/runtime-skill-command-contract'

/** The commands that the service offers from its parts' controllers. */
export type RuntimeInstalledCommandSurfaces = RuntimeAutomationCommandSurface &
  RuntimeEdgeCommandSurface &
  RuntimeFileCommandSurface &
  RuntimeGitCommandSurface &
  RuntimeRepositoryCommandSurface &
  RuntimeServiceCommandSurface &
  RuntimeSkillCommandSurface
