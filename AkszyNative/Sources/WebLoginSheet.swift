import SwiftUI
import WebKit

/// 兜底：用内嵌网页登录一次（验证码在网页里能看清），
/// 登录成功后把 cookie 取出来，交给原生部分，之后就不用再登了。
struct WebLoginSheet: View {
    let onDone: ([String: String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var loading = true

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("网页登录（验证码会更清楚）").font(AppFont.f(13, .semibold))
                Spacer()
                if loading { ProgressView().controlSize(.small) }
                Button("取消") { dismiss() }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)

            Divider()

            WebLoginWebView(onFinish: { cookies in
                onDone(cookies)
                dismiss()
            }, onProgress: { loading = $0 })
        }
        .desktopSheetFrame(width: 560, height: 660)
    }
}

#if os(macOS)
struct WebLoginWebView: NSViewRepresentable {
    let onFinish: ([String: String]) -> Void
    let onProgress: (Bool) -> Void

    func makeCoordinator() -> Coord { Coord(self) }
    func makeNSView(context: Context) -> WKWebView { makeWebView(context: context) }
    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
#else
struct WebLoginWebView: UIViewRepresentable {
    let onFinish: ([String: String]) -> Void
    let onProgress: (Bool) -> Void

    func makeCoordinator() -> Coord { Coord(self) }
    func makeUIView(context: Context) -> WKWebView { makeWebView(context: context) }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
#endif

extension WebLoginWebView {
    func makeWebView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .nonPersistent()      // 只用来取一次 cookie，不污染
        let web = WKWebView(frame: .zero, configuration: cfg)
        web.navigationDelegate = context.coordinator
        var comps = URLComponents(string: "https://sso.akszy.com/cas/login")!
        comps.queryItems = [URLQueryItem(name: "service", value: "https://jwgl.akszy.com/jsxsd/")]
        web.load(URLRequest(url: comps.url!))
        return web
    }

    final class Coord: NSObject, WKNavigationDelegate {
        let owner: WebLoginWebView
        init(_ o: WebLoginWebView) { owner = o }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            owner.onProgress(true)
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            owner.onProgress(false)
            guard let host = webView.url?.host, host.contains("jwgl.akszy.com") else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { cookies in
                var map: [String: String] = [:]
                for c in cookies where c.domain.contains("akszy.com") {
                    map[c.name] = c.value
                }
                if map["JSESSIONID"] != nil {
                    DispatchQueue.main.async { self.owner.onFinish(map) }
                }
            }
        }
    }
}
