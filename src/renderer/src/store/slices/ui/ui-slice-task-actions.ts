import type { UISlice } from './ui-slice-contract'
import type { AppStoreGet, AppStoreSet } from '../../types'

export function createUiTaskActions(set: AppStoreSet, _get: AppStoreGet): Partial<UISlice> {
  return {
    activeView: 'terminal',
    previousViewBeforeSettings: 'terminal',
    previousViewBeforeActivity: 'terminal',
    previousViewBeforeAutomations: 'terminal',
    previousViewBeforeSpace: 'terminal',
    previousViewBeforeSkills: 'terminal',
    pendingSkillShareId: null,
    pendingMarketInstall: null,
    pendingSkillsSharedView: false,
    previousViewBeforeMobile: 'terminal',
    previousViewBeforePlugins: 'terminal',
    previousViewBeforeArtifacts: 'terminal',
    setActiveView: (view) => set({ activeView: view }),
    newWorkspaceDraft: null
  }
}
