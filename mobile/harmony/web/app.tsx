import { createRoot } from 'react-dom/client'
import { formatHostKeyFingerprint } from '../../src/pairing/pairing-peer-identity'
import { paletteForScheme, radii, type as typography } from '../../src/theme/mobile-theme'
import { PAIRING_INPUT_MAX_CHARACTERS } from '../../../src/shared/remote-runtime/pairing/mobile-pairing-protocol-limits'
import { BridgeSafeAreaInsetsSchema } from '../../src/mobile-web-shell/bridge/page-geometry/bridge-safe-area-insets'
import { computerNamespace } from './device-state'
import { chinese, textForLocale as t } from './locale'
import { native, onInsets, type Insets } from './native'
import { pushOptedIn } from './push'
import { useHarmonyShell } from './use-harmony-shell'
import { Workspace } from './Workspace'

const errors = {
  invalid: t(
    '请使用 imeteo 桌面端「移动端」中的有效配对码。',
    'Use a current pairing code from Mobile in imeteo settings.'
  ),
  unreachable: t(
    '无法连接电脑。请确认手机联网且电脑上的 imeteo 正在运行。',
    'Check that your phone is online and imeteo is running on your computer.'
  ),
  incompatible: t(
    '协议版本不兼容，请更新电脑和手机上的 imeteo。',
    'Update imeteo on your computer and phone to compatible versions.'
  ),
  refused: t(
    '电脑拒绝了连接，请重新登录或重新配对。',
    'Your computer refused the connection. Sign in again or pair with a new code.'
  ),
  storage: t(
    '无法访问系统凭据，请解锁设备后重试。',
    'Could not access saved credentials. Unlock your device and try again.'
  ),
  page: t('工作区加载失败，请重新连接。', 'Could not load the workspace. Reconnect to try again.'),
  scan: t('扫码失败，请重试或粘贴配对码。', 'Could not scan. Try again or paste a pairing code.'),
  account: t(
    '无法登录 imeteo，请检查网络后重试。',
    'Could not sign in to imeteo. Check your connection and try again.'
  ),
  update: t('无法检查更新，请稍后再试。', 'Could not check for updates. Try again later.')
}

