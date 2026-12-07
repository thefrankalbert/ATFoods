import SwiftUI
import WebKit
import DesignSystem
import Networking

/// What the captcha sheet gives back. `cancelled`: the user closed it. `failed`: the page could not be shown.
public enum CaptchaResult: Equatable, Sendable {
    case token(String)
    case cancelled
    case failed
}

/// The captcha page of the web dashboard and the rules for trusting what it sends. Pure, so they are unit tested.
enum CaptchaPage {
    /// Fixed on purpose: no setting, no launch argument, no environment variable can point the sheet elsewhere.
    static let url = URL(string: "https://attabl.com/mobile/captcha")!
    /// The page posts the Turnstile token to `window.webkit.messageHandlers.attablCaptcha`.
    static let handlerName = "attablCaptcha"
    static let maxTokenLength = 4096

    static func isTrusted(_ url: URL?) -> Bool {
        guard let url, url.scheme == "https", url.host?.lowercased() == "attabl.com" else { return false }
        return url.port == nil || url.port == 443
    }

    /// The token of a script message, only when the message comes from the main frame of the trusted page.
    static func token(from body: Any, isMainFrame: Bool, frameURL: URL?) -> String? {
        guard isMainFrame, isTrusted(frameURL), let token = body as? String,
              !token.isEmpty, token.count <= maxTokenLength else { return nil }
        return token
    }
}

extension View {
    /// Sheet that shows the captcha and closes itself with the result. The token is for one sign-in only.
    func captchaSheet(isPresented: Binding<Bool>, onResult: @escaping (CaptchaResult) -> Void) -> some View {
        sheet(isPresented: isPresented) {
            CaptchaSheet { result in
                isPresented.wrappedValue = false
                onResult(result)
            }
        }
    }
}

private struct CaptchaSheet: View {
    let onResult: (CaptchaResult) -> Void

    var body: some View {
        NavigationStack {
            ZStack {
                ProgressView()   // covered by the page as soon as it paints
                CaptchaWebView(onResult: onResult)
            }
            .navigationTitle("Vérification de sécurité")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { onResult(.cancelled) }
                }
            }
        }
        .interactiveDismissDisabled()
        .privacyVeil()   // a sheet draws above the root view's veil
    }
}

private struct CaptchaWebView: UIViewRepresentable {
    let onResult: (CaptchaResult) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onResult: onResult) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()   // nothing of the check is kept on the device
        configuration.userContentController.add(context.coordinator, name: CaptchaPage.handlerName)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        webView.load(URLRequest(url: CaptchaPage.url))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        // The content controller holds its handler strongly: remove it, or the coordinator and the web view never go.
        webView.configuration.userContentController.removeScriptMessageHandler(forName: CaptchaPage.handlerName)
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        private let onResult: (CaptchaResult) -> Void
        private var finished = false

        init(onResult: @escaping (CaptchaResult) -> Void) { self.onResult = onResult }

        private func finish(_ result: CaptchaResult) {
            guard !finished else { return }
            finished = true
            onResult(result)
        }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let token = CaptchaPage.token(from: message.body, isMainFrame: message.frameInfo.isMainFrame,
                                                frameURL: message.frameInfo.request.url) else { return }
            finish(.token(token))
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            // No new window. The page itself stays on attabl.com; the widget's own frames (Cloudflare) are its business.
            guard let target = navigationAction.targetFrame else { return .cancel }
            return target.isMainFrame && !CaptchaPage.isTrusted(navigationAction.request.url) ? .cancel : .allow
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            // Page not deployed yet, or an error page: nothing to wait for.
            if navigationResponse.isForMainFrame, let http = navigationResponse.response as? HTTPURLResponse, http.statusCode >= 400 {
                finish(.failed)
                return .cancel
            }
            return .allow
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            fail(error)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            fail(error)
        }

        private func fail(_ error: Error) {
            if (error as? URLError)?.code == .cancelled { return }   // our own .cancel above
            finish(.failed)
        }
    }
}
