// Keeps the host's MCP server list in step with the servers approved plugins add.
import { stat } from 'node:fs/promises'
import { dirname, isAbsolute, relative, resolve, sep } from 'node:path'
import { botToolsPath } from '../../bots/tools/bot-tools-path'
import { mcpHostListFolder } from '../../mcp-servers/mcp-host-list-folder'
import {
  pluginMcpServerTool,
  type PluginMcpServerContribution
} from '../../../shared/plugins/contributions/plugin-mcp-server-contribution'
import type { BotToolServer } from '../../../shared/bot-tools'
import type { PluginChangeEvent } from '../../../shared/plugins/events/plugin-change-event'
import type { PluginActivationState } from '../../../shared/plugins/approval/plugin-consent-state'
import type { PluginMcpServers } from '../../mcp-servers/mcp-plugin-server-sync'
import {
  isInvalidDiscoveredPlugin,
  type DiscoveredPlugin,
  type ValidDiscoveredPlugin
} from '../discovery/plugin-discovery'
import { onPluginRemoved } from '../installation/plugin-removal-events'

const RETRY_BASE_MS = 30_000
const RETRY_MAX_MS = 15 * 60_000

/** Args starting `./` or `../` are plugin-folder paths; everything else launches as written. */
const RELATIVE_ARG = /^\.\.?(?:[\\/]|$)/

/** Env values starting `${resources}` name paths inside Orca's own resources, resolved at sync. */
const RESOURCES_ENV = /^\$\{resources\}([\\/].*)?$/

/** The server as Orca launches it: relative args become paths inside the plugin's own bytes and
 *  `${resources}` env values become paths inside Orca's install, so a bundled plugin reaches its
 *  own engine without machine-specific manifest data. Null when either would leave those roots,
 *  so a manifest cannot reach content its approval never bound. */
export function launchedPluginMcpServer(
  contribution: PluginMcpServerContribution,
  rootDir: string,
  resourcesRoot?: string | null
): BotToolServer | null {
  const server = pluginMcpServerTool(contribution)
  if ('url' in server) {
    return server
  }
  const args = server.args.map((arg) => (RELATIVE_ARG.test(arg) ? resolve(rootDir, arg) : arg))
  for (const [index, arg] of server.args.entries()) {
    if (!RELATIVE_ARG.test(arg)) {
      continue
    }
    const within = relative(rootDir, args[index])
    if (within !== '' && (within === '..' || within.startsWith(`..${sep}`) || isAbsolute(within))) {
      return null
    }
  }
  let env = server.env
  if (env) {
    for (const [key, value] of Object.entries(env)) {
      const rest = RESOURCES_ENV.exec(value)?.[1]
      if (rest === undefined) {
        continue
      }
      if (!resourcesRoot) {
        console.warn(
          `[mcp-servers] server "${contribution.name}": env ${key} uses \${resources} but the resources root is unknown; server skipped`
        )
        return null
      }
      const resolved = resolve(resourcesRoot, rest.replace(/^[\\/]/, '') || '.')
      const within = relative(resourcesRoot, resolved)
      if (
        within !== '' &&
        (within === '..' || within.startsWith(`..${sep}`) || isAbsolute(within))
      ) {
        console.warn(
          `[mcp-servers] server "${contribution.name}": env ${key} escapes the resources root; server skipped`
        )
        return null
      }
      env = { ...env, [key]: resolved }
    }
  }
  return { ...server, args, ...(env ? { env } : {}) }
}

type PluginSource = {
  whenReady(): Promise<void>
  onChanged(listener: (event: PluginChangeEvent) => void): () => void
  getDiscovered(): readonly DiscoveredPlugin[]
  isApprovedPlugin(plugin: ValidDiscoveredPlugin): boolean
  activationState(plugin: ValidDiscoveredPlugin): PluginActivationState
  options: { getPluginConsents(): Record<string, string>; bundledPluginRoot?: string }
}

/**
 * Every server an enabled, approved plugin adds. A plugin whose recorded approval names an earlier
 * version (an update installs before its approval carries over or is asked for) is held, not
 * dropped; a disabled, blocked, uninstalled, revoked or unverified one adds nothing.
 */
