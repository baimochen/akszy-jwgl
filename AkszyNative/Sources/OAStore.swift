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

    // MARK: - 泛微 e-cology 9 HRM 人事卡片动态编辑（头像 / 办公地点 / 电话 / 传真 / 邮箱 / 办公室）

    struct HRMFormOption: Identifiable, Hashable {
        let key: String
        let showname: String
        var id: String { key }
    }

    struct HRMFormField: Identifiable, Equatable {
        let key: String
        let label: String
        var value: String
        var displayValue: String
        let conditionType: String   // INPUT / SELECT / BROWSER / TEXTAREA / DATEPICKER ...
        let viewAttr: Int           // 1=只读, 2=可编辑, 3=必填可编辑
        let browserType: String     // 如 locationid -> "262"
        let options: [HRMFormOption]
        let groupTitle: String
        let isHidden: Bool
        var id: String { key }
        var isEditable: Bool { viewAttr >= 2 && !isHidden }
        var isRequired: Bool { viewAttr == 3 }
    }

    struct HRMProfileForm: Equatable {
        let hrmId: String
        let editcontact: String
        let avatarPath: String
        let canEditAvatar: Bool
        let fields: [HRMFormField]
        let rawDefaults: [String: String]
        let showFormFields: Set<String>
    }

    func fetchMyHRMProfileForm() async throws -> HRMProfileForm {
        var hrmId = user.userId.trimmingCharacters(in: .whitespacesAndNewlines)
        var avatarPath = user.avatarPath

        if let baseTitle = try? await OANet.getOAJSON("/api/hrm/resource/getResourceBaseTitle?isMobx=1"),
           let res = baseTitle["result"] as? [String: Any] {
            let rid = stringVal(res["id"])
            if !rid.isEmpty { hrmId = rid }
            let pic = stringVal(res["messagerurl"])
            if !pic.isEmpty {
                avatarPath = pic
                user.avatarPath = pic
            }
            if user.name.isEmpty {
                let ln = stringVal(res["lastname"])
                if !ln.isEmpty { user.name = ln }
            }
        }
        if hrmId.isEmpty {
            let sync = try await OANet.getOAJSON("/api/ecode/sync")
            if let data = sync["_data"] as? [String: Any],
               let u = data["_user"] as? [String: Any] {
                hrmId = stringVal(u["id"] ?? u["resourceId"])
                if !hrmId.isEmpty { user.userId = hrmId }
            }
        }
        guard !hrmId.isEmpty else {
            throw OANetError.badResponse("未能获取 OA 人员 ID，请先刷新 OA 首页或重新登录")
        }

        let cardURL = "/api/hrm/resource/getResourceCard?operation=getResourceBaseView&is_multilang_set=true&viewattr=2&id=\(hrmId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? hrmId)"
        let cardRes = try await OANet.getOAJSON(cardURL)
        guard let result = cardRes["result"] as? [String: Any] else {
            let msg = stringVal(cardRes["message"] ?? cardRes["msg"])
            throw OANetError.badResponse(msg.isEmpty ? "读取 OA 个人资料表单失败" : msg)
        }

        var canEditAvatar = true
        let encRightId = hrmId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? hrmId
        if let rightRes = try? await OANet.getOAJSON("/api/hrm/usericon/getHasRight?userId=\(encRightId)") {
            if let b = rightRes["hasRight"] as? Bool {
                canEditAvatar = b
            } else if let s = rightRes["hasRight"] as? String {
                let low = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if low == "false" || low == "0" { canEditAvatar = false }
            }
        }

        let editcontact = stringVal(result["editcontact"])
        let groups = result["conditions"] as? [[String: Any]] ?? []
        var fields: [HRMFormField] = []
        var rawDefaults: [String: String] = [:]
        var showFormFields = Set<String>()
        var seenKeys = Set<String>()

        for group in groups {
            let groupTitle = stringVal(group["title"])
            let groupHide = (group["hide"] as? Bool) == true
            let items = group["items"] as? [[String: Any]] ?? []
            for item in items {
                let domkeys = item["domkey"] as? [Any] ?? []
                guard let firstKeyAny = domkeys.first else { continue }
                let key = stringVal(firstKeyAny)
                guard !key.isEmpty else { continue }
                let condType = stringVal(item["conditionType"]).uppercased()
                if condType == "RESOURCEIMG" { continue }

                let otherParams = item["otherParams"] as? [String: Any] ?? [:]
                let itemHide = groupHide || (otherParams["hide"] as? Bool) == true

                var val = ""
                var displayVal = ""
                if let rawVal = item["value"] {
                    if let arr = rawVal as? [Any] {
                        val = arr.map { stringVal($0) }.filter { !$0.isEmpty }.joined(separator: ",")
                    } else {
                        val = stringVal(rawVal)
                    }
                }
                var browserType = ""
                var opts: [HRMFormOption] = []
                if let bParam = item["browserConditionParam"] as? [String: Any] {
                    browserType = stringVal(bParam["type"])
                    if let replaceDatas = bParam["replaceDatas"] as? [[String: Any]], !replaceDatas.isEmpty {
                        let ids = replaceDatas.map { stringVal($0["id"]) }.filter { !$0.isEmpty }
                        let names = replaceDatas.map { stringVal($0["name"]) }.filter { !$0.isEmpty }
                        if val.isEmpty && !ids.isEmpty { val = ids.joined(separator: ",") }
                        if !names.isEmpty { displayVal = names.joined(separator: ", ") }
                    }
                }
                if let rawOpts = item["options"] as? [[String: Any]] {
                    for opt in rawOpts {
                        let ok = stringVal(opt["key"])
                        let sn = stringVal(opt["showname"])
                        opts.append(HRMFormOption(key: ok, showname: sn))
                        if (opt["selected"] as? Bool) == true && val.isEmpty {
                            val = ok
                        }
                    }
                }
                if condType == "SELECT", displayVal.isEmpty {
                    displayVal = opts.first(where: { $0.key == val })?.showname ?? val
                }
                if displayVal.isEmpty {
                    displayVal = stringVal(item["showname"])
                }

                rawDefaults[key] = val
                if !itemHide { showFormFields.insert(key) }
                if seenKeys.contains(key) { continue }
                seenKeys.insert(key)

                let viewAttr: Int = {
                    if let bp = item["browserConditionParam"] as? [String: Any], condType == "BROWSER" {
                        if let v = bp["viewAttr"] as? Int { return v }
                        if let v = Int(stringVal(bp["viewAttr"])) { return v }
                    }
                    if let v = item["viewAttr"] as? Int { return v }
                    if let v = Int(stringVal(item["viewAttr"])) { return v }
                    return 2
                }()
                let label = stripHTML(stringVal(item["label"]))
                fields.append(HRMFormField(
                    key: key,
                    label: label.isEmpty ? key : label,
                    value: val,
                    displayValue: displayVal,
                    conditionType: condType,
                    viewAttr: viewAttr,
                    browserType: browserType,
                    options: opts,
                    groupTitle: groupTitle,
                    isHidden: itemHide
                ))
            }
        }

        let resolvedId = stringVal(result["id"]).isEmpty ? hrmId : stringVal(result["id"])
        return HRMProfileForm(
            hrmId: resolvedId,
            editcontact: editcontact,
            avatarPath: avatarPath,
            canEditAvatar: canEditAvatar,
            fields: fields,
            rawDefaults: rawDefaults,
            showFormFields: showFormFields
        )
    }

    /// 查询泛微通用 Browser 选择项（如办公地点 type=262）
    func fetchHRMBrowserOptions(type: String) async -> [HRMFormOption] {
        let cleanType = type.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanType.isEmpty else { return [] }
        let encType = cleanType.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? cleanType

        // 1) 主路径：/api/public/browser/data/<type> 返回 sessionKey，再查 /api/ec/dev/table/datas
        if let res = try? await OANet.getOAJSON("/api/public/browser/data/\(encType)?type=\(encType)&page=1&pageSize=100"),
           let sessionKey = res["datas"] as? String, !sessionKey.isEmpty,
           let table = try? await OANet.postOAJSON("/api/ec/dev/table/datas", form: [
               "dataKey": sessionKey,
               "current": "1",
               "pageSize": "100",
           ]),
           let rows = table["datas"] as? [[String: Any]], !rows.isEmpty {
            var out: [HRMFormOption] = []
            var seen = Set<String>()
            for row in rows {
                let id = stripHTML(stringVal(row["id"] ?? row["randomFieldId"]))
                guard !id.isEmpty, !seen.contains(id) else { continue }
                seen.insert(id)
                let name = stripHTML(stringVal(
                    row["locationname"] ?? row["locationnamespan"] ?? row["name"] ?? row["address1"] ?? row["showname"]
                ))
                let desc = stripHTML(stringVal(row["locationdesc"] ?? row["locationdescspan"]))
                let label: String
                if !name.isEmpty && !desc.isEmpty && desc != name {
                    label = "\(name)（\(desc)）"
                } else {
                    label = name.isEmpty ? id : name
                }
                out.append(HRMFormOption(key: id, showname: label))
            }
            if !out.isEmpty { return out }
        }

        // 2) 兜底路径：/api/public/browser/complete/<type> 返回 JSON 字符串数组
        if let res = try? await OANet.getOAJSON("/api/public/browser/complete/\(encType)?q=&type=\(encType)"),
           let rawStr = res["datas"] as? String,
           let data = rawStr.data(using: .utf8),
           let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
            return arr.compactMap { item in
                let id = stringVal(item["id"])
                let name = stringVal(item["name"])
                guard !id.isEmpty else { return nil }
                return HRMFormOption(key: id, showname: name.isEmpty ? id : name)
            }
        }
        return []
    }

    func saveMyHRMProfile(form: HRMProfileForm, editedValues: [String: String]) async throws {
        var params = form.rawDefaults
        for (k, v) in editedValues {
            params[k] = v.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        // 必填校验（仅校验当前界面可见且可编辑的必填字段）
        for f in form.fields where f.isEditable && f.isRequired {
            let v = (params[f.key] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if v.isEmpty {
                throw OANetError.badResponse("「\(f.label)」不能为空")
            }
        }

        // 对齐官方 saveEditCard：保存前调用 hrmResourceCheck（只读校验）
        var checkItems: [URLQueryItem] = [
            URLQueryItem(name: "id", value: form.hrmId),
            URLQueryItem(name: "sensitiveWordconfirm", value: "1"),
        ]
        for k in ["lastname", "workcode", "managerid", "mobile", "mobilecall"] where form.showFormFields.contains(k) {
            checkItems.append(URLQueryItem(name: k, value: params[k] ?? ""))
        }
        var comps = URLComponents()
        comps.path = "/api/hrm/resource/hrmResourceCheck"
        comps.queryItems = checkItems
        if let checkPath = comps.string,
           let checkRes = try? await OANet.getOAJSON(checkPath) {
            let st = stringVal(checkRes["status"])
            let msgType = stringVal(checkRes["messagetype"])
            if st == "-1" && msgType != "confirm" {
                let msg = stripHTML(stringVal(checkRes["message"] ?? checkRes["msg"]))
                throw OANetError.badResponse(msg.isEmpty ? "OA 资料校验未通过" : msg)
            }
        }

        params["operation"] = "editresourcebasicinfo"
        params["id"] = form.hrmId
        params["editcontact"] = form.editcontact

        // 写操作禁止自动重放
        let saveRes = try await OANet.postOAJSON("/api/hrm/resource/editResource", form: params, allowRetryOnAuth: false)
        let statusStr = stringVal(saveRes["status"])
        guard statusStr == "1" else {
            let msg = stripHTML(stringVal(saveRes["message"] ?? saveRes["msg"]))
            throw OANetError.badResponse(msg.isEmpty ? "保存 OA 个人资料失败" : msg)
        }
        if let baseTitle = try? await OANet.getOAJSON("/api/hrm/resource/getResourceBaseTitle?isMobx=1"),
           let res = baseTitle["result"] as? [String: Any] {
            let pic = stringVal(res["messagerurl"])
            if !pic.isEmpty { user.avatarPath = pic }
            let ln = stringVal(res["lastname"])
            if !ln.isEmpty { user.name = ln }
        }
    }

    func saveMyHRMAvatar(hrmId: String, jpegData: Data) async throws {
        guard !hrmId.isEmpty, !jpegData.isEmpty else {
            throw OANetError.badResponse("头像数据无效")
        }
        let dataUrl = "data:image/jpeg;base64,\(jpegData.base64EncodedString())"
        // 写操作禁止自动重放
        let res = try await OANet.postOAJSON(
            "/api/hrm/usericon/saveUserIcon",
            form: [
                "userId": hrmId,
                "imageDataUrl": dataUrl,
            ],
            allowRetryOnAuth: false
        )
        guard stringVal(res["status"]) == "1" else {
            let msg = stripHTML(stringVal(res["message"] ?? res["msg"]))
            throw OANetError.badResponse(msg.isEmpty ? "保存 OA 头像失败" : msg)
        }
        if let baseTitle = try? await OANet.getOAJSON("/api/hrm/resource/getResourceBaseTitle?isMobx=1"),
           let r = baseTitle["result"] as? [String: Any] {
            let pic = stringVal(r["messagerurl"])
            if !pic.isEmpty { user.avatarPath = pic }
        }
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
