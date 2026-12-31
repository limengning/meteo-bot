import type { ForwardRefExoticComponent, RefAttributes } from 'react'
import type {
  WebViewMessageEvent,
  AndroidWebViewProps,
  IOSWebViewProps,
  WindowsWebViewProps
} from 'react-native-webview/lib/WebViewTypes'

export type { WebViewMessageEvent }

export type WebViewProps = IOSWebViewProps & AndroidWebViewProps & WindowsWebViewProps

export interface WebView {
  goBack(): void
  goForward(): void
  reload(): void
  stopLoading(): void
  injectJavaScript(script: string): void
  postMessage(message: string): void
}

declare const WebView: ForwardRefExoticComponent<WebViewProps & RefAttributes<WebView>> & {
  isFileUploadSupported(): Promise<boolean>
}

export { WebView }
