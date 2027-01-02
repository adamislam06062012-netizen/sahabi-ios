import SwiftUI
import WebKit

struct ContentView: View {
    var body: some View {
        SahbiDevWebView()
            // v4.9: extend under notch + home indicator on ALL edges.
            // v4.8 ignored only the bottom, so the web view started below
            // the notch with a dark-brown band above the orange header
            // (and CSS safe-area padding could double the top gap).
            // CSS env(safe-area-inset-*) now owns the insets.
            .ignoresSafeArea()
            .background(Color(red: 1.0, green: 0.97, blue: 0.93)) // #fff7ed app bg
    }
}

/// WKWebView wrapper around the Sahbi v4.9 web bundle (Liquid Glass LITE
/// on iOS: real blur only on header + nav) (Resources/index.html).
/// Online-only account/status logic lives in the bundle + Supabase,
/// same as Android/Windows.
struct SahbiDevWebView: UIViewRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // iOS Liquid Glass is CSS scoped to html.ios-liquid-glass (see
        // index.html). Inject the class natively at document start so
        // there is no un-glassed first paint; JS UA check is the fallback.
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
        // v4.9 perf/layout: opaque web view (v4.8 isOpaque=false forced
        // alpha compositing of the whole page every frame), page bg
        // matches the bundle so overscroll/launch never flashes dark.
        let pageBg = UIColor(red: 1.0, green: 0.97, blue: 0.93, alpha: 1) // #fff7ed
        webView.isOpaque = true
        webView.backgroundColor = pageBg
        webView.scrollView.backgroundColor = pageBg
        if #available(iOS 15.0, *) {
            webView.underPageBackgroundColor = pageBg
        }
        // CSS env(safe-area-inset-*) handles notch/home indicator;
        // stop UIKit adding its own content inset on top of it.
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.scrollView.bounces = false
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.keyboardDismissMode = .interactive
        webView.allowsLinkPreview = false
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
