import type React from 'react'

import type { GlobalSettings } from '../../../../../shared/settings/global-settings-types'
import { SearchableSetting } from '../section-layout/SearchableSetting'
import { AppFontFamilyControl } from './fonts/AppFontFamilyControl'
import { SettingsRow, SettingsSwitchRow } from '../form-controls/SettingsFormControls'
import {
  DEVELOPER_TOOLS_SETTING_ID,
  getDeveloperToolsEntry,
  getThemeEntries,
  getTypographyEntries
} from './appearance-search'
import { SHOW_UI_LANGUAGE_SETTING } from '@/i18n/supported-languages'
import { useTranslate } from '@/i18n/use-translate'
import { AppearanceThemeControl } from './themes/AppearanceThemeControl'
import { AppearanceInterfaceAdvancedSettings } from './AppearanceInterfaceAdvancedSettings'
import { AppearanceLanguageSetting } from './AppearanceLanguageSetting'
import { AppearanceThemeSlotSettings } from './AppearanceThemeSlotSettings'
import { AppearanceZoomSetting } from './AppearanceZoomSetting'
import { PluginIconThemeSetting } from './PluginIconThemeSetting'
import { showsDeveloperTools } from '#shared/settings/developer-tools-visibility'

type AppearanceInterfaceSectionProps = {
  settings: GlobalSettings
  updateSettings: (updates: Partial<GlobalSettings>) => void
  applyTheme: (theme: 'system' | 'dark' | 'light') => void
  fontSuggestions: string[]
  isDesktopMac: boolean
  supportsSystemTray: boolean
  onRequestFontSuggestions?: () => void
  forceVisiblePrimary?: boolean
}

export function AppearanceInterfaceSection({
  settings,
  updateSettings,
  applyTheme,
  fontSuggestions,
  isDesktopMac,
  supportsSystemTray,
  onRequestFontSuggestions,
  forceVisiblePrimary = false
}: AppearanceInterfaceSectionProps): React.JSX.Element {
  const t = useTranslate()
  const themeEntry = getThemeEntries()[0]
  const themeLabel = t('auto.components.settings.AppearancePane.932ff1fbff', 'Theme')
  const typographyEntry = getTypographyEntries()[0]
  const developerToolsEntry = getDeveloperToolsEntry(t)

  return (
    <>
      <SearchableSetting
        id={DEVELOPER_TOOLS_SETTING_ID}
        {...developerToolsEntry}
        forceVisible={forceVisiblePrimary}
      >
        <SettingsSwitchRow
          label={developerToolsEntry.title}
          description={developerToolsEntry.description}
          checked={showsDeveloperTools(settings)}
          onChange={(checked) => updateSettings({ showDeveloperTools: checked })}
        />
      </SearchableSetting>

      <SearchableSetting
        title={themeLabel}
        description={themeEntry?.description}
        keywords={themeEntry?.keywords}
        forceVisible={forceVisiblePrimary}
      >
        <SettingsRow
          label={themeLabel}
          control={
            <AppearanceThemeControl
              label={themeLabel}
              settings={settings}
              updateSettings={updateSettings}
              applyTheme={applyTheme}
            />
          }
        />
      </SearchableSetting>

      <AppearanceThemeSlotSettings
        settings={settings}
        updateSettings={updateSettings}
        forceVisible={forceVisiblePrimary}
      />

      <PluginIconThemeSetting
        pluginIconTheme={settings.pluginIconTheme}
        updateSettings={updateSettings}
        forceVisible={forceVisiblePrimary}
      />

      {SHOW_UI_LANGUAGE_SETTING ? (
        <AppearanceLanguageSetting
          uiLanguage={settings.uiLanguage}
          forceVisible={forceVisiblePrimary}
        />
      ) : null}

      <AppearanceZoomSetting forceVisible={forceVisiblePrimary} />

      <SearchableSetting
        title={t('auto.components.settings.AppearancePane.657a7230a2', 'Interface font')}
        description={typographyEntry?.description}
        keywords={typographyEntry?.keywords}
        forceVisible={forceVisiblePrimary}
      >
        <SettingsRow
          label={t('auto.components.settings.AppearancePane.657a7230a2', 'Interface font')}
          control={
            <AppFontFamilyControl
              value={settings.appFontFamily}
              suggestions={fontSuggestions}
              updateSettings={updateSettings}
              onRequestSuggestions={onRequestFontSuggestions}
            />
          }
        />
      </SearchableSetting>

      <AppearanceInterfaceAdvancedSettings
        settings={settings}
        updateSettings={updateSettings}
        isDesktopMac={isDesktopMac}
        supportsSystemTray={supportsSystemTray}
      />
    </>
  )
}
