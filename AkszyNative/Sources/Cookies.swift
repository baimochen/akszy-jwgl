import Foundation
import WebKit

/// 复用 Python 版存下来的登录态（~/akszy_cookies.json），省得再登一次。
enum CookieBridge {
    static let path = NSString(string: "~/akszy_cookies.json").expandingTildeInPath

    struct Raw: Decodable {
        let name: String
        let value: String
        let domain: String
        let path: String
    }

    static func load() -> [HTTPCookie] {
        guard let data = FileManager.default.contents(atPath: path),
              let list = try? JSONDecoder().decode([Raw].self, from: data)
        else { return [] }

        var out: [HTTPCookie] = []
        for r in list {
            var props: [HTTPCookiePropertyKey: Any] = [
                .name: r.name,
                .value: r.value,
                .domain: r.domain,
                .path: r.path.isEmpty ? "/" : r.path,
            ]
            // 只有 https 站点的会话 cookie，统一标 secure
            if r.domain.contains("akszy.com") { props[.secure] = "TRUE" }
            if let c = HTTPCookie(properties: props) { out.append(c) }
        }
        return out
    }

    /// 先清掉旧账号的 akszy.com cookie，再灌入当前账号 cookie，避免切换账号残留旧会话
    static func install(_ cookies: [HTTPCookie], into store: WKWebsiteDataStore,
                        completion: @escaping () -> Void) {
        let http = store.httpCookieStore
        http.getAllCookies { existing in
            let stale = existing.filter { $0.domain.contains("akszy.com") }
            let group = DispatchGroup()
            for old in stale {
                group.enter()
                http.delete(old) { group.leave() }
            }
            group.notify(queue: .main) {
                guard !cookies.isEmpty else { completion(); return }
                let setGroup = DispatchGroup()
                for c in cookies {
                    setGroup.enter()
                    http.setCookie(c) { setGroup.leave() }
                }
                setGroup.notify(queue: .main) { completion() }
            }
        }
    }
}
