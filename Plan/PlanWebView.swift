import SwiftUI
import UIKit
import WebKit

private struct InjectedTokenPayload: Encodable {
    let baseURL: String
    let token: String
}

struct PlanWebView: UIViewRepresentable {
    let credentials: ServerCredentials
    let reloadToken: Int
    @Binding var loadError: String?
    @Binding var isLoading: Bool
    let onOpenSettings: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        // Persistent data store across launches.
        config.websiteDataStore = .default()
        // The web page shows its link to the app's own settings only when it sees this name.
        config.applicationNameForUserAgent = "PlanApp"

        // Non-persistent, in-memory user script injection at document start (main frame only).
        let contentController = WKUserContentController()
        if let rootURL = try? PlanAPI.webRootURL(from: credentials.serverURL),
           let script = Self.makeTokenInjectionScript(rootURL: rootURL, token: credentials.accessToken) {
            contentController.addUserScript(script)
        }
        config.userContentController = contentController
        config.defaultWebpagePreferences.allowsContentJavaScript = true

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true

        // Respect dark mode and avoid white flashes while loading.
        webView.isOpaque = false
        webView.backgroundColor = .systemBackground
        webView.scrollView.backgroundColor = .systemBackground
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic
        webView.scrollView.bounces = true

        // Pull to refresh.
        let refresh = UIRefreshControl()
        refresh.addTarget(
            context.coordinator,
            action: #selector(Coordinator.handlePullToRefresh(_:)),
            for: .valueChanged
        )
        webView.scrollView.refreshControl = refresh

