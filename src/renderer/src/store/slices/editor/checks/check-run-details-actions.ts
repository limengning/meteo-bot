import type { EditorSlice } from '../types/editor-slice'
import { translate } from '@/i18n/i18n'
import {
  buildCheckRunDetailsTabId,
  getCheckRunDetailsTabLabel,
  isSameGitHubRepository,
  type CheckRunDetailsTabPatch
} from '@/store/slices/editor/checks/check-run-details-tab'
import { isSameGitLabProjectRef } from '../../../../../../shared/gitlab/gitlab-project-ref'
import type { OpenCheckRunDetailsState } from '../../../../../../shared/editor/views/editor-tab-view-types'
import type { OpenFile } from '../types/open-file'
import { openWorkspaceEditorItem } from '../tabs/workspace-editor-item'
import { reconcileCheckDetailsReadingCache } from '@/lib/editor/view-state/check-details-reading-cache'
import {
  findCheckRequestTabId,
  captureCheckRunReload,
  getCheckRunDetailsOwnerScope,
  isSameCheckRunDetailsOwner,
  resolveCheckRunDetailsOwnership
} from './check-run-details-owner'
import type { AppStoreGet, AppStoreSet } from '../../../types'

export function createCheckRunDetailsActions(
  set: AppStoreSet,
  get: AppStoreGet
): Pick<
  EditorSlice,
  'openCheckRunDetails' | 'patchOpenCheckRunDetails' | 'reloadOpenCheckRunDetailsTab'
