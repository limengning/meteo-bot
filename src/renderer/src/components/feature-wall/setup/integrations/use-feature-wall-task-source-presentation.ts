import type { FeatureWallWorkflow } from '../../../../../../shared/feature-education/explore/feature-wall-workflows'

export type FeatureWallTaskSourcePresentation = {
  workflow: FeatureWallWorkflow
  hasConnectedTaskSource: boolean
  // Hide disconnected setup until provider checks settle to prevent flashes for connected users.
  isCheckingTaskSources: boolean
}

export function useFeatureWallTaskSourcePresentation(
  selected: FeatureWallWorkflow
): FeatureWallTaskSourcePresentation {
  return {
    workflow: selected,
    hasConnectedTaskSource: false,
    isCheckingTaskSources: false
  }
}
