// Orca's own Pi installs from the archive bundled into this build; it never downloads from GitHub.

import { existsSync } from 'node:fs'
import { isAbsolute, join, resolve } from 'node:path'
import { parseCliVersion } from '../../shared/app-lifecycle/identity/app-version'
import { getAppEnvironment, hasAppEnvironment } from '../../shared/app-lifecycle/app-environment'
import {
  PI_BUNDLED_RUNTIME_DIR,
  piBundledRuntimeAsset,
  type PiBundledRuntimeAsset
} from '../../shared/pi/pi-bundled-runtime'
import { ORCA_APP_RESOURCES_PATH_ENV } from '../../shared/runtime/desktop-bun-aot-runtime'
import { isMuslHost } from '../node-runtime/linux-libc-probe'
import type { ManagedAgentCli, ManagedRuntimePin } from '../node-runtime/managed-runtime-release'
import { requireRuntimeAnswersVersion } from '../node-runtime/managed-runtime-version-check'
import {
  currentWorkerEntryLayout,
  resolveDevCheckoutRoot
} from '../worker-threads/worker-thread-entry-path'

const LABEL = 'Pi'

/** Pi ships no musl build, so Linux musl hosts have no bundled archive to install. */
function supportedBundledAsset(
  platform: NodeJS.Platform = process.platform,
  arch: string = process.arch
): PiBundledRuntimeAsset | null {
  return platform === 'linux' && isMuslHost() ? null : piBundledRuntimeAsset(platform, arch)
}

function piCommand(platform: NodeJS.Platform = process.platform): string {
  return platform === 'win32' ? 'pi.exe' : 'pi/pi'
}

function isPackagedApp(): boolean {
  return hasAppEnvironment() && getAppEnvironment().isPackaged()
}

function candidateArchivePaths(asset: PiBundledRuntimeAsset): string[] {
  const paths: string[] = []
  const addFlat = (base: string): void => {
    paths.push(join(base, PI_BUNDLED_RUNTIME_DIR, asset.asset))
  }
  const addStaged = (base: string): void => {
    paths.push(join(base, 'resources', PI_BUNDLED_RUNTIME_DIR, asset.target, asset.asset))
  }
  if (process.resourcesPath) {
    addFlat(process.resourcesPath)
  }
  const envResources = process.env[ORCA_APP_RESOURCES_PATH_ENV]?.trim()
  if (envResources && isAbsolute(envResources)) {
    addFlat(envResources)
    addStaged(envResources)
  }
  if (isPackagedApp()) {
    const appPath = getAppEnvironment().getAppPath()
    if (appPath && isAbsolute(appPath)) {
      addFlat(appPath)
      addStaged(appPath)
    }
    return paths
  }
  const roots = [
    hasAppEnvironment() ? getAppEnvironment().getAppPath() : null,
    resolveDevCheckoutRoot(currentWorkerEntryLayout(__dirname)),
    /[\\/]src[\\/]main[\\/]pi$/.test(__dirname) ? resolve(__dirname, '../../..') : null
  ]
  for (const root of roots) {
    if (root) {
      addStaged(root)
    }
  }
  return paths
}

let resolvedPin: { value: ManagedRuntimePin | null } | null = null

function bundledPin(): ManagedRuntimePin | null {
  if (resolvedPin) {
    return resolvedPin.value
  }
  const asset = supportedBundledAsset()
  const localArchive = asset && candidateArchivePaths(asset).find((path) => existsSync(path))
  const value: ManagedRuntimePin | null =
    asset && localArchive
      ? {
          version: asset.version,
          url: asset.url,
          archiveSha256: asset.sha256,
          archiveBytes: asset.bytes,
          format: asset.format,
          executables: [piCommand()],
          localArchive
        }
      : null
  resolvedPin = { value }
  return value
}

const executable = (folder: string): string => join(folder, ...piCommand().split('/'))

export const PI_MANAGED_CLI: ManagedAgentCli = {
  runtime: {
    label: LABEL,
    root: (dataDirectory) => join(dataDirectory, 'agent-runtimes', 'pi'),
    pin: bundledPin,
    updatesToPin: true,
    installsByDefault: true,
    validate: (folder, pin, signal) =>
      requireRuntimeAnswersVersion(
        executable(folder),
        LABEL,
        pin.version,
        (answered) => parseCliVersion(answered) === pin.version,
        signal,
        { PI_SKIP_VERSION_CHECK: '1' }
      )
  },
  available: () => bundledPin() !== null,
  executable
}
