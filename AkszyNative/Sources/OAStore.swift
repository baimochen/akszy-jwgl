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
        case .doing, .center: return "doing"
        case .done: return "done"
        case .mine: return "mine"
        case .complete: return "complete"
        case .copy: return "copy"
        case .supervise: return "supervise"
        case .proxy: return "proxy"
        }
    }

    var mobileHash: String {
        switch self {
        case .doing: return "#/center/doing"
        case .done: return "#/center/done"
        case .mine: return "#/center/mine"
        case .complete: return "#/center/complete"
        case .copy: return "#/center/copy"
        case .supervise: return "#/center/supervise"
        case .proxy: return "#/center/proxy"
        case .center: return "#/center"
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

struct OAAttachmentItem: Identifiable, Hashable {
    let id: String
    let name: String
    let url: URL
    let sizeText: String
    let typeLabel: String
}

struct OADetailKV: Identifiable, Hashable {
    let id: String
    let label: String
    let value: String
}

struct OARowDetailPayload {
    var title: String
    var subtitle: String = ""
    var bodyText: String = ""
    var fields: [OADetailKV] = []
    var attachments: [OAAttachmentItem] = []
    var sourceLabel: String = "列表字段摘要"
    var isFallback: Bool = true
    var deepLinkURL: URL? = nil
    var extraMeta: [String: String] = [:]
}

enum OAWorkbenchActionKind: String, CaseIterable, Identifiable {
    case approve
    case reject
    case forward
    case markRead
    case delete

    var id: String { rawValue }

    var title: String {
        switch self {
        case .approve: return "同意"
        case .reject: return "退回"
        case .forward: return "转发"
        case .markRead: return "标已读"
        case .delete: return "删除"
        }
    }

    var icon: String {
        switch self {
        case .approve: return "checkmark.circle.fill"
        case .reject: return "arrow.uturn.backward.circle.fill"
        case .forward: return "arrowshape.turn.up.right.fill"
        case .markRead: return "envelope.open.fill"
        case .delete: return "trash.fill"
        }
    }

    var isDestructive: Bool {
        self == .reject || self == .delete
    }

    var tint: Color {
        switch self {
        case .approve: return .green
        case .reject: return .orange
        case .forward: return .blue
        case .markRead: return .teal
        case .delete: return .red
        }
    }

    var needsComment: Bool {
        self == .approve || self == .reject || self == .forward
    }

    var confirmTitle: String {
        switch self {
        case .approve: return "确认同意并提交？"
        case .reject: return "确认退回此流程？"
        case .forward: return "确认转发此流程？"
        case .markRead: return "确认标记为已读？"
        case .delete: return "确认删除此记录？"
        }
    }
}

extension OAModuleRoute {
    var workbenchItemId: String {
        switch self {
        case .workflow(let s):
            switch s {
            case .doing: return "doing"
            case .done: return "done"
            case .mine: return "mine"
            case .complete: return "complete"
            case .copy: return "copy"
            case .supervise: return "supervise"
            case .proxy: return "proxy"
            case .center: return "wfCenter"
            }
        case .createWorkflow: return "createWf"
        case .news: return "news"
        case .docs(let isAll): return isAll ? "sysDoc" : "docs"
        case .createDoc: return "createDoc"
        case .cloudDrive: return "drive"
        case .cowork: return "cowork"
        case .email: return "email"
        case .schedule: return "schedule"
        case .meeting: return "meeting"
        }
    }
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

    // MARK: - 云盘与新建文档模板

    func fetchCloudDriveItems(folderId: String? = nil) async throws -> [OATableRow] {
        let fid = (folderId ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var encodedFid = fid.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? fid
        if encodedFid.isEmpty { encodedFid = "0" }

        // 优先尝试泛微 Ecology 9 网盘/云盘 REST 接口
        let candidatePaths: [String] = [
            "/api/doc/networkdisk/list?folderId=\(encodedFid)&page=1&pageSize=40",
            "/api/doc/networkdisk/getFiles?folderId=\(encodedFid)&current=1&pageSize=40",
            "/api/doc/category/getCategoryList?parentid=\(encodedFid)&ismobile=1",
        ]
        for path in candidatePaths {
            if let res = try? await OANet.getOAJSON(path) {
                let rawList = extractFirstDictArray(res, keys: ["datas", "list", "files", "items", "result"])
                if !rawList.isEmpty {
                    return rawList.enumerated().map { idx, raw in
                        var row = toTableRow(raw, fallbackId: "drive-\(encodedFid)-\(idx)")
                        var f = row.fields
                        if f["isFolder"] == nil {
                            let isDir = stringVal(raw["isFolder"] ?? raw["isfolder"] ?? raw["isDir"]).lowercased()
                            let typeStr = stringVal(raw["type"] ?? raw["filetype"] ?? raw["nodeType"]).lowercased()
                            if isDir == "1" || isDir == "true" || typeStr.contains("folder") || typeStr.contains("dir") || path.contains("category") {
                                f["isFolder"] = "1"
                            } else {
                                f["isFolder"] = "0"
                            }
                        }
                        if f["folderId"] == nil {
                            let nextId = stringVal(raw["folderId"] ?? raw["id"] ?? raw["categoryid"])
                            if !nextId.isEmpty { f["folderId"] = nextId }
                        }
                        f["_source"] = "networkdisk"
                        row = OATableRow(id: row.id, fields: f)
                        return row
                    }
                }
            }
        }

        // 若校内云盘独立部署于 share.akszy.com，则回退展示 OA 可读文档库并明确标注回退来源
        let docs = try await fetchDocs(allDocs: false)
        return docs.map { doc in
            var f = doc.fields
            f["isFolder"] = "0"
            f["_cloudFallback"] = "1"
            if f["typename"] == nil {
                f["typename"] = f["seccategoryname"] ?? "OA 文档回退"
            }
            return OATableRow(id: doc.id, fields: f)
        }
    }

    func fetchDocTemplates() async throws -> [OATableRow] {
        // 尝试泛微新建文档分类 / 模板接口
        let paths = [
            "/api/doc/add/getDocTemplates?ismobile=1",
            "/api/doc/seccategory/getSecCategoryList?ismobile=1",
            "/api/doc/category/list?type=create&ismobile=1",
        ]
        for path in paths {
            if let res = try? await OANet.getOAJSON(path) {
                let rawList = extractFirstDictArray(res, keys: ["datas", "list", "templates", "items", "result"])
                if !rawList.isEmpty {
                    return rawList.enumerated().map { idx, raw in
                        var f = toTableRow(raw, fallbackId: "tpl-\(idx)").fields
                        if f["category"] == nil {
                            f["category"] = f["typename"] ?? f["parentName"] ?? f["maincategoryname"] ?? "通用文档"
                        }
                        if f["title"] == nil {
                            f["title"] = f["name"] ?? f["templatename"] ?? f["docsubject"] ?? "文档模板 #\(idx + 1)"
                        }
                        f["_source"] = "server"
                        return OATableRow(id: f["id"] ?? "tpl-\(idx)", fields: f)
                    }
                }
            }
        }

        // 尝试从系统文档抽样提取真实分类，并合并学校常用标准文档模板
        var rows: [OATableRow] = []
        if let docs = try? await fetchDocs(allDocs: true), !docs.isEmpty {
            var seen = Set<String>()
            for doc in docs {
                let cat = doc.firstValue(for: ["seccategoryname", "typename", "category", "maincategoryname"])
                if !cat.isEmpty && seen.insert(cat).inserted && rows.count < 8 {
                    rows.append(OATableRow(id: "cat-\(rows.count)", fields: [
                        "title": "\(cat)（参考模板）",
                        "category": cat,
                        "summary": "来源于学校 OA 现有文档目录「\(cat)」，可在网页编辑器中基于该目录新建文档。",
                        "creater": doc.firstValue(for: ["creater", "creatername", "owner"]),
                        "doclastmoddate": doc.firstValue(for: ["doclastmoddate", "createdate"]),
                        "_templateFallback": "1",
                    ]))
                }
            }
        }

        let builtIns: [(String, String, String, String)] = [
            ("tpl-notice", "通知公告标准模板", "通知公告", "标题：关于____的通知\n主送单位：各学院、各部门\n\n一、工作目标\n二、具体安排与时间节点\n三、工作要求与联系人\n\n阿克苏职业技术学院\n____年__月__日"),
            ("tpl-request", "校内工作请示模板", "公文", "标题：关于____的请示\n主送领导/部门：\n\n一、基本情况与背景\n二、拟请示事项及理由\n三、经费/资源需求说明\n\n妥否，请批示。"),
            ("tpl-report", "阶段工作报告模板", "工作总结", "标题：____阶段工作情况报告\n\n一、主要工作完成情况\n二、存在问题与原因分析\n三、下一步工作计划与建议"),
            ("tpl-minutes", "会议纪要模板", "会议管理", "会议名称：\n会议时间：\n会议地点：\n主持人：\n参会人员：\n记录人：\n\n一、议题审议情况\n二、会议决定与分工\n三、落实期限与督办人"),
            ("tpl-teach", "教学教务方案模板", "教学教务", "方案名称：\n适用专业/年级：\n牵头教研室：\n\n一、指导思想与教学目标\n二、课程与实训安排\n三、考核评价标准\n四、质量保障措施"),
            ("tpl-summary", "年度/学期总结模板", "工作总结", "标题：____学期/年度工作总结\n\n一、核心业绩与亮点\n二、数据指标完成情况\n三、不足之处与改进措施\n四、下一周期重点任务"),
        ]
        for (id, title, cat, outline) in builtIns {
            rows.append(OATableRow(id: id, fields: [
                "title": title,
                "category": cat,
                "summary": "标准化公文与教务文档提纲，支持一键复制或跳转 OA 网页编辑器新建。",
                "outline": outline,
                "_templateFallback": "1",
            ]))
        }
        return rows
    }

    // MARK: - 工作台行详情拉取（带优雅降级回退）

    func fetchRowDetail(itemId: String, row: OATableRow) async -> OARowDetailPayload {
        let baseTitle = row.firstValue(for: [
            "requestname", "requestnamenew", "subject", "docsubject",
            "title", "name", "workflowname", "coworkname"
        ])
        let resolvedTitle = baseTitle.isEmpty ? "记录 #\(row.id)" : baseTitle
        let deepLink = defaultDeepLink(itemId: itemId, row: row)
        var payload = OARowDetailPayload(
            title: resolvedTitle,
            subtitle: buildRowSubtitle(row),
            bodyText: row.firstValue(for: ["content", "summary", "outline", "remark", "description", "memo", "note"]),
            fields: buildFallbackKVs(from: row),
            attachments: extractAttachments(from: row.fields),
            sourceLabel: "列表字段摘要",
            isFallback: true,
            deepLinkURL: deepLink,
            extraMeta: row.fields
        )

        let id = resolveDetailIdentifier(itemId: itemId, row: row)
        guard !id.isEmpty, let encId = id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) else {
            return payload
        }

        let isWorkflow = ["doing", "done", "mine", "complete", "copy", "proxy", "supervise", "wfCenter"].contains(itemId)
        let isDoc = ["docs", "sysDoc", "drive"].contains(itemId)
        let isNews = itemId == "news"
        let isEmail = itemId == "email"
        let isCowork = itemId == "cowork"
        let isSchedule = itemId == "schedule"
        let isMeeting = itemId == "meeting"

        var candidateEndpoints: [String] = []
        if isWorkflow {
            candidateEndpoints = [
                "/api/workflow/reqform/loadForm?requestid=\(encId)&ismobile=1",
                "/api/workflow/reqform/requestLog?requestid=\(encId)&pageSize=15&current=1",
            ]
        } else if isEmail {
            candidateEndpoints = [
                "/api/email/view/mailDetail?mailId=\(encId)",
                "/api/email/view/info?id=\(encId)",
                "/api/email/view/getMailContent?mailid=\(encId)",
            ]
        } else if isNews {
            candidateEndpoints = [
                "/api/doc/news/detail?id=\(encId)",
                "/api/doc/detail/viewDoc?id=\(encId)",
                "/api/doc/mobile/docinfo?id=\(encId)",
            ]
        } else if isDoc {
            candidateEndpoints = [
                "/api/doc/detail/viewDoc?id=\(encId)",
                "/api/doc/mobile/docinfo?id=\(encId)",
            ]
        } else if isCowork {
            candidateEndpoints = [
                "/api/cowork/base/getCoworkDetail?id=\(encId)",
                "/api/cowork/discuss/getCoworkDiscussList?id=\(encId)&pagesize=15&pageNum=1",
            ]
        } else if isSchedule {
            candidateEndpoints = [
                "/api/workplan/calendar/viewPlan?id=\(encId)",
                "/api/workplan/detail/getPlan?id=\(encId)",
            ]
        } else if isMeeting {
            candidateEndpoints = [
                "/api/meeting/base/view?id=\(encId)",
                "/api/meeting/detail/getData?id=\(encId)",
            ]
        }

        var gotOnlineData = false
        var mergedFields: [String: String] = row.fields
        var bodyParts: [String] = []
        var fetchedAttachments: [OAAttachmentItem] = payload.attachments

        for path in candidateEndpoints {
            guard let json = try? await OANet.getOAJSON(path) else { continue }
            // 检查是否为空错误包或未登录状态
            let err = stringVal(json["errorCode"])
            if !err.isEmpty && err != "0" && err != "200" { continue }

            var hitInThisEndpoint = false

            if path.contains("requestLog") {
                let logs = extractFirstDictArray(json, keys: ["log_loglist", "datas", "list", "result"])
                if !logs.isEmpty {
                    let logLines = logs.prefix(12).compactMap { log -> String? in
                        let op = stripHTML(stringVal(log["operatorName"] ?? log["operator"] ?? log["lastname"]))
                        let node = stripHTML(stringVal(log["nodeName"] ?? log["nodename"]))
                        let time = stripHTML(stringVal(log["operateDate"] ?? log["operatedate"]))
                        let remark = stripHTML(stringVal(log["remark"] ?? log["logcontent"]))
                        let head = [op, node, time].filter { !$0.isEmpty }.joined(separator: " · ")
                        if head.isEmpty && remark.isEmpty { return nil }
                        return remark.isEmpty ? head : "\(head)\n\(remark)"
                    }
                    if !logLines.isEmpty {
                        bodyParts.append("【流转与签字意见】\n" + logLines.joined(separator: "\n\n"))
                        hitInThisEndpoint = true
                    }
                }
            } else if path.contains("getCoworkDiscussList") {
                let list = extractFirstDictArray(json, keys: ["datas", "list", "result"])
                if !list.isEmpty {
                    let lines = list.prefix(15).compactMap { d -> String? in
                        let who = stripHTML(stringVal(d["discussantName"] ?? d["createrName"] ?? d["creator"]))
                        let time = stripHTML(stringVal(d["createdate"] ?? d["createtime"]))
                        let content = stripHTML(stringVal(d["remark"] ?? d["content"]))
                        if content.isEmpty { return nil }
                        let head = [who, time].filter { !$0.isEmpty }.joined(separator: " · ")
                        return head.isEmpty ? content : "\(head)\n\(content)"
                    }
                    if !lines.isEmpty {
                        bodyParts.append("【协作讨论】\n" + lines.joined(separator: "\n\n"))
                        hitInThisEndpoint = true
                    }
                }
            } else {
                let dicts = unwrapDetailDicts(json)
                for d in dicts {
                    for (k, v) in d {
                        let s = stripHTML(stringVal(v))
                        if !s.isEmpty && s.count < 3000 {
                            if mergedFields[k] == nil || mergedFields[k]!.isEmpty {
                                mergedFields[k] = s
                            }
                        }
                    }
                    for bodyKey in ["doccontent", "newscontent", "content", "mailcontent", "remark", "description", "summary", "text"] {
                        if let raw = d[bodyKey] {
                            let clean = stripHTMLWithNewlines(stringVal(raw))
                            if clean.count > 6 && !bodyParts.contains(clean) {
                                bodyParts.append(clean)
                                hitInThisEndpoint = true
                            }
                        }
                    }
                    // 提取常见元数据用于写操作（如 workflowid / nodeid）
                    if let params = d["params"] as? [String: Any] {
                        for mk in ["workflowid", "nodeid", "lastnodeid", "requestid", "isremark", "currentnodetype"] {
                            let mv = stringVal(params[mk])
                            if !mv.isEmpty { mergedFields[mk] = mv }
                        }
                    }
                    let nestedAtts = extractAttachmentsFromJSON(d)
                    for att in nestedAtts where !fetchedAttachments.contains(where: { $0.url == att.url && $0.name == att.name }) {
                        fetchedAttachments.append(att)
                        hitInThisEndpoint = true
                    }
                }
                // 兼容 loadForm 的 maindata 字段结构
                if let mainData = json["maindata"] as? [String: Any] {
                    for (_, v) in mainData {
                        if let fieldObj = v as? [String: Any] {
                            let val = stripHTML(stringVal(fieldObj["value"] ?? fieldObj["specialobj"]))
                            if !val.isEmpty {
                                hitInThisEndpoint = true
                                if val.count > 60 && !bodyParts.contains(val) {
                                    bodyParts.append(val)
                                }
                            }
                        }
                    }
                }
            }

            if hitInThisEndpoint {
                gotOnlineData = true
            }
        }

        // 若 JSON 接口未命中正文，且 deepLink 不是 SPA #/ 空壳，则尝试解析 HTML 正文
        if !gotOnlineData, let link = deepLink, link.host == OANet.oaBase.host,
           !link.absoluteString.contains("#/") {
            if let (data, resp) = try? await OANet.follow(link), resp.statusCode == 200,
               let html = String(data: data, encoding: .utf8),
               !isSPAShellHTML(html) {
                let extracted = stripHTMLWithNewlines(html)
                if extracted.count > 40 {
                    bodyParts.append(String(extracted.prefix(2400)))
                    gotOnlineData = true
                }
            }
        }

        payload.extraMeta = mergedFields
        let mergedRow = OATableRow(id: row.id, fields: mergedFields)
        payload.fields = buildFallbackKVs(from: mergedRow)
        payload.attachments = fetchedAttachments
        if !bodyParts.isEmpty {
            payload.bodyText = bodyParts.joined(separator: "\n\n")
        }
        if gotOnlineData {
            payload.isFallback = false
            payload.sourceLabel = "在线实时详情"
        } else {
            payload.isFallback = true
            payload.sourceLabel = "列表字段摘要（接口未返回完整正文）"
        }
        return payload
    }

    // MARK: - AppSafetyUnlock 门禁写操作

    func performWorkbenchAction(itemId: String, row: OATableRow, action: String, comment: String) async throws -> String {
        guard AppSafetyUnlock.shared.isUnlocked else {
            throw OANetError.badResponse("当前处于只读安全保护状态，请先解锁写操作或使用网页模式办理。")
        }

        let trimmedComment = comment.trimmingCharacters(in: .whitespacesAndNewlines)
        let isWorkflow = ["doing", "done", "mine", "complete", "copy", "proxy", "supervise", "wfCenter"].contains(itemId)
        let isEmail = itemId == "email"

        if isWorkflow {
            let reqId = row.firstValue(for: ["requestid", "requestId", "id"])
            guard !reqId.isEmpty else {
                throw OANetError.badResponse("缺少 requestid，无法执行流程操作")
            }
            var wfId = row.firstValue(for: ["workflowid", "workflowId"])
            var nodeId = row.firstValue(for: ["nodeid", "currentnodeid"])

            if wfId.isEmpty || nodeId.isEmpty {
                let detail = await fetchRowDetail(itemId: itemId, row: row)
                if wfId.isEmpty { wfId = detail.extraMeta["workflowid"] ?? "" }
                if nodeId.isEmpty { nodeId = detail.extraMeta["nodeid"] ?? detail.extraMeta["currentnodeid"] ?? "" }
            }

            switch action {
            case OAWorkbenchActionKind.approve.rawValue, OAWorkbenchActionKind.reject.rawValue:
                let src = action == "approve" ? "submit" : "reject"
                var form: [String: String] = [
                    "requestid": reqId,
                    "src": src,
                    "remark": trimmedComment.isEmpty ? (action == "approve" ? "同意" : "退回修改") : trimmedComment,
                    "ismobile": "1",
                ]
                if !wfId.isEmpty { form["workflowid"] = wfId }
                if !nodeId.isEmpty { form["nodeid"] = nodeId }
                let res = try await OANet.postOAJSON("/api/workflow/reqform/requestOperation", form: form, allowRetryOnAuth: false)
                try ensureOAWriteSucceeded(res, fallbackError: action == "approve" ? "流程提交同意失败，请在网页模式确认必填字段" : "流程退回失败，请在网页模式办理")
                return action == "approve" ? "已提交同意意见" : "已退回此流程"

            case OAWorkbenchActionKind.forward.rawValue:
                throw OANetError.badResponse("转发流程需选择具体接收人员，请在网页模式办理转发。")

            case OAWorkbenchActionKind.delete.rawValue:
                let res = try await OANet.postOAJSON(
                    "/api/workflow/reqform/doDelete",
                    form: ["requestid": reqId, "ismobile": "1"],
                    allowRetryOnAuth: false
                )
                try ensureOAWriteSucceeded(res, fallbackError: "当前流程状态不支持删除，请在网页模式确认权限")
                return "已删除流程记录"

            default:
                throw OANetError.badResponse("不支持的流程操作：\(action)")
            }
        }

        if isEmail {
            let mailId = row.firstValue(for: ["mailid", "mailId", "id"])
            guard !mailId.isEmpty else {
                throw OANetError.badResponse("缺少邮件 ID")
            }
            switch action {
            case OAWorkbenchActionKind.markRead.rawValue:
                let res = try await OANet.postOAJSON(
                    "/api/email/list/updateReadStatus",
                    form: ["mailIds": mailId, "isRead": "1", "folderid": "0"],
                    allowRetryOnAuth: false
                )
                try ensureOAWriteSucceeded(res, fallbackError: "标记已读失败，请在网页模式查看")
                return "已标记为已读"

            case OAWorkbenchActionKind.delete.rawValue:
                let res = try await OANet.postOAJSON(
                    "/api/email/list/delete",
                    form: ["mailIds": mailId, "folderid": "0"],
                    allowRetryOnAuth: false
                )
                try ensureOAWriteSucceeded(res, fallbackError: "删除邮件失败，请在网页模式处理")
                return "已删除该邮件"

            default:
                throw OANetError.badResponse("不支持的邮件操作：\(action)")
            }
        }

        throw OANetError.badResponse("该模块写操作暂仅支持网页模式办理。")
    }

    private func ensureOAWriteSucceeded(_ res: [String: Any], fallbackError: String) throws {
        let status = stringVal(res["status"] ?? res["type"] ?? res["code"]).lowercased()
        let apiStatus = res["api_status"] as? Bool
        let flag = res["flag"] as? Bool
        let ok = status == "1" || status == "true" || status == "success" || status == "200" || apiStatus == true || flag == true
        if !ok {
            let msg = stripHTML(stringVal(res["msg"] ?? res["message"] ?? res["errMsg"] ?? res["detail"]))
            throw OANetError.badResponse(msg.isEmpty ? fallbackError : msg)
        }
    }

    private func resolveDetailIdentifier(itemId: String, row: OATableRow) -> String {
        switch itemId {
        case "doing", "done", "mine", "complete", "copy", "proxy", "supervise", "wfCenter":
            return row.firstValue(for: ["requestid", "requestId", "id"])
        case "email":
            return row.firstValue(for: ["mailid", "mailId", "id"])
        case "docs", "sysDoc", "news", "drive":
            return row.firstValue(for: ["docid", "id"])
        default:
            return row.firstValue(for: ["id", "requestid", "docid"])
        }
    }

    private func defaultDeepLink(itemId: String, row: OATableRow) -> URL? {
        let base = OANet.oaBase.absoluteString
        let reqId = row.firstValue(for: ["requestid", "requestId"])
        if ["doing", "done", "mine", "complete", "copy", "proxy", "supervise", "wfCenter"].contains(itemId), !reqId.isEmpty {
            return URL(string: "\(base)/spa/workflow/static4mobile/index.html#/req?requestid=\(reqId)")
        }
        let docId = row.firstValue(for: ["docid", "id"])
        if ["docs", "sysDoc", "news", "drive"].contains(itemId), !docId.isEmpty {
            if itemId == "drive" && row.fields["_cloudFallback"] != "1" {
                return URL(string: "https://share.akszy.com/sso")
            }
            return URL(string: "\(base)/spa/document/index.jsp?id=\(docId)")
        }
        if itemId == "email", !docId.isEmpty {
            return URL(string: "\(base)/spa/email/static4mobile/index.html#/view?id=\(docId)")
        }
        return nil
    }

    private func buildRowSubtitle(_ row: OATableRow) -> String {
        [
            row.firstValue(for: ["creater", "creatername", "creator", "sendname", "owner"]),
            row.firstValue(for: ["workflowname", "typename", "currentnodename", "category"]),
            row.firstValue(for: ["createdate", "senddate", "begindate", "doclastmoddate", "lastdiscussant"]),
        ].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private static let detailFieldLabels: [String: String] = [
        "requestid": "流程 ID", "requestname": "流程标题", "requestnamenew": "流程标题",
        "workflowname": "流程类型", "creater": "创建人", "creatername": "创建人",
        "creator": "创建人", "createdate": "创建日期", "createtime": "创建时间",
        "currentnodename": "当前节点", "unoperators": "未操作者", "receivetime": "接收时间",
        "receivedate": "接收日期", "subject": "主题", "docsubject": "文档标题",
        "sendname": "发件人", "senddate": "发送日期", "from": "发件人", "to": "收件人",
        "begindate": "开始日期", "begintime": "开始时间", "enddate": "结束日期",
        "endtime": "结束时间", "doclastmoddate": "最后修改", "owner": "负责人",
        "status": "状态", "typename": "分类", "seccategoryname": "目录",
        "category": "分类", "coworkname": "协作名称", "address": "地点",
        "roomname": "会议室", "location": "地点", "participants": "参与人",
        "lastdiscussant": "最后回复", "filesize": "文件大小", "requestmark": "流程编号",
        "currentstatus": "当前状态", "urgent": "紧急程度", "isurgent": "是否加急",
    ]

    private func buildFallbackKVs(from row: OATableRow) -> [OADetailKV] {
        row.fields
            .filter { k, v in
                let lk = k.lowercased()
                return !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                    && !lk.hasSuffix("span")
                    && !lk.hasPrefix("_")
                    && !["doccontent", "newscontent", "mailcontent", "content", "outline"].contains(lk)
                    && v.count <= 260
            }
            .sorted { $0.key < $1.key }
            .prefix(24)
            .map { k, v in
                OADetailKV(id: k, label: Self.detailFieldLabels[k.lowercased()] ?? k, value: v)
            }
    }

    private func extractFirstDictArray(_ root: [String: Any], keys: [String]) -> [[String: Any]] {
        for key in keys {
            if let arr = root[key] as? [[String: Any]], !arr.isEmpty { return arr }
            if let dict = root[key] as? [String: Any] {
                for inner in ["datas", "list", "files", "items", "records"] {
                    if let arr = dict[inner] as? [[String: Any]], !arr.isEmpty { return arr }
                }
            }
        }
        return []
    }

    private func unwrapDetailDicts(_ root: [String: Any]) -> [[String: Any]] {
        var out: [[String: Any]] = [root]
        for key in ["data", "datas", "result", "info", "detail", "doc", "mail"] {
            if let d = root[key] as? [String: Any] {
                out.append(d)
            }
        }
        return out
    }

    private func extractAttachments(from fields: [String: String]) -> [OAAttachmentItem] {
        var items: [OAAttachmentItem] = []
        for (k, v) in fields {
            let lk = k.lowercased()
            if (lk.contains("url") || lk.contains("file") || lk.contains("attach")) &&
                (v.hasPrefix("http://") || v.hasPrefix("https://") || v.hasPrefix("/weaver/") || v.hasPrefix("/spa/")) {
                if let url = v.hasPrefix("http") ? URL(string: v) : URL(string: v, relativeTo: OANet.oaBase)?.absoluteURL {
                    let name = fields["filename"] ?? fields["docaccname"] ?? url.lastPathComponent
                    items.append(OAAttachmentItem(
                        id: "\(k)-\(url.absoluteString)",
                        name: name.isEmpty ? "查看附件" : name,
                        url: url,
                        sizeText: fields["filesize"] ?? "",
                        typeLabel: url.pathExtension.uppercased()
                    ))
                }
            }
        }
        return items
    }

    private func extractAttachmentsFromJSON(_ dict: [String: Any]) -> [OAAttachmentItem] {
        var result: [OAAttachmentItem] = []
        for key in ["attachments", "attachmentList", "files", "docacc", "docAccList", "accList"] {
            guard let arr = dict[key] as? [[String: Any]] else { continue }
            for (idx, item) in arr.enumerated() {
                let name = stripHTML(stringVal(item["filename"] ?? item["name"] ?? item["imagefilename"] ?? item["title"]))
                let rawURL = stringVal(item["downloadUrl"] ?? item["downloadurl"] ?? item["loadurl"] ?? item["url"] ?? item["fileurl"])
                let fileId = stringVal(item["imagefileid"] ?? item["fileid"] ?? item["id"])
                let resolvedURL: URL?
                if !rawURL.isEmpty {
                    resolvedURL = rawURL.hasPrefix("http") ? URL(string: rawURL) : URL(string: rawURL, relativeTo: OANet.oaBase)?.absoluteURL
                } else if !fileId.isEmpty {
                    resolvedURL = URL(string: "/weaver/weaver.file.FileDownload?fileid=\(fileId)&download=1", relativeTo: OANet.oaBase)?.absoluteURL
                } else {
                    resolvedURL = nil
                }
                guard let url = resolvedURL else { continue }
                let size = stringVal(item["filesize"] ?? item["size"] ?? item["showSize"])
                let ext = (name as NSString).pathExtension.uppercased()
                result.append(OAAttachmentItem(
                    id: fileId.isEmpty ? "\(key)-\(idx)" : fileId,
                    name: name.isEmpty ? "附件 \(idx + 1)" : name,
                    url: url,
                    sizeText: size,
                    typeLabel: ext.isEmpty ? "FILE" : ext
                ))
            }
        }
        return result
    }

    private func isSPAShellHTML(_ html: String) -> Bool {
        let lower = html.lowercased()
        let hasRootContainer = lower.contains("id=\"container\"") || lower.contains("id=\"root\"") || lower.contains("id=\"app\"")
        let stripped = stripHTML(html)
        return hasRootContainer && stripped.count < 180
    }

    private func stripHTMLWithNewlines(_ s: String) -> String {
        s.replacingOccurrences(of: "(?i)<script[\\s\\S]*?</script>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(?i)<style[\\s\\S]*?</style>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "(?i)<br\\s*/?>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "(?i)</(p|div|li|tr|h[1-6])>", with: "\n", options: .regularExpression)
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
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
