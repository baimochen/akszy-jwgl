import Foundation
import WebKit

/// 复用本地持久化的登录态（~/Library/Application Support/AkszyJW/cookies.json），注入 WKWebView。
enum CookieBridge {
    static var path: String { CookieFile.path }

    struct Raw: Decodable {
        let name: String
        let value: String
        let domain: String
        let path: String
    }

    static func load() -> [HTTPCookie] {
        CookieFile.migrateLegacyHomeFilesIfNeeded()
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
            let d = r.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            if d == "akszy.com" || d.hasSuffix(".akszy.com") { props[.secure] = "TRUE" }
            if let c = HTTPCookie(properties: props) { out.append(c) }
        }
        return out
    }

    /// 先清掉旧账号的 akszy.com cookie，再灌入当前账号 cookie，避免切换账号残留旧会话
    static func install(_ cookies: [HTTPCookie], into store: WKWebsiteDataStore,
                        completion: @escaping () -> Void) {
        let http = store.httpCookieStore
        http.getAllCookies { existing in
            let stale = existing.filter {
                let d = $0.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
                return d == "akszy.com" || d.hasSuffix(".akszy.com")
            }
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

    /// 清理 WKWebsiteDataStore 中所有 *.akszy.com 会话 Cookie（登出/切号必调）
    static func clearAllAkszyCookies() async {
        let http = await MainActor.run { WKWebsiteDataStore.default().httpCookieStore }
        let existing = await http.allCookies()
        for old in existing {
            let d = old.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            if d == "akszy.com" || d.hasSuffix(".akszy.com") {
                await http.deleteCookie(old)
            }
        }
    }

    static func clearCookies(forHosts hosts: Set<String>) async {
        let http = await MainActor.run { WKWebsiteDataStore.default().httpCookieStore }
        let existing = await http.allCookies()
        for old in existing {
            let d = old.domain.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
            if hosts.contains(d) {
                await http.deleteCookie(old)
            }
        }
    }
}
