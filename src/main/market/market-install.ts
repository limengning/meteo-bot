import { createReadStream } from 'node:fs'
import { mkdir, mkdtemp, rm, writeFile } from 'node:fs/promises'
import { tmpdir } from 'node:os'
import { dirname, join } from 'node:path'
import { unzipSync } from 'fflate'
import type { MarketSkillInstall } from '#shared/rpc-contract/market/market-params'
import { summarizeSkillMarkdown } from '#shared/skills/discovery/skill-metadata'
import type { SkillInstallResult } from '#shared/skills/installation/skill-install-contract'
import {
  rejectSkillPackagePathCollisions,
  validateSkillPackageName,
  validateSkillPackagePath
} from '#shared/skills/packages/skill-package-manifest'
import type { RuntimeSkillCommandSurface } from '../runtime/integrations/skill/runtime-skill-command-contract'
import { SKILL_PACKAGE_OBSERVATION_LIMITS } from '../skills/package-archive/skill-package-identity'
import { downloadMarketSkillZip } from './market-client'

async function extractMarketSkill(zip: Uint8Array, directory: string, name: string) {
  const limits = SKILL_PACKAGE_OBSERVATION_LIMITS
  const seen = new Set<string>()
  let expectedBytes = 0
  let fileCount = 0
  const unpacked = unzipSync(zip, {
    filter: (entry) => {
      const isDirectory = entry.name.endsWith('/')
      validateSkillPackagePath(isDirectory ? entry.name.slice(0, -1) : entry.name)
      if (seen.has(entry.name)) {
        throw new Error('market-package-path-collision')
      }
      seen.add(entry.name)
      const size = entry.compression === 0 ? entry.size : entry.originalSize
      expectedBytes += size
      fileCount += Number(!isDirectory)
      if (
        seen.size > limits.maximumEntries ||
        fileCount > limits.maximumFiles ||
        expectedBytes > limits.maximumTotalBytes ||
        size > limits.maximumSingleFileBytes
      ) {
        throw new Error('market-package-too-large')
      }
      if (((entry.attrs >>> 16) & 0o170000) === 0o120000) {
        throw new Error('market-package-symlink')
      }
      return !isDirectory
    }
  })
  const entries = Object.entries(unpacked)
  const manifests = entries.filter(([path]) => path.split('/').at(-1) === 'SKILL.md')
  const manifest = manifests[0]
  if (manifests.length !== 1 || !manifest) {
    throw new Error('skill-package-skill-markdown-required')
  }
  if (summarizeSkillMarkdown(Buffer.from(manifest[1]).toString('utf8')).name !== name) {
    throw new Error('market-package-name-mismatch')
  }
  const prefix = manifest[0].slice(0, -'SKILL.md'.length)
  if (entries.some(([path]) => !path.startsWith(prefix))) {
    throw new Error('market-package-mixed-directories')
  }
  rejectSkillPackagePathCollisions(
    entries.map(([path]) => path.slice(prefix.length)),
    'skill-package'
  )
  for (const [path, bytes] of entries) {
    const destination = join(directory, ...path.slice(prefix.length).split('/'))
    await mkdir(dirname(destination), { recursive: true, mode: 0o700 })
    await writeFile(destination, bytes, { flag: 'wx', mode: 0o600 })
  }
}

export async function installMarketSkill(
  runtime: Pick<
    RuntimeSkillCommandSurface,
    | 'beginSkillUpload'
    | 'appendSkillUploadChunk'
    | 'commitSkillUpload'
    | 'cancelSkillUpload'
    | 'installSharedSkillRequest'
  >,
  input: MarketSkillInstall,
  signal?: AbortSignal
): Promise<SkillInstallResult> {
  validateSkillPackageName(input.name)
  const download = await downloadMarketSkillZip(input.name, input.version, signal)
  const workDir = await mkdtemp(join(tmpdir(), 'imeteo-market-skill-'))
  const sourceDirectory = join(workDir, 'skill')
  const archivePath = join(workDir, 'package.tar.gz')
  try {
    await extractMarketSkill(download, sourceDirectory, input.name)
    signal?.throwIfAborted()
    const { createSkillPackageArchive } =
      await import('../skills/package-archive/skill-package-creation')
    const created = await createSkillPackageArchive({
      sourceDirectory,
      archivePath,
      packageId: `market_${input.name}`,
      versionId: input.version.replaceAll('_', '__').replaceAll('.', '_d').replaceAll('+', '_p')
    })
    const identity = {
      packageId: created.manifest.packageId,
      versionId: created.manifest.versionId,
      packageDigest: created.manifest.packageDigest,
      archiveSha256: created.archiveSha256,
      compressedBytes: created.compressedBytes
    }
    signal?.throwIfAborted()
    const upload = await runtime.beginSkillUpload({ package: identity })
    try {
      const stream = createReadStream(archivePath, { highWaterMark: upload.chunkBytes, signal })
      let offset = 0
      for await (const chunk of stream) {
        const bytes = Buffer.from(chunk)
        await runtime.appendSkillUploadChunk({
          uploadId: upload.uploadId,
          offset,
          bytesBase64: bytes.toString('base64')
        })
        offset += bytes.length
      }
      await runtime.commitSkillUpload(upload.uploadId)
      return await runtime.installSharedSkillRequest(
        {
          operationId: input.operationId,
          package: identity,
          ingress: { kind: 'staged-upload', uploadId: upload.uploadId },
          destination: { scope: 'global' },
          conflictResolution: 'replace-unmodified'
        },
        signal
      )
    } finally {
      await runtime.cancelSkillUpload(upload.uploadId).catch(() => undefined)
    }
  } finally {
    await rm(workDir, { recursive: true, force: true }).catch(() => undefined)
  }
}
