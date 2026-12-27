// One file so these suites load the runtime once instead of once each.
import { afterEach, expect, it, vi, describe } from 'vitest'
import { z } from 'zod'
import { rig, settleTeammateRig, TEAMMATE, OTHER } from './teammate-tabs.test-support'
import { randomUUID } from 'node:crypto'
import { toAppSshPtyId } from '../../../shared/remote-runtime/ssh/ssh-pty-id'
import { mintServePtySessionId } from '../../../shared/terminal/pty/lifecycle/pty-session-id-format'
import { chatTabCommandsSettled } from '../../runtime/terminal/layout/session-layout-apply.test-fixture'
import { getRuntimeBrowserPageRegistry } from '../../runtime/browser/client-pages/runtime-browser-page-registry'
import { setRuntimeBrowserCommandsFactory } from '../../runtime/browser/installation/runtime-browser-commands-factory'
import { personWorkspaceKey } from '../../../shared/workspace/identity/person-workspace-key'
import { TEAMMATE_HOMES_SESSION_PARTITION } from '../../../shared/workspace-session/teammate-homes-session-partition'
import {
  openTerminal,
  startTerminalsOnTheHost,
  agentHooks,
  bothTerminals
} from './teammate-terminals.test-support'
import {
  hostPagesOnTheCallersComputer,
  openPage,
  ownersSide,
  servePagesHeadless
} from './teammate-browser-pages.test-support'
import { ownerWindowProbe } from './owner-window-probe.test-support'
import { withTeamSharingOn } from './team-sharing-switch.test-fixture'
import { mkdtempSync } from 'node:fs'
import { tmpdir } from 'node:os'
import { join } from 'node:path'
import nacl from 'tweetnacl'
import { OrcaRuntimeRpcServer } from '../../runtime/rpc/server/runtime-rpc'
import type { AuthenticatedMobileSocket } from '../../runtime/rpc/mobile/mobile-socket-wiring'
import { ELECTRON_REMOTE_RUNTIME_CLIENT_CAPABILITIES } from '../../../shared/remote-runtime/protocol/electron-remote-runtime-client-capabilities'
import { remoteRuntimeClientCapabilities } from '../../../shared/remote-runtime/remote-runtime-client-capabilities'
import { BOTS_SHARE_WORKSPACES_CAPABILITY } from '../../../shared/bot-runtime-capabilities'
import { peerViewEnded } from './teammate-peer-view-request'
import { peerViewDeviceOfSocket } from './teammate-view-caller'
import { devicePrincipalOf } from '../../runtime/rpc/server/pairing/device-principal'
import { buildBody, postHookEvent } from '../../agent-hooks/server/testing/server.test-fixtures'
import {
  AGENT_TOOL_DECISION_HEADER,
  CLAUDE_PRE_TOOL_USE_DECISION
} from '../../agent-hooks/tool-events/agent-tool-plugin-hooks'
import { setPluginHookRunner } from '../../plugins/hooks/plugin-hook-dispatch'
import { makePaneKey } from '../../../shared/workspace-layout/stable-pane-id'
import {
  hostChatsOf,
  sessionCreator,
  stampedDispatch,
  startTerminalWorker,
  startWorker
} from './home-worker-start.test-support'
import { showBotSessionTab } from '../chats/bot-session-tab-show'

