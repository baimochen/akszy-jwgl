import Combine
import Foundation
import SwiftUI

enum OADestination: String, CaseIterable, Hashable, Identifiable {
    case chat = "即时消息"
    case messages = "待办与消息通知"
    case workbench = "办公工作台"
    case todo = "待办事宜"
    case contacts = "单位通讯录"
    case myDepartment = "我的部门"
    case orgTree = "组织结构"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .chat: return "bubble.left.and.bubble.right.fill"
        case .messages: return "bell.badge.fill"
        case .workbench: return "briefcase.fill"
        case .todo: return "doc.badge.clock.fill"
        case .contacts: return "person.2.fill"
        case .myDepartment: return "person.3.fill"
        case .orgTree: return "list.bullet.indent"
        }
    }

    var tint: Color {
        switch self {
        case .chat: return .cyan
        case .messages: return .pink
        case .workbench: return .blue
        case .todo: return .orange
        case .contacts: return .teal
        case .myDepartment: return .indigo
        case .orgTree: return .green
        }
    }
}

enum OAWorkflowScope: String, Hashable {
    case doing, done, mine, complete, copy, supervise, proxy, center

    var title: String {
        switch self {
        case .doing: return "待办事宜"
        case .done: return "已办事宜"
        case .mine: return "我的请求"
        case .complete: return "办结"
        case .copy: return "抄送"
        case .supervise: return "流程督办"
        case .proxy: return "流程代理"
        case .center: return "流程中心"
        }
    }

    var apiScope: String {
        switch self {
        case .doing, .copy, .supervise, .proxy, .center: return "doing"
        case .done: return "done"
        case .mine: return "mine"
        case .complete: return "complete"
        }
    }

    var mobileHash: String {
        switch self {
        case .doing: return "#/center/doing"
        case .done: return "#/center/done"
        case .mine: return "#/center/mine"
        case .complete: return "#/center/complete"
        case .copy, .supervise, .proxy, .center: return "#/center"
        }
    }
}

enum OAModuleRoute: Hashable {
    case workflow(OAWorkflowScope)
    case createWorkflow
    case news
    case docs(isAll: Bool)
    case createDoc
    case cloudDrive
    case cowork
    case email
    case schedule
    case meeting

    var mobileURLPath: String {
        switch self {
        case .workflow(let s): return "/spa/workflow/static4mobile/index.html\(s.mobileHash)"
        case .createWorkflow: return "/spa/workflow/static4mobile/index.html#/add?moduleid=10"
        case .news: return "/wui/index.html#/main/document/news"
        case .docs, .createDoc: return "/wui/index.html#/main/document/search"
        case .cloudDrive: return "https://share.akszy.com/sso"
        case .cowork: return "/spa/cowork/static4mobile/index.html#/communication"
        case .email: return "/spa/email/static4mobile/index.html#/inbox"
        case .schedule: return "/spa/workplan/static4mobile/index.html#/calendar/myCalendar"
        case .meeting: return "/spa/meeting/static4mobile/index.html#/calendar/allMeeting"
        }
    }
}

struct OAWorkbenchItem: Identifiable, Hashable {
    let id: String
    let title: String
    let icon: String
    let tint: Color
    let route: OAModuleRoute
    let badgeKey: String?

