import Foundation
import UIKit
import WebKit
import Combine

final class BrowserTab: NSObject, ObservableObject, Identifiable {
    let id = UUID()
    let isIncognito: Bool
    let webView: WKWebView

    @Published var title: String
    @Published var urlString: String
    @Published var isLoading: Bool = false
    @Published var estimatedProgress: Double = 0
    @Published var canGoBack: Bool = false
    @Published var canGoForward: Bool = false
    @Published var isDesktopMode: Bool = true
    @Published var zoomLevel: Double = 1.0
    @Published var desktopViewportWidth: Int = 1280
    @Published var lockAutoZoomOnFocus: Bool = true
    @Published var isNewTabPage: Bool = true
    @Published var isSecure: Bool = false

    var onOpenNewTab: ((URLRequest, Bool) -> Void)?
    var onHistoryRecord: ((String, String) -> Void)?
    var onJSAlert: ((JSAlertRequest) -> Void)?

    private var kvoObservations: [NSKeyValueObservation] = []
    private var notificationObservers: [NSObjectProtocol] = []
    private var savedScrollZoomScale: CGFloat = 1.0

    init(url: URL? = nil, isIncognito: Bool = false, isDesktopMode: Bool = true) {
        self.isIncognito = isIncognito
        self.isDesktopMode = isDesktopMode
        self.title = isIncognito ? "Tab ẩn danh" : "Tab mới"
        self.urlString = url?.absoluteString ?? ""
        self.isNewTabPage = (url == nil)

        let config = WKWebViewConfiguration()
        config.websiteDataStore = isIncognito ? .nonPersistent() : .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true
        config.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"

        let prefs = WKWebpagePreferences()
        prefs.preferredContentMode = isDesktopMode ? .desktop : .mobile
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        let focusScript = WKUserScript(
            source: BrowserScripts.focusTrackerScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        config.userContentController.addUserScript(focusScript)

        if isDesktopMode {
            let viewportScript = WKUserScript(
                source: BrowserScripts.desktopViewportScript(width: 1280, lockAutoZoom: true),
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
            config.userContentController.addUserScript(viewportScript)
        }

        let wv = WKWebView(frame: .zero, configuration: config)
        wv.allowsBackForwardNavigationGestures = true
        wv.customUserAgent = isDesktopMode ? BrowserScripts.desktopSafariUserAgent : BrowserScripts.mobileSafariUserAgent
        wv.scrollView.keyboardDismissMode = .interactive
        self.webView = wv

        super.init()

        wv.navigationDelegate = self
        wv.uiDelegate = self
        setupObservers()

        if let initialURL = url {
            self.load(url: initialURL)
        }
    }

    deinit {
        kvoObservations.removeAll()
        for obs in notificationObservers {
            NotificationCenter.default.removeObserver(obs)
        }
        notificationObservers.removeAll()
    }

    private func setupObservers() {
        kvoObservations.append(
            webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if !self.isNewTabPage {
                        let rawTitle = wv.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        self.title = rawTitle.isEmpty ? (wv.url?.host ?? "Đang tải...") : rawTitle
                    }
                }
            }
        )

        kvoObservations.append(
            webView.observe(\.url, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async {
                    guard let self = self else { return }
                    if let currentURL = wv.url {
                        self.urlString = currentURL.absoluteString
                        self.isSecure = currentURL.scheme?.lowercased() == "https"
                        self.isNewTabPage = false
                    }
                }
            }
        )

        kvoObservations.append(
            webView.observe(\.isLoading, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async {
                    self?.isLoading = wv.isLoading
                }
            }
        )

        kvoObservations.append(
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async {
                    self?.estimatedProgress = wv.estimatedProgress
                }
            }
        )

        kvoObservations.append(
            webView.observe(\.canGoBack, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async {
                    self?.canGoBack = wv.canGoBack
                }
            }
        )

        kvoObservations.append(
            webView.observe(\.canGoForward, options: [.new]) { [weak self] wv, _ in
                DispatchQueue.main.async {
                    self?.canGoForward = wv.canGoForward
                }
            }
        )

