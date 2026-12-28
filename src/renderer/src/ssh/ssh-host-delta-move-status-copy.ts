import type { SshManagedServerStatus } from '../../../shared/remote-runtime/ssh/ssh-types'
import { translate } from '@/i18n/i18n'
import type { Translate } from '@/i18n/use-translate'
import type { SshHostServerStatusLine } from './ssh-host-server-status-copy'

/** A move brought unsaved edits this window does not show yet; without a word they look lost. */
export function withUnshownMovedEdits(
  line: SshHostServerStatusLine | null,
  status: SshManagedServerStatus | undefined,
  t: Translate
): SshHostServerStatusLine | null {
  if (status?.kind !== 'managed' || !status.unsavedEditsAfterRestart) {
    return line
  }
  const text = t(
    'auto.components.settings.sshHostServer.unsavedEditsAfterRestart',
    'Your unsaved edits in the moved projects will appear after you restart AICloud.'
  )
  return line ? { hint: text, ...line } : { tone: 'warning', text }
}

export function sourceChangedLine(t: Translate = translate): SshHostServerStatusLine {
  return {
    tone: 'warning',
    text: t(
      'auto.components.settings.sshHostServer.sourceChanged',
      'This computer has projects or folders for this host that its AICloud server doesn’t have yet, often added by an older version of AICloud. Move them to this host’s AICloud server, or keep the server’s version, to connect again.'
    )
  }
}
