import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { resourceManager } from '@kit.LocalizationKit';
import { setEntryDarkMode } from './EntrySignals';
import {
  APPEARANCE_DARK,
  APPEARANCE_LIGHT,
  appearancePreference,
  saveAppearancePreference
} from '../storage/AppPreferences';

function systemDark(context: common.Context): boolean {
  try {
    return context.resourceManager.getConfigurationSync().colorMode === resourceManager.ColorMode.DARK;
  } catch (e) {
    return false;
  }
}

function colorModeFor(value: string): ConfigurationConstant.ColorMode {
  if (value === APPEARANCE_DARK) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }
  if (value === APPEARANCE_LIGHT) {
    return ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT;
  }
  return ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET;
}

function applyColorMode(context: common.Context): void {
  try {
    context.getApplicationContext().setColorMode(colorModeFor(appearancePreference()));
  } catch (e) {
    // Keep the system color mode when the override cannot be applied.
  }
}

export function resolveEntryDark(context: common.Context,
  configColorMode?: ConfigurationConstant.ColorMode): boolean {
  const preference = appearancePreference();
  if (preference === APPEARANCE_DARK) {
    return true;
  }
  if (preference === APPEARANCE_LIGHT) {
    return false;
  }
  if (configColorMode !== undefined) {
    return configColorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  }
  return systemDark(context);
}

export function loadEntryAppearance(context: common.UIAbilityContext): void {
  applyColorMode(context);
  setEntryDarkMode(resolveEntryDark(context));
}

export function setEntryAppearance(context: common.UIAbilityContext, value: string): void {
  saveAppearancePreference(value);
  applyColorMode(context);
  setEntryDarkMode(resolveEntryDark(context));
}
