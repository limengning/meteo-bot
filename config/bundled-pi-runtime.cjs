const { createHash } = require('node:crypto')
const {
  copyFileSync,
  createReadStream,
  mkdirSync,
  renameSync,
  rmSync,
  statSync
} = require('node:fs')
const { stat } = require('node:fs/promises')
const { join, resolve } = require('node:path')
const {
  PI_BUNDLED_RUNTIME_DIR,
  piBundledRuntimeAsset,
  piBundledServerArchive
} = require('../src/shared/pi/pi-bundled-runtime.ts')

const ROOT = join(__dirname, '..')

function bundledPiRuntimeExtraResources(platform) {
  return [
    {
      from: `resources/${PI_BUNDLED_RUNTIME_DIR}/${platform}-\${arch}`,
      to: PI_BUNDLED_RUNTIME_DIR
    }
  ]
}

function bundledPiCacheDir(env = process.env, root = ROOT) {
  const configured = env.ORCA_PI_RUNTIME_CACHE_DIR?.trim()
  return configured ? resolve(configured) : join(root, 'out', 'pi-runtime-cache')
}

async function sha256File(path) {
  const hash = createHash('sha256')
  await new Promise((resolvePromise, reject) => {
    const stream = createReadStream(path)
    stream.on('data', (chunk) => hash.update(chunk))
    stream.on('error', reject)
    stream.on('end', resolvePromise)
  })
  return hash.digest('hex')
}

async function fileMatches(path, asset) {
  try {
    const metadata = await stat(path)
    if (!metadata.isFile() || metadata.size !== asset.bytes) {
      return false
    }
    return (await sha256File(path)) === asset.sha256
  } catch {
    return false
  }
}

function requirePiRuntimeAsset(platform, arch) {
  const asset = piBundledRuntimeAsset(platform, arch)
  if (!asset) {
    throw new Error(`Pi has no bundled runtime for ${platform}-${arch}.`)
  }
  return asset
}

async function ensureCachedPiArchive(asset, cacheDir, log) {
  const cached = join(cacheDir, asset.asset)
  if (await fileMatches(cached, asset)) {
    return cached
  }
  const partial = `${cached}.partial-${process.pid}`
  rmSync(partial, { force: true })
  mkdirSync(cacheDir, { recursive: true })
  try {
    log(`[pi-runtime] downloading Pi ${asset.version} ${asset.target} for packaging`)
    const { download } =
      await import('./scripts/node-runtime/archive-identity/update-node-runtime-pin.mjs')
    await download(asset.url, partial)
    if (!(await fileMatches(partial, asset))) {
      const metadata = statSync(partial)
      throw new Error(
        `archive did not match the Pi pin (expected ${asset.sha256}, ${asset.bytes} bytes; got ${metadata.size} bytes)`
      )
    }
    rmSync(cached, { force: true })
    renameSync(partial, cached)
    return cached
  } catch (error) {
    const detail = error instanceof Error ? error.message : String(error)
    throw new Error(
      `Couldn't prepare bundled Pi ${asset.version} for ${asset.target}: ${detail}. ` +
        `Place the verified archive (sha256 ${asset.sha256}, ${asset.bytes} bytes) at ${cached} to build offline.`,
      { cause: error }
    )
  } finally {
    rmSync(partial, { force: true })
  }
}

async function ensureBundledPiRuntime({
  platform = process.platform,
  arch = process.arch,
  root = ROOT,
  env = process.env,
  log = console.log
} = {}) {
  const asset = requirePiRuntimeAsset(platform, arch)
  const destinationDir = join(root, 'resources', PI_BUNDLED_RUNTIME_DIR, asset.target)
  const destination = join(destinationDir, asset.asset)
  if (await fileMatches(destination, asset)) {
    return destination
  }
  const cached = await ensureCachedPiArchive(asset, bundledPiCacheDir(env, root), log)
  const partial = `${destination}.partial-${process.pid}`
  rmSync(partial, { force: true })
  mkdirSync(destinationDir, { recursive: true })
  try {
    copyFileSync(cached, partial)
    if (!(await fileMatches(partial, asset))) {
      throw new Error(`Copied Pi archive changed while staging ${destination}.`)
    }
    rmSync(destination, { force: true })
    renameSync(partial, destination)
    return destination
  } finally {
    rmSync(partial, { force: true })
  }
}

async function verifyPackagedPiRuntime(resourcesDir, platform, arch) {
  const asset = requirePiRuntimeAsset(platform, arch)
  const archive = join(resourcesDir, PI_BUNDLED_RUNTIME_DIR, asset.asset)
  if (!(await fileMatches(archive, asset))) {
    throw new Error(
      `[verify-packaged-pi-runtime] packaged app is missing a valid bundled Pi archive: ${archive}`
    )
  }
  console.log(`[verify-packaged-pi-runtime] OK — verified Pi ${asset.version} ${asset.target}`)
  return archive
}

async function stageBundledPiForServer(outDir, target) {
  const relativeArchive = piBundledServerArchive(target)
  if (!relativeArchive) {
    return
  }
  const [platform, arch] = target.split('-')
  const archive = await ensureBundledPiRuntime({ platform, arch })
  mkdirSync(join(outDir, PI_BUNDLED_RUNTIME_DIR), { recursive: true })
  copyFileSync(archive, join(outDir, relativeArchive))
}

function argument(name) {
  const index = process.argv.indexOf(name)
  return index === -1 ? null : process.argv[index + 1]
}

if (require.main === module) {
  const platform = argument('--platform') ?? process.platform
  const arch = argument('--arch') ?? process.arch
  ensureBundledPiRuntime({ platform, arch }).then(
    (path) => console.log(path),
    (error) => {
      console.error(error instanceof Error ? error.message : error)
      process.exitCode = 1
    }
  )
}

module.exports = {
  bundledPiCacheDir,
  bundledPiRuntimeExtraResources,
  ensureBundledPiRuntime,
  stageBundledPiForServer,
  verifyPackagedPiRuntime
}
