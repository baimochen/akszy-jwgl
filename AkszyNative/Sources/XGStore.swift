import Foundation
import SwiftUI

enum XGDestination: String, CaseIterable, Hashable, Identifiable {
    case home = "学工首页"
    case affairs = "学工应用"
    case processCenter = "事务中心"
    case holiday = "请假管理"
    case studentStats = "学生统计"
    case contacts = "学院通讯录"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "graduationcap.fill"
        case .affairs: return "square.grid.2x2.fill"
        case .processCenter: return "doc.badge.clock.fill"
        case .holiday: return "calendar.badge.clock"
        case .studentStats: return "chart.pie.fill"
        case .contacts: return "person.3.fill"
        }
    }

    var tint: Color {
        switch self {
        case .home: return .indigo
        case .affairs: return .blue
        case .processCenter: return .orange
        case .holiday: return .pink
        case .studentStats: return .teal
        case .contacts: return .green
        }
    }
}

enum XGNativeModule: Hashable {
    case processCenter(initialTab: Int)
    case holidayManage
    case holidayStats
    case studentStats
    case studentCollect
    case apartment
    case notices
    case webFallback(title: String, route: String)
}

enum XGIconMapper {
    static func icon(for name: String, route: String = "") -> String {
        if name.contains("请假") && name.contains("统计") { return "chart.bar.doc.horizontal" }
        if name.contains("请假") { return "calendar.badge.clock" }
        if name.contains("待办") || name.contains("事务") { return "doc.badge.clock.fill" }
        if name.contains("申请") { return "square.and.pencil" }
        if name.contains("迎新") { return "sparkles" }
        if name.contains("公寓") || name.contains("住宿") || name.contains("床") || name.contains("宿舍") { return "bed.double.fill" }
        if name.contains("卫生") { return "checkmark.seal.fill" }
        if name.contains("违纪") || name.contains("晚归") { return "exclamationmark.triangle.fill" }
        if name.contains("统计") || route.contains("Statis") { return "chart.pie.fill" }
        if name.contains("采集") || route.contains("Collect") { return "checklist" }
        if name.contains("考核") { return "rosette" }
        if name.contains("困难") || name.contains("资助") { return "heart.text.square.fill" }
        if name.contains("勤工") { return "briefcase.fill" }
        if name.contains("公告") { return "megaphone.fill" }
        if name.contains("提醒") || name.contains("消息") { return "bell.badge.fill" }
        return "app.badge.fill"
    }

    static func tint(for name: String) -> Color {
        if name.contains("请假") { return .orange }
        if name.contains("迎新") { return .pink }
        if name.contains("公寓") || name.contains("宿舍") { return .teal }
        if name.contains("统计") || name.contains("采集") { return .blue }
        if name.contains("考核") { return .purple }
        if name.contains("困难") || name.contains("勤工") { return .green }
        return .indigo
    }

    static func resolveModule(name: String, route: String) -> XGNativeModule {
        if route.contains("sm-holiday/teacher/main") || name == "请假管理" { return .holidayManage }
        if route.contains("sm-holiday/teacher/index") || name == "请假统计" { return .holidayStats }
        if route.contains("stuInforStatis") || name == "学生信息统计" { return .studentStats }
        if route.contains("studentInfoCollect") || name == "学生信息采集" { return .studentCollect }
        if route == "#/apartment" || name == "公寓管理" { return .apartment }
        if route.contains("processCenter") { return .processCenter(initialTab: 0) }
        return .webFallback(title: name, route: route)
    }
}

struct XGUserProfile {
    var userId: String = ""
    var userName: String = ""
    var departmentId: String = ""
    var departmentName: String = ""
    var userType: String = ""

    var displayName: String { userName.isEmpty ? userId : userName }
}

struct XGAuditCounts {
    var todoCount = 0
    var applyCount = 0
    var participatedCount = 0
    var waitReadCount = 0
    var businessCount = 0
    var draftCount = 0
}

