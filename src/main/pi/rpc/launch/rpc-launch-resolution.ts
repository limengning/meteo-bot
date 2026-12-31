import { piConversationFiles, readPiSessionHeader, samePiDirectory } from './pi-session-header'
export { readPiSessionHeader, samePiDirectory } from './pi-session-header'
import { isAbsolute } from 'node:path'
import { readSavedDeepSeekApiKey } from '../../../deepseek/deepseek-api-key-store'
import {
  PI_DEFAULT_DEEPSEEK_MODEL,
  piDeepseekModelArg,
  type PiDeepseekModel
} from '../../../../shared/pi/pi-provider-config'
import { agentSessionRefusalError } from '../../../../shared/agent-session/failures/agent-session-wire-refusals'
import {
  agentSessionProviderHandleChainHead,
  type AgentSessionProviderHandleLink
} from '../../../../shared/agent-session/lifecycle/provider-handles/agent-session-provider-handle'
import { agentSessionProviderHandleKey } from '../../../../shared/agent-session/lifecycle/provider-handles/agent-session-provider-handle-encoding'
import { requireLegacyAgentSessionAccountHome } from '../../../../shared/agent-session/lifecycle/accounts/agent-session-account-home'
import type { resolveCliCommand } from '../../../../shared/shell/command-resolution/node-cli-command-resolution'
import { hasReachedAppVersion } from '../../../../shared/app-lifecycle/identity/app-version'
import {
  checkAgentCliVersion,
  type AgentCliVersionCheck,
  type AgentCliVersionReader
} from '../../../agent-launch/preflight/agent-cli-version-probe'
import { AgentCliInstallationError } from '../../../native-chat/agent-launch/agent-cli-installation-error'
import {
  resolveAgainAfterRefreshOnMissingProgram,
  assertStructuredAgentResolutionCurrent,
  type StructuredAgentResolutionOperation,
  resolveStructuredAgentCommand,
  resolveStructuredAgentCommandAsync,
  type StructuredAgentCommand,
  type StructuredAgentCommandSettings
} from '../../../native-chat/agent-launch/structured-agent-command-resolution'
import type { StructuredAgentLaunchPartResolver } from '../../../runtime/agent-session/launch/structured-agent-launch-composition'
import { isWindowsProcessStartTimeAvailable } from '../../../windows/windows-process-table'
import { sessionIdFromFileName } from '../../../ai-vault/parsing/session-scanner-accumulator'
import {
  withPiVisualsEnv,
  piToolLimit,
  withoutPiCallerEnv,
  type PiRpcLaunchOptions
} from './rpc-launch'
import {
  ensurePiBackgroundWorkBridge,
  type PiBackgroundWorkLaunch
} from '../background-work/rpc-background-work-bridge'
import { piBackgroundCompactionLaunchFields } from '../compaction/rpc-background-compaction-extension'
import { preparePiChatRoster, type PiExtensionPolicy } from './pi-chat-roster'
import type { StructuredAgentSessionLogger } from '../../../native-chat/agent-session-wire/host/structured-agent-session-logger'
import { linkedSkillsSection } from '../../../native-chat/native-chat-skill-roots'
import { writeAcpInstructionsFile } from '../../../acp/launch/acp-instructions'
import { deliverHostMcpServersBesideConfig } from '../../../mcp-servers/session-host-mcp-delivery'
import { SessionMcpTools, withSessionMcpToolsEnv } from '../../../mcp-servers/session-mcp-tools'
import {
  PI_BOT_TOOLS_EXTENSION_FILE,
  PI_BOT_TOOLS_EXTENSION_SOURCE,
  piBotToolsConfig
} from '../../../bots/tools/bot-tools-pi'
import { writePiExtensionFile } from './pi-extension-file'
import {
  inheritWindowsDiscoveryPath,
  readWindowsDiscoveryPath
} from '../../../pty/environment/windows-app-path'
import { resolveDiscoveryWindowsPiShimAsync } from './rpc-windows-shim-resolution'
import {
  installedManagedAgentVersion,
  managedAgentCommand
} from '../../../managed-agent-cli/managed-agent-cli-registry'
import { PI_BUNDLED_RUNTIME_VERSION } from '#shared/pi/pi-bundled-runtime'
import { WORKBENCH_CHAT_UNAVAILABLE } from '#shared/agent-launch/workbench-agent'
import { AgentSessionPreSpawnError } from '../../../native-chat/agent-session-wire/providers/structured-agent-session-adapter-errors'
import { isAgentFullAccessBlocked } from '#shared/agent-launch/permissions/agent-full-access-policy'
import { PI_MANAGED_CLI } from '../../pi-managed-runtime'

