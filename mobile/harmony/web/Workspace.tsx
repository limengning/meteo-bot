import { useEffect, useRef, useState } from 'react'
import { textForLocale } from './locale'
import type { Computer, ConnectionFailure } from './pairing'
import { openComputer, type StartupStage } from './session'

const startupLabels = {
  relay: textForLocale('正在连接中继…', 'Connecting to Relay…'),
  waiting: textForLocale('正在等待电脑接入中继…', 'Waiting for your computer to join Relay…'),
  handshaking: textForLocale('正在建立安全连接…', 'Establishing a secure connection…'),
  retrying: textForLocale('正在重试连接…', 'Retrying connection…'),
  checking: textForLocale('正在检查电脑状态…', 'Checking your computer’s status…'),
  loading: textForLocale('正在加载工作区…', 'Loading workspaces…')
}

export function Workspace({
  computer,
  leave,
  target
}: {
  computer: Computer
  leave: (failure?: ConnectionFailure) => void
  target?: { href: string }
}) {
  const [stage, setStage] = useState<StartupStage | null>('direct')
  const [notice, setNotice] = useState(false)
  const current = useRef<ReturnType<typeof openComputer> | null>(null)
  useEffect(() => {
    let timer: ReturnType<typeof setTimeout>
    const session = openComputer(computer, {
      progress: setStage,
      painted: () => setStage(null),
      leave,
      unsupported: () => {
        clearTimeout(timer)
        setNotice(true)
        timer = setTimeout(() => setNotice(false), 3000)
      }
    })
    current.current = session
    const back = () => {
      if (!session.back()) {
        leave()
      }
    }
    window.addEventListener('orca-back', back)
    return () => {
      clearTimeout(timer)
      window.removeEventListener('orca-back', back)
      session.close()
      current.current = null
    }
  }, [computer, leave])
  useEffect(() => {
    if (target) {
      current.current?.open(target.href)
    }
  }, [computer, target])
  if (stage) {
    return (
      <main>
        <p role="status">
          {stage === 'direct'
            ? textForLocale('正在连接', 'Connecting to') +
              ' ' +
              new URL(computer.endpoint).host +
              '…'
            : startupLabels[stage]}
        </p>
        <button className="quiet" onClick={() => leave()}>
          {textForLocale('取消', 'Cancel')}
        </button>
      </main>
    )
  }
  return notice ? (
    <p role="status" className="toast">
      {textForLocale('鸿蒙端暂不支持此操作', 'This action is unavailable on HarmonyOS')}
    </p>
  ) : null
}