struct XGAppItem: Identifiable, Hashable {
    let id: String
    let name: String
    let route: String
    let category: String
    let hot: Bool
}

struct XGAppCategory: Identifiable, Hashable {
    let id: String
    let name: String
    let items: [XGAppItem]
}

struct XGCollegeContact: Identifiable, Hashable {
    let id: String
    let name: String
    let count: Int
    let classes: [String]
}

struct XGRecordItem: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let badge: String
    let rawFields: [String: String]
}

struct XGStudentStats {
    var total = 0
    var girls = 0
    var boys = 0
}

@MainActor
final class XGStore: ObservableObject {
    @Published var user = XGUserProfile()
    @Published var audit = XGAuditCounts()
    @Published var collects: [XGAppItem] = []
    @Published var recommends: [XGAppItem] = []
    @Published var appCategories: [XGAppCategory] = []
    @Published var colleges: [XGCollegeContact] = []
    @Published var studentStats = XGStudentStats()
    @Published var msgBadgeCount = 0
    @Published var notices: [XGRecordItem] = []
    @Published var reminds: [XGRecordItem] = []
    @Published var loading = false
    @Published var loadedOverview = false
    @Published var errorMsg: String?

    func reset() {
        XGNet.reloadForActiveAccount()
        user = XGUserProfile()
        audit = XGAuditCounts()
        collects = []
        recommends = []
        appCategories = []
        colleges = []
        studentStats = XGStudentStats()
        msgBadgeCount = 0
        notices = []
        reminds = []
        loadedOverview = false
        errorMsg = nil
    }

    func loadOverview(force: Bool = false) async {
        if loadedOverview && !force { return }
        loading = true
        errorMsg = nil
        defer { loading = false }

        do {
            let uData = try await XGNet.bootstrapFromCAS(forceRefresh: force)
            user.userId = str(uData["userId"])
            user.userName = str(uData["userName"])
            user.departmentId = str(uData["departmentId"])
            user.departmentName = str(uData["departmentName"])
            user.userType = str(uData["userType"])
            loadedOverview = true
        } catch {
            errorMsg = error.localizedDescription
            return
        }

        await refreshDashboardData()
    }

    func refreshDashboardData() async {
        async let auditTask: Void = loadAuditCounts()
        async let appsTask: Void = loadAllAppsAndShortcuts()
        async let msgTask: Void = loadNoticesAndReminds()
        async let statsTask: Void = loadStudentStats()
        async let contactTask: Void = loadColleges()
        _ = await (auditTask, appsTask, msgTask, statsTask, contactTask)
    }

    private func loadAuditCounts() async {
        guard let obj = try? await XGNet.getAPI("/api/sm-bpm-expansion/process/Audit/auditTabinfo/get"),
              let d = obj["data"] as? [String: Any] else { return }
        audit = XGAuditCounts(
            todoCount: int(d["todoCount"]),
            applyCount: int(d["applyCount"]),
            participatedCount: int(d["participatedCount"]),
            waitReadCount: int(d["waitReadCount"]),
            businessCount: int(d["businessCount"]),
            draftCount: int(d["draftCount"])
        )
    }