const WORKBENCH_SYSTEM_PROMPT =
  'You are an assistant in the imeteo weather workbench. Follow the digital employee’s role when one is provided. Distinguish observations from forecasts, name the time and location when available, and never invent weather data or actions. Refer to your role rather than the underlying implementation unless asked.'
const WORKBENCH_FULL_ACCESS_TOOLS = 'read,bash,edit,write,mcp__*'

export type PiRpcResolvedLaunch = PiRpcLaunchOptions & {
  previous: AgentSessionProviderHandleLink | null
  replacement?: 'unsaved' | 'restore-failed'
  /** Conversation files, newest first; empty for a new conversation. */
  lineage?: readonly string[]
  /** Pi shrinks every image it is sent, including ones queued mid-turn. */
  shrinksImages?: true
  /** Pi >= 1.0.4 accepts `--no-tools --no-mcp` (used by isolated background-compaction helpers). */
  supportsLimitedTools?: true
  bundledRuntime?: string
}
export type PiRpcLaunchPartDeps = {
  resolveCommand?: typeof resolveCliCommand
  probeVersion?: AgentCliVersionReader
  resolveFullAccess?: () => boolean
  ensureBackgroundWorkBridge?: () => Promise<PiBackgroundWorkLaunch | null>
  extensionPolicy?: () => PiExtensionPolicy
  logger?: StructuredAgentSessionLogger
  /** Where a chat's standing instructions are written for Pi to read. */
  dataDirectory: string
  /** This host's configured DeepSeek default model; absent uses the bundled one. */
  resolveDefaultModel?: () => PiDeepseekModel | null
}

// RPC turns require agent_settled (Pi 0.84+); older versions remain terminal-only.
export const PI_RPC_MINIMUM_VERSIONS = ['0.84.0'] as const
// Before 1.5.1 Pi shrinks prompt images but sends steered and follow-up ones as given.
const PI_SHRINKS_EVERY_IMAGE_VERSION = '1.5.1'

export async function resolvePiRpcCommandAsync(
  env: Readonly<Record<string, string>>,
  commandSettings: StructuredAgentCommandSettings = {},
  resolve?: typeof resolveCliCommand
): Promise<StructuredAgentCommand> {
  if (!resolve) {
    try {
      const resolved = await resolveStructuredAgentCommandAsync('pi', commandSettings, {
        pathEnv: readWindowsDiscoveryPath(env) ?? env.PATH ?? env.Path ?? null,
        homePath: env.HOME ?? env.USERPROFILE
      })
      return await resolveDiscoveryWindowsPiShimAsync(resolved, env, commandSettings)
    } catch {
      if (!PI_MANAGED_CLI.available()) {
        throw new AgentSessionPreSpawnError(WORKBENCH_CHAT_UNAVAILABLE, { reason: 'cliMissing' })
      }
    }
    if (!installedBundledPiCommand() && PI_MANAGED_CLI.available()) {
      const { ensureBundledChatInstalled } =
        await import('../../../runtime/rpc/methods/host-management/managed-runtime-install')
      await ensureBundledChatInstalled().catch((error: unknown) => {
        throw new AgentSessionPreSpawnError(
          new Error(WORKBENCH_CHAT_UNAVAILABLE, { cause: error }),
          {
            reason: 'launchPreparationFailed'
          }
        )
      })
    }
    return bundledPiRpcCommand()
  }
  const homePath = env.HOME ?? env.USERPROFILE
  const pathEnv = readWindowsDiscoveryPath(env) ?? env.PATH ?? env.Path ?? null
  const opts = { pathEnv, ...(homePath ? { homePath } : {}) }
  const resolved = resolveStructuredAgentCommand('pi', commandSettings, opts, { resolve })
  return resolveDiscoveryWindowsPiShimAsync(resolved, env, commandSettings)
}

