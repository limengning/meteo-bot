import { webview } from '@kit.ArkWeb';
import { J } from '../core/Json';
import { utf8ByteLength } from './BridgeTypes';
import { BRIDGE_MAX_MESSAGE_BYTES } from './BridgeRouting';
import {
  MOBILE_WEB_SHELL_BRIDGE_MAX_MESSAGE_BYTES,
  MOBILE_WEB_SHELL_NETWORK_API_BLOCKER,
  shellBridgeInstallerScript,
  WebShellDocumentServer,
  WebShellRefusal,
  WebShellResponse
} from './WebShellServer';

export class ShellWebCallbacks {
  onLoadState: (state: string, reason: string, background: boolean, crashed: boolean) => void =
    (state: string, reason: string, background: boolean, crashed: boolean): void => {
    };
  onBridgeMessage: (json: string) => void = (json: string): void => {
  };
  onExternalNavigation: (url: string) => void = (url: string): void => {
  };
  onPageFirstPaint: () => void = (): void => {
  };
  onDisposed: () => void = (): void => {
  };
}

export class ShellWebViewHandle {
  postMessage: ((json: string) => Promise<void>) | null = null;
  reload: (() => void) | null = null;
  dispose: (() => void) | null = null;
}

class OrcaBridgeProxyTarget {
  listener: ((token: string, json: string) => void) | null = null;

  postMessage(token: string, json: string): void {
    const listener = this.listener;
    if (listener !== null) {
      listener(token, json);
    }
  }
}

function logShell(message: string): void {
  console.info('OrcaShell ' + message);
}

@Component
export struct ShellWebView {
  server: WebShellDocumentServer = new WebShellDocumentServer();
  callbacks: ShellWebCallbacks = new ShellWebCallbacks();
  handle: ShellWebViewHandle = new ShellWebViewHandle();
  @Prop bridgeEnabled: boolean = true;
  @Prop originHost: string = '';
  @Prop proxyName: string = '';
  @Prop token: string = '';

  private controller: webview.WebviewController = new webview.WebviewController();
  private proxyTarget: OrcaBridgeProxyTarget = new OrcaBridgeProxyTarget();
  private proxyConfig: JavaScriptProxy | null = null;
  private startScripts: ScriptItem[] = [];
  private controllerAttached: boolean = false;
  private destroyed: boolean = false;
  private documentFailed: boolean = false;
  private documentCommitted: boolean = false;
  private bridgeReadyFromPage: boolean = false;
  private terminal: boolean = false;
  private lastEmitted: string = '';
  private initialLoadPending: boolean = false;

  aboutToAppear(): void {
    const proxy = this.proxyTarget;
    proxy.listener = (token: string, json: string): void => {
      this.receiveProxyMessage(token, json);
    };
    const config: JavaScriptProxy = {
      object: this.proxyTarget,
      name: this.proxyName,
      methodList: ['postMessage'],
      controller: this.controller
    };
    this.proxyConfig = config;
    const blocker: ScriptItem = {
      script: MOBILE_WEB_SHELL_NETWORK_API_BLOCKER,
      scriptRules: ['*']
    };
    this.startScripts.push(blocker);
    if (this.bridgeEnabled && this.originHost.length > 0) {
      const installer: ScriptItem = {
        script: shellBridgeInstallerScript(this.originHost, this.proxyName, this.token),
        scriptRules: ['*']
      };
      this.startScripts.push(installer);
    }
    this.handle.postMessage = (json: string): Promise<void> => {
      return this.postBridgeMessage(json);
    };
    this.handle.reload = (): void => {
      this.reloadDocument();
    };
    this.handle.dispose = (): void => {
      this.disposeView();
    };
  }

  aboutToDisappear(): void {
    this.disposeView();
  }