    private func loadAllAppsAndShortcuts() async {
        if let colObj = try? await XGNet.getAPI("/api/zhxg-fwgl/CollectAppManagement/getCollectAppInfo?czd=mobile"),
           let arr = colObj["data"] as? [[String: Any]] {
            collects = arr.compactMap { it in
                let name = str(it["YYMC"])
                let route = str(it["YYLJ"])
                guard !name.isEmpty else { return nil }
                return XGAppItem(id: str(it["YYID"]).isEmpty ? name : str(it["YYID"]),
                                 name: name, route: route, category: "收藏", hot: false)
            }
        }

        if let recObj = try? await XGNet.getAPI("/api/zhxg-fwgl/appRecommomend/queryAppRecommend?roleCode=tea&czd=mobile"),
           let arr = recObj["data"] as? [[String: Any]] {
            recommends = arr.compactMap { it in
                let name = str(it["YYMC"])
                let route = str(it["YYLJ"])
                guard !name.isEmpty else { return nil }
                return XGAppItem(id: str(it["PKID"]).isEmpty ? name : str(it["PKID"]),
                                 name: name, route: route, category: str(it["FWFLMC"]), hot: false)
            }
        }

        if let allObj = try? await XGNet.postAPI("/api/zhxg-fwgl/appManagement/getAllAppInfo"),
           let data = allObj["data"] as? [String: Any],
           let list = data["appList"] as? [[String: Any]] {
            appCategories = list.compactMap { cat in
                let catName = str(cat["name"])
                let catId = str(cat["pkid"]).isEmpty ? catName : str(cat["pkid"])
                let items = (cat["list"] as? [[String: Any]] ?? []).compactMap { it -> XGAppItem? in
                    let n = str(it["name"])
                    let r = str(it["yylj"])
                    guard !n.isEmpty else { return nil }
                    return XGAppItem(
                        id: str(it["pkid"]).isEmpty ? "\(catId)-\(n)" : str(it["pkid"]),
                        name: n,
                        route: r,
                        category: catName,
                        hot: bool(it["hot"])
                    )
                }
                return items.isEmpty ? nil : XGAppCategory(id: catId, name: catName, items: items)
            }
        }
    }

    private func loadNoticesAndReminds() async {
        var nextNotices: [XGRecordItem] = []
        var nextReminds: [XGRecordItem] = []

        if let tzObj = try? await XGNet.getAPI("/api/zhxg-fwgl/zhxgTzggGgb/getTzggListByPageNum?pageNum=1&pageSize=15&userId=\(XGNet.userId)"),
           let d = tzObj["data"] as? [String: Any],
           let list = d["list"] as? [[String: Any]] {
            nextNotices = mapRecords(list, fallbackPrefix: "tz")
        }
        if let msgObj = try? await XGNet.postAPI("/api/zhxg-fwgl/xxzxpt/queryInnerMsgList"),
           let list = msgObj["data"] as? [[String: Any]] {
            nextReminds = mapRecords(list, fallbackPrefix: "msg")
        }

        notices = nextNotices
        reminds = nextReminds

        // 仅依据真实站内提醒未读条目计算角标（不再把 getCountOfYypz 配置项数当作未读消息角标）
        let unreadReminds = nextReminds.filter { item in
            let flag = firstVal(item.rawFields, ["sfyd", "ydzt", "isRead", "readFlag", "sfyyd", "ydbz"])
            if flag.isEmpty { return true }
            return flag == "0" || flag.lowercased() == "false" || flag == "N" || flag == "未读"
        }.count
        msgBadgeCount = nextReminds.isEmpty ? 0 : unreadReminds
    }

    func loadStudentStats() async {
        guard let obj = try? await XGNet.getAPI("/api/sm-student/openapi/queryStudentCount"),
              let d = obj["data"] as? [String: Any] else { return }
        studentStats = XGStudentStats(
            total: int(d["STUDENTCOUNT"]),
            girls: int(d["GIRLCOUNT"]),
            boys: int(d["BOYCOUNT"])
        )
    }

    func loadColleges() async {
        guard let obj = try? await XGNet.getAPI("/api/sm-student/openapi/mailListForTea"),
              let arr = obj["data"] as? [[String: Any]] else { return }
        colleges = arr.compactMap { it in
            let id = str(it["bmid"])
            let name = str(it["bmmc"])
            guard !name.isEmpty else { return nil }
            let bjList = (it["bjList"] as? [[String: Any]] ?? []).compactMap { str($0["bjmc"] ?? $0["name"]) }
            return XGCollegeContact(id: id.isEmpty ? name : id, name: name, count: int(it["bmnums"]), classes: bjList)
        }
    }