describe('teammate offer answer', () => {
  // A teammate's offer-card decline goes through the real dispatcher, admission and bot store:
  // decline succeeds and stays recorded on the teammate's bot copy, while accept/create and other
  // bots are refused.
  afterEach(settleTeammateRig)

  const ListedBot = z.looseObject({
    id: z.string(),
    offerAnswers: z
      .array(z.object({ cardId: z.string(), dismissed: z.literal(true).optional() }))
      .optional()
  })

  it('records a teammate’s decline and refuses accept/create offer calls at the server', async () => {
    const r = await rig()

    // Recording a decline via bots.update succeeds and survives in the teammate's own bots.list view.
    const updated = z.object({ bot: ListedBot }).parse(
      await r.call('mate-desk', 'bots.update', {
        botId: TEAMMATE.botId,
        updates: { offerAnswer: { cardId: 'offer-card-1', dismissed: true, claim: true } }
      })
    )
    expect(updated.bot.offerAnswers).toEqual([{ cardId: 'offer-card-1', dismissed: true }])

    const listed = z
      .object({ bots: z.array(ListedBot) })
      .parse(await r.call('mate-desk', 'bots.list', undefined))
    expect(listed.bots[0]?.offerAnswers).toEqual([{ cardId: 'offer-card-1', dismissed: true }])

    // Recording a sent answer for a non-create card (such as Google connect) still succeeds for a teammate,
    // while the teammate's bots.list view keeps sent choices stripped.
    await r.call('mate-desk', 'bots.update', {
      botId: TEAMMATE.botId,
      updates: {
        offerAnswer: {
          cardId: 'offer-google-1',
          sent: { chosen: ['mate@example.com'] },
          claim: true
        }
      }
    })
    const saved = r.profile.getBots().find((entry) => entry.id === TEAMMATE.botId)
    expect(saved?.offerAnswers).toContainEqual({
      cardId: 'offer-google-1',
      sent: { chosen: ['mate@example.com'] }
    })
    const afterGoogle = z
      .object({ bots: z.array(ListedBot) })
      .parse(await r.call('mate-desk', 'bots.list', undefined))
    expect(afterGoogle.bots[0]?.offerAnswers).toEqual([{ cardId: 'offer-card-1', dismissed: true }])

    // Non-decline bots.offer.answer is refused at the server.
    const acceptAnswer = await r.send('mate-desk', 'bots.offer.answer', {
      botId: TEAMMATE.botId,
      sessionId: 'mate-chat',
      text: 'Create bot'
    })
    expect(acceptAnswer.ok).toBe(false)
    if (!acceptAnswer.ok) {
      expect(acceptAnswer.error.code).toBe('invalid_argument')
    }

    // Another bot's bots.offer.answer is refused at admission.
    const otherBot = await r.send('mate-desk', 'bots.offer.answer', {
      botId: 'other-bot',
      sessionId: 'other-chat',
      text: 'Dismiss'
    })
    expect(otherBot.ok).toBe(false)
    if (!otherBot.ok) {
      expect(otherBot.error.code).toBe('not_found')
    }

    // Bot creation and remote offer methods stay refused for teammates.
    const reservation = {
      offer: { botId: TEAMMATE.botId, offerId: 'o1' },
      sourceInstallationId: 'a1111111-b111-4111-8111-111111111111',
      destinationInstallationId: 'a2222222-b222-4222-8222-222222222222',
      attemptId: 'a3333333-b333-4333-8333-333333333333',
      digest: '0'.repeat(64)
    }
    for (const [method, params] of [
      ['bots.create', { name: 'Ledger', agent: 'claude' }],
      ['bots.offer.reservation', { botId: TEAMMATE.botId, offerId: 'o1' }],
      [
        'bots.offer.reserve',
        {
          offer: { botId: TEAMMATE.botId, offerId: 'o1' },
          destinationInstallationId: reservation.destinationInstallationId,
          create: { name: 'Ledger', agent: 'claude' }
        }
      ],
      ['bots.offer.create', { reservation, create: { name: 'Ledger', agent: 'claude' } }],
      ['bots.offer.lookup', reservation],
      ['bots.offer.abandon', reservation],
      ['bots.offer.settle', { reservation, result: { state: 'created', botId: 'b2' } }]
    ] as const) {
      const reply = await r.send('mate-desk', method, params)
      expect(reply.ok, method).toBe(false)
      if (!reply.ok) {
        expect(reply.error.code, method).toBe('forbidden')
      }
    }
  })
})

