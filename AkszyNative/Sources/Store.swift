import SwiftUI
import Combine

struct MenuItem: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let path: String          // 例如 /jskb/jskb_list.do
}

struct MenuGroup: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let items: [MenuItem]
}

@MainActor
final class AppStore: ObservableObject {
    @Published var groups: [MenuGroup] = []
    @Published var loadedMenu = false
    @Published var currentTitle = "阿克苏教务"
    @Published var isLoggedIn = false
    @Published var statusText = "正在连接…"

    let base = "https://jwgl.akszy.com/jsxsd/"
    let casURL: URL = {
        var c = URLComponents(string: "https://sso.akszy.com/cas/login")!
        c.queryItems = [URLQueryItem(name: "service",
                                     value: "https://jwgl.akszy.com/jsxsd/")]
        return c.url!
    }()

    static func absURL(_ path: String) -> URL? {
        if path.hasPrefix("http") { return URL(string: path) }
        let p = path.hasPrefix("/jsxsd") ? path : "/jsxsd" + path
        return URL(string: "https://jwgl.akszy.com" + p)
    }

    /// 原生 HTTP 直接拉取并解析后台菜单，避免依赖 WebView 首屏渲染
    func loadMenuNatively() async {
        do {
            let html = try await Net.get("/jsxsd/")
            let parsed = Self.parseMenu(html)
            if !parsed.isEmpty {
                applyMenu(parsed)
                isLoggedIn = true
                statusText = "已登录 · 教务系统"
                diag("原生菜单 \(groups.count) 组 / \(groups.reduce(0) { $0 + $1.items.count }) 项")
            }
        } catch {
            diag("原生菜单加载失败（将由 WebView 兜底）: \(error.localizedDescription)")
        }
    }

    func applyMenu(_ rawGroups: [MenuGroup]) {
        groups = Self.reorganize(rawGroups)
        loadedMenu = !groups.isEmpty
    }

    /// 将教务后台零碎且包含不合理的 17 个原始分组，重整为逻辑清晰的业务一级分组（保留所有原始功能项，未知角色项自动保留）
    static func reorganize(_ rawGroups: [MenuGroup]) -> [MenuGroup] {
        let allItems = rawGroups.flatMap { $0.items }
        guard !allItems.isEmpty else { return [] }

        let categories: [(name: String, match: (MenuItem) -> Bool)] = [
            ("授课与课务", { item in
                let p = item.path
                return p.contains("jskb_list")
                    || p.contains("jstksqcx")
                    || p.contains("kqgl")
                    || p.contains("skjhcx")
                    || p.contains("grjxrw")
                    || p.contains("xkxszj")
                    || p.contains("xstksh")
                    || p.contains("jsjy")
                    || p.contains("Meeting")
            }),
            ("课表与周历查询", { item in
                let p = item.path
                return p.contains("jxzl")
                    || p.contains("/kbcx/")
                    || p.contains("jxapcx")
                    || p.contains("llsykb")
            }),
            ("学生成绩", { item in
                let p = item.path
                return p.contains("/cjgl/")
                    || p.contains("cjdfccx")
                    || p.contains("cjqr")
            }),
            ("考试与考务", { item in
                item.path.contains("/jskw/")
            }),
            ("培养方案与开课", { item in
                let p = item.path
                return p.contains("/jspyfa/")
                    || p.contains("tskk")
                    || p.contains("zysq")
            }),
            ("评价、教材与科研", { item in
                let p = item.path
                return p.contains("/jspj/")
                    || p.contains("jsgzl")
                    || p.contains("jcsm")
                    || p.contains("njsjc")
                    || p.contains("/xmjl/")
                    || p.contains("/sxsxgl/")
            }),
            ("毕业设计", { item in
                item.path.contains("/bysj/")
            }),
            ("消息与个人设置", { item in
                let p = item.path
                return p.contains("/ggly/")
                    || p.contains("/grsz/")
                    || p.contains("/zxwd/")
                    || p.contains("/jsxx/")
            }),
        ]

        var buckets: [[MenuItem]] = Array(repeating: [], count: categories.count)
        var usedPaths = Set<String>()

        for item in allItems {
            if let idx = categories.firstIndex(where: { $0.match(item) }) {
                buckets[idx].append(item)
                usedPaths.insert(item.path)
            }
        }

        var result: [MenuGroup] = []
        for (idx, cat) in categories.enumerated() where !buckets[idx].isEmpty {
            result.append(MenuGroup(name: cat.name, items: buckets[idx]))
        }

        // 若有管理员/其他角色新增的未知项，按原分组名保留，确保不遗漏
        for rawGroup in rawGroups {
            let extra = rawGroup.items.filter { !usedPaths.contains($0.path) }
            if !extra.isEmpty {
                result.append(MenuGroup(name: rawGroup.name, items: extra))
            }
        }
        return result
    }

    static func parseMenu(_ html: String) -> [MenuGroup] {
        let segment: String
        if let r = html.range(of: "sidebar-menu") {
            segment = String(html[r.lowerBound...])
        } else {
            segment = html
        }

        let ns = segment as NSString
        var ranges: [NSRange] = []
        if let re = try? NSRegularExpression(pattern: "<li\\s+class=\"treeview[^\"]*\"[^>]*>") {
            ranges = re.matches(in: segment, range: NSRange(location: 0, length: ns.length)).map { $0.range }
        }
        guard !ranges.isEmpty else { return [] }

        var out: [MenuGroup] = []
        for i in 0..<ranges.count {
            let start = ranges[i].location + ranges[i].length
            let end = (i + 1 < ranges.count) ? ranges[i + 1].location : ns.length
            let chunk = ns.substring(with: NSRange(location: start, length: end - start))

            let gMatch = HTMLTable.groupMatches("<span>([^<]+)</span>", chunk).first
            let groupName = gMatch.flatMap { $0.count > 1 ? HTMLTable.strip($0[1]) : nil } ?? "其它"

            var items: [MenuItem] = []
            for m in HTMLTable.groupMatches("data-url=\"([^\"]+)\"[^>]*>([\\s\\S]*?)</a>", chunk) {
                guard m.count >= 3 else { continue }
                let url = HTMLTable.decodeEntities(m[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                let name = HTMLTable.strip(m[2])
                if !name.isEmpty, !url.isEmpty {
                    items.append(MenuItem(name: name, path: url))
                }
            }
            if !items.isEmpty {
                out.append(MenuGroup(name: groupName.isEmpty ? "其它" : groupName, items: items))
            }
        }
        return out
    }

    /// 从页面里抠菜单（就是后台那份 ul.sidebar-menu，供 WebView 兜底）
    static let menuJS = """
    (function(){
      const out = [];
      document.querySelectorAll('ul.sidebar-menu > li.treeview').forEach(function(li){
        const span = li.querySelector('a > span') || li.querySelector('span');
        const group = span ? span.innerText.trim() : '';
        const items = [];
        li.querySelectorAll('li[data-url]').forEach(function(x){
          const a = x.querySelector('a');
          const name = a ? a.innerText.trim() : '';
          const url = x.getAttribute('data-url');
          if (name && url) items.push({name: name, url: url});
        });
        if (items.length) out.push({group: group, items: items});
      });
      return JSON.stringify(out);
    })();
    """
}
