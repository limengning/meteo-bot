// Packaged private deployment: merge resources/packaged-env.json into the environment before
// any ORCA_* consumer reads it. Dev builds never have the file beside the Electron binary.
import { readFileSync } from 'node:fs'
import { join } from 'node:path'

export function applyPackagedEnv(): void {
  const resourcesDir = process.resourcesPath
  if (!resourcesDir) {
    return
  }
  try {
    const envFile = join(resourcesDir, 'packaged-env.json')
    const packaged = JSON.parse(readFileSync(envFile, 'utf8')) as Record<string, unknown>
    for (const [key, value] of Object.entries(packaged)) {
      if (typeof value === 'string' && value && !process.env[key]) {
        process.env[key] = value
      }
    }
  } catch {
    // Missing, malformed or unreadable packaged env: keep stock defaults.
  }
}