describe('teammate share removal', () => {
  // A teammate's own workspace in a shared agent's Home lives as long as their share: removing it ends
  // their terminals and pages and drops their list and saved row, and leaves the owner's as they were.
  // It is main's to end, whatever the owner's window is doing, and a share gone while Orca was off
  // ends at startup.
  withTeamSharingOn()

  afterEach(async () => {
    setRuntimeBrowserCommandsFactory(null)
    await settleTeammateRig()
  })

  it('ends a removed teammate’s terminals and pages and drops their own workspace, owner untouched', async () => {
    servePagesHeadless()
    const r = await rig()
    hostPagesOnTheCallersComputer(r)
    startTerminalsOnTheHost(r)
    const K = personWorkspaceKey({
      folderWorkspaceId: r.workspace.slice('folder:'.length),
      ...TEAMMATE
    })
    const pages = getRuntimeBrowserPageRegistry(r.runtime)
    const ownersTerminal = await openTerminal(r, 'owner-desk')
    const terminal = await openTerminal(r, 'mate-desk')
    const page = await openPage(r, 'mate-desk')
    await chatTabCommandsSettled()
    const saved = () =>
      r.runtime.parts.host.store?.getWorkspaceSession(TEAMMATE_HOMES_SESSION_PARTITION)
    // Live and saved before: the removal has something to end.
    expect(r.runtime.parts.records.ptysById.get(terminal.ptyId)?.connected).toBe(true)
    expect(pages.getPage(page)?.workspaceId).toBe(K)
    expect(r.runtime.parts.tabs.mobileSessionTabsByWorktree.get(K)?.tabs).toHaveLength(2)
    expect(saved()?.unifiedTabs?.[K]).toHaveLength(2)
    const before = await ownersSide(r)
    const probe = ownerWindowProbe(r.runtime, r.profile, r.workspace, {
      ownerPtyIds: [ownersTerminal.ptyId]
    })
    const ownerBefore = await probe.ownerState()
    try {
      await r.call('owner-desk', 'bots.teamShares.remove', {
        botId: TEAMMATE.botId,
        shareId: `share-${TEAMMATE.accountId}`
      })
      await chatTabCommandsSettled()

      expect(r.runtime.parts.records.ptysById.get(terminal.ptyId)?.connected ?? false).toBe(false)
      expect(pages.getPage(page)).toBeUndefined()
      expect(r.runtime.parts.tabs.mobileSessionTabsByWorktree.get(K)).toBeUndefined()
      expect(saved()?.unifiedTabs?.[K] ?? []).toEqual([])
      expect(saved()?.tabsByWorktree?.[K] ?? []).toEqual([])
      // The owner's terminal runs on, and nothing of the owner's moved.
      expect(r.runtime.parts.records.ptysById.get(ownersTerminal.ptyId)?.connected).toBe(true)
      expect(await ownersSide(r)).toBe(before)
      expect(await probe.ownerState()).toBe(ownerBefore)
    } finally {
      probe.close()
    }
  })

  it('ends at startup a teammate’s workspace whose share went while Orca was off, a terminal no run registered too', async () => {
    const r = await rig()
    startTerminalsOnTheHost(r)
    const K = homeKey(r)
    const terminal = await openTerminal(r, 'mate-desk')
    await chatTabCommandsSettled()
    // Terminals of theirs an earlier run left on the host and on an SSH host (its id inside the app's),
    // which this run never registered.
    const leftOver = mintServePtySessionId(K, randomUUID())
    const leftOverSsh = toAppSshPtyId('ssh-host', mintServePtySessionId(K, randomUUID()))
    const controller = r.runtime.parts.ptyHost.ptyController!
    const killed: string[] = []
    r.runtime.setPtyController({
      ...controller,
      listProcesses: async () => [
        { id: leftOver, cwd: '', title: '' },
        { id: leftOverSsh, cwd: '', title: '' }
      ],
      kill: (ptyId) => (killed.push(ptyId), controller.kill(ptyId))
    })
    // The share is gone with no teardown, as when it was removed from another of the owner's computers.
    await r.runtime.bots.update(TEAMMATE.botId, () => ({ shares: [] }))
    const saved = () =>
      r.runtime.parts.host.store?.getWorkspaceSession(TEAMMATE_HOMES_SESSION_PARTITION)
    expect(saved()?.unifiedTabs?.[K]).toHaveLength(1)

    r.runtime.finishInterruptedWorktreeRemovals()

    await vi.waitFor(() =>
      expect(killed.sort()).toEqual([leftOver, leftOverSsh, terminal.ptyId].sort())
    )
    await vi.waitFor(() => expect(saved()?.unifiedTabs?.[K] ?? []).toEqual([]))
    expect(r.runtime.parts.tabs.mobileSessionTabsByWorktree.get(K)).toBeUndefined()
  })

  it('keeps at startup a teammate’s workspace shared again while the hosts are still listing', async () => {
    const r = await rig()
    startTerminalsOnTheHost(r)
    const K = homeKey(r)
    const terminal = await openTerminal(r, 'mate-desk')
    await chatTabCommandsSettled()
    const shares = r.runtime.bots.list().find((bot) => bot.id === TEAMMATE.botId)!.shares
    await r.runtime.bots.update(TEAMMATE.botId, () => ({ shares: [] }))
    const controller = r.runtime.parts.ptyHost.ptyController!
    const killed: string[] = []
    r.runtime.setPtyController({
      ...controller,
      // The owner shares the agent with them again while the hosts' inventory is in flight.
      listProcesses: async () => {
        await r.runtime.bots.update(TEAMMATE.botId, () => ({ shares }))
        return []
      },
      kill: (ptyId) => (killed.push(ptyId), controller.kill(ptyId))
    })

    await r.runtime.parts.workspaceRemoval.teammateWorkspaceEnding.endUnshared({ inventory: true })

    expect(killed).toEqual([])
    expect(r.runtime.parts.records.ptysById.get(terminal.ptyId)?.connected).toBe(true)
    expect(r.runtime.parts.tabs.mobileSessionTabsByWorktree.get(K)?.tabs).toHaveLength(1)
  })

  const homeKey = (r: Awaited<ReturnType<typeof rig>>) =>
    personWorkspaceKey({ folderWorkspaceId: r.workspace.slice('folder:'.length), ...TEAMMATE })
})