        // Track user's intentional pinch zoom scale
        kvoObservations.append(
            webView.scrollView.observe(\.zoomScale, options: [.new]) { [weak self] scrollView, _ in
                guard let self = self else { return }
                let pinchState = scrollView.pinchGestureRecognizer?.state
                if pinchState == .began || pinchState == .changed {
                    self.savedScrollZoomScale = scrollView.zoomScale
                }
            }
        )

        // Prevent iOS WKWebView from auto-zooming when tapping text / opening keyboard
        let kbHandler: (Notification) -> Void = { [weak self] _ in
            guard let self = self, self.lockAutoZoomOnFocus else { return }
            let target = self.savedScrollZoomScale > 0 ? self.savedScrollZoomScale : self.webView.scrollView.minimumZoomScale
            let restoreZoom = { [weak self] in
                guard let self = self, self.lockAutoZoomOnFocus else { return }
                let pinchState = self.webView.scrollView.pinchGestureRecognizer?.state
                if pinchState == .began || pinchState == .changed { return }
                let minScale = self.webView.scrollView.minimumZoomScale
                let clampedTarget = max(minScale, target)
                if abs(self.webView.scrollView.zoomScale - clampedTarget) > 0.01 {
                    self.webView.scrollView.setZoomScale(clampedTarget, animated: false)
                }
            }
            DispatchQueue.main.async(execute: restoreZoom)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: restoreZoom)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.18, execute: restoreZoom)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35, execute: restoreZoom)
        }
        notificationObservers.append(
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardWillShowNotification, object: nil, queue: .main, using: kbHandler)
        )
        notificationObservers.append(
            NotificationCenter.default.addObserver(forName: UIResponder.keyboardDidShowNotification, object: nil, queue: .main, using: kbHandler)
        )
    }

    // MARK: - Navigation

    func load(input: String) {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let url = Self.resolveURL(from: trimmed) {
            load(url: url)
        }
    }

    func load(url: URL) {
        isNewTabPage = false
        urlString = url.absoluteString
        isSecure = url.scheme?.lowercased() == "https"
        let request = URLRequest(url: url)
        webView.load(request)
    }

    func load(request: URLRequest) {
        isNewTabPage = false
        if let u = request.url {
            urlString = u.absoluteString
            isSecure = u.scheme?.lowercased() == "https"
        }
        webView.load(request)
    }

    func goHome() {
        webView.stopLoading()
        isNewTabPage = true
        title = isIncognito ? "Tab ẩn danh" : "Tab mới"
        urlString = ""
        isSecure = false
    }

    func goBack() {
        if webView.canGoBack {
            webView.goBack()
        }
    }

    func goForward() {
        if webView.canGoForward {
            webView.goForward()
        }
    }

    func reloadOrStop() {
        if isLoading {
            webView.stopLoading()
        } else if !isNewTabPage {
            webView.reload()
        }
    }

    func toggleDesktopMode() {
        isDesktopMode.toggle()
        rebuildUserScripts()
        webView.customUserAgent = isDesktopMode ? BrowserScripts.desktopSafariUserAgent : BrowserScripts.mobileSafariUserAgent
        webView.configuration.defaultWebpagePreferences.preferredContentMode = isDesktopMode ? .desktop : .mobile
        if !isNewTabPage {
            if isDesktopMode {
                webView.evaluateJavaScript(BrowserScripts.desktopViewportScript(width: desktopViewportWidth, lockAutoZoom: lockAutoZoomOnFocus), completionHandler: nil)
            } else {
                webView.evaluateJavaScript(BrowserScripts.mobileViewportScript, completionHandler: nil)
            }
            if let currentURL = webView.url {
                webView.load(URLRequest(url: currentURL))
            } else {
                webView.reload()
            }
        }
    }

    func setDesktopViewportWidth(_ width: Int) {
        desktopViewportWidth = width
        if isDesktopMode {
            rebuildUserScripts()
            webView.evaluateJavaScript(BrowserScripts.desktopViewportScript(width: width, lockAutoZoom: lockAutoZoomOnFocus), completionHandler: nil)
            if !isNewTabPage {
                webView.reload()
            }
        }
    }

    private func rebuildUserScripts() {
        let controller = webView.configuration.userContentController
        controller.removeAllUserScripts()
        let focusScript = WKUserScript(
            source: BrowserScripts.focusTrackerScript,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: false
        )
        controller.addUserScript(focusScript)
        if isDesktopMode {
            let viewportScript = WKUserScript(
                source: BrowserScripts.desktopViewportScript(width: desktopViewportWidth, lockAutoZoom: lockAutoZoomOnFocus),
                injectionTime: .atDocumentEnd,
                forMainFrameOnly: true
            )
            controller.addUserScript(viewportScript)
        }
    }

    func setZoom(_ scale: Double) {
        let clamped = max(0.3, min(2.0, scale))
        zoomLevel = clamped
        webView.evaluateJavaScript(BrowserScripts.zoomScript(scale: clamped), completionHandler: nil)
    }

    func setLockAutoZoom(_ locked: Bool) {
        lockAutoZoomOnFocus = locked
        rebuildUserScripts()
        if isDesktopMode {
            webView.evaluateJavaScript(
                BrowserScripts.desktopViewportScript(width: desktopViewportWidth, lockAutoZoom: locked),
                completionHandler: nil
            )
        }
        savedScrollZoomScale = webView.scrollView.zoomScale
    }

    // MARK: - Desktop Keyboard Actions (Ctrl+A / Ctrl+C / Ctrl+V / Ctrl+X / Ctrl+Z / Copy All)

    func performSelectAll(completion: @escaping (String, Int) -> Void) {
        webView.evaluateJavaScript(BrowserScripts.selectAllScript) { result, _ in
            guard let json = result as? String,
                  let data = json.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion("error", 0)
                return
            }
            let scope = obj["scope"] as? String ?? "page"
            let length = obj["length"] as? Int ?? 0
            completion(scope, length)
        }
    }

    func performCopySelection(completion: @escaping (String) -> Void) {
        webView.evaluateJavaScript(BrowserScripts.copySelectionScript) { result, _ in
            completion((result as? String) ?? "")
        }
    }

    func performCopyAll(completion: @escaping (String, String) -> Void) {
        webView.evaluateJavaScript(BrowserScripts.copyAllScript) { result, _ in
            guard let json = result as? String,
                  let data = json.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion("error", "")
                return
            }
            let scope = obj["scope"] as? String ?? "page"
            let text = obj["text"] as? String ?? ""
            completion(scope, text)
        }
    }

    func performPaste(text: String, completion: @escaping (Bool, String) -> Void) {
        let script = BrowserScripts.pasteScript(text: text)
        webView.evaluateJavaScript(script) { result, _ in
            guard let json = result as? String,
                  let data = json.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion(false, "error")
                return
            }
            let ok = obj["ok"] as? Bool ?? false
            let detail = (obj["target"] as? String) ?? (obj["reason"] as? String) ?? ""
            completion(ok, detail)
        }
    }

    func performCut(completion: @escaping (Bool, String) -> Void) {
        webView.evaluateJavaScript(BrowserScripts.cutSelectionScript) { result, _ in
            guard let json = result as? String,
                  let data = json.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                completion(false, "")
                return
            }
            let ok = obj["ok"] as? Bool ?? false
            let text = obj["text"] as? String ?? ""
            completion(ok, text)
        }
    }

    func performUndo(completion: @escaping (Bool) -> Void) {
        webView.evaluateJavaScript(BrowserScripts.undoScript) { result, _ in
            let status = result as? String ?? ""
            completion(status == "ok")
        }
    }

    func findInPage(query: String, backward: Bool = false, completion: @escaping (Bool) -> Void) {
        webView.evaluateJavaScript(BrowserScripts.findInPageScript(query: query, backward: backward)) { result, _ in
            completion((result as? Bool) ?? false)
        }
    }

    // MARK: - URL Resolver

    static func resolveURL(from input: String) -> URL? {
        if let direct = URL(string: input),
           let scheme = direct.scheme?.lowercased(),
           ["http", "https", "about", "file"].contains(scheme) {
            return direct
        }

        // Check if input looks like a domain (e.g. "google.com", "vnexpress.net/tin-tuc")
        let hasSpaces = input.contains(" ")
        if !hasSpaces && input.contains(".") {
            if let withHTTPS = URL(string: "https://\(input)") {
                return withHTTPS
            }
        }

        // Fallback: Google Search
        var components = URLComponents(string: "https://www.google.com/search")
        components?.queryItems = [URLQueryItem(name: "q", value: input)]
        return components?.url
    }
}