function installedBundledPiCommand(): string | null {
  return PI_MANAGED_CLI.available() &&
    installedManagedAgentVersion('pi') === PI_BUNDLED_RUNTIME_VERSION
    ? managedAgentCommand('pi')
    : null
}

export function bundledPiRpcCommand(): StructuredAgentCommand {
  const command = installedBundledPiCommand()
  if (!command) {
    throw new AgentSessionPreSpawnError(WORKBENCH_CHAT_UNAVAILABLE, { reason: 'cliMissing' })
  }
  return { command, prefixArgs: [] }
}

export function checkPiRpcVersion(
  launch: {
    operation?: StructuredAgentResolutionOperation
    command: string
    prefixArgs?: readonly string[]
    cwd: string
    env: Record<string, string>
  },
  read?: AgentCliVersionReader
): Promise<AgentCliVersionCheck> {
  const { command: program, prefixArgs, cwd, env, operation } = launch
  return checkAgentCliVersion(
    { program, prefixArgs, cwd, env, operation },
    PI_RPC_MINIMUM_VERSIONS,
    read
  )
}

/** Resolve chat/catalog launches identically; refresh the environment once if Pi is missing. */
export function resolvePiRpcInvocation(deps: {
  operation?: StructuredAgentResolutionOperation
  accountDir: string
  resolveEnvironment: () => Promise<NodeJS.ProcessEnv>
  commandSettings?: StructuredAgentCommandSettings
  resolveCommand?: typeof resolveCliCommand
  refreshEnvironmentAfterMiss?: (askedAt: number) => Promise<void>
  /** Base for relative PATH entries; defaults to Orca's working directory. */
  resolveWorkingDirectory?: () => Promise<string> | string
}): Promise<
  StructuredAgentCommand & { env: Record<string, string>; injectedDeepSeekApiKey?: true }
> {
  return resolveAgainAfterRefreshOnMissingProgram(
    async () => {
      const sourceEnv = await deps.resolveEnvironment()
      const env = Object.fromEntries(
        Object.entries(sourceEnv).filter(
          (entry): entry is [string, string] => entry[1] !== undefined
        )
      )
      inheritWindowsDiscoveryPath(sourceEnv, env)
      assertStructuredAgentResolutionCurrent(deps.operation)
      env.PI_CODING_AGENT_DIR = deps.accountDir
      env.PI_SKIP_VERSION_CHECK = '1'
      // Orca's saved DeepSeek key stands in for Pi's /login unless the environment brings its own.
      let injectedDeepSeekApiKey: true | undefined
      if (env.DEEPSEEK_API_KEY === undefined) {
        const saved = await readSavedDeepSeekApiKey().catch(() => null)
        if (saved !== null) {
          env.DEEPSEEK_API_KEY = saved
          injectedDeepSeekApiKey = true
        }
      }
      const command = await resolvePiRpcCommandAsync(env, deps.commandSettings, deps.resolveCommand)
      return {
        env,
        ...(injectedDeepSeekApiKey ? { injectedDeepSeekApiKey: true as const } : {}),
        ...command
      }
    },
    deps.refreshEnvironmentAfterMiss,
    { env: ({ env }) => env, cwd: deps.resolveWorkingDirectory },
    deps.operation
  )
}

