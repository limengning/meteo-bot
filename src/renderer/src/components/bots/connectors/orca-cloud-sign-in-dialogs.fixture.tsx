// Each setup dialog a bot asks for Orca sign-in in, signed out and once Sign in carried it on.
import { defineFixture } from '../../../component-fixtures/component-fixture'
import { BotShareFlow } from '../sharing/BotShareFlow'
import { click, cos, settle, signedOutStore, stubCloud } from './orca-cloud-sign-in-host-fixture'

const shareDialog = (): React.JSX.Element => <BotShareFlow bot={cos} onClose={() => {}} />

/** Share bot…, signed out: review the parts before signing in. */
export const shareSignedOut = defineFixture({
  width: 1000,
  store: signedOutStore(),
  setup: () => stubCloud(),
  render: shareDialog
})
export const shareResumed = defineFixture({
  width: 1000,
  store: signedOutStore(),
  setup: () => stubCloud(),
  render: shareDialog,
  interact: () => click('Sign in to publish').then(() => settle(1500))
})
