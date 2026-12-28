import { createHash } from 'node:crypto'
import nacl from 'tweetnacl'
import { WebSocketServer, type WebSocket } from 'ws'
import { DesktopMobileE2EEV2Session } from '../../src/main/runtime/rpc/mobile/e2ee/mobile-e2ee-v2-desktop-session'
import {
  isDevicePublicKeyB64,
  verifyDeviceProof
} from '../../src/shared/remote-runtime/pairing/device-key-proof'

const PORT = Number(process.env.PORT) || 6798
const DEVICE_KEY_TICKET = 'pair-device-key-ticket'
const EXCHANGE_TICKET = 'pair-exchange-ticket'
const acceptedTokens = new Set<string>(['v2-device-token', DEVICE_KEY_TICKET, EXCHANGE_TICKET])
const fixedSecret = Buffer.from(
  '000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f',
  'hex'
)
const keyPair = nacl.box.keyPair.fromSecretKey(new Uint8Array(fixedSecret))
const publicKeyB64 = Buffer.from(keyPair.publicKey).toString('base64')

const MOCK_INDEX_HTML = `<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover">
<title>AICloud Mock Shell</title>
<link rel="stylesheet" href="/app.css">
</head>
<body>
<main id="app">
  <header class="top">
    <p class="eyebrow">ORCA MOBILE WEB</p>
    <h1 id="title">Loading workspace</h1>
    <p class="sub" id="sub">Waiting for the shell handshake</p>
  </header>
  <section class="card" id="card">
    <div class="row"><span>Bridge</span><strong id="bridge-state">Connecting</strong></div>
    <div class="row"><span>Host</span><strong id="host-name">—</strong></div>
    <div class="row"><span>Route</span><strong id="route-name">—</strong></div>
    <div class="row"><span>Connection</span><strong id="connection-state">—</strong></div>
    <div class="row"><span>Build</span><strong id="build-id">—</strong></div>
    <div class="row"><span>Session</span><strong id="session-id">—</strong></div>
    <div class="row"><span>Layout</span><strong id="layout">—</strong></div>
    <div class="row"><span>Insets</span><strong id="insets">—</strong></div>
    <div class="row"><span>Keyboard</span><strong id="keyboard">—</strong></div>
    <div class="row"><span>Color scheme</span><strong id="scheme">—</strong></div>
    <div class="row"><span>Host status</span><strong id="status">—</strong></div>
  </section>
  <button id="claim" class="button" type="button">Claim back</button>
</main>
<script src="/app.js"></script>
</body>
</html>
`

const MOCK_APP_CSS = `:root { color-scheme: light; }
* { box-sizing: border-box; }
html, body { margin: 0; padding: 0; background: #ffffff; color: #1a1a1a; font-family: system-ui, sans-serif; }
body { min-height: 100vh; }
main { max-width: 720px; margin: 0 auto; padding: 32px 20px 40px; }
.eyebrow { margin: 0 0 8px; font-size: 11px; letter-spacing: 0.08em; text-transform: uppercase; font-weight: 600; color: #6b6b6b; }
h1 { margin: 0; font-size: 22px; line-height: 28px; }
.sub { margin: 6px 0 20px; font-size: 14px; line-height: 20px; color: #5f5f5f; }
.card { border: 1px solid #e2e2e2; border-radius: 16px; padding: 4px 16px; background: #fafafa; }
.row { display: flex; justify-content: space-between; gap: 16px; padding: 11px 0; border-bottom: 1px solid #ececec; font-size: 14px; }
.row:last-child { border-bottom: none; }
.row span { color: #6b6b6b; }
.row strong { font-weight: 600; text-align: right; word-break: break-all; }
.button { display: block; width: 100%; height: 44px; margin-top: 16px; border: 1px solid #d5d5d5; border-radius: 12px; background: #ffffff; color: #1a1a1a; font-size: 15px; font-weight: 600; }
body.dark { background: #111111; color: #f2f2f2; }
body.dark .eyebrow, body.dark .sub, body.dark .row span { color: #9a9a9a; }
body.dark .card { background: #1a1a1a; border-color: #2c2c2c; }
body.dark .row { border-bottom-color: #262626; }
body.dark .button { background: #222222; border-color: #333333; color: #f2f2f2; }
`

