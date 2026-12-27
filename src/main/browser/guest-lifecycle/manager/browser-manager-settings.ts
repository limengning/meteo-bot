import type { KeybindingOverrides } from '../../../../shared/keybindings/types'

export type BrowserManagerSettings = {
  keybindings?: KeybindingOverrides
  /** Absent = inactive, so guests never claim the floating chords by default. */
  floatingWorkspaceShortcutsActive?: boolean
}
