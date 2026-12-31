import { Configuration, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit'
import { window } from '@kit.ArkUI'

export default class EntryAbility extends UIAbility {
  onCreate(want: Want): void {
    this.receivedLink(want)
  }

  onNewWant(want: Want): void {
    this.receivedLink(want)
  }

  private receivedLink(want: Want): void {
    if (want.uri && /^imeteo:\/\/auth\/?\?/.test(want.uri) && want.uri.length <= 2048) {
      AppStorage.setOrCreate('accountReturn', want.uri)
      return
    }
    const notification = want.parameters?.['orcaPush']
    if (typeof notification === 'string' && notification.length <= 4096) {
      AppStorage.setOrCreate('orcaPushTap', notification)
    }
  }

  async onWindowStageCreate(stage: window.WindowStage): Promise<void> {
    const main = stage.getMainWindowSync()
    await main.setWindowLayoutFullScreen(true)
    await this.applySystemBarColors(main)
    await stage.loadContent('pages/Index')
  }

  onForeground(): void {
    AppStorage.setOrCreate('appForeground', true)
  }

  onBackground(): void {
    AppStorage.setOrCreate('appForeground', false)
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    void window.getLastWindow(this.context)
      .then((main) => this.applySystemBarColors(main, newConfig.colorMode))
      .catch(() => {})
  }

  private async applySystemBarColors(
    main: window.Window,
    mode?: ConfigurationConstant.ColorMode
  ): Promise<void> {
    const dark =
      (mode ?? this.context.config.colorMode) === ConfigurationConstant.ColorMode.COLOR_MODE_DARK
    const content = dark ? '#FFFFFF' : '#000000'
    await main.setWindowSystemBarProperties({
      statusBarContentColor: content,
      navigationBarContentColor: content
    })
  }
}