// MARK: - WKNavigationDelegate

extension BrowserTab: WKNavigationDelegate {
    func webView(
        _ webView: WKWebView,
        decidePolicyFor navigationAction: WKNavigationAction,
        preferences: WKWebpagePreferences,
        decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
    ) {
        preferences.preferredContentMode = isDesktopMode ? .desktop : .mobile
        preferences.allowsContentJavaScript = true

        // Ensure Google Sign-In always sees a genuine WebKit/Safari UA so it never triggers "browser may not be secure"
        if BrowserScripts.requiresNativeSafariUA(for: navigationAction.request.url) {
            let safeUA = isDesktopMode ? BrowserScripts.desktopSafariUserAgent : BrowserScripts.mobileSafariUserAgent
            if webView.customUserAgent != safeUA {
                webView.customUserAgent = safeUA
            }
        }

        // Open target="_blank" in a new tab
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            if ["http", "https"].contains(url.scheme?.lowercased() ?? "") {
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.onOpenNewTab?(navigationAction.request, self.isIncognito)
                }
                decisionHandler(.cancel, preferences)
                return
            }
        }

        decisionHandler(.allow, preferences)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if isDesktopMode {
            webView.evaluateJavaScript(BrowserScripts.desktopViewportScript(width: desktopViewportWidth, lockAutoZoom: lockAutoZoomOnFocus), completionHandler: nil)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
            guard let self = self else { return }
            self.savedScrollZoomScale = self.webView.scrollView.zoomScale
        }
        if zoomLevel != 1.0 {
            webView.evaluateJavaScript(BrowserScripts.zoomScript(scale: zoomLevel), completionHandler: nil)
        }
        if !isIncognito, let url = webView.url?.absoluteString {
            let pageTitle = webView.title?.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedTitle = (pageTitle?.isEmpty == false) ? pageTitle! : (webView.url?.host ?? url)
            DispatchQueue.main.async { [weak self] in
                self?.onHistoryRecord?(resolvedTitle, url)
            }
        }
    }
}

