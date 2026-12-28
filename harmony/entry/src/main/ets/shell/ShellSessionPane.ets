import { HostShellController, ShellBinding, WebShellSession } from './WebShellSession';
import { ShellWebView } from './ShellWebView';
import { ShellState, ShellVerdict } from './WebShellModel';
import { OrcaTheme, themeFor } from '../ui/OrcaTheme';
import {
  failureMessage,
  formatMegabytes,
  isRetryableFailure,
  openFailureDetail,
  openingLabel,
  wallContent
} from '../ui/ShellPresentation';

@Component
export struct ShellSessionPane {
  session: WebShellSession | null = null;
  controller: HostShellController | null = null;
  @State private paneRevision: number = 0;
  @Prop dark: boolean = false;
  @Prop safeTop: number = 0;
  @Prop safeBottom: number = 0;
  @Prop hostTitle: string = '';
  onBack: () => void = (): void => {
  };
  onRetry: () => void = (): void => {
  };
  onDiagnostics: () => void = (): void => {
  };

  private lightTheme: OrcaTheme = themeFor(false);
  private darkTheme: OrcaTheme = themeFor(true);
  private readonly onControllerChanged: () => void = (): void => {
    this.paneRevision++;
  };

  aboutToAppear(): void {
    if (this.controller !== null) {
      this.controller.addChangeListener(this.onControllerChanged);
    }
  }

  aboutToDisappear(): void {
    if (this.controller !== null) {
      this.controller.removeChangeListener(this.onControllerChanged);
    }
  }

  private pal(): OrcaTheme {
    return this.dark ? this.darkTheme : this.lightTheme;
  }

  private live(): boolean {
    // Ties builder reads to controller changes so partial updates re-evaluate them.
    return this.paneRevision >= 0;
  }

  private hasSession(): boolean {
    return this.live() && this.session !== null;
  }

  private isReadySession(): boolean {
    return this.live() && this.session !== null && this.session.isReady();
  }

  private state(): ShellState {
    const session = this.live() ? this.session : null;
    return session === null ? new ShellState() : session.getState();
  }

  private stateKind(): string {
    return this.state().kind;
  }

  private stateReason(): string {
    return this.state().reason;
  }

  private stateDetail(): string {
    const detail = this.state().detail;
    return detail === null ? '' : detail;
  }

  private isWaiting(): boolean {
    const kind = this.stateKind();
    return kind === 'checking' || kind === 'fetching' || kind === 'activating';
  }

  private isFetching(): boolean {
    return this.stateKind() === 'fetching';
  }

  private retryAllowed(): boolean {
    const kind = this.stateKind();
    if (kind === 'offline') {
      return true;
    }
    if (kind === 'failed') {
      return isRetryableFailure(this.stateReason());
    }
    return false;
  }

  private downloadFraction(): number {
    const session = this.live() ? this.session : null;
    if (session === null) {
      return 0;
    }
    const fraction = session.downloadFraction();
    if (fraction < 0) {
      return 0;
    }
    return fraction > 1 ? 1 : fraction;
  }

  private progressWidth(): number {
    return 180 * this.downloadFraction();
  }

  private fetchCaption(): string {
    const state = this.state();
    const progress = formatMegabytes(state.receivedBytes) + ' of ' +
      formatMegabytes(state.totalBytes) + ' MB';
    if (this.hostTitle.length > 0) {
      return 'from ' + this.hostTitle + ' · ' + progress;
    }
    return progress;
  }

  private waitingLabel(): string {
    if (this.stateKind() === 'activating') {
      const session = this.session;
      return session === null ? 'Opening workspace' : openingLabel(session);
    }
    return 'Checking host';
  }

  private failureDetailText(): string {
    const detail = openFailureDetail(this.state());
    return detail === null ? '' : detail;
  }

  private routeUnavailableMessage(): string {
    if (this.hostTitle.length > 0) {
      return 'This screen needs a newer AICloud on your phone or on ' + this.hostTitle + '.';
    }
    return 'This screen needs a newer AICloud.';
  }

