// Decides when an installed copy is brought up to date without a click: a runtime that follows its
// latest release retries hourly in memory; one kept at its pin keeps a record on disk.

import type {
  ManagedRuntimeInstallState,
  ManagedRuntimeOperation
} from '../../shared/agent-launch/installation/managed-runtime-install'
import {
  autoUpdateRecordFile,
  PinnedRuntimeAutoUpdate,
  type InstalledRelease,
  type InstallOutcome
} from './managed-runtime-auto-update'
import {
  runtimeReleaseId,
  type ManagedRuntime,
  type ManagedRuntimePin
} from './managed-runtime-release'
import { isFinalInstallFailure } from './managed-runtime-release-install'

const LATEST_RETRY_MS = 60 * 60_000
// An install nobody asked for keeps this much more free than one the user started: the old release
// stays until the next start (about 1.7 GB under the root on Linux), and the user's own work needs room.
const AUTOMATIC_FREE_SPACE_MARGIN_BYTES = 2 * 1024 ** 3

/** What an automatic install passes the installer. */
export type AutomaticInstallOptions = { automatic: true; firstInstall?: true }

/** What an install run carries about the automatic check. */
export type AutomaticRunFlags = {
  /** Started by the automatic check and not joined by the user's Update: the kill switch may stop it. */
  automatic?: true
  /** Its attempt was counted when the check took it. */
  counted?: true
  /** Installing the runtime's first Orca copy. */
  firstInstall?: true
  /** Stopped because automatic updates were turned off, not declined by the user. */
  stoppedBySwitch?: true
  /** Failed in a way that will recur, so no automatic attempt follows. */
  finalFailure?: true
  unwatch?: () => void
}

/** What the updater reads from, and starts installs on, in its installation. */
export type AutoUpdateHost = {
  enabled(): boolean
  busy(): boolean
  hostHasBuild?(): boolean
  /** Fresh status; `source` says whether new chats run Orca's copy. */
  status(): Promise<ManagedRuntimeInstallState>
  install(options?: AutomaticInstallOptions): ManagedRuntimeOperation
  /** Told when automatic updates are turned off; returns an unsubscribe. */
  watchEnabled?: (onDisabled: () => void) => () => void
  /** Clients re-read status: what it reports has changed without an operation changing. */
  changed(): void
}

export class ManagedRuntimeAutoUpdater {
  /** One attempt per release per hour, so a failing update isn't redownloaded on every use. */
  private lastLatest: { version: string; at: number } | null = null
  private readonly record: PinnedRuntimeAutoUpdate | null
  /** Whether this process has run its check; until then a due pinned update is still coming. */
  private checked = false
  private checking = false
  /** Whether status told clients an update is pending, so they left Update out. */
  private reportedPending = false

  constructor(
    private readonly runtime: ManagedRuntime,
    root: string,
    private readonly host: AutoUpdateHost
  ) {
    this.record =
      runtime.updatesToPin || runtime.installsByDefault
        ? new PinnedRuntimeAutoUpdate(autoUpdateRecordFile(root))
        : null
  }

  /** Bring Orca's own copy to the latest or pinned release, or install its default copy;
   *  touches no user's own, and updates only the copy new chats run. */
  async updateIfBehind(publishedRelease: () => Promise<boolean>): Promise<void> {
    const { runtime, host, record, reportedPending } = this
    if (this.checking) {
      return
    }
    this.checking = true
    this.checked = true
    this.reportedPending = false
    let started = false
    let before: { pin: ManagedRuntimePin | null; hostHasBuild: boolean | undefined } | null = null
    try {
      if ((!runtime.refreshPin && !record) || host.busy() || !host.enabled()) {
        return
      }
      const firstInstall = await this.firstInstallCandidate()
      if (host.busy() || !host.enabled()) {
        return
      }
      // Nothing installed has nothing to update, so the latest release isn't looked up.
      if (!firstInstall && !(await publishedRelease())) {
        return
      }
      if (runtime.refreshPin) {
        before = { pin: runtime.pin(), hostHasBuild: host.hostHasBuild?.() }
        if (!(await this.refreshLatest()) || host.busy() || !host.enabled()) {
          return
        }
      }
      started = await this.installIfBehind()
    } finally {
      this.checking = false
      // A check that installs publishes its operation and the newly known release together.
      if (!started) {
        const pin = before ? runtime.pin() : null
        if (
          reportedPending ||
          (before &&
            (!samePin(before.pin, pin) ||
              (pin === null && before.hostHasBuild !== host.hostHasBuild?.())))
        ) {
          host.changed()
        }
      }
    }
  }

  /** Whether Orca should install its first copy unasked: absent both here and on the user's host. */
  private async firstInstallCandidate(): Promise<boolean> {
    const { runtime, host, record } = this
    if (!runtime.installsByDefault) {
      return false
    }
    const state = await host.status()
    return (
      state.available &&
      state.source === null &&
      state.installedVersion === null &&
      (await record?.defaultInstallIsDeclined()) !== true
    )
  }

