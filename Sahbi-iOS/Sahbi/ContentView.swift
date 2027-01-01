import SwiftUI
import WebKit

struct ContentView: View {
    var body: some View {
        SahbiWebView()
            .ignoresSafeArea(.container, edges: .bottom)
            .background(Color(red: 0.09, green: 0.07, blue: 0.05))
    }
}

/// WKWebView wrapper around the exact Sahbi v4.7 web bundle (Liquid Glass on iOS) (Resources/index.html).
/// Online-only account/status logic lives in the bundle + Supabase, same as Android/Windows.
struct SahbiWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // iOS 26 Liquid Glass: the bundle is a WKWebView, so glass is CSS
        // backdrop-filter scoped to html.ios-liquid-glass (see index.html).
        // Native SwiftUI .glassEffect needs the iOS 26 SDK + a native surface;
        // deployment target stays iOS 15, so inject the class natively here
        // (JS UA detection in the bundle is the fallback) and let CSS render
        // translucent blur, specular highlights, adaptive light/dark glass.
        let glassScript = WKUserScript(
            source: "document.documentElement.classList.add('ios-liquid-glass');",
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
        config.userContentController.addUserScript(glassScript)
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // Persistent storage so the online session survives relaunch.
        config.websiteDataStore = .default()

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.scrollView.bounces = false
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0.09, green: 0.07, blue: 0.05, alpha: 1)
        context.coordinator.webView = webView

        if let url = Bundle.main.url(forResource: "index", withExtension: "html") {
            webView.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        weak var webView: WKWebView?
        private var observer: NSObjectProtocol?

        override init() {
            super.init()
            observer = NotificationCenter.default.addObserver(
                forName: .sahbiDeepLink, object: nil, queue: .main
            ) { [weak self] note in
                guard let url = note.object as? URL else { return }
                // Tell the bundle the email-confirmation deep link arrived.
                let safe = url.absoluteString.replacingOccurrences(of: "'", with: "")
                self?.webView?.evaluateJavaScript(
                    "window.dispatchEvent(new CustomEvent('sahbi-deep-link',{detail:'\(safe)'}));"
                    + "if(location.hash.indexOf('auth')<0){location.hash='auth-confirmed';}"
                )
            }
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }

        // Camera/mic for the studied-today proof (iOS 15+).
        @available(iOS 15.0, *)
        func webView(_ webView: WKWebView,
                     requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                     initiatedByFrame frame: WKFrameInfo,
                     type: WKMediaCaptureType,
                     decisionHandler: @escaping (WKPermissionDecision) -> Void) {
            decisionHandler(.grant)
        }

        // External links (payment/provider pages) open in Safari, app stays put.
        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            if navigationAction.navigationType == .linkActivated,
               let url = navigationAction.request.url,
               let scheme = url.scheme, scheme == "http" || scheme == "https" {
                UIApplication.shared.open(url)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }
    }
}
