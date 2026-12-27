export function isRemoteHeadRef(
  ref: string,
  remotes: readonly string[] | ReadonlySet<string> = []
): boolean {
  if (!ref.endsWith('/HEAD')) {
    return false
  }
  const shortRef = ref.startsWith('refs/remotes/') ? ref.slice('refs/remotes/'.length) : ref
  if (shortRef === 'HEAD') {
    return false
  }
  const remote = shortRef.slice(0, -'/HEAD'.length)
  // An unconfigured remote is unambiguous only when its name is one segment.
  return (
    !remote.includes('/') || ('has' in remotes ? remotes.has(remote) : remotes.includes(remote))
  )
}
