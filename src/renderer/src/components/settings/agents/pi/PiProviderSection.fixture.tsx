import { defineFixture } from '../../../../component-fixtures/component-fixture'
import { getDefaultSettings } from '../../../../../../shared/orca-profiles/constants'
import { PiProviderSection } from './PiProviderSection'

const settings = getDefaultSettings('D:/work')

/** Local-only provider config, as the Agents settings page shows it on this computer. */
export const local = defineFixture({
  width: 720,
  render: () => <PiProviderSection settings={settings} />
})
export const proPicked = defineFixture({
  width: 720,
  render: () => <PiProviderSection settings={{ ...settings, piDefaultModel: 'deepseek-v4-pro' }} />
})
