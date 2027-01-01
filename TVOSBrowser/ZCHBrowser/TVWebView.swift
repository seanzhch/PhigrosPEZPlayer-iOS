import Foundation
import SwiftUI
import WebKit

struct TVWebView: UIViewRepresentable {
    @ObservedObject var store: BrowserStore

    func makeCoordinator() -> Coordinator {
        Coordinator(store: store)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.mediaPlaybackRequiresUserAction = false
        config.mediaTypesRequiringUserActionForPlayback = []
        let prefs = WKPreferences()
        prefs.javaScriptEnabled = true
        prefs.javaScriptCanOpenWindowsAutomatically = false
        config.preferences = prefs

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        webView.backgroundColor = UIColor.black
        webView.isOpaque = true
        webView.scrollView.backgroundColor = UIColor.black
        webView.scrollView.indicatorStyle = .white
        webView.customUserAgent = store.desktopMode ? BrowserStore.desktopUA : BrowserStore.mobileUA

        context.coordinator.observeProgress(webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        let c = context.coordinator
        c.store = store

        if c.lastUAToken != store.uaToken {
            c.lastUAToken = store.uaToken
            webView.customUserAgent = store.desktopMode ? BrowserStore.desktopUA : BrowserStore.mobileUA
            if webView.url != nil { webView.reload() }
        }

        if c.lastNavigateToken != store.navigateToken {
            c.lastNavigateToken = store.navigateToken
            if let url = store.navigateURL {
                var req = URLRequest(url: url)
                req.cachePolicy = .reloadIgnoringLocalCacheData
                webView.load(req)
            }
        }

        if c.lastReloadToken != store.reloadToken {
            c.lastReloadToken = store.reloadToken
            webView.reload()
        }

        if c.lastGoBackToken != store.goBackToken {
            c.lastGoBackToken = store.goBackToken
            if webView.canGoBack { webView.goBack() }
        }

        if c.lastGoForwardToken != store.goForwardToken {
            c.lastGoForwardToken = store.goForwardToken
            if webView.canGoForward { webView.goForward() }
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate {
        var store: BrowserStore
        var lastNavigateToken = 0
        var lastReloadToken = 0
        var lastUAToken = 0
        var lastGoBackToken = 0
        var lastGoForwardToken = 0
        private var progressObservation: NSKeyValueObservation?

        init(store: BrowserStore) {
            self.store = store
            self.lastNavigateToken = store.navigateToken
            self.lastReloadToken = store.reloadToken
            self.lastUAToken = store.uaToken
            self.lastGoBackToken = store.goBackToken
            self.lastGoForwardToken = store.goForwardToken
        }

        func observeProgress(_ webView: WKWebView) {
            progressObservation = webView.observe(\.estimatedProgress, options: [.initial, .new]) { [weak self] wv, _ in
                guard let self = self else { return }
                DispatchQueue.main.async {
                    self.store.progress = wv.estimatedProgress
                }
            }
        }

        deinit {
            progressObservation?.invalidate()
        }

        func webView(_ webView: WKWebView,
                     decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            let scheme = url.scheme?.lowercased() ?? ""
            if scheme != "http" && scheme != "https" && scheme != "about" {
                decisionHandler(.cancel)
                return
            }
            if navigationAction.targetFrame == nil && navigationAction.navigationType == .linkActivated {
                webView.load(navigationAction.request)
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didStart navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.store.isLoading = true
                self.store.loadError = nil
                self.store.canGoBack = webView.canGoBack
                self.store.canGoForward = webView.canGoForward
                self.store.progress = 0.05
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.store.isLoading = false
                self.store.progress = 1
                self.store.canGoBack = webView.canGoBack
                self.store.canGoForward = webView.canGoForward
                if let url = webView.url?.absoluteString, url.hasPrefix("http") {
                    let title = webView.title?.isEmpty == false ? webView.title! : url
                    self.store.pageTitle = title
                    self.store.currentURLString = url
                    self.store.addressText = url
                    self.store.recordHistory(title: title, url: url)
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            let ns = error as NSError
            if ns.code == NSURLErrorCancelled { return }
            DispatchQueue.main.async {
                self.store.isLoading = false
                self.store.progress = 0
                self.store.loadError = .load(error.localizedDescription)
            }
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            let ns = error as NSError
            if ns.code == NSURLErrorCancelled { return }
            DispatchQueue.main.async {
                self.store.isLoading = false
                self.store.progress = 0
                self.store.loadError = .load(error.localizedDescription)
            }
        }
    }
}