const MOCK_APP_JS = `(function () {
  var bridge = globalThis.orcaBridge;
  var app = document.getElementById('app');
  var fields = {
    bridge: document.getElementById('bridge-state'),
    host: document.getElementById('host-name'),
    route: document.getElementById('route-name'),
    connection: document.getElementById('connection-state'),
    build: document.getElementById('build-id'),
    session: document.getElementById('session-id'),
    layout: document.getElementById('layout'),
    insets: document.getElementById('insets'),
    keyboard: document.getElementById('keyboard'),
    scheme: document.getElementById('scheme'),
    status: document.getElementById('status')
  };
  var title = document.getElementById('title');
  var sub = document.getElementById('sub');
  var claimButton = document.getElementById('claim');
  var claiming = false;
  var init = null;

  function setText(node, value) {
    if (node) {
      node.textContent = value;
    }
  }

  function send(payload) {
    if (!bridge || typeof bridge.postMessage !== 'function') {
      return;
    }
    payload.v = 1;
    bridge.postMessage(JSON.stringify(payload));
  }

  function render() {
    if (!init) {
      return;
    }
    var host = init.host || {};
    var hostStatus = init.hostStatus || null;
    setText(title, host.personalName || host.name || host.id || 'Mock Host');
    setText(sub, 'Loaded from the host bundle' + (init.buildId ? ' · ' + String(init.buildId).slice(0, 12) : ''));
    setText(fields.bridge, 'Ready');
    setText(fields.host, host.name || host.id || '—');
    setText(fields.route, init.route && init.route.pathname ? init.route.pathname : '—');
    setText(fields.connection, init.connection && init.connection.state ? init.connection.state : '—');
    setText(fields.build, init.buildId ? String(init.buildId).slice(0, 16) : '—');
    setText(fields.session, init.sessionId ? String(init.sessionId).slice(0, 16) : '—');
    setText(fields.layout, init.ownsHostArea ? 'owns host area' : 'framed');
    var insets = init.safeAreaInsets || null;
    setText(fields.insets, insets ? [insets.top || 0, insets.right || 0, insets.bottom || 0, insets.left || 0].join(' / ') : '0 / 0 / 0 / 0');
    setText(fields.keyboard, String(init.keyboardInset || 0));
    setText(fields.scheme, init.colorScheme || 'light');
    setText(fields.status, hostStatus ? (hostStatus.appVersion || 'status') + ' · ' + ((hostStatus.capabilities || []).length + 1) + ' caps' : 'pending');
    if (init.colorScheme === 'dark') {
      document.body.classList.add('dark');
    } else {
      document.body.classList.remove('dark');
    }
  }

  if (bridge && typeof bridge.onmessage !== 'undefined') {
    bridge.onmessage = function (event) {
      var message = null;
      try {
        message = JSON.parse(event.data);
      } catch (error) {
        return;
      }
      if (!message || message.v !== 1) {
        return;
      }
      if (message.type === 'init') {
        init = message;
        render();
        send({ type: 'notify', name: 'painted' });
      }
    };
  }

  if (claimButton) {
    claimButton.addEventListener('click', function () {
      claiming = !claiming;
      claimButton.textContent = claiming ? 'Release back' : 'Claim back';
      send({ type: 'notify', name: 'back-claim', claimed: claiming });
    });
  }

  send({
    type: 'ready',
    storageKeys: ['orca-mock-key'],
    connectionPathFrames: true,
    appInactiveFrames: true,
    appResumedFrames: true,
    botItemLinks: true,
    relayedGroupRooms: true,
    workspacePeerRoutes: true,
    connectorReturnFrames: true
  });
  setText(fields.bridge, 'Sent ready');
})();
`

function sha256Hex(bytes: Buffer): string {
  return createHash('sha256').update(bytes).digest('hex')
}

const bundleAssetBytes = new Map<string, Buffer>()
const bundleAssets = [
  {
    path: 'app.css',
    contentType: 'text/css; charset=utf-8',
    bytes: Buffer.from(MOCK_APP_CSS, 'utf8')
  },
  {
    path: 'app.js',
    contentType: 'text/javascript; charset=utf-8',
    bytes: Buffer.from(MOCK_APP_JS, 'utf8')
  },
  {
    path: 'index.html',
    contentType: 'text/html; charset=utf-8',
    bytes: Buffer.from(MOCK_INDEX_HTML, 'utf8')
  }
]
  .sort((a, b) => (a.path < b.path ? -1 : a.path > b.path ? 1 : 0))
  .map((asset) => {
    bundleAssetBytes.set(asset.path, asset.bytes)
    return {
      path: asset.path,
      sha256: sha256Hex(asset.bytes),
      byteLength: asset.bytes.byteLength,
      contentType: asset.contentType
    }
  })
