import {
  normalizeExecutionHostId,
  type ExecutionHostId
} from '../../../../shared/execution-host/execution-host'
import { shouldApplyWorkspaceSourceAutoName } from '../../../../shared/new-workspace/workspace-source'
import type { WorkspaceCreationTargetHint } from '@/lib/workspace/creation/project-host-workspace-target'

export function isExplicitWorkspaceNameInput({
  name,
  lastAutoName,
  lookupTextIsQuery
}: {
  name: string
  lastAutoName: string
  lookupTextIsQuery?: boolean
}): boolean {
  // Why: a user-authored name must win over linked-item and first-message AI naming.
  return !shouldApplyWorkspaceSourceAutoName({ currentName: name, lastAutoName, lookupTextIsQuery })
}

type InitialWorkspaceRunSeedInput = {
  draftProjectId?: string | null
  draftHostId?: string | null
  draftProjectHostSetupId?: string | null
  initialWorkspaceTarget?: WorkspaceCreationTargetHint | null
}

export function resolveInitialWorkspaceRunSeed({
  draftProjectId,
  draftHostId,
  draftProjectHostSetupId,
  initialWorkspaceTarget
}: InitialWorkspaceRunSeedInput): {
  projectId: string | null
  hostId: ExecutionHostId | null
  projectHostSetupId: string | null
} {
  const initialRunTarget = initialWorkspaceTarget
  return {
    projectId: draftProjectId ?? initialRunTarget?.projectId ?? null,
    hostId: normalizeExecutionHostId(draftHostId ?? initialRunTarget?.hostId),
    projectHostSetupId: draftProjectHostSetupId ?? initialRunTarget?.projectHostSetupId ?? null
  }
}