  private wallVerdict(): ShellVerdict {
    const verdict = this.state().verdict;
    return verdict === null ? new ShellVerdict() : verdict;
  }

  private wallTitle(): string {
    return wallContent(this.wallVerdict()).title;
  }

  private wallBody(): string {
    return wallContent(this.wallVerdict()).body;
  }

  private wallRecoveryNote(): string {
    return wallContent(this.wallVerdict()).recoveryNote;
  }

  private hasBanner(): boolean {
    const session = this.live() ? this.session : null;
    return session !== null && session.banner() !== null;
  }

  private bannerMessage(): string {
    const session = this.live() ? this.session : null;
    if (session === null) {
      return '';
    }
    const banner = session.banner();
    return banner === null ? '' : banner.message;
  }

  private dismissBanner(): void {
    const session = this.session;
    if (session !== null) {
      session.dismissBanner();
    }
  }

  private readyBindings(): ShellBinding[] {
    const session = this.live() ? this.session : null;
    if (session === null || !session.isReady()) {
      return [];
    }
    const binding = session.getBinding();
    if (binding === null || binding.disposed) {
      return [];
    }
    return [binding];
  }

  private showPageCover(): boolean {
    const session = this.live() ? this.session : null;
    if (session === null || !session.isReady()) {
      return false;
    }
    const frame = session.pageFrame();
    return frame !== 'painted';
  }

  private coverLabel(): string {
    const session = this.live() ? this.session : null;
    return session === null ? 'Opening workspace' : openingLabel(session);
  }

  @Builder
  BackButton() {
    Stack() {
      SymbolGlyph($r('sys.symbol.chevron_left'))
        .fontSize(24)
        .fontColor([this.pal().foreground])
    }
    .width(44)
    .height(44)
    .onClick(() => {
      this.onBack();
    })
    .accessibilityText('Back')
  }

  @Builder
  HeaderBar() {
    Column() {
      Blank()
        .height(this.safeTop)
      Row() {
        this.BackButton()
        Text(this.hostTitle)
          .fontSize(17)
          .lineHeight(21)
          .fontWeight(600)
          .fontColor(this.pal().foreground)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .textAlign(TextAlign.Center)
          .layoutWeight(1)
        Blank()
          .width(44)
          .height(44)
      }
      .width('100%')
      .height(52)
      .padding({ left: 4, right: 4 })
      .alignItems(VerticalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  WaitingBody() {
    Column() {
      if (this.isFetching()) {
        Stack({ alignContent: Alignment.Center }) {
          Stack({ alignContent: Alignment.Start }) {
            Stack()
              .width(180)
              .height(4)
              .borderRadius(2)
              .backgroundColor(this.pal().raised)
            Stack()
              .width(this.progressWidth())
              .height(4)
              .borderRadius(2)
              .backgroundColor(this.pal().textSecondary)
          }
          .width(180)
          .height(4)
          .clip(true)
        }
        .width(180)
        .height(20)
      } else {
        LoadingProgress()
          .width(20)
          .height(20)
          .color(this.pal().textSecondary)
      }
      Text(this.isFetching() ? 'Downloading the latest app' : this.waitingLabel())
        .fontSize(15)
        .lineHeight(21)
        .fontColor(this.pal().textSecondary)
        .textAlign(TextAlign.Center)
        .margin({ top: 12 })
      if (this.isFetching()) {
        Text(this.fetchCaption())
          .fontSize(13)
          .lineHeight(17)
          .fontColor(this.pal().textMuted)
          .textAlign(TextAlign.Center)
          .margin({ top: 8 })
      }
    }
    .width('100%')
    .padding({ left: 24, right: 24 })
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  RetryButton() {
    Row() {
      Text('Try again')
        .fontSize(15)
        .fontWeight(600)
        .fontColor(this.pal().foreground)
    }
    .height(44)
    .padding({ left: 16, right: 16 })
    .borderRadius(12)
    .backgroundColor(this.pal().raised)
    .border({ width: 1, color: this.pal().borderSubtle })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onRetry();
    })
  }

  @Builder
  DiagnosticsButton() {
    Row() {
      Text('Diagnostics')
        .fontSize(15)
        .fontWeight(600)
        .fontColor(this.pal().textSecondary)
    }
    .height(44)
    .padding({ left: 16, right: 16 })
    .borderRadius(12)
    .border({ width: 1, color: this.pal().borderSubtle })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      this.onDiagnostics();
    })
  }