const bundleBuildId = sha256Hex(Buffer.from(JSON.stringify(bundleAssets), 'utf8'))
const BUNDLE_CHUNK_BYTES = 48 * 1024
const bundleManifest = {
  schemaVersion: 1,
  buildId: bundleBuildId,
  desktopVersion: '0.0.1-mock',
  minCompatibleRuntimeProtocolVersion: 1,
  runtimeProtocolVersion: 1,
  pageVersion: 8,
  entrypoint: 'index.html',
  totalBytes: bundleAssets.reduce((sum, asset) => sum + asset.byteLength, 0),
  assets: bundleAssets,
  routes: [
    {
      pathname: '/h/[hostId]',
      grants: ['navigate', 'storage', 'externalLink', 'haptics'],
      optionalGrants: ['native.store.rows', 'native.clipboard.write', 'native.clipboard.read'],
      canOwnHostArea: true,
      canOwnHostAreaAcrossLayouts: true
    }
  ]
}

const HOST_STATUS = {
  runtimeId: 'v2-mock-runtime',
  capabilities: ['pairing.device-key.v1', 'pairing.ticket-exchange.v1', 'mobileWeb.bundle.v1'],
  protocolVersion: 1,
  minCompatibleMobileVersion: 1,
  appVersion: '0.0.1-mock',
  floatingWorkspaceEnabled: false,
  hostPlatform: 'win32',
  terminalWindowsShell: null,
  machineName: 'Mock Workstation',
  hostMachine: { kind: 'desktop', model: 'Mock X1' },
  agentSessionsHidden: true,
  remoteUpdateSupport: { installMode: 'manual', automatic: false, reason: 'mock host' },
  hostDescriptor: { installationId: '11111111-1111-4111-8111-111111111111' },
  windowCount: 1,
  tabCount: 0,
  terminalCount: 0
}

