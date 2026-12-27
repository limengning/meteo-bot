import { createContext, useMemo, type ReactNode } from 'react'
import { useAppStoreKey } from '@/store/use-app-store-keys'
import type { ExecutionHostId } from '../../../../../../shared/execution-host/execution-host'

export type NativeChatLinkPeek = {
  /** Null while web link previews are turned off. */
  webPreviews: { runtimeEnvironmentId: string | null } | null
}

export const NativeChatLinkPeekContext = createContext<NativeChatLinkPeek>({
  webPreviews: null
})

/** Shared by a chat transcript or a single terminal URL. */
export function NativeChatLinkPeekProvider({
  fileLinkContext,
  children
}: {
  fileLinkContext: { worktreeId?: string; runtimeEnvironmentId: string | null } | null
  /** The workspace's host, kept for callers; previews no longer route by it. */
  hostId?: ExecutionHostId
  /** Kept for callers; previews no longer pause reads while hidden. */
  isVisible?: boolean
  children: ReactNode
}): React.JSX.Element {
  const webPreviewsEnabled = useAppStoreKey(
    'settings',
    (settings) => settings?.nativeChatLinkPreviews !== false
  )
  const runtimeEnvironmentId = fileLinkContext?.runtimeEnvironmentId ?? null
  const value = useMemo(
    () => ({ webPreviews: webPreviewsEnabled ? { runtimeEnvironmentId } : null }),
    [runtimeEnvironmentId, webPreviewsEnabled]
  )
  return (
    <NativeChatLinkPeekContext.Provider value={value}>
      {children}
    </NativeChatLinkPeekContext.Provider>
  )
}