export function piRpcLaunchPart(
  deps: PiRpcLaunchPartDeps
): StructuredAgentLaunchPartResolver<PiRpcResolvedLaunch> {
  return async (basis, identity) => {
    const { record } = basis
    if (process.platform === 'win32' && !isWindowsProcessStartTimeAvailable()) {
      throw new Error('Pi structured sessions require Windows process creation-time proof')
    }
    const accountHome = requireLegacyAgentSessionAccountHome(record.accountHome)
    const cwd = await basis.launchDirectory()
    const { env, command, prefixArgs, injectedDeepSeekApiKey } = await resolvePiRpcInvocation({
      accountDir: accountHome.path,
      resolveEnvironment: basis.environment,
      commandSettings: basis.commandSettings(),
      resolveCommand: deps.resolveCommand,
      refreshEnvironmentAfterMiss: basis.refreshAfterMissingProgram,
      resolveWorkingDirectory: () => cwd
    })
    const previous = agentSessionProviderHandleChainHead(record.providerHandleChain)
    let sessionFile: string | undefined
    let forkFile: string | undefined
    let replacement: PiRpcResolvedLaunch['replacement']
    if (previous) {
      if (
        previous.handle.transport !== 'jsonl-rpc' ||
        previous.handle.agent !== 'pi' ||
        !isAbsolute(previous.handle.nativeId)
      ) {
        throw new Error('Pi resume handle is not a host session file')
      }
      const source = previous.handle.nativeId
      const header = await readPiSessionHeader(source)
      if (
        previous.origin === 'adopted' &&
        (!header ||
          header.id !== sessionIdFromFileName(source) ||
          !(await samePiDirectory(header.cwd, cwd)))
      ) {
        throw agentSessionRefusalError('agent_session_identity_required', {
          reason: 'transcriptNotFound'
        })
      }
      if (header === null) {
        replacement = previous.origin === 'created' ? 'unsaved' : 'restore-failed'
      } else if (await samePiDirectory(header.cwd, cwd)) {
        sessionFile = source
      } else {
        forkFile = source
      }
    }
    const launchVersion = await checkPiRpcVersion(
      { command, prefixArgs, cwd, env },
      deps.probeVersion
    )
    if (launchVersion.status === 'tooOld') {
      throw AgentCliInstallationError.tooOld('pi', launchVersion)
    }
    const chatOnly =
      isAgentFullAccessBlocked() ||
      (!basis.readOnly &&
        (basis.permissionMode ?? record.permissionMode ?? 'ask') !== 'full-access')
    const tools = piToolLimit(chatOnly ? 'reply-only' : basis.readOnly, launchVersion)
    const visuals = tools === 'none' ? null : await basis.visuals()
    const linked = await basis.linkedSkills()
    // Only a folder with skills; Pi loads every SKILL.md under it, links included.
    const linkedRoot = linked.projects.length > 0 ? linked.root : null
    // A bot's own skills too: Pi skips its home's .agents/skills links until the user trusts the
    // folder, and drops a skill it reaches both ways because both resolve to the same file.
    const skillDirs =
      tools === 'none'
        ? []
        : [
            ...(visuals ? [visuals.skill.skillsRoot] : []),
            ...(await basis.ownSkills()),
            ...(linkedRoot ? [linkedRoot.skillsRoot] : [])
          ]
    const instructions = await basis.instructions(
      tools === 'none' ? undefined : linkedSkillsSection(linked, linkedRoot ? [] : linked.projects)
    )
    const instructionsFile = instructions
      ? await writeAcpInstructionsFile(deps.dataDirectory, identity.sessionId, instructions)
      : undefined
    // Pi registers each server beside its own; a host-list server named like one of them stays out.
    const botTools = tools
      ? SessionMcpTools.none
      : await deliverHostMcpServersBesideConfig(basis, 'pi', { env, cwd })
    const botServers = piBotToolsConfig(botTools)
    const roster = tools ? null : preparePiChatRoster(deps, accountHome.path)
    const rosterExtension = roster && (await roster)
    const backgroundWork = await (
      deps.ensureBackgroundWorkBridge ??
      (() =>
        ensurePiBackgroundWorkBridge((error) =>
          deps.logger?.warn('Pi chat starts without its background-work bridge', {
            scope: 'pi-background-work',
            error
          })
        ))
    )()
    const bgCompaction = await piBackgroundCompactionLaunchFields({
      tools,
      hasBackgroundWork: backgroundWork !== null,
      launchVersion,
      prefixArgs,
      logger: deps.logger
    })
    return {
      launch: {
        command,
        prefixArgs,
        fullAccess: deps.resolveFullAccess?.() ?? true,
        ...(!deps.resolveCommand
          ? { bundledRuntime: PI_BUNDLED_RUNTIME_VERSION, systemPrompt: WORKBENCH_SYSTEM_PROMPT }
          : {}),
        extraArgs: [
          ...(!deps.resolveCommand && tools === null
            ? ['--tools', WORKBENCH_FULL_ACCESS_TOOLS]
            : []),
          ...(sessionFile === undefined && forkFile === undefined && injectedDeepSeekApiKey
            ? [
                '--model',
                piDeepseekModelArg(deps.resolveDefaultModel?.() ?? PI_DEFAULT_DEEPSEEK_MODEL)
              ]
            : [])
        ],
        previous,
        ...(sessionFile || forkFile
          ? { lineage: piConversationFiles(record.providerHandleChain) }
          : {}),
        ...(sessionFile ? { sessionFile } : {}),
        ...(forkFile ? { forkFile } : {}),
        ...(replacement ? { replacement } : {}),
        ...(backgroundWork ? { backgroundWork } : {}),
        ...bgCompaction,
        ...(rosterExtension ? { rosterExtension } : {}),
        ...(instructionsFile ? { instructionsFile } : {}),
        ...(skillDirs.length > 0 ? { skillDirs } : {}),
        ...(tools ? { tools } : {}),
        ...(botServers
          ? {
              botTools: {
                extension: await writePiExtensionFile(
                  deps.dataDirectory,
                  PI_BOT_TOOLS_EXTENSION_FILE,
                  PI_BOT_TOOLS_EXTENSION_SOURCE
                ),
                servers: botServers
              }
            }
          : {}),
        ...(launchVersion.status === 'ready' &&
        hasReachedAppVersion(launchVersion.version, PI_SHRINKS_EVERY_IMAGE_VERSION)
          ? { shrinksImages: true as const }
          : {})
      },
      ...withPiVisualsEnv(withSessionMcpToolsEnv(withoutPiCallerEnv(env), botTools), visuals)
    }
  }
}

