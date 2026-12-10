import AzmnAdminKit
import AzmnCore
import SwiftUI
import WebKit

/**
 The provider's challenge (SEC-194), drawn the way the Flutter `CaptchaChallengeSheet` draws it: a title with a close
 button, the page in a web view, a spinner until it loads, and the page's sentence when it will not load.

 The rules are not here: `AdminCaptcha` holds the page URL, which navigations are allowed, what counts as a token, and the
 one-retry rule, so the app target only carries the platform web view. The page hands the token back on the JavaScript
 channel `EdmnCaptcha`, and the token goes straight to the caller and nowhere else: it is never logged and never stored.
 */
struct CaptchaSheet: View {
    let pageURL: URL
    /// The token, or nil when the operator closed the challenge. The caller shows the server's refusal in that case.
    let onToken: (String?) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var loading = true
    @State private var failed = false

    var body: some View {
        VStack(spacing: AzmnSpacing.xs) {
            HStack {
                AdminText(key: "captchaTitle").font(AzmnType.cardTitle.font)
                Spacer()
                Button {
                    onToken(nil)
                    dismiss()
                } label: {
                    AdminText(key: "cancel").font(AzmnType.secondary.font)
                }
            }
            .padding(.horizontal, AzmnSpacing.md)
            if failed {
                AdminText(key: "captchaLoadFailed")
                    .font(AzmnType.secondary.font)
                    .foregroundStyle(AzmnColors.textSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(AzmnSpacing.lg)
            } else {
                ZStack {
                    CaptchaWebView(
                        pageURL: pageURL,
                        onToken: { token in
                            onToken(token)
                            dismiss()
                        },
                        onFinished: { loading = false },
                        onFailed: {
                            failed = true
                            loading = false
                        }
                    )
                    if loading { ProgressView() }
                }
            }
        }
        .padding(.top, AzmnSpacing.md)
        .background(AzmnColors.background)
    }
}

/// The web view itself: the only platform piece the rules in `AdminCaptcha` do not cover.
private struct CaptchaWebView: UIViewRepresentable {
    let pageURL: URL
    let onToken: (String) -> Void
    let onFinished: () -> Void
    let onFailed: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.userContentController.add(context.coordinator, name: AdminCaptcha.handlerName)
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.load(URLRequest(url: pageURL))
        return webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    /// The handler is held strongly by the content controller; leaving it registered would keep the coordinator alive.
    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: AdminCaptcha.handlerName)
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKScriptMessageHandler {
        private let parent: CaptchaWebView

        init(_ parent: CaptchaWebView) { self.parent = parent }

        /// Main-frame navigation stays on the page's own origin; the provider's frames load inside it.
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
            let allowed = AdminCaptcha.navigationAllowed(page: parent.pageURL, target: url.absoluteString,
                                                         isMainFrame: isMainFrame)
            decisionHandler(allowed ? .allow : .cancel)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { parent.onFinished() }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            parent.onFailed()
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            parent.onFailed()
        }

        func userContentController(_ userContentController: WKUserContentController,
                                   didReceive message: WKScriptMessage) {
            guard message.name == AdminCaptcha.handlerName,
                  let token = AdminCaptcha.token(from: message.body as? String)
            else { return }
            parent.onToken(token)
        }
    }
}
