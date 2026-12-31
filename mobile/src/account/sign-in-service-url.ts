import { cleanCloudServiceOrigin } from '../../../src/shared/network/cloud-service-url'
import { IMETEO_WEBSITE_ORIGIN } from '../../../src/shared/network/imeteo-service-origins'

const developing = typeof __DEV__ !== 'undefined' && __DEV__

export const signInServiceUrl =
  (developing && cleanCloudServiceOrigin(process.env.EXPO_PUBLIC_ORCA_ACCOUNT_SERVICE, true)) ||
  IMETEO_WEBSITE_ORIGIN

export const computersServiceUrl = signInServiceUrl