        context.coordinator.webView = webView
        context.coordinator.lastReloadToken = reloadToken
        context.coordinator.loadInitialRoot(in: webView)
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        context.coordinator.parent = self
        if context.coordinator.lastReloadToken != reloadToken {
            context.coordinator.lastReloadToken = reloadToken
            context.coordinator.reloadOrLoadRoot(in: webView)
        }
    }

    private static func makeTokenInjectionScript(rootURL: URL, token: String) -> WKUserScript? {
        let payload = InjectedTokenPayload(baseURL: rootURL.absoluteString, token: token)
        guard let encodedData = try? JSONEncoder().encode(payload),
              let jsonLiteral = String(data: encodedData, encoding: .utf8) else {
            return nil
        }

        let source = """
        (function() {
          const cfg = \(jsonLiteral);
          try {
            const expectedOrigin = new URL(cfg.baseURL).origin;
            if (expectedOrigin && expectedOrigin !== "null" && window.location.origin === expectedOrigin) {
              window.localStorage.setItem("plan_token", cfg.token);
            }
          } catch (_) {}
        })();
        """

        return WKUserScript(
            source: source,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true
        )
    }

    // MARK: - Coordinator

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        var parent: PlanWebView
        weak var webView: WKWebView?
        var lastReloadToken: Int = 0

        init(parent: PlanWebView) {
            self.parent = parent
        }

        private var configuredRootURL: URL? {
            try? PlanAPI.webRootURL(from: parent.credentials.serverURL)
        }

        private var configuredOrigin: WebOrigin? {
            guard let url = configuredRootURL else { return nil }
            return WebOrigin(url: url)
        }

        func loadInitialRoot(in webView: WKWebView) {
            guard let rootURL = configuredRootURL else {
                DispatchQueue.main.async {
                    self.parent.loadError = PlanAPIError.invalidURL.detailedMessage
                    self.parent.isLoading = false
                }
                return
            }
            let request = URLRequest(url: rootURL)
            webView.load(request)
        }

        func reloadOrLoadRoot(in webView: WKWebView) {
            if let currentURL = webView.url,
               let expected = configuredOrigin,
               WebOrigin(url: currentURL) == expected {
                webView.reload()
            } else {
                loadInitialRoot(in: webView)
            }
        }

        @objc func handlePullToRefresh(_ sender: UIRefreshControl) {
            guard let webView = webView else {
                sender.endRefreshing()
                return
            }
            reloadOrLoadRoot(in: webView)
        }

        private func openExternallyIfSupported(_ url: URL) {
            guard let scheme = url.scheme?.lowercased(),
                  ["https", "http", "mailto", "tel"].contains(scheme) else {
                return
            }
            UIApplication.shared.open(url)
        }

        // MARK: WKNavigationDelegate

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationActionPolicy) -> Void
        ) {
            guard let targetURL = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }

            if targetURL.scheme?.lowercased() == "planapp" {
                if targetURL.host == "settings", navigationAction.sourceFrame.isMainFrame {
                    parent.onOpenSettings()
                }
                decisionHandler(.cancel)
                return
            }

            if targetURL.absoluteString == "about:blank" {
                if navigationAction.targetFrame?.isMainFrame == true {
                    decisionHandler(.cancel)
                } else {
                    decisionHandler(.allow)
                }
                return
            }

            guard let expectedOrigin = configuredOrigin,
                  let destinationOrigin = WebOrigin(url: targetURL),
                  destinationOrigin == expectedOrigin else {
                // Any other origin opens in Safari, never inside the web view.
                let isUserOrMainNavigation =
                    navigationAction.targetFrame == nil ||
                    navigationAction.targetFrame?.isMainFrame == true ||
                    navigationAction.navigationType == .linkActivated
                if isUserOrMainNavigation {
                    openExternallyIfSupported(targetURL)
                }
                decisionHandler(.cancel)
                return
            }

            decisionHandler(.allow)
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationResponse: WKNavigationResponse,
            decisionHandler: @escaping @MainActor @Sendable (WKNavigationResponsePolicy) -> Void
        ) {
            if navigationResponse.isForMainFrame,
               let responseURL = navigationResponse.response.url,
               let expectedOrigin = configuredOrigin,
               WebOrigin(url: responseURL) != expectedOrigin {
                openExternallyIfSupported(responseURL)
                decisionHandler(.cancel)
                return
            }
            // A proxy error page (server down) would otherwise look like an empty app.
            if navigationResponse.isForMainFrame,
               let http = navigationResponse.response as? HTTPURLResponse,
               http.statusCode >= 500 {
                webView.scrollView.refreshControl?.endRefreshing()
                let message = PlanAPIError.server(http.statusCode).detailedMessage
                DispatchQueue.main.async {
                    self.parent.isLoading = false
                    self.parent.loadError = message
                }
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            DispatchQueue.main.async {
                self.parent.isLoading = true
                self.parent.loadError = nil
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            webView.scrollView.refreshControl?.endRefreshing()
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.loadError = nil
            }
        }

        func webView(
            _ webView: WKWebView,
            didFail navigation: WKNavigation!,
            withError error: Error
        ) {
            handleNavigationError(error, in: webView)
        }

        func webView(
            _ webView: WKWebView,
            didFailProvisionalNavigation navigation: WKNavigation!,
            withError error: Error
        ) {
            handleNavigationError(error, in: webView)
        }

        private func handleNavigationError(_ error: Error, in webView: WKWebView) {
            webView.scrollView.refreshControl?.endRefreshing()

            let nsError = error as NSError
            if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
                DispatchQueue.main.async { self.parent.isLoading = false }
                return
            }
            if nsError.domain == "WebKitErrorDomain" && (nsError.code == 102 || nsError.code == 204) {
                DispatchQueue.main.async { self.parent.isLoading = false }
                return
            }

            let message = Self.turkishMessage(for: error)
            DispatchQueue.main.async {
                self.parent.isLoading = false
                self.parent.loadError = message
            }
        }

        private static func turkishMessage(for error: Error) -> String {
            if let urlError = error as? URLError {
                switch urlError.code {
                case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed:
                    return "İnternet bağlantısı yok. Bağlantınızı kontrol edip tekrar deneyin."
                case .timedOut:
                    return "Sunucu zamanında yanıt vermedi (zaman aşımı)."
                case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
                    return "Sunucuya ulaşılamadı. Sunucu adresini kontrol edin."
                case .secureConnectionFailed,
                     .serverCertificateUntrusted,
                     .serverCertificateHasBadDate,
                     .serverCertificateHasUnknownRoot,
                     .serverCertificateNotYetValid:
                    return "Güvenli (HTTPS) bağlantı doğrulanamadı."
                default:
                    return "Sayfa yüklenemedi. Lütfen tekrar deneyin."
                }
            }
            return "Sayfa yüklenemedi. Lütfen tekrar deneyin."
        }

        // MARK: WKUIDelegate (target=_blank and JS alert/confirm/prompt)

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if let targetURL = navigationAction.request.url {
                if let expectedOrigin = configuredOrigin,
                   WebOrigin(url: targetURL) == expectedOrigin {
                    webView.load(navigationAction.request)
                } else {
                    openExternallyIfSupported(targetURL)
                }
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptAlertPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor @Sendable () -> Void
        ) {
            guard let presenter = topPresenter(for: webView) else {
                completionHandler()
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Tamam", style: .default) { _ in
                completionHandler()
            })
            presenter.present(alert, animated: true)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptConfirmPanelWithMessage message: String,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor @Sendable (Bool) -> Void
        ) {
            guard let presenter = topPresenter(for: webView) else {
                completionHandler(false)
                return
            }
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "İptal", style: .cancel) { _ in
                completionHandler(false)
            })
            alert.addAction(UIAlertAction(title: "Tamam", style: .default) { _ in
                completionHandler(true)
            })
            presenter.present(alert, animated: true)
        }

        func webView(
            _ webView: WKWebView,
            runJavaScriptTextInputPanelWithPrompt prompt: String,
            defaultText: String?,
            initiatedByFrame frame: WKFrameInfo,
            completionHandler: @escaping @MainActor @Sendable (String?) -> Void
        ) {
            guard let presenter = topPresenter(for: webView) else {
                completionHandler(nil)
                return
            }
            let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
            alert.addTextField { textField in
                textField.text = defaultText
            }
            alert.addAction(UIAlertAction(title: "İptal", style: .cancel) { _ in
                completionHandler(nil)
            })
            alert.addAction(UIAlertAction(title: "Tamam", style: .default) { _ in
                completionHandler(alert.textFields?.first?.text ?? "")
            })
            presenter.present(alert, animated: true)
        }

        private func topPresenter(for webView: WKWebView) -> UIViewController? {
            let rootVC: UIViewController? = webView.window?.rootViewController ?? {
                let scenes = UIApplication.shared.connectedScenes
                    .compactMap { $0 as? UIWindowScene }
                    .filter { $0.activationState == .foregroundActive }
                return scenes.first?.keyWindow?.rootViewController
            }()

            guard var top = rootVC else { return nil }
            while let presented = top.presentedViewController, !presented.isBeingDismissed {
                top = presented
            }
            guard top.viewIfLoaded?.window != nil else { return nil }
            return top
        }
    }
}