  /** Whether it started an install. */
  private async installIfBehind(): Promise<boolean> {
    const { runtime, host, record } = this
    const state = await host.status()
    if (!state.available || state.version === null || host.busy() || !host.enabled()) {
      return false
    }
    if (runtime.installsByDefault && state.source === null && state.installedVersion === null) {
      const pin = runtime.pin()
      if (
        !pin ||
        !record ||
        !(await record.takeFirstInstall(pin)) ||
        host.busy() ||
        !host.enabled()
      ) {
        return false
      }
      host.install({ automatic: true, firstInstall: true })
      return true
    }
    if (state.source !== 'managed' || state.installedVersion === null || state.installedCurrent) {
      return false
    }
    if (runtime.updatesToPin) {
      const pin = runtime.pin()
      if (!pin || !record || !(await record.take(pin, state)) || host.busy() || !host.enabled()) {
        return false
      }
      host.install({ automatic: true })
      return true
    }
    const last = this.lastLatest
    if (last?.version === state.version && Date.now() - last.at < LATEST_RETRY_MS) {
      return false
    }
    this.lastLatest = { version: state.version, at: Date.now() }
    host.install({ automatic: true })
    return true
  }

  private async refreshLatest(): Promise<boolean> {
    const controller = new AbortController()
    const unwatch = this.host.watchEnabled?.(() => controller.abort())
    try {
      await this.runtime.refreshPin?.(controller.signal)
    } catch (error) {
      if (!controller.signal.aborted) {
        console.warn(`[managed-runtime] ${this.runtime.label} latest release unknown:`, error)
      }
    } finally {
      unwatch?.()
    }
    return !controller.signal.aborted
  }

  /** Whether clients may leave Update out: this process's check is still to run and will fetch the pin. */
  async pending(
    state: Pick<ManagedRuntimeInstallState, 'source'> & InstalledRelease
  ): Promise<boolean> {
    const pending =
      !this.checked &&
      this.runtime.updatesToPin === true &&
      this.host.enabled() &&
      state.source === 'managed' &&
      (await this.record?.firstAttemptDue(this.runtime.pin(), state)) === true
    // Read again: the check may have run while the record was read.
    this.reportedPending ||= pending && !this.checked
    return pending && !this.checked
  }

  /** Marks a run the check started, and watches the kill switch while it runs. */
  adopt(
    run: AutomaticRunFlags,
    options: AutomaticInstallOptions | undefined,
    stop: () => void
  ): void {
    if (options?.automatic) {
      run.automatic = true
      run.counted = true
      if (options.firstInstall) {
        run.firstInstall = true
      }
      run.unwatch = this.host.watchEnabled?.(stop)
    }
  }

  /** Stops a run the check started that hasn't published its release; the user's own runs go on. */
  stop(
    run: (AutomaticRunFlags & { committed: boolean; controller: AbortController }) | null
  ): void {
    if (run?.automatic && !run.committed) {
      run.stoppedBySwitch = true
      run.controller.abort()
    }
  }

  /** The user's Update joined this run: it is theirs now, so the kill switch leaves it alone. */
  joined(run: AutomaticRunFlags, options: AutomaticInstallOptions | undefined): void {
    if (!options?.automatic && run.automatic) {
      run.automatic = undefined
      run.unwatch?.()
      run.unwatch = undefined
    }
  }

  /** What an automatic install passes the installer. */
  installOptions(run: AutomaticRunFlags): { automaticFreeSpaceMarginBytes?: number } {
    return run.counted && (this.runtime.updatesToPin || run.firstInstall)
      ? { automaticFreeSpaceMarginBytes: AUTOMATIC_FREE_SPACE_MARGIN_BYTES }
      : {}
  }

  failed(run: AutomaticRunFlags, error: unknown): void {
    run.finalFailure = isFinalInstallFailure(error) || undefined
  }

  /** Records how a run ended, before the outcome is published, so a status read it prompts sees it;
   *  also for a run whose outcome is never published because another install replaced it. */
  ended(
    run: AutomaticRunFlags,
    kind: ManagedRuntimeOperation['kind'],
    phase: ManagedRuntimeOperation['phase']
  ): Promise<void> {
    run.unwatch?.()
    run.unwatch = undefined
    if (!this.runtime.updatesToPin && run.stoppedBySwitch) {
      this.lastLatest = null
    }
    const outcome: InstallOutcome = {
      kind,
      phase,
      automatic: run.counted === true,
      stoppedBySwitch: run.stoppedBySwitch === true,
      finalFailure: run.finalFailure === true,
      ...(run.firstInstall && { firstInstall: true })
    }
    return (this.runtime.updatesToPin || run.firstInstall) && this.record
      ? this.record.settled(this.runtime.pin(), outcome)
      : Promise.resolve()
  }

  /** Removing Orca's copy: pinned records forget retries while default installs stay declined. */
  removed(): Promise<void> {
    if (!this.record) {
      return Promise.resolve()
    }
    return this.runtime.installsByDefault
      ? this.record.declineDefault(this.runtime.pin())
      : this.record.forget()
  }

  /** A failed update says the older copy is still the one in use, so it doesn't read as broken. */
  failureText(text: string, before: InstalledRelease | null): string {
    const pin = this.runtime.pin()
    const kept =
      this.runtime.updatesToPin && before && !before.installedCurrent
        ? before.installedVersion
        : null
    return pin && kept
      ? `Couldn't update to ${pin.version}, so ${kept} is still in use. ${text}`
      : text
  }
}

function samePin(left: ManagedRuntimePin | null, right: ManagedRuntimePin | null): boolean {
  return (
    left === right ||
    (left !== null &&
      right !== null &&
      left.version === right.version &&
      left.archiveBytes === right.archiveBytes &&
      runtimeReleaseId(left) === runtimeReleaseId(right))
  )
}