// MARK: - WKUIDelegate

extension BrowserTab: WKUIDelegate {
    func webView(
        _ webView: WKWebView,
        createWebViewWith configuration: WKWebViewConfiguration,
        for navigationAction: WKNavigationAction,
        windowFeatures: WKWindowFeatures
    ) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.onOpenNewTab?(navigationAction.request, self.isIncognito)
            }
        }
        return nil
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptAlertPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping () -> Void
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let handler = self.onJSAlert else {
                completionHandler()
                return
            }
            handler(JSAlertRequest(kind: .alert(message: message, completion: completionHandler)))
        }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptConfirmPanelWithMessage message: String,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (Bool) -> Void
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let handler = self.onJSAlert else {
                completionHandler(false)
                return
            }
            handler(JSAlertRequest(kind: .confirm(message: message, completion: completionHandler)))
        }
    }

    func webView(
        _ webView: WKWebView,
        runJavaScriptTextInputPanelWithPrompt prompt: String,
        defaultText: String?,
        initiatedByFrame frame: WKFrameInfo,
        completionHandler: @escaping (String?) -> Void
    ) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self, let handler = self.onJSAlert else {
                completionHandler(nil)
                return
            }
            handler(JSAlertRequest(kind: .prompt(
                message: prompt,
                defaultText: defaultText ?? "",
                completion: completionHandler
            )))
        }
    }
}