  private disposeView(): void {
    if (this.destroyed) {
      return;
    }
    this.destroyed = true;
    this.documentCommitted = false;
    this.bridgeReadyFromPage = false;
    this.handle.postMessage = null;
    this.handle.reload = null;
    this.handle.dispose = null;
    if (this.controllerAttached) {
      try {
        this.controller.stop();
      } catch (e) {
      }
    }
    this.callbacks.onDisposed();
  }

  private emit(state: string, reason: string, background: boolean = false,
    crashed: boolean = false): void {
    if (this.destroyed) {
      return;
    }
    const key = state + '|' + reason;
    if (this.terminal) {
      return;
    }
    if (key === this.lastEmitted) {
      return;
    }
    this.lastEmitted = key;
    if (state === 'failed') {
      this.terminal = true;
    }
    this.callbacks.onLoadState(state, reason, background, crashed);
  }

  private reportDocumentFailure(): void {
    if (this.destroyed || this.documentFailed) {
      return;
    }
    this.bridgeReadyFromPage = false;
    this.documentCommitted = false;
    this.documentFailed = true;
    logShell('document load failed');
    this.emit('failed', 'document-load-failed');
  }

  private failPropUpdate(reason: string): void {
    this.documentCommitted = false;
    this.bridgeReadyFromPage = false;
    this.emit('failed', reason);
  }

  private loadShellDocument(): void {
    if (this.destroyed || this.documentFailed) {
      return;
    }
    const originHost = this.server.originHost;
    if (originHost === null) {
      this.failPropUpdate('isolation-unavailable');
      return;
    }
    const url = 'https://' + originHost + '/';
    logShell('loadUrl ' + url);
    this.initialLoadPending = true;
    try {
      this.controller.loadUrl(url);
    } catch (e) {
      logShell('loadUrl threw ' + this.errorText(e));
      this.failPropUpdate('document-load-failed');
    }
  }

  private reloadDocument(): void {
    if (this.destroyed || this.terminal) {
      return;
    }
    this.documentFailed = false;
    this.documentCommitted = false;
    this.bridgeReadyFromPage = false;
    this.lastEmitted = '';
    this.loadShellDocument();
  }

  private onControllerReady(): void {
    if (this.controllerAttached || this.destroyed) {
      return;
    }
    this.controllerAttached = true;
    const host = this.server.originHost;
    if (host === null) {
      this.failPropUpdate('isolation-unavailable');
      return;
    }
    this.emit('loading', '');
    this.loadShellDocument();
  }

  private handleIntercept(event: OnInterceptRequestEvent): WebResourceResponse {
    const request = event.request;
    const url = request.getRequestUrl();
    const method = request.getRequestMethod();
    let hasRange = false;
    try {
      const headers = request.getRequestHeader();
      for (const header of headers) {
        if (header.headerKey.toLowerCase() === 'range') {
          hasRange = true;
          break;
        }
      }
    } catch (e) {
    }
    const served = this.server.serveRequest(url, method, hasRange);
    if (served !== null) {
      return this.toArkResponse(served);
    }
    const mainFrame = request.isMainFrame();
    logShell('refused ' + method + ' ' + url + ' main=' + mainFrame);
    if (mainFrame) {
      this.reportDocumentFailure();
    }
    return this.toArkResponse(WebShellRefusal.create());
  }

  private toArkResponse(response: WebShellResponse): WebResourceResponse {
    const out = new WebResourceResponse();
    out.setResponseCode(response.status);
    out.setReasonMessage(response.reason);
    out.setResponseMimeType(response.mimeType);
    if (response.charset.length > 0) {
      out.setResponseEncoding(response.charset);
    }
    const headers: Header[] = [];
    for (const header of response.headers) {
      const item: Header = { headerKey: header.headerKey, headerValue: header.headerValue };
      headers.push(item);
    }
    out.setResponseHeader(headers);
    const bytes = response.data;
    const buffer: ArrayBuffer = bytes.buffer.slice(bytes.byteOffset,
      bytes.byteOffset + bytes.byteLength);
    out.setResponseData(buffer);
    out.setResponseIsReady(true);
    return out;
  }

