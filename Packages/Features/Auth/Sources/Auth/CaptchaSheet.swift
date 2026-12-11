import SwiftUI
import WebKit
import DesignSystem

#if ATF_CAPTCHA_E2E && !DEBUG
#error("ATF_CAPTCHA_E2E est reserve aux builds Debug")
#endif

/// What the captcha sheet gives back. `cancelled`: the user closed it. `failed`: the page could not be shown.
public enum CaptchaResult: Equatable, Sendable {
    case token(String)
    case cancelled
    case failed
}

/// The captcha page of the web dashboard and the rules for trusting what it sends. Pure, so they are unit tested.
enum CaptchaPage {
    /// Fixed on purpose: no setting, no launch argument, no environment variable can point the sheet elsewhere.
    #if ATF_CAPTCHA_E2E
    // Test-only build (never a scheme of the project): the page served by the local web build.
    static let url = URL(string: "http://127.0.0.1:3262/auth/mobile-captcha")!
    #else
    static let url = URL(string: "https://attabl.com/auth/mobile-captcha")!
    #endif
    /// The page posts the Turnstile token to `window.webkit.messageHandlers.attablCaptcha`.
    static let handlerName = "attablCaptcha"
    static let maxTokenLength = 4096
    /// After this long without a token the sheet says so and points to "Réessayer".
    static let stallDelay: Duration = .seconds(15)
    /// After this long (per attempt) without a token the sheet gives up: the sign-in is not sent, the user can try again.
    static let giveUpDelay: Duration = .seconds(60)

    static func isTrusted(_ url: URL?) -> Bool {
        #if ATF_CAPTCHA_E2E
        if url?.scheme == "http", url?.host == "127.0.0.1", url?.port == 3262 { return true }
        #endif
        guard let url, url.scheme == "https", url.host?.lowercased() == "attabl.com" else { return false }
        return url.port == nil || url.port == 443
    }

    /// The token of a script message, only when the message comes from the main frame of the trusted page.
    static func token(from body: Any, isMainFrame: Bool, frameURL: URL?) -> String? {
        guard isMainFrame, isTrusted(frameURL), let token = body as? String,
              !token.isEmpty, token.count <= maxTokenLength else { return nil }
        return token
    }

    /// A navigation without a target frame is a new window: refused. The main frame stays on attabl.com; the widget's
    /// own frames (Cloudflare) are its business.
    static func allowsNavigation(targetIsMainFrame: Bool?, url: URL?) -> Bool {
        guard let targetIsMainFrame else { return false }
        return !targetIsMainFrame || isTrusted(url)
    }

    /// Page not deployed yet, or an error page: nothing to wait for.
    static func isErrorStatus(_ statusCode: Int) -> Bool { statusCode >= 400 }

    /// Our own `.cancel` of a navigation comes back as a `.cancelled` error: not a failure of the page.
    static func isOurOwnCancellation(_ error: Error) -> Bool { (error as? URLError)?.code == .cancelled }
}

/// Lets the toolbar load the page again.
@MainActor
final class CaptchaReloader {
    fileprivate weak var webView: WKWebView?

    /// Loads the page from the start: a fresh widget (`reload()` alone does nothing once a load has failed).
    func reload() {
        webView?.load(URLRequest(url: CaptchaPage.url))
    }
}

/// One result per sheet: whichever of "Annuler" and the token comes first wins, the other is ignored.
@MainActor
final class CaptchaOnce {
    private var delivered = false

    func deliver(_ result: CaptchaResult, to handler: (CaptchaResult) -> Void) {
        guard !delivered else { return }
        delivered = true
        handler(result)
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
    @State private var once = CaptchaOnce()
    @State private var reloader = CaptchaReloader()
    @State private var attempt = 0
    @State private var stalled = false

    var body: some View {
        NavigationStack {
            ZStack {
                ProgressView()   // covered by the page as soon as it paints
                CaptchaWebView(reloader: reloader) { result in once.deliver(result, to: onResult) }
            }
            .safeAreaInset(edge: .bottom) {
                if stalled {
                    Text("La vérification prend du temps. Touchez Réessayer, ou Annuler pour revenir à la connexion.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .padding()
                        .frame(maxWidth: .infinity)
                        .background(.regularMaterial)
                }
            }
            .navigationTitle("Vérification de sécurité")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Annuler") { once.deliver(.cancelled, to: onResult) }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Réessayer") {
                        stalled = false
                        attempt += 1
                        reloader.reload()
                    }
                }
            }
        }
        .interactiveDismissDisabled()
        .privacyVeil()   // a sheet draws above the root view's veil
        // One timer per attempt, cancelled with the sheet: no token in time = say so, then give up with a failure.
        .task(id: attempt) {
            guard (try? await Task.sleep(for: CaptchaPage.stallDelay)) != nil else { return }
            stalled = true
            guard (try? await Task.sleep(for: CaptchaPage.giveUpDelay - CaptchaPage.stallDelay)) != nil else { return }
            once.deliver(.failed, to: onResult)
        }
    }
}

private struct CaptchaWebView: UIViewRepresentable {
    let reloader: CaptchaReloader
    let onResult: (CaptchaResult) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onResult: onResult) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .nonPersistent()   // nothing of the check is kept on the device
        configuration.userContentController.add(context.coordinator, name: CaptchaPage.handlerName)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = false
        reloader.webView = webView
        reloader.reload()
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    static func dismantleUIView(_ webView: WKWebView, coordinator: Coordinator) {
        // The content controller holds its handler strongly: remove it, or the coordinator and the web view never go.
        webView.configuration.userContentController.removeScriptMessageHandler(forName: CaptchaPage.handlerName)
    }

    @MainActor
    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        /// `CaptchaOnce` (in the sheet) already lets only the first result through.
        private let onResult: (CaptchaResult) -> Void

        init(onResult: @escaping (CaptchaResult) -> Void) { self.onResult = onResult }

        func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
            guard let token = CaptchaPage.token(from: message.body, isMainFrame: message.frameInfo.isMainFrame,
                                                frameURL: message.frameInfo.request.url) else { return }
            onResult(.token(token))
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
            CaptchaPage.allowsNavigation(targetIsMainFrame: navigationAction.targetFrame?.isMainFrame,
                                         url: navigationAction.request.url) ? .allow : .cancel
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse) async -> WKNavigationResponsePolicy {
            if navigationResponse.isForMainFrame, let http = navigationResponse.response as? HTTPURLResponse,
               CaptchaPage.isErrorStatus(http.statusCode) {
                onResult(.failed)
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
            if CaptchaPage.isOurOwnCancellation(error) { return }
            onResult(.failed)
        }
    }
}
