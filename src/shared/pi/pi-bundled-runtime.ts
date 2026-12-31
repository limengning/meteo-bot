// Pi releases bundled into Orca and staged for packaging; installations read the local archive.

export type PiBundledRuntimeFormat = 'tar.gz' | 'zip'
export type PiBundledRuntimeTarget =
  | 'darwin-arm64'
  | 'darwin-x64'
  | 'linux-arm64'
  | 'linux-x64'
  | 'win32-arm64'
  | 'win32-x64'

export type PiBundledRuntimeAsset = {
  version: string
  target: PiBundledRuntimeTarget
  format: PiBundledRuntimeFormat
  asset: string
  url: string
  sha256: string
  bytes: number
}

export const PI_BUNDLED_RUNTIME_VERSION = '1.12.0'
export const PI_BUNDLED_RUNTIME_DIR = 'pi'

const PI_RELEASE_BASE_URL = `https://github.com/earendil-works/pi/releases/download/v${PI_BUNDLED_RUNTIME_VERSION}`

const PI_BUNDLED_RUNTIME_ASSETS: Record<
  PiBundledRuntimeTarget,
  { format: PiBundledRuntimeFormat; asset: string; sha256: string; bytes: number }
> = {
  'darwin-arm64': {
    format: 'tar.gz',
    asset: 'pi-darwin-arm64.tar.gz',
    sha256: 'fbf4a8baf545d3f020c75f69bc4a4222ccad5c30a526c17d54716d7c7069f208',
    bytes: 48242670
  },
  'darwin-x64': {
    format: 'tar.gz',
    asset: 'pi-darwin-x64.tar.gz',
    sha256: '9f80ba641a765dbc97279397f41b635e0a2888094fca70031c132852756e6bcb',
    bytes: 50749610
  },
  'linux-arm64': {
    format: 'tar.gz',
    asset: 'pi-linux-arm64.tar.gz',
    sha256: '5c3c02ebf6df79153b7dba9642b57f42868e00bc6439f43c258b80bb6ac270b7',
    bytes: 58951627
  },
  'linux-x64': {
    format: 'tar.gz',
    asset: 'pi-linux-x64.tar.gz',
    sha256: '993e539ef8b49a0b90e6ea2bf343521af1f340917e4bbeef66c30b71711a0966',
    bytes: 59087655
  },
  'win32-arm64': {
    format: 'zip',
    asset: 'pi-windows-arm64.zip',
    sha256: 'db7358c9f332f7e722cc9fc5a28c399e9943cecac97562cb0a96e956890a29c1',
    bytes: 56780852
  },
  'win32-x64': {
    format: 'zip',
    asset: 'pi-windows-x64.zip',
    sha256: 'e5a6085dabaeb534bf3893efab2976c56513dc14b61434e8e70c62af624950ee',
    bytes: 62104500
  }
}

function isPiBundledRuntimeTarget(value: string): value is PiBundledRuntimeTarget {
  return Object.hasOwn(PI_BUNDLED_RUNTIME_ASSETS, value)
}

export function piBundledRuntimeAsset(
  platform: string,
  arch: string
): PiBundledRuntimeAsset | null {
  const target = `${platform}-${arch}`
  if (!isPiBundledRuntimeTarget(target)) {
    return null
  }
  const entry = PI_BUNDLED_RUNTIME_ASSETS[target]
  return {
    version: PI_BUNDLED_RUNTIME_VERSION,
    target,
    format: entry.format,
    asset: entry.asset,
    url: `${PI_RELEASE_BASE_URL}/${entry.asset}`,
    sha256: entry.sha256,
    bytes: entry.bytes
  }
}

export function piBundledServerArchive(target: string): string | null {
  const [platform, arch, libc] = target.split('-')
  const asset = platform && arch && libc !== 'musl' ? piBundledRuntimeAsset(platform, arch) : null
  return asset ? `${PI_BUNDLED_RUNTIME_DIR}/${asset.asset}` : null
}