export function pluginMcpServers(service: PluginSource): PluginMcpServers {
  const held = new Set<string>()
  const consents = service.options.getPluginConsents()
  const bundledRoot = service.options.bundledPluginRoot
  const resourcesRoot = bundledRoot ? dirname(dirname(bundledRoot)) : null
  const declared = service.getDiscovered().flatMap((plugin) => {
    if (isInvalidDiscoveredPlugin(plugin)) {
      return []
    }
    if (!service.isApprovedPlugin(plugin)) {
      if (service.activationState(plugin) === 'pending' && plugin.pluginKey in consents) {
        held.add(plugin.pluginKey)
      }
      return []
    }
    return plugin.manifest.contributes.mcpServers.flatMap((contribution) => {
      const server = launchedPluginMcpServer(contribution, plugin.rootDir, resourcesRoot)
      if (server === null) {
        console.warn(
          `[mcp-servers] ${plugin.pluginKey}: server "${contribution.name}" has an argument outside the plugin folder and is skipped`
        )
        return []
      }
      return [{ pluginKey: plugin.pluginKey, pluginName: plugin.manifest.name, server }]
    })
  })
  return { declared, held }
}

async function hostListDirectoryMissing(): Promise<boolean> {
  try {
    // Guarded saves briefly move the file aside, but its directory stays in place.
    await stat(dirname(botToolsPath(mcpHostListFolder())))
    return false
  } catch (error) {
    // Only absence rules out stale entries. Other errors need the sync's retry path.
    return typeof error === 'object' && error !== null && 'code' in error && error.code === 'ENOENT'
  }
}

/**
 * Syncs after each plugin refresh (startup's first one included) and uninstall; `changed` tells
 * clients when a sync wrote. One sync at a time: a request during one cancels its unwritten
 * snapshot, so a plugin disabled meanwhile is never written back, and runs once more after it.
 * The same plugin servers as the last settled sync skip the list, as after an appearance change.
 */
export function installPluginMcpServerSync(
  service: PluginSource,
  changed: () => void,
  log: (message: string) => void = console.warn
): () => void {
  let running: AbortController | null = null
  let again = false
  // Why retry: only plugin changes start a sync, so a failed removal would otherwise stay put.
  let failures = 0
  let retry: ReturnType<typeof setTimeout> | null = null
  let settled: string | null = null
  const sync = async (): Promise<void> => {
    if (retry) {
      clearTimeout(retry)
      retry = null
    }
    if (running) {
      again = true
      running.abort()
      return
    }
    try {
      do {
        again = false
        const run = new AbortController()
        running = run
        // Why after settling: mid-refresh nothing reads as approved, which would drop every server.
        await service.whenReady()
        const plugins = pluginMcpServers(service)
        if (
          plugins.declared.length === 0 &&
          plugins.held.size === 0 &&
          (await hostListDirectoryMissing())
        ) {
          settled = null
          failures = 0
          continue
        }
        try {
          const { pluginMcpServersVersion, syncPluginMcpServers } =
            await import('../../mcp-servers/mcp-plugin-server-sync')
          const version = await pluginMcpServersVersion(plugins)
          if (run.signal.aborted || version === settled) {
            continue
          }
          settled = null
          const result = await syncPluginMcpServers(plugins, { signal: run.signal })
          if (result.wrote) {
            changed()
          }
          if (result.settled) {
            settled = version
            failures = 0
          } else {
            settled = null
            if (!run.signal.aborted) {
              failures += 1
            }
          }
        } catch (error) {
          log(`[mcp-servers] could not sync plugin servers: ${String(error)}`)
          failures += 1
        }
      } while (again)
    } finally {
      running = null
    }
    if (failures > 0) {
      retry = setTimeout(
        () => void sync(),
        Math.min(RETRY_BASE_MS * 2 ** (failures - 1), RETRY_MAX_MS)
      )
      retry.unref?.()
    }
  }
  // Why only content changes: worker starts and stops change nothing a plugin declares.
  const stopChanges = service.onChanged((event) => {
    if (event.contentPacksChanged) {
      void sync()
    }
  })
  const stopRemovals = onPluginRemoved(() => void sync())
  void sync()
  return () => {
    if (retry) {
      clearTimeout(retry)
    }
    stopChanges()
    stopRemovals()
  }
}