> {
  // Restored numeric request IDs belong to a previous renderer lifetime.
  const requests = new WeakSet<OpenCheckRunDetailsState>()
  const patchCheckRunDetailsTab = (
    id: string,
    contextKey: string,
    check: OpenCheckRunDetailsState['check'],
    state: CheckRunDetailsTabPatch
  ): void => {
    let accepted: { previous: OpenCheckRunDetailsState; next: OpenCheckRunDetailsState } | undefined
    set((s) => {
      const existing = s.openFiles.find((f) => f.id === id)
      if (existing?.mode !== 'check-details' || !existing.checkRunDetails) {
        return s
      }
      const current = existing.checkRunDetails
      if (current.contextKey !== contextKey) {
        return s
      }
      if (
        state.requestId !== undefined &&
        current.requestId !== undefined &&
        state.requestId < current.requestId
      ) {
        return s
      }
      // Async sidebar project lookup must not clear a previously known MR ref.
      const githubRepository = state.githubRepository ?? current.githubRepository ?? null
      const gitlabProjectRef = state.gitlabProjectRef ?? current.gitlabProjectRef ?? null
      const nextCheckRunDetails: OpenCheckRunDetailsState = {
        contextKey,
        check,
        requestId: state.requestId ?? current.requestId,
        details: state.details,
        loading: state.loading,
        error: state.error,
        githubRepository,
        gitlabProjectRef
      }
      if (
        current.contextKey === nextCheckRunDetails.contextKey &&
        current.requestId === nextCheckRunDetails.requestId &&
        current.check.status === nextCheckRunDetails.check.status &&
        current.check.conclusion === nextCheckRunDetails.check.conclusion &&
        current.loading === nextCheckRunDetails.loading &&
        current.error === nextCheckRunDetails.error &&
        current.details === nextCheckRunDetails.details &&
        isSameGitHubRepository(current.githubRepository ?? null, githubRepository) &&
        isSameGitLabProjectRef(current.gitlabProjectRef ?? null, gitlabProjectRef)
      ) {
        return s
      }
      accepted = { previous: current, next: nextCheckRunDetails }
      return {
        openFiles: s.openFiles.map((f) =>
          f.id === id ? { ...f, checkRunDetails: nextCheckRunDetails } : f
        )
      }
    })
    if (accepted) {
      const { previous, next } = accepted
      requests.add(next)
      reconcileCheckDetailsReadingCache(id, previous, next, () => {
        const live = get().openFiles.find((file) => file.id === id)
        return live?.mode === 'check-details' && live.checkRunDetails === next
      })
    }
  }

  return {
    openCheckRunDetails: (worktreeId, contextKey, check, state) => {
      const resolvedOwnership = resolveCheckRunDetailsOwnership(get(), worktreeId)
      const id = buildCheckRunDetailsTabId(
        worktreeId,
        check,
        getCheckRunDetailsOwnerScope(resolvedOwnership)
      )
      const label = getCheckRunDetailsTabLabel(check)
      const checkRunDetails: OpenCheckRunDetailsState = {
        contextKey,
        check,
        requestId: state.requestId,
        details: state.details,
        loading: state.loading,
        error: state.error,
        githubRepository: state.githubRepository ?? null,
        gitlabProjectRef: state.gitlabProjectRef ?? null
      }
      let accepted:
        | {
            previous: OpenCheckRunDetailsState | undefined
            next: OpenCheckRunDetailsState
          }
        | undefined
      set((s) => {
        const existing = s.openFiles.find((f) => f.id === id)
        // Why: an open whose owner cannot be resolved must not leave the tab reloading through its old owner.
        const ownership =
          existing && isSameCheckRunDetailsOwner(existing, resolvedOwnership)
            ? {}
            : (resolvedOwnership ?? {
                runtimeEnvironmentId: undefined,
                operationProvenance: undefined
              })
        if (existing) {
          const existingDetails = existing.checkRunDetails
          const incomingIsStale =
            existing.mode === 'check-details' &&
            existingDetails?.contextKey === contextKey &&
            existingDetails.requestId !== undefined &&
            (state.requestId === undefined || state.requestId < existingDetails.requestId)
          if (!incomingIsStale) {
            accepted = {
              previous: existing.mode === 'check-details' ? existingDetails : undefined,
              next: checkRunDetails
            }
          }
          return {
            openFiles: s.openFiles.map((f) =>
              f.id === id
                ? {
                    ...f,
                    ...ownership,
                    mode: 'check-details' as const,
                    relativePath: label,
                    language: 'plaintext',
                    checkRunDetails: incomingIsStale ? existingDetails : checkRunDetails
                  }
                : f
            ),
            activeFileId: id,
            activeTabType: 'editor',
            activeFileIdByWorktree: {
              ...s.activeFileIdByWorktree,
              [worktreeId]: id
            },
            activeTabTypeByWorktree: {
              ...s.activeTabTypeByWorktree,
              [worktreeId]: 'editor'
            }
          }
        }

        accepted = { previous: undefined, next: checkRunDetails }
        const newFile: OpenFile = {
          id,
          filePath: id,
          relativePath: label,
          worktreeId,
          ...ownership,
          language: 'plaintext',
          isDirty: false,
          mode: 'check-details',
          checkRunDetails
        }

        return {
          openFiles: [...s.openFiles, newFile],
          activeFileId: id,
          activeTabType: 'editor',
          activeFileIdByWorktree: {
            ...s.activeFileIdByWorktree,
            [worktreeId]: id
          },
          activeTabTypeByWorktree: {
            ...s.activeTabTypeByWorktree,
            [worktreeId]: 'editor'
          }
        }
      })
      if (accepted) {
        const { previous, next } = accepted
        requests.add(next)
        reconcileCheckDetailsReadingCache(id, previous, next, () => {
          const live = get().openFiles.find((file) => file.id === id)
          return live?.mode === 'check-details' && live.checkRunDetails === next
        })
      }
      void openWorkspaceEditorItem(get(), id, worktreeId, label, 'check-details')
    },

    // Why: sidebar detail fetches can finish after the full-details tab is open; update the snapshot without stealing focus.
    patchOpenCheckRunDetails: (worktreeId, contextKey, check, state) => {
      const live = get()
      // Why: a request's completion belongs to the tab it started on, even after the user selects a twin host.
      const id =
        findCheckRequestTabId(live.openFiles, worktreeId, check, state.requestId, requests) ??
        buildCheckRunDetailsTabId(
          worktreeId,
          check,
          getCheckRunDetailsOwnerScope(resolveCheckRunDetailsOwnership(live, worktreeId))
        )
      patchCheckRunDetailsTab(id, contextKey, check, state)
    },

    // The GitHub/GitLab checks fetches are retired; a stale tab only ever reports no details.
    reloadOpenCheckRunDetailsTab: async (fileId) => {
      const target = captureCheckRunReload(get(), fileId)
      if (!target) {
        return
      }
      const { checkRunDetails } = target
      const { contextKey, check } = checkRunDetails
      patchCheckRunDetailsTab(fileId, contextKey, check, {
        details: checkRunDetails.details,
        loading: false,
        error: translate(
          'auto.store.slices.editor.checkRunDetailsUnavailable',
          'No details are available for this check.'
        )
      })
    }
  }
}
