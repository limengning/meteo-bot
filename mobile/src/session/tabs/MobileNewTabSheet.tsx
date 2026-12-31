import { useRef } from 'react'
import { FileText, Globe, MessageSquarePlus, SquareTerminal, UserRound } from 'lucide-react-native'
import {
  ActionSheetContent,
  type ActionSheetAction
} from '../../components/sheets/ActionSheetModal'
import { BottomDrawer } from '../../components/bottom-drawer/BottomDrawer'
import {
  LIST_LEADING_INSET,
  ListGroup,
  ListRow,
  SectionHeader
} from '../../components/list/ListGroup'
import { SheetHeader } from '../../components/nav-bar/SheetHeader'
import { useMobileTranslation } from '../../i18n/use-mobile-translation'
import { spacing } from '../../theme/mobile-theme'
import { themedStyleSheet, useThemedStyles } from '../../theme/themed-styles'
import { useMobileColors } from '../../theme/use-mobile-color-scheme'
import {
  WINDOWS_GIT_BASH_SHELL,
  type BuiltInWindowsTerminalShell
} from '../../../../src/shared/shell/launch/windows-terminal-shell'

export type MobileNewTabBotActions = {
  homeChat: ActionSheetAction
  sideChat: ActionSheetAction
}

type Props = {
  visible: boolean
  workspaceName: string
  bot: MobileNewTabBotActions | null
  canCreateBrowser: boolean
  /** The profile a new browser tab opens in; null hides the row (one profile, or an older host). */
  browserProfileLabel: string | null
  canCreateMarkdownNote: boolean
  onClose: () => void
  onCreateChat?: () => void
  /** Desktop's Windows shell entries the host would start, its default first; empty keeps one Terminal row. */
  terminalShells: readonly BuiltInWindowsTerminalShell[]
  onCreateTerminal: (shell?: BuiltInWindowsTerminalShell) => void
  /** Runs after the sheet has gone, so it may open another modal. */
  onCreateBrowser: () => void
  /** Runs after the sheet has gone, so it may open the picker. */
  onChooseBrowserProfile: () => void
  onCreateMarkdownNote: () => void
}

// Desktop's names for its Windows shell menu entries.
function windowsShellLabel(
  shell: BuiltInWindowsTerminalShell,
  t: ReturnType<typeof useMobileTranslation>
): string {
  switch (shell) {
    case 'powershell.exe':
      return t('session.sheets.shellPowerShell', 'PowerShell')
    case 'cmd.exe':
      return t('session.sheets.shellCmd', 'CMD Prompt')
    case WINDOWS_GIT_BASH_SHELL:
      return t('session.sheets.shellGitBash', 'Git Bash')
    case 'wsl.exe':
      return t('session.sheets.shellWsl', 'WSL')
  }
}

export function MobileNewTabSheet({
  visible,
  workspaceName,
  bot,
  canCreateBrowser,
  browserProfileLabel,
  canCreateMarkdownNote,
  onClose,
  onCreateChat,
  terminalShells,
  onCreateTerminal,
  onCreateBrowser,
  onChooseBrowserProfile,
  onCreateMarkdownNote
}: Props) {
  const styles = useThemedStyles(stylesSheet)
  const colors = useMobileColors()
  const t = useMobileTranslation()
  // Wait for the iOS sheet window to unmount before presenting another native modal.
  const afterCloseRef = useRef<(() => void) | null>(null)
  const closeThen = (action: () => void) => {
    afterCloseRef.current = action
    onClose()
  }
  const closeAndRun = (action: () => void) => {
    onClose()
    action()
  }
  const iconColor = colors.textSecondary
  return (
    <BottomDrawer
      visible={visible}
      onClose={onClose}
      onAfterClose={() => {
        const run = afterCloseRef.current
        afterCloseRef.current = null
        run?.()
      }}
      dragContentToDismiss
    >
      <SheetHeader
        title={t('session.sheets.newTab', 'New tab')}
        {...(workspaceName ? { subtitle: workspaceName } : {})}
      />
      {bot ? (
        <ActionSheetContent
          actions={[
            { ...bot.homeChat, onPress: () => closeThen(bot.homeChat.onPress) },
            { ...bot.sideChat, onPress: () => closeAndRun(bot.sideChat.onPress) }
          ]}
        />
      ) : null}
      {bot ? <SectionHeader title={t('session.sheets.more', 'More')} /> : null}
      <ListGroup separatorInset={LIST_LEADING_INSET} style={bot ? undefined : styles.actions}>
        {!bot && onCreateChat ? (
          <ListRow
            title={t('session.sheets.newChat', 'New chat')}
            leading={<MessageSquarePlus size={16} color={iconColor} />}
            onPress={() => closeAndRun(onCreateChat)}
          />
        ) : null}
        {terminalShells.length > 0 ? (
          terminalShells.map((shell) => (
            <ListRow
              key={shell}
              title={t('session.sheets.terminalWithShell', 'Terminal: {{shell}}', {
                shell: windowsShellLabel(shell, t)
              })}
              leading={<SquareTerminal size={16} color={iconColor} />}
              onPress={() => closeAndRun(() => onCreateTerminal(shell))}
            />
          ))
        ) : (
          <ListRow
            key="terminal"
            title={t('session.sheets.terminal', 'Terminal')}
            leading={<SquareTerminal size={16} color={iconColor} />}
            onPress={() => closeAndRun(() => onCreateTerminal())}
          />
        )}
        {canCreateBrowser ? (
          <ListRow
            key="browser"
            title={t('session.sheets.browser', 'Browser')}
            leading={<Globe size={16} color={iconColor} />}
            onPress={() => closeThen(onCreateBrowser)}
          />
        ) : null}
        {canCreateBrowser && browserProfileLabel !== null ? (
          <ListRow
            key="browserProfile"
            title={t('session.browserProfile.title', 'Profile')}
            leading={<UserRound size={16} color={iconColor} />}
            value={browserProfileLabel}
            picker
            onPress={() => closeThen(onChooseBrowserProfile)}
          />
        ) : null}
        {canCreateMarkdownNote ? (
          <ListRow
            key="markdownNote"
            title={t('session.sheets.markdownNote', 'Markdown note')}
            leading={<FileText size={16} color={iconColor} />}
            onPress={() => closeAndRun(onCreateMarkdownNote)}
          />
        ) : null}
      </ListGroup>
    </BottomDrawer>
  )
}

const stylesSheet = themedStyleSheet(() => ({
  actions: { marginTop: spacing.lg }
}))