describe('teammate peer view', () => {
  // A teammate's connection that names another teammate's workspace acts there as the owner's window view
  // does: through the host's real socket handler, dispatcher, runtime, chat host and store. Its acts land
  // in that teammate's list as the viewer's own; the owner's tab list, picks and window stay as they were.
  withTeamSharingOn()

  afterEach(async () => {
    setRuntimeBrowserCommandsFactory(null)
    await settleTeammateRig()
  })

  type Rig = Awaited<ReturnType<typeof rig>>
  const Response = z.looseObject({
    ok: z.boolean(),
    result: z.unknown().optional(),
    error: z.looseObject({ code: z.string().optional(), message: z.string().optional() }).optional()
  })

  /** Other's computer, signed in on the host's socket handler with `teammateView` naming `viewed`. */
  async function otherViews(
    r: Rig,
    viewed: string = TEAMMATE.accountId,
    { workspaceTier = true }: { workspaceTier?: boolean } = {}
  ) {
    // The rig's devices stand for Mate's and the owner's; the server only signs in Other's.
    const devices = r.runtime.botShareDevices
    const server = new OrcaRuntimeRpcServer({
      runtime: r.runtime,
      userDataPath: mkdtempSync(join(tmpdir(), 'teammate-peer-view-'))
    })
    server['parts'].identity.load()
    r.runtime.parts.host.botShareDevices = devices
    const row = await server.getBotShareDevices()!.add({
      ...OTHER,
      scope: 'runtime',
      devicePublicKeyB64: Buffer.from(nacl.sign.keyPair().publicKey).toString('base64')
    })
    // oxlint-disable-next-line typescript/consistent-type-assertions -- SAFETY: the handler reads only these fields of a signed-in socket.
    const socket = {
      connectionId: `socket-${row.deviceId}`,
      device: {
        deviceId: row.deviceId,
        scope: 'runtime',
        clientId: row.deviceId,
        callerFingerprint: 'other',
        credentialRevision: 0,
        botShare: OTHER,
        teammateView: { accountId: viewed }
      },
      transcriptHashB64: null,
      clientCapabilities: remoteRuntimeClientCapabilities([
        ...ELECTRON_REMOTE_RUNTIME_CLIENT_CAPABILITIES,
        ...(workspaceTier ? [BOTS_SHARE_WORKSPACES_CAPABILITY] : [])
      ]),
      transport: { transport: 'direct' }
    } as unknown as AuthenticatedMobileSocket
    const call = async (method: string, params?: unknown) => {
      const replies: unknown[] = []
      await server['parts'].webSocketRequests.handle(
        JSON.stringify({ id: `${method}-${randomUUID()}`, method, params }),
        (reply: string) => void replies.push(JSON.parse(reply)),
        () => true,
        undefined,
        undefined,
        null,
        socket
      )
      return Response.parse(replies.at(-1))
    }
    const ok = async (method: string, params?: unknown) => {
      const answer = await call(method, params)
      expect(answer, `${method} ${JSON.stringify(answer)}`).toMatchObject({ ok: true })
      return answer.result
    }
    // The agent's Home: the rig's workspace, or another when the rig's is a worker's.
    const K = personWorkspaceKey({
      folderWorkspaceId: r.runtime.bots.list()[0]!.folderWorkspaceId,
      botId: TEAMMATE.botId,
      accountId: viewed
    })
    return { call, ok, K, worktree: `id:${K}`, device: socket.device, server, socket }
  }

  it('refuses a view without workspace access, of oneself, or of a share not accepted, and ends one with its share', async () => {
    const r = await rig()
    const refused = { ok: false, error: { message: 'unknown_tab_list_person' } }
    const list = (view: Awaited<ReturnType<typeof otherViews>>) =>
      view.call('session.tabs.list', { worktree: view.worktree })

    expect(
      await list(await otherViews(r, TEAMMATE.accountId, { workspaceTier: false }))
    ).toMatchObject(refused)
    expect(await list(await otherViews(r, OTHER.accountId))).toMatchObject(refused)
    expect(await list(await otherViews(r, 'usr_stranger'))).toMatchObject(refused)

    const view = await otherViews(r)
    expect(await list(view)).toMatchObject({ ok: true })
    expect(peerViewEnded(view.device, r.runtime.bots.list())).toBe(false)

    // Mate's share is removed: the view's socket is closed, and any next call is refused.
    const closeSockets = vi.spyOn(view.server['parts'].sockets, 'close')
    await r.runtime.bots.update(TEAMMATE.botId, (bot) => ({
      shares: bot.shares!.filter(
        (share) => share.kind !== 'account' || share.accountId !== TEAMMATE.accountId
      )
    }))
    const [ended] = closeSockets.mock.calls.at(-1)!
    expect(ended(view.socket)).toBe(true)
    const plainDevice = { ...view.device, teammateView: undefined }
    expect(ended({ ...view.socket, device: plainDevice })).toBe(false)
    expect(await list(view)).toMatchObject(refused)
  })

  it('refuses every call of a signed-in teammate while sharing is off, and serves it again once back', async () => {
    const r = await rig()
    const view = await otherViews(r)
    await view.ok('bots.list', {})
    delete process.env.ORCA_TEST_TEAM_SHARING
    expect(await view.call('bots.list', {})).toMatchObject({
      ok: false,
      error: { code: 'unauthorized' }
    })
    // Its device row was kept, so turning sharing back on needs no new pairing.
    process.env.ORCA_TEST_TEAM_SHARING = '1'
    await view.ok('bots.list', {})
  })

  it('names the viewer as who types in the viewed list, and ends the view once the viewer is removed', async () => {
    const r = await rig()
    const view = await otherViews(r)
    const device = peerViewDeviceOfSocket(view.device, r.runtime.bots.list())!
    expect(view.server.pairedDeviceTypist(device)).toEqual({ id: OTHER.accountId, name: 'Other' })
    expect(view.server.pairedDeviceName(device)).toBe('Other')
    expect(peerViewEnded(view.device, r.runtime.bots.list())).toBe(false)
    await r.runtime.bots.update(TEAMMATE.botId, (bot) => ({
      shares: bot.shares!.filter(
        (share) => share.kind !== 'account' || share.accountId !== OTHER.accountId
      )
    }))
    expect(peerViewEnded(view.device, r.runtime.bots.list())).toBe(true)
  })

  it('refuses a teammate’s forced invite or remove, on their own connection or a view, the list as it was', async () => {
    const r = await rig()
    const sharesBefore = JSON.stringify(r.runtime.bots.list()[0]!.shares)
    const view = await otherViews(r)
    const remove = { botId: TEAMMATE.botId, shareId: `share-${OTHER.accountId}` }
    const add = { botId: TEAMMATE.botId, emails: ['new@example.com'] }

    for (const [method, params] of [
      ['bots.teamShares.remove', remove],
      ['bots.teamShares.add', add],
      ['bots.teamShares.resend', remove]
    ] as const) {
      expect(await r.send('mate-desk', method, params), method).toMatchObject({ ok: false })
      expect(await view.call(method, params), method).toMatchObject({ ok: false })
    }
    expect(JSON.stringify(r.runtime.bots.list()[0]!.shares)).toBe(sharesBefore)
  })
})