  @Builder
  ActionRow() {
    Row({ space: 8 }) {
      if (this.retryAllowed()) {
        this.RetryButton()
      }
      this.DiagnosticsButton()
    }
    .margin({ top: 16 })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  OfflineBody() {
    Column() {
      SymbolGlyph($r('sys.symbol.wifi_slash'))
        .fontSize(24)
        .fontColor([this.pal().textMuted])
        .margin({ bottom: 12 })
      Text('Connect to this host to download the latest app')
        .fontSize(15)
        .lineHeight(21)
        .fontWeight(600)
        .fontColor(this.pal().foreground)
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 320 })
      this.ActionRow()
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 24, right: 24, bottom: this.safeBottom })
  }

  @Builder
  FailedBody() {
    Column() {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
        .fontSize(24)
        .fontColor([this.pal().textMuted])
        .margin({ bottom: 12 })
      Text(failureMessage(this.stateReason()))
        .fontSize(15)
        .lineHeight(21)
        .fontWeight(600)
        .fontColor(this.pal().foreground)
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 320 })
        .margin({ bottom: 4 })
      if (this.failureDetailText().length > 0) {
        Text(this.failureDetailText())
          .fontSize(15)
          .lineHeight(20)
          .fontColor(this.pal().textSecondary)
          .textAlign(TextAlign.Center)
          .constraintSize({ maxWidth: 320 })
          .margin({ top: 4 })
      }
      if (this.stateDetail().length > 0) {
        Text(this.stateDetail())
          .fontSize(13)
          .lineHeight(17)
          .fontFamily('monospace')
          .fontColor(this.pal().textMuted)
          .textAlign(TextAlign.Center)
          .maxLines(3)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .copyOption(CopyOptions.LocalDevice)
          .constraintSize({ maxWidth: 320 })
          .padding({ top: 8, bottom: 8, left: 12, right: 12 })
          .margin({ top: 12 })
          .backgroundColor(this.pal().panel)
          .borderRadius(12)
          .border({ width: 1, color: this.pal().borderSubtle })
      }
      this.ActionRow()
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 24, right: 24, bottom: this.safeBottom })
  }

  @Builder
  RouteUnavailableBody() {
    Column() {
      SymbolGlyph($r('sys.symbol.exclamationmark_circle'))
        .fontSize(28)
        .fontColor([this.pal().textMuted])
        .margin({ bottom: 12 })
      Text('Update AICloud')
        .fontSize(18)
        .lineHeight(23)
        .fontWeight(600)
        .fontColor(this.pal().foreground)
        .textAlign(TextAlign.Center)
      Text(this.routeUnavailableMessage())
        .fontSize(16)
        .lineHeight(21)
        .fontColor(this.pal().textSecondary)
        .textAlign(TextAlign.Center)
        .constraintSize({ maxWidth: 280 })
        .margin({ top: 6 })
      Stack() {
        Row() {
          Text('Back')
            .fontSize(13)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
        }
        .height(32)
        .padding({ left: 14, right: 14 })
        .borderRadius(12)
        .backgroundColor(this.pal().raised)
        .border({ width: 1, color: this.pal().borderSubtle })
        .alignItems(VerticalAlign.Center)
      }
      .height(44)
      .margin({ top: 12 })
      .onClick(() => {
        this.onBack();
      })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 24, right: 24, bottom: this.safeBottom })
  }

  @Builder
  WallBody() {
    Column() {
      Column() {
        Text(this.wallTitle())
          .fontSize(19)
          .lineHeight(25)
          .fontWeight(700)
          .fontColor(this.pal().foreground)
          .margin({ bottom: 8 })
        Text(this.wallBody())
          .fontSize(15)
          .lineHeight(20)
          .fontColor(this.pal().textSecondary)
          .margin({ bottom: 16 })
        Row() {
          Text('Back to hosts')
            .fontSize(15)
            .fontWeight(600)
            .fontColor(this.pal().foreground)
        }
        .width('100%')
        .height(44)
        .borderRadius(12)
        .backgroundColor(this.pal().raised)
        .justifyContent(FlexAlign.Center)
        .alignItems(VerticalAlign.Center)
        .onClick(() => {
          this.onBack();
        })
        Text(this.wallRecoveryNote())
          .fontSize(13)
          .lineHeight(17)
          .fontColor(this.pal().textMuted)
          .margin({ top: 12 })
      }
      .width('100%')
      .constraintSize({ maxWidth: 400 })
      .padding(16)
      .backgroundColor(this.pal().panel)
      .borderRadius(16)
      .border({ width: 1, color: this.pal().borderSubtle })
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .padding({ left: 16, right: 16, bottom: this.safeBottom })
  }

  @Builder
  WaitingPane() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.WaitingBody()
      }
      .width('100%')
      .height('100%')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      Stack() {
        this.BackButton()
      }
      .position({ x: 12, y: this.safeTop + 8 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().background)
  }

  @Builder
  StatePane() {
    if (this.stateKind() === 'route-unavailable') {
      Column() {
        this.RouteUnavailableBody()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.pal().background)
    } else if (this.stateKind() === 'wall') {
      Column() {
        this.WallBody()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.pal().background)
    } else if (this.isWaiting()) {
      this.WaitingPane()
    } else {
      Column() {
        this.HeaderBar()
        if (this.stateKind() === 'offline') {
          this.OfflineBody()
        } else {
          this.FailedBody()
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.pal().background)
    }
  }

  @Builder
  BannerRow() {
    Row() {
      Text(this.bannerMessage())
        .fontSize(14)
        .lineHeight(19)
        .fontColor(this.pal().textSecondary)
        .layoutWeight(1)
      Stack() {
        SymbolGlyph($r('sys.symbol.xmark'))
          .fontSize(16)
          .fontColor([this.pal().textMuted])
      }
      .width(44)
      .height(44)
      .onClick(() => {
        this.dismissBanner();
      })
      .accessibilityText('Dismiss notice')
    }
    .width('100%')
    .constraintSize({ minHeight: 44 })
    .padding({ left: 16, right: 2 })
    .alignItems(VerticalAlign.Center)
    .backgroundColor(this.pal().panel)
    .borderWidth({ bottom: 1 })
    .borderColor({ bottom: this.pal().statusRed })
  }

  @Builder
  ReadyPane() {
    Stack() {
      Column() {
        if (this.hasBanner()) {
          this.BannerRow()
        }
        Column() {
          ForEach(this.readyBindings(), (binding: ShellBinding) => {
            Stack() {
              ShellWebView({
                server: binding.server,
                callbacks: binding.callbacks,
                handle: binding.handle,
                bridgeEnabled: true,
                originHost: binding.originHost,
                proxyName: binding.proxyName,
                token: binding.token
              })
            }
            .width('100%')
            .height('100%')
          }, (binding: ShellBinding) => binding.id + '|' + binding.sessionId + '|' + binding.buildId)
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .padding({ top: this.hasBanner() ? this.safeTop : 0 })

      if (this.showPageCover()) {
        Column() {
          Stack() {
            LoadingProgress()
              .width(20)
              .height(20)
              .color(this.pal().textSecondary)
          }
          .height(20)
          Text(this.coverLabel())
            .fontSize(15)
            .lineHeight(21)
            .fontColor(this.pal().textSecondary)
            .textAlign(TextAlign.Center)
            .margin({ top: 12 })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .padding({ left: 16, right: 16 })
        .backgroundColor(this.pal().background)
        .hitTestBehavior(HitTestMode.None)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().background)
  }

  build() {
    Stack() {
      if (this.hasSession()) {
        if (this.isReadySession()) {
          this.ReadyPane()
        } else {
          this.StatePane()
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.pal().background)
  }
}
