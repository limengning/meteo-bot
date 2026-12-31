import { useLocalSearchParams } from 'expo-router'
import { firstParam } from '../../../src/navigation/route-param-reader'
import { MobileTasksCapabilityGate } from '../../../src/tasks/MobileTasksCapabilityGate'
import { MobileTasksScreen } from '../../../src/tasks/MobileTasksScreen'

// Render screen directly: native sibling imports a shell module that throws in browsers, and manifest imports every route.
export default function MobileTasksRoute() {
  const { hostId } = useLocalSearchParams<{ hostId?: string | string[] }>()
  return (
    <MobileTasksCapabilityGate hostId={firstParam(hostId)}>
      <MobileTasksScreen />
    </MobileTasksCapabilityGate>
  )
}