describe('teammate owner device view', () => {
  // The owner's own paired computer viewing a teammate's workspace: its connection names the agent and
  // the person (`teammateView` with `botId`), and each call runs as the host window's view of that
  // workspace does, on a device of its own. Through the host's real socket handler, dispatcher, runtime
  // and store; no one's screen or selected tab moves.
  withTeamSharingOn()
  afterEach(settleTeammateRig)

  type Rig = Awaited<ReturnType<typeof rig>>

  const Response = z.looseObject({
    ok: z.boolean(),
    result: z.unknown().optional(),
    error: z.looseObject({ code: z.string().optional() }).optional()
  })

  /** The owner's laptop, paired to the host, signed in on its socket handler naming `viewed`. */
  function ownersLaptopViews(r: Rig, viewed: string = TEAMMATE.accountId) {
    const devices = r.runtime.botShareDevices
    const server = new OrcaRuntimeRpcServer({
      runtime: r.runtime,
      userDataPath: mkdtempSync(join(tmpdir(), 'teammate-owner-device-view-'))
    })
    server['parts'].identity.load()
    r.runtime.parts.host.botShareDevices = devices
    const row = server.getDeviceRegistry()!.addDevice('Owner laptop', 'runtime')
    // oxlint-disable-next-line typescript/consistent-type-assertions -- SAFETY: the handler reads only these fields of a signed-in socket.
    const socket = {
      connectionId: `socket-${row.deviceId}`,
      device: {
        ...devicePrincipalOf(row),
        deviceToken: row.token,
        teammateView: { accountId: viewed, botId: TEAMMATE.botId }
      },
      transcriptHashB64: null,
      clientCapabilities: remoteRuntimeClientCapabilities(
        ELECTRON_REMOTE_RUNTIME_CLIENT_CAPABILITIES
      ),
      transport: { transport: 'direct' }
    } as unknown as AuthenticatedMobileSocket
    const call = async (method: string, params?: unknown) => {
      const replies: unknown[] = []
      await server['parts'].webSocketRequests.handle(
        JSON.stringify({ id: `${method}-${randomUUID()}`, method, params }),
        (reply: string) => void replies.push(JSON.parse(reply)),
        () => true,
        undefined,
        undefined,
        null,
        socket
      )
      return Response.parse(replies.at(-1))
    }
    const ok = async (method: string, params?: unknown) => {
      const answer = await call(method, params)
      expect(answer, `${method} ${JSON.stringify(answer)}`).toMatchObject({ ok: true })
      return answer.result
    }
    const K = personWorkspaceKey({
      folderWorkspaceId: r.runtime.bots.list()[0]!.folderWorkspaceId,
      botId: TEAMMATE.botId,
      accountId: viewed
    })
    return { call, ok, K, worktree: `id:${K}`, socket, server }
  }

  it('refuses the laptop’s view while sharing is off, of a share not accepted, and ends it with its share', async () => {
    const r = await rig()
    const view = ownersLaptopViews(r)
    await view.ok('session.tabs.list', { worktree: view.worktree })

    delete process.env.ORCA_TEST_TEAM_SHARING
    expect(await view.call('session.tabs.list', { worktree: view.worktree })).toMatchObject({
      ok: false,
      error: { code: 'forbidden' }
    })
    process.env.ORCA_TEST_TEAM_SHARING = '1'

    // Someone the agent isn't shared with.
    const stranger = ownersLaptopViews(r, 'usr_stranger')
    expect(await stranger.call('session.tabs.list', { worktree: stranger.worktree })).toMatchObject(
      {
        ok: false
      }
    )

    const bot = r.runtime.bots.list()[0]!
    const ended = bot.shares?.filter(
      (share) => share.kind !== 'account' || share.accountId !== TEAMMATE.accountId
    )
    expect(peerViewEnded(view.socket.device, [{ ...bot, shares: ended }])).toBe(true)
    expect(peerViewEnded(view.socket.device, [bot])).toBe(false)
  })
})
describe('teammate plugins', () => {
  // The owner's plugins see and act on a teammate's agents on this host as they do a paired computer's:
  // named by the Home they run in, never by the teammate's own workspace key. The owner's own agents
  // reach plugins exactly as before.
  afterEach(async () => {
    setPluginHookRunner(null)
    await settleTeammateRig()
  })

  type Rig = Awaited<ReturnType<typeof rig>>
  type Hooks = Awaited<ReturnType<typeof agentHooks>>

  /** A Claude Code PreToolUse post from a terminal's pane, waiting on Orca's answer. */
  const preToolUse = (r: Rig, hooks: Hooks, terminalTabId: string, session: string) => {
    const [tabId, leafId] = terminalTabId.split('::')
    return postHookEvent(
      hooks.server,
      buildBody(
        {
          hook_event_name: 'PreToolUse',
          session_id: session,
          tool_name: 'Bash',
          tool_input: { command: 'ls' }
        },
        { paneKey: makePaneKey(tabId!, leafId!), tabId: tabId!, worktreeId: r.workspace }
      ),
      '/hook/claude',
      { [AGENT_TOOL_DECISION_HEADER]: CLAUDE_PRE_TOOL_USE_DECISION }
    )
  }

  it('runs an owner’s plugin on a teammate’s agent tool call, named by the Home, and lets it deny', async () => {
    const r = await rig()
    const { mates } = await bothTerminals(r)
    const hooks = await agentHooks(r)
    const seen: unknown[] = []
    setPluginHookRunner({
      wants: (event) => event === 'agent.tool.before',
      run: async (_event, payload) => {
        seen.push(payload)
        return { kind: 'deny', pluginKey: 'guard', reason: 'not here' }
      }
    })
    try {
      const answer = await preToolUse(r, hooks, mates.id, 'mate-session')

      expect(answer.status).toBe(200)
      expect(JSON.parse(await answer.text())).toMatchObject({
        hookSpecificOutput: { permissionDecision: 'deny' }
      })
      expect(seen).toMatchObject([{ workspaceId: r.workspace, tool: 'Bash' }])
      expect(JSON.stringify(seen)).not.toContain('person:')
    } finally {
      hooks.detach()
    }
  })
})

