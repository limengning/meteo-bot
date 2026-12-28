import { createHash } from 'node:crypto'
import { readFile, stat } from 'node:fs/promises'
import { join, normalize } from 'node:path'
import { findEnclosingGitDir } from '../../git/source-control/resolve-git-dir'
import { DIFF_STAMP_RACY_WRITE_MARGIN_MS } from '../../git/source-control/input-stamps/worktree-diff-stamp'
import { isDefinitiveAbsence } from '../../../shared/errors/definitive-filesystem-absence'

const MAX_RACY_CONFIG_HASH_BYTES = 64 * 1024

export type ConfigFileStats = {
  mtimeMs: number
  ctimeMs: number
  size: number
  ino: string
  contentHash?: string
}

export function normalizeConfigPathKey(configPath: string): string {
  // Preserve case so Windows per-directory case-sensitive files (remote.conf vs REMOTE.conf) never collide.
  return process.platform === 'win32' ? normalize(configPath) : configPath
}

/** Resolve repo-local config roots only (`commonDir/config` and `gitDir/config.worktree`). */
export async function resolveRepoLocalGitConfigRoots(
  repoPath: string
): Promise<{ headPath: string; configPaths: readonly string[] } | null> {
  const located = await findEnclosingGitDir(repoPath, {})
  if (!located) {
    return null
  }
  return {
    headPath: join(located.gitDir, 'HEAD'),
    configPaths: [join(located.commonDir, 'config'), join(located.gitDir, 'config.worktree')]
  }
}

/** Stat a config file with racy-write protection: recent writes hash small files and return the exact bytes read. */
export async function readConfigFileSignatureEntry(configPath: string): Promise<{
  signature: string
  stats: ConfigFileStats | null
  contentText?: string
}> {
  const pathKey = normalizeConfigPathKey(configPath)
  let fileStat
  try {
    fileStat = await stat(configPath)
  } catch (error) {
    if (isDefinitiveAbsence(error)) {
      return { signature: `${pathKey}\0missing`, stats: null }
    }
    throw error
  }
  const ino =
    typeof fileStat.ino === 'number' && Number.isFinite(fileStat.ino) && fileStat.ino !== 0
      ? String(fileStat.ino)
      : '-'
  const nowMs = Date.now()
  const newestMs = Math.max(fileStat.mtimeMs, fileStat.ctimeMs)
  let contentHash: string | undefined
  let contentText: string | undefined
  if (nowMs - newestMs < DIFF_STAMP_RACY_WRITE_MARGIN_MS) {
    if (fileStat.size > MAX_RACY_CONFIG_HASH_BYTES) {
      throw new Error('Recent large config file cannot be proven unchanged')
    }
    try {
      const raw = await readFile(configPath)
      contentHash = createHash('sha256').update(raw).digest('hex')
      contentText = raw.toString('utf8')
    } catch (error) {
      if (isDefinitiveAbsence(error)) {
        return { signature: `${pathKey}\0missing`, stats: null }
      }
      throw error
    }
  }
  const stats: ConfigFileStats = {
    mtimeMs: fileStat.mtimeMs,
    ctimeMs: fileStat.ctimeMs,
    size: fileStat.size,
    ino,
    ...(contentHash ? { contentHash } : {})
  }
  const signature = contentHash
    ? `${pathKey}\0${stats.mtimeMs}\0${stats.ctimeMs}\0${stats.size}\0${stats.ino}\0${contentHash}`
    : `${pathKey}\0${stats.mtimeMs}\0${stats.ctimeMs}\0${stats.size}\0${stats.ino}`
  return { signature, stats, ...(contentText !== undefined ? { contentText } : {}) }
}