const server = new WebSocketServer({ host: '127.0.0.1', port: PORT })
server.on('connection', (ws: WebSocket) => {
  console.log('[v2mock] connection')
  let session: DesktopMobileE2EEV2Session | null = null
  let authenticated = false
  let authenticatedToken = ''

  const fail = (code: number, reason: string) => {
    console.log('[v2mock] fail ' + code + ' ' + reason)
    try {
      ws.close(code, reason)
    } catch {}
  }
  const send = (sessionValue: DesktopMobileE2EEV2Session, payload: unknown) => {
    ws.send(sessionValue.sealText(JSON.stringify(payload)))
  }

  ws.on('message', (data: Buffer) => {
    const text = data.toString()
    if (!session) {
      let hello: unknown
      try {
        hello = JSON.parse(text)
      } catch {
        fail(4001, 'Invalid handshake')
        return
      }
      const created = DesktopMobileE2EEV2Session.create({
        hello,
        serverSecretKey: keyPair.secretKey,
        expectedContext: { transport: 'direct' }
      })
      if (!created) {
        fail(4001, 'Bad hello')
        return
      }
      session = created
      console.log('[v2mock] v2 ready transcript=' + session.transcriptHashB64)
      ws.send(JSON.stringify(session.ready))
      return
    }
    const activeSession = session
    const plaintext = activeSession.openText(text)
    if (plaintext === null) {
      fail(4003, 'Decrypt failed')
      return
    }
    console.log('[v2mock] plaintext ' + plaintext.slice(0, 300))
    if (!authenticated) {
      let auth: Record<string, unknown>
      try {
        auth = JSON.parse(plaintext)
      } catch {
        fail(4001, 'Bad auth')
        return
      }
      if (
        auth.type !== 'e2ee_auth' ||
        auth.v !== 2 ||
        auth.transcriptHashB64 !== activeSession.transcriptHashB64 ||
        typeof auth.deviceToken !== 'string' ||
        !acceptedTokens.has(auth.deviceToken)
      ) {
        send(activeSession, { type: 'e2ee_error', error: { code: 'unauthorized' } })
        fail(4001, 'Unauthorized')
        return
      }
      authenticated = true
      authenticatedToken = auth.deviceToken
      send(activeSession, {
        type: 'e2ee_authenticated',
        v: 2,
        transcriptHashB64: activeSession.transcriptHashB64
      })
      console.log('[v2mock] authenticated token=' + authenticatedToken.slice(0, 12))
      return
    }
    const request = JSON.parse(plaintext) as {
      id: string
      method: string
      params?: Record<string, unknown>
    }
    if (request.method === 'runtime.clientCapabilities.update') {
      send(activeSession, { id: request.id, ok: true, result: { accepted: true } })
    } else if (request.method === 'status.get') {
      send(activeSession, { id: request.id, ok: true, result: HOST_STATUS })
    } else if (request.method === 'mobileWeb.bundle.manifest') {
      console.log('[v2mock] bundle manifest build=' + bundleBuildId)
      send(activeSession, {
        id: request.id,
        ok: true,
        result: { manifest: bundleManifest, chunkBytes: BUNDLE_CHUNK_BYTES }
      })
    } else if (request.method === 'mobileWeb.bundle.chunk') {
      const params = request.params ?? {}
      const bytes = typeof params.path === 'string' ? bundleAssetBytes.get(params.path) : undefined
      const asset = bundleAssets.find((item) => item.path === params.path)
      const rawOffset = params.offset
      const offset = typeof rawOffset === 'number' && Number.isInteger(rawOffset) ? rawOffset : -1
      if (
        params.buildId !== bundleBuildId ||
        !bytes ||
        !asset ||
        offset < 0 ||
        offset > bytes.byteLength
      ) {
        console.log(
          '[v2mock] bundle chunk rejected build=' +
            String(params.buildId) +
            ' path=' +
            String(params.path) +
            ' offset=' +
            String(rawOffset)
        )
        send(activeSession, {
          id: request.id,
          ok: false,
          error: { code: 'invalid_params', message: 'Bad bundle chunk request' }
        })
        return
      }
      const slice = bytes.subarray(offset, offset + BUNDLE_CHUNK_BYTES)
      const eof = offset + slice.byteLength >= bytes.byteLength
      send(activeSession, {
        id: request.id,
        ok: true,
        result: {
          buildId: bundleBuildId,
          path: asset.path,
          offset,
          assetByteLength: bytes.byteLength,
          sha256: asset.sha256,
          eof,
          dataBase64: slice.toString('base64')
        }
      })
    } else if (request.method === 'pairing.registerDeviceKey') {
      const params = request.params ?? {}
      if (authenticatedToken === EXCHANGE_TICKET) {
        console.log('[v2mock] registerDeviceKey declined for exchange-only ticket')
        send(activeSession, {
          id: request.id,
          ok: false,
          error: {
            code: 'device_key_refused',
            message: 'this mock declines device keys for the exchange-only ticket'
          }
        })
        return
      }
      const verified =
        isDevicePublicKeyB64(params.devicePublicKeyB64) &&
        typeof params.deviceLabel === 'string' &&
        params.deviceLabel.length > 0 &&
        verifyDeviceProof({
          devicePublicKeyB64: params.devicePublicKeyB64,
          deviceProofB64: params.deviceProofB64,
          purpose: 'register',
          transcriptHashB64: activeSession.transcriptHashB64
        })
      if (!verified) {
        console.log('[v2mock] registerDeviceKey proof rejected')
        send(activeSession, {
          id: request.id,
          ok: false,
          error: { code: 'bad_auth', message: 'device proof did not verify' }
        })
        return
      }
      console.log(
        '[v2mock] registerDeviceKey verified key=' +
          String(params.devicePublicKeyB64) +
          ' label=' +
          params.deviceLabel
      )
      send(activeSession, { id: request.id, ok: true, result: { deviceId: 'mock-device-key-1' } })
    } else if (request.method === 'pairing.exchangeTicket') {
      const params = request.params ?? {}
      const newToken = params.deviceToken
      if (typeof newToken !== 'string' || !/^[0-9a-f]{48}$/.test(newToken)) {
        send(activeSession, {
          id: request.id,
          ok: false,
          error: { code: 'invalid_params', message: 'bad exchanged device token' }
        })
        return
      }
      acceptedTokens.add(newToken)
      console.log('[v2mock] exchangeTicket accepted token=' + newToken.slice(0, 12))
      send(activeSession, {
        id: request.id,
        ok: true,
        result: { deviceId: 'mock-exchange-device' }
      })
    } else {
      send(activeSession, {
        id: request.id,
        ok: false,
        error: { code: 'method_not_found', message: 'Unknown: ' + request.method }
      })
    }
  })
  ws.on('close', () => console.log('[v2mock] close'))
})

console.log('[v2mock] listening ws://127.0.0.1:' + PORT)
console.log('[v2mock] tokens ' + Array.from(acceptedTokens).join(','))
console.log('[v2mock] publicKey ' + publicKeyB64)
console.log('[v2mock] bundle build=' + bundleBuildId + ' bytes=' + bundleManifest.totalBytes)
