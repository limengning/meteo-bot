import { z } from 'zod'
import { lazyZodSchema } from '../../schema/lazy-zod-schema'
import { OptionalString, requiredString } from '../rpc-param-primitives'

export const SlugRepo = lazyZodSchema(() =>
  z.object({
    owner: requiredString('Missing owner'),
    repo: requiredString('Missing repo'),
    // Preserve Enterprise host through parsing for host-qualified gh requests.
    host: OptionalString
  })
)
