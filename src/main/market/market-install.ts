import { mkdir, rm, stat, writeFile } from 'node:fs/promises'
import { randomUUID } from 'node:crypto'
import { join } from 'node:path'
import { app } from 'electron'
import { unzipSync } from 'fflate'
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
 * Market skills install by converting the market's raw skill zip into Orca's
 * own package format with the app's packager, then staging through the
 * trusted upload channel (the market origin lives only in the main process;
 * the renderer passes just the skill name; the archive sha256 is verified by
 * the install pipeline against the packager output).
 */
export async function installMarketSkill(
  runtime: OrcaRuntimeService,
  input: MarketInstallInput,
  signal?: AbortSignal
) {
  const detail = await fetchMarketSkill(input.skillName)
  const download = await downloadMarketSkillZip(input.skillName)
  const version = (detail.latestVersion ?? download.version ?? 'latest').replace(
    /[^A-Za-z0-9_-]/g,
    '-'
  )

  const workDir = join(app.getPath('userData'), 'market-downloads', randomUUID())
  const sourceDir = join(workDir, 'skill')
  const archivePath = join(workDir, 'package.tar.gz')
  await mkdir(sourceDir, { recursive: true, mode: 0o700 })

  try {
    // Nacos zips usually nest entries under one top folder; strip it so SKILL.md sits at the root.
    const entries = unzipSync(download.bytes)
    const paths = Object.keys(entries).filter((key) => !key.endsWith('/'))
    const prefix = paths.length
      ? paths.reduce(
          (acc, p) => {
            while (acc && !p.startsWith(`${acc}/`)) {
              acc = acc.slice(0, acc.lastIndexOf('/'))
            }
            return acc
          },
          paths[0].split('/')[0] ?? ''
        )
      : ''
    for (const [entryPath, bytes] of Object.entries(entries)) {
      if (entryPath.endsWith('/')) {
        continue
      }
      const relative =
        prefix && entryPath.startsWith(`${prefix}/`)
          ? entryPath.slice(prefix.length + 1)
          : entryPath
      if (!relative || relative.includes('..')) {
        continue
      }
      const target = join(sourceDir, relative)
      await mkdir(join(target, '..'), { recursive: true, mode: 0o700 })
      await writeFile(target, bytes)
    }

    // 动态导入：打包器静态触达 plugins 分块，会触发主进程分块隔离守卫
    const { createSkillPackageArchive } =
      await import('../skills/package-archive/skill-package-creation')
    const created = await createSkillPackageArchive({
      sourceDirectory: sourceDir,
      archivePath,
      packageId: packageId(input.skillName),
      versionId: version
    })
    const archiveBytes = await stat(archivePath)
    if (archiveBytes.size > 40 * 1024 * 1024) {
      throw new Error('market-package-too-large')
    }

    const packageIdentity = {
      packageId: packageId(input.skillName),
      versionId: version,
      packageDigest: created.manifest.packageDigest,
      archiveSha256: created.archiveSha256,
      compressedBytes: created.compressedBytes
    }
    const begin = await runtime.beginSkillUpload({ package: packageIdentity })
    const chunkBytes = begin.chunkBytes > 0 ? begin.chunkBytes : 256 * 1024
    const archiveData = await import('node:fs/promises').then((m) => m.readFile(archivePath))
    try {
      let offset = 0
      while (offset < archiveData.length) {
        const chunk = archiveData.subarray(offset, offset + chunkBytes)
        await runtime.appendSkillUploadChunk({
          uploadId: begin.uploadId,
          offset,
          bytesBase64: Buffer.from(chunk).toString('base64')
        })
        offset += chunk.length
        if (signal?.aborted) {
          throw new Error('skill-install-cancelled')
        }
      }
      await runtime.commitSkillUpload(begin.uploadId)
    } catch (error) {
      await runtime.cancelSkillUpload(begin.uploadId).catch(() => {})
      throw error
    }

    const request: SkillInstallRequest = {
      operationId: input.operationId,
      package: packageIdentity,
      ingress: { kind: 'staged-upload', uploadId: begin.uploadId },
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
    await rm(workDir, { recursive: true, force: true }).catch(() => {})
  }
}

function packageId(name: string): string {
  // manifest 的 ID_PATTERN 不允许点号
  return `market_${name}`.slice(0, 128)
}