  private isInlineSubframeUrl(url: string): boolean {
    return url === 'about:blank' || url.startsWith('about:srcdoc') || url.startsWith('data:') ||
      url.startsWith('blob:');
  }

  private handleLoadIntercept(request: WebResourceRequest): boolean {
    const url = request.getRequestUrl();
    const mainFrame = request.isMainFrame();
    if (!mainFrame) {
      if (this.isInlineSubframeUrl(url)) {
        return false;
      }
      const path = this.server.pathForUrl(url);
      if (path !== null && path !== '/') {
        return false;
      }
      logShell('blocked subframe ' + url);
      return true;
    }
    const isDocumentUrl = this.server.isDocumentUrl(url);
    if (isDocumentUrl) {
      if (this.initialLoadPending) {
        this.initialLoadPending = false;
        return false;
      }
      logShell('blocked document navigation ' + url);
      return true;
    }
    if (this.initialLoadPending) {
      this.initialLoadPending = false;
    }
    let hasGesture = false;
    try {
      hasGesture = request.isRequestGesture();
    } catch (e) {
    }
    if (!hasGesture) {
      logShell('blocked navigation without gesture ' + url);
      return true;
    }
    const offered = url.length > 0 && url.length <= 4096 ? url : null;
    if (offered === null) {
      logShell('blocked long navigation ' + url);
      return true;
    }
    logShell('offer external ' + offered);
    this.callbacks.onExternalNavigation(offered);
    return true;
  }

  private onPageBegin(url: string): void {
    this.bridgeReadyFromPage = false;
    this.documentCommitted = false;
    this.initialLoadPending = false;
    if (this.documentFailed || this.destroyed) {
      return;
    }
    if (!this.server.isDocumentUrl(url)) {
      logShell('pageBegin ignored ' + url);
      return;
    }
    this.documentCommitted = true;
    this.emit('loading', '');
  }

  private onPageEnd(url: string): void {
    if (this.documentFailed || this.destroyed || !this.documentCommitted) {
      return;
    }
    if (this.controllerAttached) {
      try {
        this.controller.clearHistory();
      } catch (e) {
      }
    }
    this.emit('ready', '');
  }

  private handleMainFrameError(request: WebResourceRequest): void {
    let main = false;
    try {
      main = request.isMainFrame();
    } catch (e) {
    }
    if (main) {
      this.reportDocumentFailure();
    }
  }

  private handleRenderExited(reason: RenderExitReason): void {
    if (this.destroyed) {
      return;
    }
    this.bridgeReadyFromPage = false;
    this.documentCommitted = false;
    const crashed = reason === RenderExitReason.ProcessCrashed;
    logShell('render exited reason=' + reason + ' crashed=' + crashed);
    this.emit('failed', 'render-process-gone', false, crashed);
  }

  private receiveProxyMessage(token: string, json: string): void {
    if (!this.bridgeEnabled || this.destroyed || this.documentFailed) {
      return;
    }
    if (token !== this.token) {
      logShell('bridge refused token');
      return;
    }
    if (!this.documentCommitted) {
      logShell('bridge refused uncommitted');
      return;
    }
    if (utf8ByteLength(json) > MOBILE_WEB_SHELL_BRIDGE_MAX_MESSAGE_BYTES) {
      logShell('bridge refused oversize inbound');
      return;
    }
    if (!this.bridgeReadyFromPage) {
      this.bridgeReadyFromPage = true;
      logShell('bridge spoke');
    }
    this.callbacks.onBridgeMessage(json);
  }

