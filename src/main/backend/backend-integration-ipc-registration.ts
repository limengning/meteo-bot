import {
  BACKEND_CORE_IPC_INVOKE_CHANNELS,
  type BackendCoreIpcHostSendChannel
} from '../../shared/backend/backend-runtime-contract'
import type { IpcHandleRegistrar } from '../ipc/lazy-ipc-handle-group'
import type { Store } from '../persistence/loading-store/store'
import type { OrcaRuntimeService } from '../runtime/orca-runtime'
import { registerLazyBackendIpcGroup } from './backend-core-ipc-host'
import type { BackendExposedCoreServices } from './core-runtime'

const channelsByPrefix = (prefix: string) =>
  BACKEND_CORE_IPC_INVOKE_CHANNELS.filter((c) => c.startsWith(prefix))

export type RegisterBackendIntegrationIpcOptions = {
  registrar: IpcHandleRegistrar
  runtime: OrcaRuntimeService
  store: Store
  services: BackendExposedCoreServices
  hasLiveDesktopRenderer: () => boolean
  hasLiveSender: (senderId: number) => boolean
  hostSend: (
    senderId: number | null,
    channel: BackendCoreIpcHostSendChannel,
    args: unknown[]
  ) => void
}

/** Registers Row 11a + 11b integration IPC groups (link preview) in the desktop backend. */
export function registerBackendIntegrationIpcHandlers(
  opts: RegisterBackendIntegrationIpcOptions
): void {
  const { registrar } = opts

  registerLazyBackendIpcGroup(registrar, channelsByPrefix('linkPreview:'), async (ipc) => {
    const { registerLinkPreviewHandlers } = await import('../ipc/link-preview')
    registerLinkPreviewHandlers(ipc)
  })
}
