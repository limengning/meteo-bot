import type { ReactNode } from 'react'
import { useHostProtocolGates } from '../components/host-connection/host-protocol-gates-context'
import { MobileStateView } from '../components/feedback/MobileStateView'
import { useMobileTranslation } from '../i18n/use-mobile-translation'
import { hostStackHostRoute } from '../navigation/host-stack-navigation'
import { useRouteHandoff } from '../navigation/route-handoff'
import { useLegacyWorkflows } from './screen-state/use-legacy-workflows'

export function MobileTasksCapabilityGate({
  hostId,
  children
}: {
  hostId: string
  children: ReactNode
}) {
  const t = useMobileTranslation()
  const router = useRouteHandoff()
  const { statusPending } = useHostProtocolGates()
  const supported = useLegacyWorkflows()
  if (supported) {
    return children
  }
  return (
    <MobileStateView
      loading={statusPending}
      title={
        statusPending
          ? t('tasks.listState.loading', 'Loading tasks…')
          : t('tasks.listState.unavailable', 'Tasks unavailable')
      }
      action={
        statusPending
          ? null
          : {
              label: t('common.back', 'Back'),
              onPress: () => router.replace(hostId ? hostStackHostRoute(hostId) : '/')
            }
      }
    />
  )
}
