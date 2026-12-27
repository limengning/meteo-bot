import { createServer } from 'node:http'
import { expect, type ElectronApplication, type Page } from '@stablyai/playwright-test'
import { stripAnsiEscapeSequences } from '../../../../src/shared/terminal/protocol/escape/ansi-escape-sequences'
import { getTerminalContent } from '../../terminal/layout/terminal-pane-identity'
import { execInTerminal } from '../../terminal/layout/terminal-pane-operations'

export type MoveFixtureServer = {
  readonly url: (step: number) => string
  readonly close: () => Promise<void>
}

export async function startMoveFixtureServer(): Promise<MoveFixtureServer> {
  const server = createServer((request, response) => {
    const step = (
      new URL(request.url ?? '/', 'http://127.0.0.1').pathname.split('/')[2] ?? '1'
    ).replace(/[^\w-]/g, '')
    response.writeHead(200, {
      'Content-Type': 'text/html; charset=utf-8',
      'Cache-Control': 'no-store'
    })
    response.end(
      `<!doctype html><html><head><title>Move Fixture ${step}</title></head><body><h1>Step ${step}</h1></body></html>`
    )
  })
  await new Promise<void>((resolve) => server.listen(0, '127.0.0.1', resolve))
  const address = server.address()
  if (!address || typeof address === 'string') {
    throw new Error('Move fixture server has no TCP port')
  }
  const { port } = address
  return {
    url: (step) => `http://127.0.0.1:${port}/step/${step}`,
    close: () =>
      new Promise<void>((resolve, reject) =>
        server.close((error) => (error ? reject(error) : resolve()))
      )
  }
}

/** Sentinel echoes whose expansions distinguish PowerShell, cmd and POSIX shells. */
export type TerminalShellKind = 'powershell' | 'cmd' | 'posix'

export async function detectTerminalShell(page: Page, ptyId: string): Promise<TerminalShellKind> {
  const answerAfter = async (sentinel: string): Promise<string> => {
    await execInTerminal(page, ptyId, `echo ${sentinel}`)
    let answer = ''
    try {
      await expect
        .poll(
          async () => {
            // PSReadLine colors the echoed input, so strip ANSI before matching the sentinel.
            const lines = stripAnsiEscapeSequences(await getTerminalContent(page, 16_000))
              .split(/\r?\n/)
              .map((line) => line.trim())
            // PowerShell renders the prompt and the typed input on one line: match by inclusion.
            let idx = -1
            for (let i = lines.length - 1; i >= 0; i -= 1) {
              if (lines[i]!.includes(`echo ${sentinel}`)) {
                idx = i
                break
              }
            }
            // Keep polling until the typed sentinel's echo exists AND the shell redraws its
            // prompt (or prints the answer) — the echo renders before the expansion does.
            if (idx === -1) {
              return false
            }
            const after = lines.slice(idx + 1)
            const firstMeaningful = after.find((line) => line.length > 0)
            if (!firstMeaningful) {
              return false
            }
            // An unset variable prints an empty line (POSIX); a prompt line ends with '>' or '$'.
            answer = /[>$]$/.test(firstMeaningful) ? '' : firstMeaningful
            return true
          },
          { timeout: 15_000, message: `Shell probe ${sentinel} never echoed back` }
        )
        .toBe(true)
    } catch (error) {
      const tail = stripAnsiEscapeSequences(await getTerminalContent(page, 2_000))
        .split(/\r?\n/)
        .map((line) => line.trim())
        .filter(Boolean)
        .slice(-6)
      console.warn(`[shell-probe] sentinel "${sentinel}" tail:`, JSON.stringify(tail))
      throw error
    }
    return answer
  }
  // PowerShell expands $PSHOME to an install path; cmd echoes the literal; POSIX expands nothing.
  if ((await answerAfter('$PSHOME')).includes(':\\')) {
    return 'powershell'
  }
  // cmd expands %CMDCMDLINE% to its own executable path; the other shells echo the literal.
  if ((await answerAfter('%CMDCMDLINE%')).includes(':\\')) {
    return 'cmd'
  }
  return 'posix'
}

export async function readShellPidInTerminal(
  page: Page,
  ptyId: string,
  tag: string
): Promise<string> {
  // Identity probes are shell-specific: PowerShell has $PID, cmd only session env vars, POSIX has $$.
  const shell = await detectTerminalShell(page, ptyId)
  if (shell === 'cmd') {
    // A session env var survives only in the same cmd instance, so it reads back identically
    // across window moves and changes when the shell respawns.
    const identityPattern = new RegExp(`${tag}=${tag}-(\\d+)`)
    await execInTerminal(page, ptyId, `if not defined ${tag} set "${tag}=${tag}-%random%%random%"`)
    await execInTerminal(page, ptyId, `set ${tag}`)
    let identity: string | null = null
    await expect
      .poll(
        async () => {
          const content = await getTerminalContent(page, 16_000)
          const match = identityPattern.exec(content)
          identity = match?.[1] ?? null
          return identity
        },
        { timeout: 20_000, message: `Shell PID marker ${tag} did not appear in terminal` }
      )
      .not.toBeNull()
    return `${tag}-${identity!}`
  }
  const isPowerShell = shell === 'powershell'
  const command = isPowerShell ? `Write-Output "${tag}=$PID"` : `printf '%s%s\\n' '${tag}=' "$$"`
  const pattern = new RegExp(`${tag}=(\\d+)`)
  await execInTerminal(page, ptyId, command)
  let pid: string | null = null
  try {
    await expect
      .poll(
        async () => {
          const content = await getTerminalContent(page, 16_000)
          const match = pattern.exec(content)
          pid = match?.[1] ?? null
          return pid
        },
        { timeout: 20_000, message: `Shell PID marker ${tag} did not appear in terminal` }
      )
      .not.toBeNull()
  } catch (error) {
    const tail = stripAnsiEscapeSequences(await getTerminalContent(page, 2_000))
      .split(/\r?\n/)
      .map((line) => line.trim())
      .filter(Boolean)
      .slice(-6)
    console.warn(`[pid-probe] tag=${tag} shell=${shell} tail:`, JSON.stringify(tail))
    throw error
  }
  return pid!
}

