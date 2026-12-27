import type { ComposerGroups } from '../composer-groups'
import { useCallback } from 'react'
import type { SparsePreset } from '../../../../../shared/worktree/create-types'
import { translate } from '@/i18n/i18n'

export function useBranchStartPointActions(
  groups: Pick<
    ComposerGroups,
    | 'initialTargetState'
    | 'sourceContextState'
    | 'workspaceIdentityState'
    | 'asyncComposerState'
    | 'targetChangeActions'
  >
) {
  const { initialProjectGroupAppliedRef, setProjectError, setSelectedProjectGroupId } =
    groups.initialTargetState
  const {
    baseBranch,
    baseBranchNamesWorkspace,
    setBaseBranch,
    setBaseBranchNamesWorkspace,
    setBranchNameOverride,
    setBranchNameOverridePreservesNameEdits,
    setCompareBaseRef,
    setForkPushWarning,
    setPushTarget,
    setReuseEligibleBranch,
    setReuseSelectedBranch,
    setStartFromResetHint
  } = groups.workspaceIdentityState
  const {
    branchAutoNameRef,
    setSparseDirectories,
    setSparseEnabled,
    setSparseSelectedPresetId,
    smartSourceSelectionRef
  } = groups.asyncComposerState
  const { handleRepoChange } = groups.targetChangeActions

  const showProjectRequiredError = useCallback((): void => {
    setProjectError(
      translate(
        'auto.hooks.useComposerState.chooseOrAddProjectBeforeWorkspace',
        'Choose or add a project before creating a workspace.'
      )
    )
    requestAnimationFrame(() => {
      document
        .querySelector<HTMLElement>(
          '[data-contextual-tour-target="workspace-creation-project"] [data-project-combobox-root="true"][role="combobox"]'
        )
        ?.focus()
    })
  }, [setProjectError])

  const handleSparseSelectPreset = useCallback(
    (preset: SparsePreset | null): void => {
      if (preset) {
        setSparseEnabled(true)
        setSparseDirectories(preset.directories.join('\n'))
        setSparseSelectedPresetId(preset.id)
      } else {
        setSparseEnabled(false)
        setSparseDirectories('')
        setSparseSelectedPresetId(null)
      }
    },
    [setSparseDirectories, setSparseEnabled, setSparseSelectedPresetId]
  )

  const handleBaseBranchChange = useCallback(
    (next: string | undefined): void => {
      smartSourceSelectionRef.current = null
      setBaseBranch(next)
      setBaseBranchNamesWorkspace(false)
      setCompareBaseRef(undefined)
      setPushTarget(undefined)
      // Only source-owned refs pin a name that changing the base invalidates.
      if (baseBranch && baseBranchNamesWorkspace) {
        setBranchNameOverride(undefined)
        setBranchNameOverridePreservesNameEdits(false)
        branchAutoNameRef.current = ''
      }
      setReuseEligibleBranch(null)
      setReuseSelectedBranch(false)
      setForkPushWarning(null)
      setStartFromResetHint(null)
    },
    [
      baseBranch,
      baseBranchNamesWorkspace,
      branchAutoNameRef,
      setBaseBranch,
      setBaseBranchNamesWorkspace,
      setBranchNameOverride,
      setBranchNameOverridePreservesNameEdits,
      setCompareBaseRef,
      setForkPushWarning,
      setPushTarget,
      setReuseEligibleBranch,
      setReuseSelectedBranch,
      setStartFromResetHint,
      smartSourceSelectionRef
    ]
  )

  const selectAddedProjectRepo = useCallback(
    (nextRepoId: string): void => {
      initialProjectGroupAppliedRef.current = true
      setSelectedProjectGroupId(null)
      setProjectError(null)
      handleRepoChange(nextRepoId)
    },
    [handleRepoChange, initialProjectGroupAppliedRef, setProjectError, setSelectedProjectGroupId]
  )

  return {
    showProjectRequiredError,
    handleSparseSelectPreset,
    handleBaseBranchChange,
    selectAddedProjectRepo
  }
}
