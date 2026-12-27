// A connector host call's answer as the renderer sees it: the cloud's error code, or one of the desktop's.
export type ConnectorCallResult<T> =
  | { ok: true; value: T }
  | { ok: false; error: string; detail?: string }

export const CONNECTOR_DESKTOP_ERRORS = {
  signedOut: 'signed_out',
  unreachable: 'cloud_unreachable',
  failed: 'cloud_error'
} as const
