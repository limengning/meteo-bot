import { mkdir, rm, writeFile } from 'node:fs/promises'
import { randomUUID } from 'node:crypto'
import { join } from 'node:path'
import { app } from 'electron'
import {
  SKILL_INSTALL_CAPABILITY,
  SKILL_INSTALL_UPDATE_REQUIRED_MESSAGE
} from '../../shared/skills/capabilities/skill-install-capability'
import type { SkillInstallRequest } from '../../shared/skills/installation/skill-install-contract'
import { getRuntimeEnvironmentStatus } from '../runtime/environments/status/runtime-environment-status-probe'
import type { OrcaRuntimeService } from '../runtime/orca-runtime'
import { installSkillOnRemoteRuntime } from '../skills/runtime-transfer/skill-remote-installation'
import { downloadMarketSkillZip, fetchMarketSkill } from './market-client'

export type MarketInstallInput = {
  skillName: string
  operationId: string
  destination: SkillInstallRequest['destination']
  providers?: string[]
  environmentId?: string
  conflictResolution?: 'replace-unmodified' | 'replace-and-discard-local' | 'cancel'
}

/**
 * Market skills install through a `local-file` ingress: the URL lives only in
 * the main process (self-hosted market origin), the renderer passes just the
 * skill name, and the archive is integrity-checked against the sha256 the
 * market service computes server-side.
 */
export async function installMarketSkill(
  runtime: OrcaRuntimeService,
  input: MarketInstallInput,
  signal?: AbortSignal
) {
  const detail = await fetchMarketSkill(input.skillName)
  const version = detail.latestVersion ?? 'latest'
  const staged = await stageDownload(input.skillName)
  try {
    const request: SkillInstallRequest = {
      operationId: input.operationId,
      package: {
        packageId: `market.${input.skillName}`.slice(0, 128),
        versionId: version,
        packageDigest: staged.archiveSha256,
        archiveSha256: staged.archiveSha256,
        compressedBytes: staged.compressedBytes
      },
      ingress: { kind: 'local-file', path: staged.path },
      destination: input.destination,
      ...(input.providers ? { providers: input.providers } : {}),
      conflictResolution: input.conflictResolution
    }
    if (!input.environmentId) {
      return { status: 'ok' as const, value: await runtime.installSharedSkillRequest(request) }
    }
    const userDataPath = app.getPath('userData')
    const status = await getRuntimeEnvironmentStatus(userDataPath, input.environmentId, 15_000)
    if (
      status.ok !== true ||
      status.result.capabilities?.includes(SKILL_INSTALL_CAPABILITY) !== true
    ) {
      return { status: 'unsupported' as const, message: SKILL_INSTALL_UPDATE_REQUIRED_MESSAGE }
    }
    return {
      status: 'ok' as const,
      value: await installSkillOnRemoteRuntime({
        userDataPath,
        environmentId: input.environmentId,
        request,
        capabilities: status.result.capabilities ?? [],
        requireHttps: app.isPackaged,
        signal
      })
    }
  } finally {
    await rm(staged.path, { force: true }).catch(() => {})
  }
}

async function stageDownload(name: string): Promise<{
  path: string
  archiveSha256: string
  compressedBytes: number
}> {
  const download = await downloadMarketSkillZip(name)
  const directory = join(app.getPath('userData'), 'market-downloads')
  await mkdir(directory, { recursive: true })
  const path = join(directory, `${randomUUID()}.zip`)
  await writeFile(path, download.bytes)
  return { path, archiveSha256: download.archiveSha256, compressedBytes: download.compressedBytes }
}