  postBridgeMessage(json: string): Promise<void> {
    if (!this.bridgeEnabled || this.destroyed || !this.controllerAttached) {
      return Promise.reject(new Error('The mobile web shell bridge is not installed on this view'));
    }
    if (!this.documentCommitted || !this.bridgeReadyFromPage) {
      return Promise.reject(new Error('The mobile web shell bridge is not installed on this view'));
    }
    if (utf8ByteLength(json) > BRIDGE_MAX_MESSAGE_BYTES ||
      utf8ByteLength(json) > MOBILE_WEB_SHELL_BRIDGE_MAX_MESSAGE_BYTES) {
      return Promise.reject(new Error('A bridge message exceeds the ' +
        MOBILE_WEB_SHELL_BRIDGE_MAX_MESSAGE_BYTES + ' byte cap'));
    }
    const script = '(function(){var b=globalThis.orcaBridge;' +
      "if(!b||typeof b.__deliver!=='function')return '';" +
      'b.__deliver(' + J.quote(json) + ");return 'ok'})()";
    return new Promise<void>((resolve: () => void, reject: (error: Error) => void): void => {
      try {
        this.controller.runJavaScript(script).then((result: string): void => {
          if (this.destroyed) {
            reject(new Error('the shell was torn down'));
            return;
          }
          if (result !== null && result !== undefined && result.includes('ok')) {
            resolve();
          } else {
            reject(new Error('The mobile web shell bridge could not deliver a message: missing'));
          }
        }).catch((e: Object): void => {
          logShell('deliver failed ' + this.errorText(e));
          reject(new Error('The mobile web shell bridge could not deliver a message: error'));
        });
      } catch (e) {
        logShell('deliver threw ' + this.errorText(e));
        reject(new Error('The mobile web shell bridge could not deliver a message: error'));
      }
    });
  }

  private errorText(error: Object | null | undefined): string {
    if (error instanceof Error) {
      return (error as Error).message;
    }
    return error === null || error === undefined ? '' : error.toString();
  }

  private logConsole(event: OnConsoleEvent): boolean {
    try {
      logShell('console ' + event.message.getMessage());
    } catch (e) {
    }
    return false;
  }

  build() {
    Column() {
      if (this.proxyConfig !== null) {
        Web({ src: '', controller: this.controller })
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Transparent)
          .javaScriptAccess(true)
          .domStorageAccess(false)
          .databaseAccess(false)
          .fileAccess(false)
          .mixedMode(MixedMode.None)
          .cacheMode(CacheMode.Online)
          .geolocationAccess(false)
          .mediaPlayGestureAccess(true)
          .multiWindowAccess(false)
          .blockNetwork(true)
          .javaScriptProxy(this.proxyConfig)
          .runJavaScriptOnDocumentStart(this.startScripts)
          .onControllerAttached((): void => {
            this.onControllerReady();
          })
          .onInterceptRequest((event: OnInterceptRequestEvent): WebResourceResponse => {
            return this.handleIntercept(event);
          })
          .onLoadIntercept((event: OnLoadInterceptEvent): boolean => {
            return this.handleLoadIntercept(event.data);
          })
          .onPageBegin((event: OnPageBeginEvent): void => {
            this.onPageBegin(event.url);
          })
          .onPageEnd((event: OnPageEndEvent): void => {
            this.onPageEnd(event.url);
          })
          .onFirstContentfulPaint((_event: OnFirstContentfulPaintEvent): void => {
            if (this.documentCommitted && !this.documentFailed) {
              this.callbacks.onPageFirstPaint();
            }
          })
          .onErrorReceive((event: OnErrorReceiveEvent): void => {
            this.handleMainFrameError(event.request);
          })
          .onHttpErrorReceive((event: OnHttpErrorReceiveEvent): void => {
            this.handleMainFrameError(event.request);
          })
          .onRenderExited((event: OnRenderExitedEvent): void => {
            this.handleRenderExited(event.renderExitReason);
          })
          .onDownloadStart((_event: OnDownloadStartEvent): void => {
          })
          .onConsole((event: OnConsoleEvent): boolean => {
            return this.logConsole(event);
          })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(Color.Transparent);
  }
}