    func fetchProcessList(isWaiting: Bool) async throws -> [XGRecordItem] {
        let path = isWaiting
            ? "/api/sm-mobile/processCenter/queryBpmwaitingProcess?pageNum=1&pageSize=20&keyword=&lcids="
            : "/api/sm-mobile/processCenter/queryBpmApplyedProcess?pageNum=1&pageSize=20&keyword="
        let obj = try await XGNet.getAPI(path)
        let list = ((obj["data"] as? [String: Any])?["list"] as? [[String: Any]]) ?? []
        return mapRecords(list, fallbackPrefix: isWaiting ? "wait" : "apply")
    }

    func fetchHolidayRecords(waitingOnly: Bool) async throws -> [XGRecordItem] {
        let path = waitingOnly
            ? "/api/sm-holiday/openapi/queryBpmWaitingProcess?pageNum=1&pageSize=20&xmxh=&lclx=0&qjqx=-1&qjsclx=0"
            : "/api/sm-holiday/openapi/getUserHolidayInfoListTea?qjztm=0&isxj=8&pageSize=20&pageNum=1&xmxh=&qjqx=-1&qjsclx=0"
        let obj = try await XGNet.getAPI(path)
        let list = ((obj["data"] as? [String: Any])?["list"] as? [[String: Any]])
            ?? (obj["data"] as? [[String: Any]])
            ?? []
        return mapRecords(list, fallbackPrefix: "holiday")
    }

    func fetchCollectTasks() async throws -> [XGRecordItem] {
        let obj = try await XGNet.postAPI("/api/sm-student/openapi/studentInfoCollect/getValidTask/\(XGNet.userId)")
        let list = (obj["data"] as? [[String: Any]]) ?? ((obj["data"] as? [String: Any])?["list"] as? [[String: Any]]) ?? []
        return mapRecords(list, fallbackPrefix: "collect")
    }

    private func mapRecords(_ arr: [[String: Any]], fallbackPrefix: String) -> [XGRecordItem] {
        arr.enumerated().map { idx, raw in
            var flat: [String: String] = [:]
            for (k, v) in raw {
                let s = str(v)
                if !s.isEmpty { flat[k] = s }
            }
            let title = firstVal(flat, ["bt", "title", "lcmc", "rwmc", "xm", "name", "processName", "ggbt"])
            let sub = [
                firstVal(flat, ["xh", "fqr", "fqrmc", "departmentName", "bmmc"]),
                firstVal(flat, ["qjlxmc", "qjztmc", "hjmc", "ztmc", "nodeName"]),
                firstVal(flat, ["cjsj", "fbsj", "kssj", "createTime", "sqsj"]),
            ].filter { !$0.isEmpty }.joined(separator: " · ")
            let badge = firstVal(flat, ["ztmc", "qjztmc", "statusName", "hjmc"])
            let id = firstVal(flat, ["pkid", "id", "lcid", "taskId"])
            return XGRecordItem(
                id: id.isEmpty ? "\(fallbackPrefix)-\(idx)" : id,
                title: title.isEmpty ? "记录 #\(idx + 1)" : title,
                subtitle: sub,
                badge: badge,
                rawFields: flat
            )
        }
    }

    private func firstVal(_ map: [String: String], _ keys: [String]) -> String {
        for k in keys {
            if let v = map[k], !v.isEmpty { return v }
        }
        return ""
    }

    private func str(_ any: Any?) -> String {
        guard let any else { return "" }
        if let s = any as? String { return s.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = any as? NSNumber { return n.stringValue }
        return ""
    }

    private func int(_ any: Any?) -> Int {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String, let i = Int(s) { return i }
        return 0
    }

    private func bool(_ any: Any?) -> Bool {
        if let b = any as? Bool { return b }
        if let i = any as? Int { return i != 0 }
        if let s = any as? String { return s == "true" || s == "1" }
        return false
    }
}