    /// 全部采用 Apple 原生 SF Symbols，对齐 18 项办公入口
    static let allItems: [OAWorkbenchItem] = [
        .init(id: "doing", title: "待办事宜", icon: "doc.badge.clock.fill", tint: .orange, route: .workflow(.doing), badgeKey: "1"),
        .init(id: "done", title: "已办事宜", icon: "checkmark.seal.fill", tint: .teal, route: .workflow(.done), badgeKey: "2"),
        .init(id: "mine", title: "我的请求", icon: "person.text.rectangle.fill", tint: .blue, route: .workflow(.mine), badgeKey: "3"),
        .init(id: "complete", title: "办结", icon: "checkmark.circle.fill", tint: .green, route: .workflow(.complete), badgeKey: nil),

        .init(id: "copy", title: "抄送", icon: "arrowshape.turn.up.right.fill", tint: .pink, route: .workflow(.copy), badgeKey: nil),
        .init(id: "createWf", title: "新建流程", icon: "plus.circle.fill", tint: .indigo, route: .createWorkflow, badgeKey: nil),
        .init(id: "proxy", title: "流程代理", icon: "arrow.triangle.branch", tint: .cyan, route: .workflow(.proxy), badgeKey: "5"),
        .init(id: "supervise", title: "流程督办", icon: "exclamationmark.bubble.fill", tint: .red, route: .workflow(.supervise), badgeKey: nil),

        .init(id: "wfCenter", title: "流程中心", icon: "flowchart.fill", tint: .blue, route: .workflow(.center), badgeKey: nil),
        .init(id: "news", title: "新闻", icon: "newspaper.fill", tint: .purple, route: .news, badgeKey: nil),
        .init(id: "docs", title: "文档", icon: "doc.text.fill", tint: .indigo, route: .docs(isAll: false), badgeKey: nil),
        .init(id: "drive", title: "云盘", icon: "icloud.fill", tint: .cyan, route: .cloudDrive, badgeKey: nil),

        .init(id: "createDoc", title: "新建文档", icon: "doc.badge.plus", tint: .teal, route: .createDoc, badgeKey: nil),
        .init(id: "sysDoc", title: "系统文档", icon: "folder.fill", tint: .mint, route: .docs(isAll: true), badgeKey: nil),
        .init(id: "cowork", title: "协作", icon: "bubble.left.and.text.bubble.right.fill", tint: .blue, route: .cowork, badgeKey: nil),
        .init(id: "email", title: "邮件", icon: "envelope.fill", tint: .orange, route: .email, badgeKey: nil),

        .init(id: "schedule", title: "日程", icon: "calendar", tint: .red, route: .schedule, badgeKey: nil),
        .init(id: "meeting", title: "会议", icon: "person.3.fill", tint: .green, route: .meeting, badgeKey: nil),
    ]
}

struct OAUserProfile {
    var userId: String = ""
    var loginId: String = ""
    var name: String = ""
    var department: String = ""
    var subCompany: String = ""
    var secLevel: String = ""
    var avatarPath: String = ""
}

struct OATableRow: Identifiable {
    let id: String
    let fields: [String: String]

    func firstValue(for keys: [String]) -> String {
        for k in keys {
            if let v = fields[k]?.trimmingCharacters(in: .whitespacesAndNewlines), !v.isEmpty {
                return v
            }
        }
        return ""
    }
}

struct OAContactPerson: Identifiable, Hashable {
    let id: String
    let name: String
    let shortName: String
    let workcode: String
    let department: String
    let subCompany: String
    let jobTitle: String
    let mobile: String
    let email: String
    let avatarPath: String
}

enum OAOrgNodeType: String, Hashable {
    case company, subCompany, department
}

struct OAOrgNode: Identifiable, Hashable {
    let id: String
    let name: String
    let type: OAOrgNodeType
    var count: Int?
}

struct OACreateWorkflowGroup: Identifiable {
    struct Entry: Identifiable {
        let id: String
        let name: String
        let mobileURL: String
    }
    let id: String
    let name: String
    let items: [Entry]
}

struct OAMessageGroupItem: Identifiable {
    let id: String
    let title: String
    let count: Int
}

@MainActor
final class OAStore: ObservableObject {
    @Published var user = OAUserProfile()
    @Published var flowCounts: [String: Int] = [:]
    @Published var msgCount: Int = 0
    @Published var msgGroups: [OAMessageGroupItem] = []
    @Published var recentTodoItems: [OATableRow] = []
    @Published var recentNewsItems: [OATableRow] = []
    @Published var isLoadingOverview = false
    @Published var loadedOverview = false
    @Published var statusError: String?
    @Published var unreadChatCount: Int = 0

    let chat = OAChatStore()
    private var chatCancellable: AnyCancellable?
    private var unreadCancellable: AnyCancellable?
    private static let avatarCache: NSCache<NSString, PlatformImage> = {
        let c = NSCache<NSString, PlatformImage>()
        c.countLimit = 180
        c.totalCostLimit = 30 * 1024 * 1024
        return c
    }()

