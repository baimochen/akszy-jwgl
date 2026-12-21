import SwiftUI
import WebKit

private let diagQueue = DispatchQueue(label: "com.akszy.jwgl.diag")
func diag(_ msg: String) {
    let line = "\(Date().formatted(date: .omitted, time: .standard))  \(msg)\n"
    diagQueue.async {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("akszy_native.log")
        if let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
           (attrs[.size] as? Int64 ?? 0) > 2 * 1024 * 1024 {
            try? FileManager.default.removeItem(at: url)
        }
        guard let data = line.data(using: .utf8) else { return }
        if let h = try? FileHandle(forWritingTo: url) {
            defer { try? h.close() }
            _ = try? h.seekToEnd()
            try? h.write(contentsOf: data)
        } else {
            try? data.write(to: url, options: .atomic)
        }
    }
}

#if os(macOS)
struct WebView: NSViewRepresentable {
    @ObservedObject var store: AppStore
    @Binding var goTo: String?

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }
    func makeNSView(context: Context) -> WKWebView { makeWebView(context: context) }
    func updateNSView(_ web: WKWebView, context: Context) { updateWebView(web, context: context) }
}
#else
struct WebView: UIViewRepresentable {
    @ObservedObject var store: AppStore
    @Binding var goTo: String?

    func makeCoordinator() -> Coordinator { Coordinator(store: store) }
    func makeUIView(context: Context) -> WKWebView { makeWebView(context: context) }
    func updateUIView(_ web: WKWebView, context: Context) { updateWebView(web, context: context) }
}
#endif

extension WebView {
    func makeWebView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()          // 登录状态持久化
        cfg.preferences.isElementFullscreenEnabled = true

        let web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = context.coordinator
        web.uiDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        #if os(macOS)
        web.setValue(false, forKey: "drawsBackground")   // 让毛玻璃透出来
        #else
        web.isOpaque = false
        web.backgroundColor = .clear
        #endif
        context.coordinator.web = web
        let start = URL(string: store.base)
        let jar = CookieBridge.load()
        diag("注入 cookie \(jar.count) 条")
        CookieBridge.install(jar, into: cfg.websiteDataStore) {
            context.coordinator.cookiesInstalled = true
            let pending = context.coordinator.pendingURL ?? start
            context.coordinator.pendingURL = nil
            if let pending {
                web.load(URLRequest(url: pending))
            }
        }
        context.coordinator.observeCookies()
        return web
    }

    func updateWebView(_ web: WKWebView, context: Context) {
        guard let target = goTo, let url = AppStore.absURL(target) else { return }
        if !context.coordinator.cookiesInstalled {
            context.coordinator.pendingURL = url
        } else if web.url?.absoluteString != url.absoluteString {
            web.load(URLRequest(url: url))
        }
        DispatchQueue.main.async { goTo = nil }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let store: AppStore
        weak var web: WKWebView?
        var cookiesInstalled = false
        var pendingURL: URL?
        private var token: NSObjectProtocol?

        init(store: AppStore) { self.store = store }

        deinit {
            if let token { NotificationCenter.default.removeObserver(token) }
        }

        private static func isAllowedNavigation(_ url: URL) -> Bool {
            guard let scheme = url.scheme?.lowercased(),
                  scheme == "http" || scheme == "https" else { return false }
            guard let host = url.host?.lowercased() else { return false }
            return host == "akszy.com" || host.hasSuffix(".akszy.com")
        }

        func observeCookies() {
            token = NotificationCenter.default.addObserver(
                forName: .syncWebCookies, object: nil, queue: .main
            ) { [weak self] _ in
                guard let self, let web = self.web else { return }
                let jar = CookieBridge.load()
                CookieBridge.install(jar, into: web.configuration.websiteDataStore) {
                    self.cookiesInstalled = true
                    if let target = self.pendingURL ?? URL(string: self.store.base) {
                        self.pendingURL = nil
                        web.load(URLRequest(url: target))
                    }
                }
            }
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel); return
            }
            if url.absoluteString == "about:blank" || Self.isAllowedNavigation(url) {
                decisionHandler(.allow)
                return
            }
            if let scheme = url.scheme?.lowercased(), scheme == "https" {
                PlatformActions.openURL(url)
            }
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard let url = webView.url else { return }
            diag("didFinish \(url.host ?? "")\(url.path)")
            let host = url.host?.lowercased() ?? ""
            let logged = (host == "jwgl.akszy.com")
            DispatchQueue.main.async {
                self.store.isLoggedIn = logged
                self.store.statusText = logged ? "已登录 · 教务系统" : "未登录 · 请先登录"
            }
            webView.evaluateJavaScript("document.title") { title, _ in
                if let t = title as? String, !t.isEmpty {
                    DispatchQueue.main.async { self.store.currentTitle = t }
                }
            }
            if logged && !store.loadedMenu {
                webView.evaluateJavaScript(AppStore.menuJS) { raw, _ in
                    guard let s = raw as? String,
                          let data = s.data(using: .utf8),
                          let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
                    else { return }
                    var groups: [MenuGroup] = []
                    for g in arr {
                        let name = g["group"] as? String ?? ""
                        let items = (g["items"] as? [[String: String]] ?? []).map {
                            MenuItem(name: $0["name"] ?? "", path: $0["url"] ?? "")
                        }
                        if !items.isEmpty { groups.append(MenuGroup(name: name, items: items)) }
                    }
                    DispatchQueue.main.async {
                        self.store.applyMenu(groups)
                        diag("menu \(self.store.groups.count) 组 / \(self.store.groups.reduce(0){ $0 + $1.items.count }) 项")
                    }
                }
            }
        }

        // target=_blank 的链接在当前视图打开（仅限 *.akszy.com 协议白名单）
        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction,
                     windowFeatures: WKWindowFeatures) -> WKWebView? {
            if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
                if Self.isAllowedNavigation(url) {
                    webView.load(URLRequest(url: url))
                } else if url.scheme?.lowercased() == "https" {
                    PlatformActions.openURL(url)
                }
            }
            return nil
        }
    }
}