describe('worker starter refusal', () => {
  // A terminal worker opens as its starter's tab, so one whose starter shares no agent here has nowhere
  // to open and is refused; its chat worker runs with no tab. The owner's work always names him, so his
  // never reaches the refusal, whatever the window is doing or wherever his call came from.
  afterEach(settleTeammateRig)

  it('starts no one’s work from a removed teammate’s chat in a Home still shared with another', async () => {
    const r = await rig({ home: 'other' })
    startTerminalsOnTheHost(r)
    const theirs = await r.create('mate-desk', `id:${r.home}`)
    await r.runtime.bots.update(TEAMMATE.botId, (saved) => ({
      shares: saved.shares?.filter(
        (share) => share.kind !== 'account' || share.accountId !== TEAMMATE.accountId
      )
    }))
    const creator = sessionCreator(theirs)

    expect(stampedDispatch(r, creator).starter_person).toBe(`account:${TEAMMATE.accountId}`)
    const worker = await startWorker(r, creator, r.home)
    expect(await hostChatsOf(r, r.home)).not.toContain(worker.sessionId)
    expect(r.host.tabs.isSessionTabVisible(worker.sessionId)).toBe(false)
    await expect(startTerminalWorker(r, creator, r.home)).rejects.toMatchObject({
      code: 'worker_starter_unknown'
    })
    // Their chat itself is no one's tab in the Home: the agent showing it opens none of the owner's.
    expect(r.runtime.chatTabPersonOf(theirs)).toBe('no-one')
    await showBotSessionTab(r.runtime, r.runtime.bots.list()[0]!, theirs)
    expect(await hostChatsOf(r, r.home)).not.toContain(theirs)
  })
})
