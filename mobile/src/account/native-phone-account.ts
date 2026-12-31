import AsyncStorage from '@react-native-async-storage/async-storage'
import { AppState } from 'react-native'
import { resolveMobileDeviceLabel } from '../host-credentials/mobile-device-label'
import {
  deletePairingKeychainItem,
  readPairingKeychainItem,
  writePairingKeychainItem
} from '../host-credentials/pairing-keychain'
import { createServicePhoneAccount } from './service-phone-account'

const KEYCHAIN_KEY = 'orca.phone-account'
const IN_USE_KEY = 'orca:phone-account-in-use'

export function createNativePhoneAccount(serviceUrl: string) {
  return createServicePhoneAccount(serviceUrl, {
    storage: {
      async read() {
        return (await AsyncStorage.getItem(IN_USE_KEY)) === null
          ? null
          : ((await readPairingKeychainItem(KEYCHAIN_KEY)) ?? undefined)
      },
      async write(raw) {
        if (raw !== null) {
          await writePairingKeychainItem(KEYCHAIN_KEY, raw)
          await AsyncStorage.setItem(IN_USE_KEY, '1')
        } else {
          await deletePairingKeychainItem(KEYCHAIN_KEY)
          await AsyncStorage.removeItem(IN_USE_KEY)
        }
      }
    },
    deviceName: resolveMobileDeviceLabel,
    openSignIn: async (pageUrl, returnUrl) => {
      const { openAuthSessionAsync } = await import('./sign-in-sheet')
      return openAuthSessionAsync(pageUrl, returnUrl)
    },
    onForeground: (wake) => {
      const listener = AppState.addEventListener('change', (state) => {
        if (state === 'active') {
          wake()
        }
      })
      return () => listener.remove()
    }
  })
}
