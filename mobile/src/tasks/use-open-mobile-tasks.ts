import { useCallback } from 'react'
import { useQueries } from '@tanstack/react-query'
import { useOpenHostStackRoute } from '../navigation/use-open-host-stack-route'
import { mobileTasksRouteTarget } from './mobile-task-navigation'
import type { TaskProvider } from '../../../src/shared/work-items/task-providers'
import type { HostProfile } from '../host-catalog/host-profile'
import {
  decodeHostStatusReply,
  hostConnectionEpoch,
  readHostStatusReply
} from '../query/host-status-query'
import { useRpcClientContext } from '../transport/connection/client-context'
import { MOBILE_TASKS_CAPABILITY } from './screen-state/mobile-tasks-capability'

export function useMobileTasksHosts(hosts: HostProfile[]): HostProfile[] {
  const context = useRpcClientContext()
  const results = useQueries({
    queries: hosts.map(({ id }) => {
      const client = context.getExistingClient(id)
      return {
        queryKey: [
          'mobile-tasks-support',
          id,
          context.getClientId(id),
          client && hostConnectionEpoch(client)
        ],
        enabled: client?.getState() === 'connected',
        staleTime: Infinity,
        queryFn: async () => {
          if (!client || client.getState() !== 'connected') {
            return false
          }
          const reply = await readHostStatusReply(client, { failWhenDisconnected: true })
          return (
            decodeHostStatusReply(reply)?.status?.capabilities?.includes(
              MOBILE_TASKS_CAPABILITY
            ) === true
          )
        }
      }
    })
  })
  return hosts.filter(
    ({ id }, index) => results[index]?.data === true && context.getState(id) === 'connected'
  )
}

export function useOpenMobileTasks(): (hostId: string, provider?: TaskProvider) => void {
  const openHostStackRoute = useOpenHostStackRoute()

  return useCallback(
    (hostId, provider) => {
      openHostStackRoute(hostId, mobileTasksRouteTarget(hostId, provider))
    },
    [openHostStackRoute]
  )
}