export async function activateBrowserTabInWorkspace(
  page: Page,
  worktreeId: string,
  browserTabId: string
): Promise<void> {
  await expect
    .poll(
      () =>
        page.evaluate(
          ({ wt, tabId }) => {
            const store = window.__store?.getState()
            if (!store) {
              return false
            }
            store.setActiveView('terminal')
            store.setActiveWorktree(wt, undefined, { skipActivationSpawn: true })
            const unified = (store.unifiedTabsByWorktree[wt] ?? []).find(
              (tab) => tab.contentType === 'browser' && tab.entityId === tabId
            )
            if (!unified) {
              return false
            }
            store.activateTab(unified.id)
            store.focusGroup(wt, unified.groupId)
            return true
          },
          { wt: worktreeId, tabId: browserTabId }
        ),
      { timeout: 20_000, message: `Browser tab "${browserTabId}" missing from "${worktreeId}"` }
    )
    .toBe(true)
}

export async function activateTerminalTabInWorkspace(
  page: Page,
  worktreeId: string,
  terminalTabId: string
): Promise<void> {
  await expect
    .poll(
      () =>
        page.evaluate(
          ({ wt, tabId }) => {
            const store = window.__store?.getState()
            if (!store) {
              return false
            }
            store.setActiveView('terminal')
            store.setActiveWorktree(wt, undefined, { skipActivationSpawn: true })
            const unified = (store.unifiedTabsByWorktree[wt] ?? []).find(
              (tab) => tab.contentType === 'terminal' && tab.entityId === tabId
            )
            if (!unified) {
              return false
            }
            store.activateTab(unified.id)
            store.setActiveTab(tabId)
            store.focusGroup(wt, unified.groupId)
            store.setActiveTabType('terminal', wt)
            return true
          },
          { wt: worktreeId, tabId: terminalTabId }
        ),
      { timeout: 20_000, message: `Terminal tab "${terminalTabId}" missing from "${worktreeId}"` }
    )
    .toBe(true)
}

export async function waitForBrowserGuestReady(
  page: Page,
  browserTabId: string,
  browserPageId: string,
  expectedUrl: string
): Promise<number> {
  const selector = `[data-browser-overlay-tab-id="${browserTabId}"] webview`
  let guestWcId: number | null = null
  await expect
    .poll(
      async () => {
        const probe = await page.evaluate(
          async ({ sel, pageId }) => {
            const webview = document.querySelector<Electron.WebviewTag>(sel)
            if (!webview) {
              return { ready: false, url: null, wcId: null, registered: false }
            }
            try {
              const url = webview.getURL()
              const loading = webview.isLoading()
              const wcId = webview.getWebContentsId()
              const registered = await window.api.browser.isGuestRegistered({
                browserPageId: pageId,
                webContentsId: wcId
              })
              return { ready: !loading && registered, url, wcId, registered }
            } catch {
              return { ready: false, url: null, wcId: null, registered: false }
            }
          },
          { sel: selector, pageId: browserPageId }
        )
        if (probe.ready && probe.url === expectedUrl && typeof probe.wcId === 'number') {
          guestWcId = probe.wcId
          return true
        }
        return false
      },
      {
        timeout: 30_000,
        message: `Browser guest "${browserTabId}" did not finish loading "${expectedUrl}"`
      }
    )
    .toBe(true)
  return guestWcId!
}

export async function evalInBrowserGuest<T>(
  page: Page,
  browserTabId: string,
  expression: string
): Promise<T> {
  const selector = `[data-browser-overlay-tab-id="${browserTabId}"] webview`
  return page.evaluate(
    async ({ sel, expr }) => {
      const webview = document.querySelector<Electron.WebviewTag>(sel)
      if (!webview) {
        throw new Error(`Browser guest unavailable for selector ${sel}`)
      }
      // oxlint-disable-next-line typescript/consistent-type-assertions -- SAFETY: executeJavaScript returns unknown; caller supplies the expected JSON shape.
      return (await webview.executeJavaScript(expr, true)) as T
    },
    { sel: selector, expr: expression }
  )
}

export async function waitForStoreBrowserUrl(
  page: Page,
  browserTabId: string,
  expectedUrl: string
): Promise<void> {
  await expect
    .poll(
      () =>
        page.evaluate(
          ({ tabId, url }) => {
            const pages = window.__store?.getState().browserPagesByWorkspace[tabId] ?? []
            return pages.some((entry) => entry.url === url)
          },
          { tabId: browserTabId, url: expectedUrl }
        ),
      {
        timeout: 20_000,
        message: `Store browserPagesByWorkspace["${browserTabId}"] never recorded "${expectedUrl}"`
      }
    )
    .toBe(true)
}

export async function waitForWebContentsDestroyed(
  app: ElectronApplication,
  webContentsId: number
): Promise<void> {
  await expect
    .poll(
      () =>
        app.evaluate(({ webContents }, id) => {
          const target = webContents.fromId(id)
          return target == null || target.isDestroyed()
        }, webContentsId),
      {
        timeout: 20_000,
        message: `Old browser guest webContents ${webContentsId} was not disposed`
      }
    )
    .toBe(true)
}