export function piRpcProviderLink(
  launch: PiRpcResolvedLaunch,
  file: string,
  fence: number,
  linkId: string,
  at: number
): AgentSessionProviderHandleLink {
  if (!isAbsolute(file)) {
    throw new Error('Pi did not return an absolute session file')
  }
  const previous = launch.previous
  if (launch.sessionFile && file !== launch.sessionFile) {
    throw new Error('Pi resumed a different session file')
  }
  if (launch.forkFile && file === launch.forkFile) {
    throw new Error('Pi did not fork the session for its new directory')
  }
  const key = previous ? agentSessionProviderHandleKey(previous.handle) : undefined
  return {
    linkId,
    handle: { transport: 'jsonl-rpc', agent: 'pi', nativeId: file },
    origin: launch.forkFile ? 'forked' : launch.sessionFile ? 'resumed' : 'created',
    mintedAtFence: fence,
    observedAt: at,
    ...(launch.forkFile && key ? { forkedFromKey: key } : {}),
    ...(launch.replacement === 'unsaved' && key
      ? { supersedesKey: key, ...(previous?.replaces ? { replaces: previous.replaces } : {}) }
      : {}),
    ...(launch.replacement === 'restore-failed' && key
      ? { replaces: { key, reason: 'restore-failed', replacedAt: at } }
      : {})
  }
}