    init() {
        chatCancellable = chat.objectWillChange.sink { [weak self] _ in
            self?.objectWillChange.send()
        }
        unreadCancellable = chat.$conversations
            .map { $0.reduce(0) { $0 + max(0, $1.unreadCount) } }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] count in
                self?.unreadChatCount = count
            }
    }

    func reset() {
        OANet.reloadForActiveAccount()
        Self.avatarCache.removeAllObjects()
        chat.reset()
        user = OAUserProfile()
        flowCounts = [:]
        msgCount = 0
        msgGroups = []
        recentTodoItems = []
        recentNewsItems = []
        loadedOverview = false
        statusError = nil
    }

    func cachedAvatarImage(path: String) -> PlatformImage? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("icon_m_wev8"), !trimmed.contains("icon_w_wev8") else { return nil }
        return Self.avatarCache.object(forKey: trimmed as NSString)
    }

    func loadAvatarImage(path: String) async -> PlatformImage? {
        let trimmed = path.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !trimmed.contains("icon_m_wev8"), !trimmed.contains("icon_w_wev8") else { return nil }
        let cacheKey = trimmed as NSString
        if let cached = Self.avatarCache.object(forKey: cacheKey) {
            return cached
        }
        let url: URL? = trimmed.hasPrefix("http")
            ? URL(string: trimmed)
            : URL(string: trimmed, relativeTo: OANet.oaBase)?.absoluteURL
        guard let url, let (data, resp) = try? await OANet.follow(url),
              resp.statusCode == 200,
              let img = PlatformImage(data: data) else {
            return nil
        }
        Self.avatarCache.setObject(img, forKey: cacheKey)
        return img
    }

    func loadOverview(force: Bool = false) async {
        if loadedOverview && !force { return }
        isLoadingOverview = true
        statusError = nil
        defer { isLoadingOverview = false }

        do {
            let sync = try await OANet.getOAJSON("/api/ecode/sync")
            var parsedUser = false
            if let data = sync["_data"] as? [String: Any],
               let u = data["_user"] as? [String: Any] {
                user = OAUserProfile(
                    userId: stringVal(u["id"] ?? u["resourceId"]),
                    loginId: stringVal(u["loginId"]),
                    name: stringVal(u["lastName"]),
                    department: stringVal(u["departmentName"]),
                    subCompany: stringVal(u["subCompanyName"]),
                    secLevel: stringVal(u["secLevel"]),
                    avatarPath: ""
                )
                parsedUser = true
            }
            if let baseTitle = try? await OANet.getOAJSON("/api/hrm/resource/getResourceBaseTitle?isMobx=1"),
               let res = baseTitle["result"] as? [String: Any] {
                let pic = stringVal(res["messagerurl"])
                if !pic.isEmpty { user.avatarPath = pic }
                if user.name.isEmpty { user.name = stringVal(res["lastname"]) }
            }
            if parsedUser { loadedOverview = true }
        } catch {
            statusError = error.localizedDescription
        }

        await refreshCountsAndMessages()
    }

    func refreshCountsAndMessages() async {
        async let flowTask: Void = loadPortalFlowCounts()
        async let msgTask: Void = loadMessageSummary()
        async let imTask: Void = chat.ensureConnectedAndRefresh()
        async let todoTask: [OATableRow]? = try? fetchWorkflows(scope: .doing)
        async let newsTask: [OATableRow]? = try? fetchNews()
        let (_, _, _, todos, news) = await (flowTask, msgTask, imTask, todoTask, newsTask)
        if let todos { recentTodoItems = Array(todos.prefix(5)) }
        if let news { recentNewsItems = Array(news.prefix(5)) }
    }

    private func loadPortalFlowCounts() async {
        guard let obj = try? await OANet.getPortalJSON("/api/portal/fanwei/getFolwConut"),
              let arr = obj["data"] as? [[String: Any]] else { return }
        var map: [String: Int] = [:]
        for item in arr {
            let key = stringVal(item["systemURl"])
            let cnt = intVal(item["messageCount"])
            if !key.isEmpty { map[key] = cnt }
        }
        flowCounts = map
    }

    func loadMessageSummary() async {
        if let cObj = try? await OANet.getOAJSON("/api/msgcenter/homepage/getMsgCount") {
            msgCount = intVal(cObj["count"])
        }
        if let listObj = try? await OANet.getOAJSON("/api/msgcenter/homepage/getMsgTypeNumberList?groupid=&keyword="),
           let items = listObj["item"] as? [[String: Any]] {
            msgGroups = items.enumerated().map { idx, it in
                OAMessageGroupItem(
                    id: stringVal(it["id"]).isEmpty ? "\(idx)" : stringVal(it["id"]),
                    title: stringVal(it["typename"] ?? it["title"] ?? it["name"] ?? "通知消息"),
                    count: intVal(it["count"] ?? it["num"])
                )
            }
        }
    }

    // MARK: - 通讯录与组织结构

    func fetchOrgRoot() async throws -> (rootName: String, rootCount: Int?, categories: [OAOrgNode]) {
        let res = try await OANet.getOAJSON(
            "/api/public/browser/data/1?cmd=v2resourcetree&virtualtype=1&status=8&isNoAccount=1&ismobile=1"
        )
        let datas = res["datas"] as? [String: Any] ?? [:]
        let rootName = stringVal(datas["lastname"]).isEmpty ? "阿克苏职业技术学院" : stringVal(datas["lastname"])
        let rawChildren = datas["children"] as? [[String: Any]] ?? []
        var cats = rawChildren.compactMap { item -> OAOrgNode? in
            let id = stringVal(item["id"])
            let name = stringVal(item["lastname"] ?? item["name"])
            guard !id.isEmpty, !name.isEmpty else { return nil }
            let type: OAOrgNodeType = stringVal(item["type"]) == "dept" ? .department : .subCompany
            return OAOrgNode(id: id, name: name, type: type, count: nil)
        }
        let rootCnt = await fetchOrgNodeCount(subCompanyId: nil, departmentId: nil)
        await withTaskGroup(of: (Int, Int?).self) { group in
            for idx in cats.indices {
                let node = cats[idx]
                group.addTask {
                    let c = await self.fetchOrgNodeCount(
                        subCompanyId: node.type == .subCompany ? node.id : nil,
                        departmentId: node.type == .department ? node.id : nil
                    )
                    return (idx, c)
                }
            }
            for await (idx, c) in group {
                cats[idx].count = c
            }
        }
        return (rootName, rootCnt, cats)
    }

    func fetchSubCompanyDepartments(subCompanyId: String) async throws -> [OAOrgNode] {
        let res = try await OANet.getOAJSON(
            "/api/public/browser/data/1?cmd=v2resourcetree&type=subcom&id=\(subCompanyId)&virtualtype=1&status=8&isNoAccount=1&ismobile=1"
        )
        let rawList = res["datas"] as? [[String: Any]] ?? []
        var depts = rawList.compactMap { item -> OAOrgNode? in
            let id = stringVal(item["id"])
            let name = stringVal(item["lastname"] ?? item["name"])
            guard !id.isEmpty, !name.isEmpty else { return nil }
            let t = stringVal(item["type"])
            let nodeType: OAOrgNodeType = t == "subcom" ? .subCompany : .department
            return OAOrgNode(id: id, name: name, type: nodeType, count: nil)
        }
        await withTaskGroup(of: (Int, Int?).self) { group in
            for idx in depts.indices {
                let node = depts[idx]
                group.addTask {
                    let c = await self.fetchOrgNodeCount(
                        subCompanyId: node.type == .subCompany ? node.id : nil,
                        departmentId: node.type == .department ? node.id : nil
                    )
                    return (idx, c)
                }
            }
            for await (idx, c) in group {
                depts[idx].count = c
            }
        }
        return depts
    }

    func fetchDepartmentMembers(departmentId: String) async throws -> [OAContactPerson] {
        let res = try await OANet.getOAJSON(
            "/api/public/browser/data/1?cmd=v2resourcetree&type=dept&id=\(departmentId)&virtualtype=1&status=8&isNoAccount=1&ismobile=1"
        )
        return extractResourceArray(res["datas"]).map(parseMobileResource)
    }

    func fetchContactsByCmd(_ cmd: String, keyword: String = "") async throws -> [OAContactPerson] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        var path = "/api/public/browser/data/1?cmd=\(cmd)&virtualtype=1&status=8&isNoAccount=1&ismobile=1&min=1&max=300"
        if cmd == "branch" { path += "&alllevel=1" }
        if !q.isEmpty, let enc = q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
            path += "&lastname=\(enc)&keyword=\(enc)"
        }
        let res = try await OANet.getOAJSON(path)
        let arr = extractResourceArray(res["datas"])
        if !arr.isEmpty {
            return arr.map(parseMobileResource)
        }
        if cmd == "branch" || cmd == "newly" {
            return []
        }
        var form: [String: String] = [
            "tabkey": cmd == "underling" ? "default_1" : "default_3",
            "showAllLevel": "1",
        ]
        if !q.isEmpty { form["resourcename"] = q }
        let searchRes = try await OANet.postOAJSON("/api/hrm/search/getHrmSearchResult", form: form)
        let key = stringVal(searchRes["sessionkey"])
        guard !key.isEmpty else { return [] }
        let rows = try await fetchEcTable(sessionKey: key, pageSize: 200)
        return rows.map { row in
            let name = row.firstValue(for: ["lastname", "lastnameSpan"])
            return OAContactPerson(
                id: row.id,
                name: name,
                shortName: String(name.suffix(2)),
                workcode: row.firstValue(for: ["workcode"]),
                department: row.firstValue(for: ["departmentid", "departmentidspan"]),
                subCompany: row.firstValue(for: ["subcompanyid1", "subcompanyid1span"]),
                jobTitle: row.firstValue(for: ["jobtitle", "jobtitlespan"]),
                mobile: row.firstValue(for: ["mobile"]),
                email: row.firstValue(for: ["email"]),
                avatarPath: ""
            )
        }.filter { !$0.name.isEmpty }
    }

    func fetchOrgNodeCount(subCompanyId: String?, departmentId: String?) async -> Int? {
        var form: [String: String] = [
            "tabkey": "default_3",
            "showAllLevel": "1",
        ]
        if let subCompanyId {
            form["subcompanyid1"] = subCompanyId
        } else if let departmentId {
            form["departmentid"] = departmentId
        } else {
            form["virtualtype"] = "1"
        }
        guard let res = try? await OANet.postOAJSON("/api/hrm/search/getHrmSearchResult", form: form) else {
            return nil
        }
        let key = stringVal(res["sessionkey"])
        guard !key.isEmpty,
              let cntObj = try? await OANet.postOAJSON("/api/ec/dev/table/counts", form: ["dataKey": key]) else {
            return nil
        }
        return intVal(cntObj["count"])
    }

    private func extractResourceArray(_ any: Any?) -> [[String: Any]] {
        if let arr = any as? [[String: Any]] {
            return arr.filter { stringVal($0["type"]).isEmpty || stringVal($0["type"]) == "resource" }
        }
        if let dict = any as? [String: Any] {
            if let children = dict["children"] as? [[String: Any]] { return extractResourceArray(children) }
            if let users = dict["users"] as? [[String: Any]] { return extractResourceArray(users) }
        }
        return []
    }

    private func parseMobileResource(_ item: [String: Any]) -> OAContactPerson {
        let name = stripHTML(stringVal(item["lastname"] ?? item["lastnamespan"] ?? item["name"]))
        var short = String(name.suffix(2))
        var pic = stringVal(item["icon"] ?? item["messagerurl"] ?? item["img"])
        if let reqParamsStr = item["requestParams"] as? String,
           let data = reqParamsStr.data(using: .utf8),
           let rp = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            let rpShort = stringVal(rp["shortname"])
            if !rpShort.isEmpty { short = rpShort }
            let rpPic = stringVal(rp["messagerurl"])
            if !rpPic.isEmpty { pic = rpPic }
        }
        return OAContactPerson(
            id: stringVal(item["id"]).isEmpty ? UUID().uuidString : stringVal(item["id"]),
            name: name,
            shortName: short.isEmpty ? "人" : short,
            workcode: stringVal(item["workcode"]),
            department: stripHTML(stringVal(item["departmentname"] ?? item["departmentidspan"])),
            subCompany: stripHTML(stringVal(item["subcompanyname"] ?? item["subcompanyid1span"])),
            jobTitle: stripHTML(stringVal(item["jobtitlename"] ?? item["jobtitlespan"] ?? item["jobtitle"])),
            mobile: stringVal(item["mobile"]),
            email: stringVal(item["email"]),
            avatarPath: pic
        )
    }

    // MARK: - 工作台模块通用数据

    func fetchWorkflows(scope: OAWorkflowScope) async throws -> [OATableRow] {
        let res = try await OANet.getOAJSON(
            "/api/workflow/mobile/getListResult?moduleid=10&menuid=10&viewType=1&mobileTabId=-1&ismobile=1&viewScope=\(scope.apiScope)"
        )
        let key = stringVal(res["datas"] ?? res["sessionkey"])
        guard !key.isEmpty else { return [] }
        return try await fetchEcTable(sessionKey: key, pageSize: 30)
    }

    func fetchCreateWorkflowGroups() async throws -> [OACreateWorkflowGroup] {
        let res = try await OANet.getOAJSON("/api/workflow/createreq/wfinfo?needall=1&tabkey=1&menuid=10&ismobile=1")
        guard let arr = res["datas"] as? [[String: Any]] else { return [] }
        return arr.map { g in
            let beans = (g["wfbeans"] as? [[String: Any]] ?? []).map { b in
                OACreateWorkflowGroup.Entry(
                    id: stringVal(b["id"]),
                    name: stringVal(b["name"]),
                    mobileURL: stringVal(b["mobileurl"])
                )
            }
            return OACreateWorkflowGroup(
                id: stringVal(g["id"]),
                name: stringVal(g["typeName"]),
                items: beans
            )
        }.filter { !$0.items.isEmpty }
    }

    func fetchDocs(allDocs: Bool) async throws -> [OATableRow] {
        let viewCond = allDocs ? "0" : "2"
        let res = try await OANet.getOAJSON("/api/doc/searchlist/list?viewcondition=\(viewCond)&menuIds=2,760")
        let key = stringVal(res["sessionkey"] ?? res["datas"])
        guard !key.isEmpty else { return [] }
        return try await fetchEcTable(sessionKey: key, pageSize: 30)
    }

    func fetchNews() async throws -> [OATableRow] {
        let res = try await OANet.getOAJSON("/api/doc/news/list?id=1")
        let list = res["list"] as? [[String: Any]] ?? []
        return list.enumerated().map { idx, raw in toTableRow(raw, fallbackId: "news-\(idx)") }
    }

    func fetchCowork() async throws -> [OATableRow] {
        let res = try await OANet.getOAJSON(
            "/api/cowork/base/getCoworkList?type=all&labelid=allTab&orderType=important&layout=1&pagesize=30&pageNum=1"
        )
        let list = (res["datas"] as? [[String: Any]]) ?? (res["list"] as? [[String: Any]]) ?? []
        return list.enumerated().map { idx, raw in toTableRow(raw, fallbackId: "cowork-\(idx)") }
    }

    func fetchEmails() async throws -> (unread: Int, rows: [OATableRow]) {
        let uObj = try? await OANet.getOAJSON("/api/portal/emailmenu/unreadCount")
        let unread = intVal(uObj?["inboxUnreadCount"])
        let res = try await OANet.getOAJSON("/api/email/list/allList?folderid=0&menu_folderid=0&current=1&pageSize=20")
        let bean = res["tableBean"] as? [String: Any]
        let list = (bean?["datas"] as? [[String: Any]]) ?? (res["datas"] as? [[String: Any]]) ?? []
        let rows = list.enumerated().map { idx, raw in toTableRow(raw, fallbackId: "mail-\(idx)") }
        return (unread, rows)
    }

    func fetchScheduleEvents() async throws -> [OATableRow] {
        let res = try await OANet.postOAJSON("/api/workplan/calendar/MyCalendar", form: [:])
        let list = (res["mobileEvents"] as? [[String: Any]]) ?? (res["events"] as? [[String: Any]]) ?? []
        return list.enumerated().map { idx, raw in toTableRow(raw, fallbackId: "wp-\(idx)") }
    }

    func fetchMeetingEvents() async throws -> [OATableRow] {
        let res = try await OANet.postOAJSON("/api/meeting/calendar/getData", form: [:])
        let list = (res["mobileEvents"] as? [[String: Any]]) ?? (res["events"] as? [[String: Any]]) ?? []
        return list.enumerated().map { idx, raw in toTableRow(raw, fallbackId: "mt-\(idx)") }
    }

    func fetchEcTable(sessionKey: String, page: Int = 1, pageSize: Int = 30) async throws -> [OATableRow] {
        let res = try await OANet.postOAJSON("/api/ec/dev/table/datas", form: [
            "dataKey": sessionKey,
            "current": "\(page)",
            "pageSize": "\(pageSize)",
        ])
        let datas = res["datas"] as? [[String: Any]] ?? []
        return datas.enumerated().map { idx, raw in toTableRow(raw, fallbackId: "\(sessionKey)-\(idx)") }
    }

    private func toTableRow(_ raw: [String: Any], fallbackId: String) -> OATableRow {
        var flat: [String: String] = [:]
        for (k, v) in raw {
            let clean = stripHTML(stringVal(v))
            if !clean.isEmpty { flat[k] = clean }
        }
        let rowId = flat["requestid"] ?? flat["id"] ?? flat["docid"] ?? fallbackId
        return OATableRow(id: rowId, fields: flat)
    }

    private func stringVal(_ any: Any?) -> String {
        guard let any else { return "" }
        if let s = any as? String { return s }
        if let n = any as? NSNumber { return n.stringValue }
        if let d = any as? [String: Any], let label = d["label"] as? String { return label }
        return ""
    }

    private func intVal(_ any: Any?) -> Int {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String, let i = Int(s) { return i }
        return 0
    }

    private func stripHTML(_ s: String) -> String {
        s.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