function App() {
  const {
    screen,
    busy,
    failure,
    computers,
    savedAccount,
    currentComputer,
    candidate,
    code,
    target,
    pushResult,
    account,
    accountLoading,
    discovery,
    latest,
    actions
  } = useHarmonyShell()

  if (screen === 'workspace' && currentComputer) {
    return (
      <Workspace
        key={computerNamespace(currentComputer)}
        computer={currentComputer}
        leave={actions.leaveWorkspace}
        target={target}
      />
    )
  }
  const cancel = (
    <button className="quiet" onClick={() => actions.home()}>
      {t('取消', 'Cancel')}
    </button>
  )
  return (
    <main>
      <img src="/orca.png" alt="" width="64" height="64" style={{ borderRadius: radii.surface }} />
      <h1 style={{ ...typography.pageTitle, lineHeight: typography.pageTitle.lineHeight + 'px' }}>
        {screen === 'confirm'
          ? t('确认配对', 'Confirm pairing')
          : screen === 'forget'
            ? t('移除电脑？', 'Forget computer?')
            : screen === 'notifications'
              ? t('通知', 'Notifications')
              : 'imeteo'}
      </h1>
      <fieldset disabled={busy}>
        {screen === 'home' && (
          <>
            {account?.account ? (
              <>
                <p>{account.account.email}</p>
                <h2>{t('我的设备', 'My devices')}</h2>
                {discovery?.listUnavailable ? (
                  <p role="status">
                    {t(
                      '暂时无法获取设备列表，稍后会自动重试。',
                      'Could not load your devices. Trying again shortly.'
                    )}
                  </p>
                ) : discovery?.computers === undefined ? (
                  <p role="status">{t('正在查找设备…', 'Looking for your devices…')}</p>
                ) : (
                  !discovery.computers?.length && (
                    <p>
                      {t(
                        '在电脑上登录同一账号，设备会自动显示。',
                        'Sign in on your computer with the same account to discover it here.'
                      )}
                    </p>
                  )
                )}
                <ul className="computers" aria-label={t('我的设备', 'My devices')}>
                  {discovery?.computers?.map((computer) => {
                    const saved = savedAccount?.computers.find(
                      ({ publicKeyB64 }) => publicKeyB64 === computer.publicKey
                    )
                    return (
                      <li key={computer.computerId}>
                        <button
                          disabled={!savedAccount || !computer.online || !!computer.unavailable}
                          onClick={() => void actions.connectAccountComputer(computer)}
                        >
                          {computer.name} {computer.online ? '' : t('（离线）', ' (offline)')}
                        </button>
                        {saved && (
                          <button
                            className="quiet"
                            aria-label={t('通知设置：', 'Notifications for ') + computer.name}
                            onClick={() => actions.showComputerSetting(saved, 'notifications')}
                          >
                            {t('通知', 'Notifications')}
                          </button>
                        )}
                      </li>
                    )
                  })}
                </ul>
                <button className="quiet" onClick={actions.signOut}>
                  {t('退出登录', 'Sign out')}
                </button>
              </>
            ) : (
              <button className="primary" disabled={accountLoading} onClick={actions.signIn}>
                {t('登录 imeteo 官网账号', 'Sign in to imeteo')}
              </button>
            )}
            {computers.length ? (
              <>
                <h2>{t('已配对电脑', 'Paired computers')}</h2>
                <ul className="computers" aria-label={t('已配对电脑', 'Paired computers')}>
                  {computers.map((computer) => {
                    const address = new URL(computer.endpoint).host
                    return (
                      <li key={computer.id}>
                        <button onClick={() => void actions.reconnect(computer)}>{address}</button>
                        <button
                          className="quiet"
                          aria-label={t('通知设置：', 'Notifications for ') + address}
                          onClick={() => actions.showComputerSetting(computer, 'notifications')}
                        >
                          {t('通知', 'Notifications')}
                        </button>
                        <button
                          className="quiet"
                          aria-label={t('移除电脑：', 'Forget computer ') + address}
                          onClick={() => actions.showComputerSetting(computer, 'forget')}
                        >
                          {t('移除', 'Forget')}
                        </button>
                      </li>
                    )
                  })}
                </ul>
              </>
            ) : (
              <p>
                {t(
                  '也可以在电脑上的 imeteo「设置 → 移动端」获取配对码。',
                  'You can also get a pairing code from Settings → Mobile on your computer.'
                )}
              </p>
            )}
            <button onClick={actions.scan}>{t('扫描二维码', 'Scan QR code')}</button>
            <button onClick={actions.showPaste}>{t('粘贴配对码', 'Paste pairing code')}</button>
            {latest ? (
              <button onClick={actions.downloadUpdate}>
                {t('获取新版 ', 'Get version ')}
                {latest}
              </button>
            ) : (
              <button className="quiet" onClick={actions.checkUpdate}>
                {t('检查更新', 'Check for updates')}
              </button>
            )}
            {latest === null && <p role="status">{t('暂无可用更新', 'No update available')}</p>}
          </>
        )}
        {screen === 'paste' && (
          <>
            <label htmlFor="code">{t('配对码或配对链接', 'Pairing code or link')}</label>
            <input
              id="code"
              type="password"
              autoComplete="off"
              maxLength={PAIRING_INPUT_MAX_CHARACTERS}
              value={code}
              onChange={(event) => actions.setCode(event.target.value)}
            />
            <button
              className="primary"
              disabled={!code.trim()}
              onClick={() => actions.confirm(code)}
            >
              {t('继续', 'Continue')}
            </button>
            {cancel}
          </>
        )}
        {screen === 'confirm' && candidate && (
          <>
            <p>{new URL(candidate.endpoint).host}</p>
            <code>{formatHostKeyFingerprint(candidate.publicKeyB64)}</code>
            {computers.some(({ id }) => id === candidate.id) && (
              <p>{t('这将更新这台电脑的配对。', 'This updates the pairing for this computer.')}</p>
            )}
            <button className="primary" onClick={() => void actions.accept(candidate)}>
              {busy ? t('正在配对…', 'Pairing…') : t('配对并连接', 'Pair and connect')}
            </button>
            {cancel}
          </>
        )}
        {screen === 'forget' && currentComputer && (
          <>
            <p>{new URL(currentComputer.endpoint).host}</p>
            <p>{t('移除后需要重新配对。', 'You will need a new pairing code to reconnect.')}</p>
            <button onClick={actions.forget}>{t('移除', 'Forget')}</button>
            {cancel}
          </>
        )}
        {screen === 'notifications' && currentComputer && (
          <>
            <p>
              {discovery?.computers?.find(
                ({ publicKey }) =>
                  currentComputer.openedBy && publicKey === currentComputer.publicKeyB64
              )?.name ?? new URL(currentComputer.endpoint).host}
            </p>
            <p>
              {t(
                '通过华为推送接收这台电脑的任务提醒。',
                'Receive task alerts from this computer through Huawei Push Kit.'
              )}
            </p>
            <button onClick={() => void actions.updatePush(currentComputer)}>
              {pushOptedIn(currentComputer)
                ? t('关闭推送', 'Disable push')
                : t('开启推送', 'Enable push')}
            </button>
            {pushResult && <p role="status">{pushResult}</p>}
            {cancel}
          </>
        )}
      </fieldset>
      {actions.cancelConnection && (
        <button className="quiet" onClick={actions.cancelConnection}>
          {t('取消连接', 'Cancel connection')}
        </button>
      )}
      {(failure || account?.lastProblem) && <p role="alert">{errors[failure ?? 'account']}</p>}
    </main>
  )
}

const dark = matchMedia('(prefers-color-scheme: dark)')
function applyTheme(): void {
  const scheme = dark.matches ? 'dark' : 'light'
  const palette = paletteForScheme(scheme)
  const style = document.body.style
  style.colorScheme = scheme
  style.backgroundColor = palette.bgBase
  style.color = palette.textPrimary
  style.fontSize = typography.body.fontSize + 'px'
  style.lineHeight = typography.body.lineHeight + 'px'
  style.setProperty('--bg', palette.bgBase)
  style.setProperty('--panel', palette.bgPanel)
  style.setProperty('--primary', palette.surfaceBright)
  style.setProperty('--muted', palette.textSecondary)
  style.setProperty('--border', palette.borderSubtle)
  style.setProperty('--error', palette.statusRed)
  style.setProperty('--radius', radii.control + 'px')
}
function applyInsets(insets: Insets): void {
  const style = document.documentElement.style
  style.setProperty('--safe-top', insets.top + 'px')
  style.setProperty('--safe-right', insets.right + 'px')
  style.setProperty('--safe-bottom', insets.bottom + 'px')
  style.setProperty('--safe-left', insets.left + 'px')
}
document.documentElement.lang = chinese ? 'zh-Hans' : 'en'
applyTheme()
dark.addEventListener('change', applyTheme)
void native('insets')
  .then((value) => {
    const parsed = BridgeSafeAreaInsetsSchema.safeParse(JSON.parse(value))
    if (parsed.success) {
      applyInsets(parsed.data)
    }
  })
  .catch(() => {})
onInsets(applyInsets)
createRoot(document.getElementById('root')!).render(<App />)
