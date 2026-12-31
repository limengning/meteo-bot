import { useOptionalHostProtocolGates } from '../../components/host-connection/host-protocol-gates-context'
import { useRouteRelaysCapability } from '../../worktree/execution-hosts/workspace-server-context'
import { MOBILE_TASKS_CAPABILITY } from './mobile-tasks-capability'

export function useLegacyWorkflows(): boolean {
  const gates = useOptionalHostProtocolGates()
  const relayed = useRouteRelaysCapability(MOBILE_TASKS_CAPABILITY)
  return (
    gates?.statusPending === false &&
    gates.hostCapabilities.includes(MOBILE_TASKS_CAPABILITY) &&
    relayed
  )
}
