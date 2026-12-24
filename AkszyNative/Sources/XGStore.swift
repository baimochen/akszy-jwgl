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

enum XGActionError: LocalizedError {
    case safetyLocked
    case missingIdentifier(String)

    var errorDescription: String? {
        switch self {
        case .safetyLocked:
            return "当前处于只读安全护栏模式，请在工作台连续点击 5 次并输入口令解锁后再执行写操作。"
        case .missingIdentifier(let msg):
            return msg
        }
    }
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

struct XGProcessTab: Identifiable, Hashable {
    let id: Int
    let title: String
    let shortTitle: String
    let icon: String
    let tint: Color

    static let allTabs: [XGProcessTab] = [
        XGProcessTab(id: 0, title: "我的待办", shortTitle: "待办", icon: "tray.full.fill", tint: .orange),
        XGProcessTab(id: 1, title: "我的申请", shortTitle: "申请", icon: "paperplane.fill", tint: .blue),
        XGProcessTab(id: 2, title: "我的待阅", shortTitle: "待阅", icon: "envelope.badge.fill", tint: .pink),
        XGProcessTab(id: 3, title: "我的参与", shortTitle: "参与", icon: "person.2.fill", tint: .teal),
        XGProcessTab(id: 4, title: "我的已办", shortTitle: "已办", icon: "checkmark.circle.fill", tint: .green),
        XGProcessTab(id: 5, title: "我的草稿", shortTitle: "草稿", icon: "doc.text.fill", tint: .gray),
        XGProcessTab(id: 6, title: "全部事务", shortTitle: "全部", icon: "square.stack.3d.up.fill", tint: .indigo),
    ]
}

struct XGApartmentModuleItem: Identifiable, Hashable {
    let id: String
    let section: String
    let title: String
    let route: String
    let icon: String
    let tint: Color
    let summary: String
    let filterChips: [String]
    let previewEndpoints: [String]

    static let allItems: [XGApartmentModuleItem] = [
        XGApartmentModuleItem(
            id: "queryInfo",
            section: "信息查询",
            title: "住宿信息",
            route: "#/apartment/queryInfo",
            icon: "bed.double.fill",
            tint: .teal,
            summary: "按楼栋、学院或学号检索学生当前住宿分配与房间详情。",
            filterChips: ["全部楼栋", "男生公寓", "女生公寓", "已入住", "空床"],
            previewEndpoints: [
                "/api/sm-apartment/openapi/queryStudentRoomInfo?pageNum=1&pageSize=20",
                "/api/sm-apartment/apartment/queryInfo?pageNum=1&pageSize=20",
            ]
        ),
        XGApartmentModuleItem(
            id: "bedInfo",
            section: "信息查询",
            title: "床源信息",
            route: "#/apartment/bedInfo",
            icon: "square.grid.2x2.fill",
            tint: .blue,
            summary: "查看各公寓楼宇、楼层与房间可用床位余量及占用状态。",
            filterChips: ["全部", "可用床位", "已分配", "维修/停用"],
            previewEndpoints: [
                "/api/sm-apartment/openapi/queryBedInfo?pageNum=1&pageSize=20",
                "/api/sm-apartment/apartment/bedInfo?pageNum=1&pageSize=20",
            ]
        ),
        XGApartmentModuleItem(
            id: "holidayStay",
            section: "公寓管理",
            title: "假期留宿申请",
            route: "#/apartment/holidayStay",
            icon: "calendar.badge.plus",
            tint: .indigo,
            summary: "查阅寒暑假及法定节假日学生留宿申请记录与审批状态。",
            filterChips: ["全部", "待审批", "已通过", "已驳回"],
            previewEndpoints: [
                "/api/sm-apartment/openapi/queryHolidayStayList?pageNum=1&pageSize=20",
            ]
        ),
        XGApartmentModuleItem(
            id: "hygieneCheck",
            section: "公寓管理",
            title: "宿舍卫生检查评比",
            route: "#/apartment/hygieneCheck",
            icon: "checkmark.seal.fill",
            tint: .green,
            summary: "按周次与楼栋浏览宿舍卫生评分、优良寝室及整改项。",
            filterChips: ["本周", "优秀寝室", "合格", "待整改"],
            previewEndpoints: [
                "/api/sm-apartment/openapi/queryHygieneCheckList?pageNum=1&pageSize=20",
            ]
        ),
        XGApartmentModuleItem(
            id: "hygieneStat",
            section: "公寓管理",
            title: "宿舍卫生检查统计",
            route: "#/apartment/hygieneStat",
            icon: "chart.bar.fill",
            tint: .mint,
            summary: "按学院与楼栋汇总宿舍卫生达标率、平均分及历史排名趋势。",
            filterChips: ["按学院", "按楼栋", "近四周", "本学期"],
            previewEndpoints: [
                "/api/sm-apartment/openapi/queryHygieneStat",
            ]
        ),
        XGApartmentModuleItem(
            id: "discipline",
            section: "违纪登记",
            title: "宿舍违纪登记",
            route: "#/apartment/discipline",
            icon: "exclamationmark.triangle.fill",
            tint: .orange,
            summary: "记录与核查宿舍违规电器、卫生不达标、夜不归宿等违纪明细。",
            filterChips: ["全部", "待处理", "已通报", "已结案"],
            previewEndpoints: [
                "/api/sm-apartment/openapi/queryDisciplineList?pageNum=1&pageSize=20",
            ]
        ),
        XGApartmentModuleItem(
            id: "disciplineStat",
            section: "违纪登记",
            title: "违纪统计",
            route: "#/apartment/disciplineStat",
            icon: "chart.pie.fill",
            tint: .red,
            summary: "按违纪类型、二级学院及时间维度统计违纪发生频次。",
            filterChips: ["本月", "本学期", "按学院", "按类型"],
            previewEndpoints: [
                "/api/sm-apartment/openapi/queryDisciplineStat",
            ]
        ),
        XGApartmentModuleItem(
            id: "lateReturn",
            section: "违纪登记",
            title: "晚归情况统计",
            route: "#/apartment/lateReturn",
            icon: "moon.stars.fill",
            tint: .purple,
            summary: "汇总公寓门禁晚归与未归数据，支持按日期、楼栋与学院筛选。",
            filterChips: ["昨晚", "近 7 天", "晚归", "未归"],
            previewEndpoints: [
                "/api/sm-apartment/openapi/queryLateReturnStat",
            ]
        ),
    ]

    static var groupedSections: [(String, [XGApartmentModuleItem])] {
        let order = ["信息查询", "公寓管理", "违纪登记"]
        return order.compactMap { sec in
            let list = allItems.filter { $0.section == sec }
            return list.isEmpty ? nil : (sec, list)
        }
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

    var allCount: Int {
        todoCount + applyCount + participatedCount + waitReadCount + businessCount + draftCount
    }

    func count(for tab: Int) -> Int {
        switch tab {
        case 0: return todoCount
        case 1: return applyCount
        case 2: return waitReadCount
        case 3: return participatedCount
        case 4: return businessCount
        case 5: return draftCount
        case 6: return allCount
        default: return 0
        }
    }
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

struct XGCollegeMember: Identifiable, Hashable {
    let id: String
    let name: String
    let role: String
    let phone: String
    let className: String
    let extra: String
}

struct XGCollegeContact: Identifiable, Hashable {
    let id: String
    let name: String
    let count: Int
    let classes: [String]
    var classDetails: [XGCollegeMember] = []
    var counselors: [XGCollegeMember] = []
}

struct XGRecordItem: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let badge: String
    let rawFields: [String: String]

    var isUnread: Bool {
        for key in ["sfyd", "ydzt", "isRead", "readFlag", "sfyyd", "ydbz"] {
            if let flag = rawFields[key], !flag.isEmpty {
                return flag == "0" || flag.lowercased() == "false" || flag == "N" || flag == "未读"
            }
        }
        return false
    }

    var senderText: String {
        for key in ["fbr", "fbrmc", "fsr", "fsrmc", "fqrmc", "fqr", "departmentName", "bmmc", "createBy", "author"] {
            if let v = rawFields[key], !v.isEmpty { return v }
        }
        return ""
    }

    var dateText: String {
        for key in ["fbsj", "cjsj", "sqsj", "createTime", "sendTime", "kssj", "updateTime"] {
            if let v = rawFields[key], !v.isEmpty { return v }
        }
        return ""
    }

    var leaveCategory: String {
        for key in ["qjlxmc", "qjlx", "lcmc", "typeName", "holidayType"] {
            if let v = rawFields[key], !v.isEmpty { return v }
        }
        return "未分类"
    }

    enum SemanticStatus {
        case pending, approved, rejected, info, neutral
    }

    var semanticStatus: SemanticStatus {
        let s = (badge + " " + (rawFields["qjztmc"] ?? "") + " " + (rawFields["ztmc"] ?? "") + " " + (rawFields["statusName"] ?? "")).lowercased()
        let code = rawFields["qjztm"] ?? rawFields["ztm"] ?? ""
        if s.contains("驳回") || s.contains("拒绝") || s.contains("不通过") || s.contains("退回") || s.contains("撤回") || s.contains("作废") || code == "3" || code == "4" {
            return .rejected
        }
        if s.contains("通过") || s.contains("同意") || s.contains("已批") || s.contains("已销") || s.contains("已办") || s.contains("完成") || s.contains("办结") || code == "2" {
            return .approved
        }
        if s.contains("待") || s.contains("审") || s.contains("处理中") || s.contains("进行中") || s.contains("提交") || code == "0" || code == "1" {
            return .pending
        }
        if s.contains("草稿") || s.contains("未提交") {
            return .neutral
        }
        if !badge.isEmpty {
            return .info
        }
        return .neutral
    }

    var statusColor: Color {
        switch semanticStatus {
        case .pending: return .orange
        case .approved: return .green
        case .rejected: return .red
        case .info: return .blue
        case .neutral: return .secondary
        }
    }
}

struct XGStudentStats {
    var total = 0
    var girls = 0
    var boys = 0
}

struct XGLeaveBreakdownItem: Identifiable, Hashable {
    let id: String
    let label: String
    let count: Int
    let tint: Color

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(label)
        hasher.combine(count)
    }
}

struct XGLeaveStats {
    var total: Int = 0
    var pending: Int = 0
    var approved: Int = 0
    var rejected: Int = 0
    var other: Int = 0
    var byType: [XGLeaveBreakdownItem] = []
    var byStatus: [XGLeaveBreakdownItem] = []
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

        if let tzObj = try? await XGNet.getAPI("/api/zhxg-fwgl/zhxgTzggGgb/getTzggListByPageNum?pageNum=1&pageSize=20&userId=\(XGNet.userId)"),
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

        // 仅依据真实站内提醒未读条目计算角标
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
            let bjRaw = it["bjList"] as? [[String: Any]] ?? []
            let bjList = bjRaw.compactMap { str($0["bjmc"] ?? $0["name"]) }.filter { !$0.isEmpty }
            let classMembers = bjRaw.enumerated().compactMap { idx, raw -> XGCollegeMember? in
                let clsName = str(raw["bjmc"] ?? raw["name"])
                let teacher = str(raw["bzr"] ?? raw["fdy"] ?? raw["fdyxm"] ?? raw["teacherName"] ?? raw["xm"])
                let phone = str(raw["lxdh"] ?? raw["sjh"] ?? raw["phone"] ?? raw["tel"])
                let nums = int(raw["bjnums"] ?? raw["rs"] ?? raw["count"])
                guard !clsName.isEmpty || !teacher.isEmpty else { return nil }
                return XGCollegeMember(
                    id: "\(id)-cls-\(idx)",
                    name: teacher.isEmpty ? clsName : teacher,
                    role: teacher.isEmpty ? "班级" : "班主任/辅导员",
                    phone: phone,
                    className: clsName,
                    extra: nums > 0 ? "\(nums) 人" : ""
                )
            }
            let rawCounselors = (it["fdyList"] as? [[String: Any]])
                ?? (it["teaList"] as? [[String: Any]])
                ?? (it["userList"] as? [[String: Any]])
                ?? []
            let counselors = rawCounselors.enumerated().compactMap { idx, raw -> XGCollegeMember? in
                let mName = str(raw["xm"] ?? raw["name"] ?? raw["userName"])
                guard !mName.isEmpty else { return nil }
                return XGCollegeMember(
                    id: "\(id)-tea-\(idx)",
                    name: mName,
                    role: str(raw["zw"] ?? raw["roleName"] ?? raw["gwmc"]).isEmpty ? "辅导员/教师" : str(raw["zw"] ?? raw["roleName"] ?? raw["gwmc"]),
                    phone: str(raw["lxdh"] ?? raw["sjh"] ?? raw["phone"] ?? raw["tel"]),
                    className: str(raw["bjmc"] ?? raw["bmmc"]),
                    extra: str(raw["gh"] ?? raw["zgh"] ?? raw["userId"])
                )
            }
            return XGCollegeContact(
                id: id.isEmpty ? name : id,
                name: name,
                count: int(it["bmnums"]),
                classes: bjList,
                classDetails: classMembers,
                counselors: counselors
            )
        }
    }

    // MARK: - 事务中心（支持全部 7 个页签）

    func fetchProcessList(isWaiting: Bool) async throws -> [XGRecordItem] {
        try await fetchProcessList(tab: isWaiting ? 0 : 1)
    }

    func fetchProcessList(tab: Int, keyword: String = "") async throws -> [XGRecordItem] {
        let result = try await fetchProcessListWithNote(tab: tab, keyword: keyword)
        return result.items
    }

    func fetchProcessListWithNote(tab: Int, keyword: String = "") async throws -> (items: [XGRecordItem], note: String?) {
        let kw = keyword.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        switch tab {
        case 0:
            let path = "/api/sm-mobile/processCenter/queryBpmwaitingProcess?pageNum=1&pageSize=30&keyword=\(kw)&lcids="
            let obj = try await XGNet.getAPI(path)
            return (extractList(from: obj, prefix: "wait"), nil)
        case 1:
            let path = "/api/sm-mobile/processCenter/queryBpmApplyedProcess?pageNum=1&pageSize=30&keyword=\(kw)"
            let obj = try await XGNet.getAPI(path)
            return (extractList(from: obj, prefix: "apply"), nil)
        case 2:
            return try await fetchOptionalProcessTab(
                candidates: [
                    "/api/sm-mobile/processCenter/queryBpmWaitReadProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                    "/api/sm-mobile/processCenter/queryBpmToReadProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                    "/api/sm-mobile/processCenter/queryBpmReadProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                ],
                prefix: "waitread",
                tabTitle: "我的待阅"
            )
        case 3:
            return try await fetchOptionalProcessTab(
                candidates: [
                    "/api/sm-mobile/processCenter/queryBpmParticipatedProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                    "/api/sm-mobile/processCenter/queryBpmPartProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                ],
                prefix: "part",
                tabTitle: "我的参与"
            )
        case 4:
            return try await fetchOptionalProcessTab(
                candidates: [
                    "/api/sm-mobile/processCenter/queryBpmFinishedProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                    "/api/sm-mobile/processCenter/queryBpmDoneProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                    "/api/sm-mobile/processCenter/queryBpmCompletedProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                ],
                prefix: "done",
                tabTitle: "我的已办"
            )
        case 5:
            return try await fetchOptionalProcessTab(
                candidates: [
                    "/api/sm-mobile/processCenter/queryBpmDraftProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                    "/api/sm-mobile/processCenter/queryDraftProcess?pageNum=1&pageSize=30&keyword=\(kw)",
                ],
                prefix: "draft",
                tabTitle: "我的草稿"
            )
        case 6:
            async let waitingItems = fetchProcessTabSafely(0, keyword: keyword)
            async let applyItems = fetchProcessTabSafely(1, keyword: keyword)
            async let doneItems = fetchProcessTabSafely(4, keyword: keyword)
            let (w, a, d) = await (waitingItems, applyItems, doneItems)
            var seen = Set<String>()
            var merged: [XGRecordItem] = []
            for item in w + a + d {
                if seen.insert(item.id).inserted {
                    merged.append(item)
                }
            }
            let note = merged.isEmpty ? "当前暂无可汇总的事务记录，如需完整查询请打开移动网页版。" : "已聚合待办、申请与已办等可用接口数据。"
            return (merged, note)
        default:
            return ([], "未知事务页签")
        }
    }

    private func fetchProcessTabSafely(_ tab: Int, keyword: String) async -> [XGRecordItem] {
        (try? await fetchProcessListWithNote(tab: tab, keyword: keyword).items) ?? []
    }

    private func fetchOptionalProcessTab(candidates: [String], prefix: String, tabTitle: String) async throws -> (items: [XGRecordItem], note: String?) {
        for path in candidates {
            do {
                let obj = try await XGNet.getAPI(path)
                let rawCode = obj["code"] ?? (obj["meta"] as? [String: Any])?["statusCode"]
                let code = rawCode != nil ? int(rawCode) : (obj["data"] != nil ? 200 : -1)
                if code == 404 || code == 500 || code == 405 || code == -1 { continue }
                let list = extractList(from: obj, prefix: prefix)
                if !list.isEmpty {
                    return (list, nil)
                }
                if code == 200 || code == 0, obj["data"] != nil {
                    return ([], nil)
                }
            } catch XGNetError.casSessionNeeded {
                throw XGNetError.casSessionNeeded
            } catch {
                continue
            }
        }
        return ([], "学校服务端暂未对原生端开放「\(tabTitle)」接口或当前为空，可点击下方按钮在移动网页查看。")
    }

    // MARK: - 请假与统计

    func fetchHolidayRecords(waitingOnly: Bool, pageSize: Int = 50) async throws -> [XGRecordItem] {
        let path = waitingOnly
            ? "/api/sm-holiday/openapi/queryBpmWaitingProcess?pageNum=1&pageSize=\(pageSize)&xmxh=&lclx=0&qjqx=-1&qjsclx=0"
            : "/api/sm-holiday/openapi/getUserHolidayInfoListTea?qjztm=0&isxj=8&pageSize=\(pageSize)&pageNum=1&xmxh=&qjqx=-1&qjsclx=0"
        let obj = try await XGNet.getAPI(path)
        return extractList(from: obj, prefix: "holiday")
    }

    static func computeLeaveStats(from items: [XGRecordItem]) -> XGLeaveStats {
        var pending = 0
        var approved = 0
        var rejected = 0
        var other = 0
        var typeCounter: [String: Int] = [:]

        for item in items {
            switch item.semanticStatus {
            case .pending: pending += 1
            case .approved: approved += 1
            case .rejected: rejected += 1
            case .info, .neutral: other += 1
            }
            let typeName = item.leaveCategory
            typeCounter[typeName, default: 0] += 1
        }

        let palette: [Color] = [.orange, .blue, .teal, .indigo, .pink, .green, .purple, .mint]
        let byType = typeCounter
            .sorted { $0.value > $1.value || ($0.value == $1.value && $0.key < $1.key) }
            .enumerated()
            .map { idx, kv in
                XGLeaveBreakdownItem(id: "type-\(kv.key)", label: kv.key, count: kv.value, tint: palette[idx % palette.count])
            }

        var byStatus: [XGLeaveBreakdownItem] = [
            XGLeaveBreakdownItem(id: "st-pending", label: "待审批", count: pending, tint: .orange),
            XGLeaveBreakdownItem(id: "st-approved", label: "已通过", count: approved, tint: .green),
            XGLeaveBreakdownItem(id: "st-rejected", label: "已驳回", count: rejected, tint: .red),
        ]
        if other > 0 {
            byStatus.append(XGLeaveBreakdownItem(id: "st-other", label: "其他状态", count: other, tint: .secondary))
        }

        return XGLeaveStats(
            total: items.count,
            pending: pending,
            approved: approved,
            rejected: rejected,
            other: other,
            byType: byType,
            byStatus: byStatus
        )
    }

    // MARK: - 学院通讯录下钻

    func fetchCollegeMembers(college: XGCollegeContact) async -> (members: [XGCollegeMember], note: String?) {
        var collected: [XGCollegeMember] = college.counselors
        let encodedId = college.id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? college.id

        let candidatePaths = [
            "/api/sm-student/openapi/mailListForTea?bmid=\(encodedId)",
            "/api/sm-student/openapi/queryCounselorList?bmid=\(encodedId)",
            "/api/sm-student/openapi/queryTeacherListByOrg?bmid=\(encodedId)",
        ]

        for path in candidatePaths {
            guard let obj = try? await XGNet.getAPI(path) else { continue }
            if let arr = obj["data"] as? [[String: Any]], !arr.isEmpty {
                let parsed = parseCollegeMembers(arr, collegeId: college.id, collegeName: college.name)
                if !parsed.isEmpty {
                    var seen = Set(collected.map { "\($0.name)-\($0.phone)-\($0.role)" })
                    for m in parsed where seen.insert("\(m.name)-\(m.phone)-\(m.role)").inserted {
                        collected.append(m)
                    }
                    break
                }
            } else if let dict = obj["data"] as? [String: Any],
                      let arr = (dict["list"] as? [[String: Any]]) ?? (dict["records"] as? [[String: Any]]),
                      !arr.isEmpty {
                let parsed = parseCollegeMembers(arr, collegeId: college.id, collegeName: college.name)
                if !parsed.isEmpty {
                    collected.append(contentsOf: parsed)
                    break
                }
            }
        }

        if collected.isEmpty {
            let classTeachers = college.classDetails.filter { !$0.phone.isEmpty || $0.role == "班主任/辅导员" }
            if !classTeachers.isEmpty {
                collected = classTeachers
            }
        }

        let note: String? = collected.isEmpty
            ? "当前服务端通讯录接口仅返回学院与班级人数汇总，未下发辅导员/学生明细联系方式；如需完整名单可在移动学工网页端查看。"
            : nil
        return (collected, note)
    }

    private func parseCollegeMembers(_ arr: [[String: Any]], collegeId: String, collegeName: String) -> [XGCollegeMember] {
        var out: [XGCollegeMember] = []
        for (idx, raw) in arr.enumerated() {
            // 避免把学院自身统计行当成成员
            let bmmc = str(raw["bmmc"])
            if !bmmc.isEmpty && raw["xm"] == nil && raw["userName"] == nil && raw["fdyxm"] == nil {
                if bmmc == collegeName, let bjList = raw["bjList"] as? [[String: Any]] {
                    for (bIdx, bj) in bjList.enumerated() {
                        let teacher = str(bj["bzr"] ?? bj["fdy"] ?? bj["fdyxm"] ?? bj["teacherName"] ?? bj["xm"])
                        let phone = str(bj["lxdh"] ?? bj["sjh"] ?? bj["phone"] ?? bj["tel"])
                        let cls = str(bj["bjmc"] ?? bj["name"])
                        if !teacher.isEmpty {
                            out.append(XGCollegeMember(
                                id: "\(collegeId)-m-bj-\(bIdx)",
                                name: teacher,
                                role: "班主任/辅导员",
                                phone: phone,
                                className: cls,
                                extra: ""
                            ))
                        }
                    }
                }
                continue
            }
            let name = str(raw["xm"] ?? raw["name"] ?? raw["userName"] ?? raw["fdyxm"])
            guard !name.isEmpty else { continue }
            let role = firstNonEmpty([
                str(raw["zw"]), str(raw["roleName"]), str(raw["gwmc"]), "辅导员/教师"
            ])
            let phone = firstNonEmpty([
                str(raw["lxdh"]), str(raw["sjh"]), str(raw["phone"]), str(raw["tel"])
            ])
            let cls = firstNonEmpty([str(raw["bjmc"]), bmmc])
            let extra = firstNonEmpty([str(raw["gh"]), str(raw["zgh"]), str(raw["xh"])])
            out.append(XGCollegeMember(
                id: "\(collegeId)-m-\(idx)-\(name)",
                name: name,
                role: role,
                phone: phone,
                className: cls,
                extra: extra
            ))
        }
        return out
    }

    // MARK: - 采集任务与公寓预览

    func fetchCollectTasks() async throws -> [XGRecordItem] {
        let obj = try await XGNet.postAPI("/api/sm-student/openapi/studentInfoCollect/getValidTask/\(XGNet.userId)")
        let list = (obj["data"] as? [[String: Any]]) ?? ((obj["data"] as? [String: Any])?["list"] as? [[String: Any]]) ?? []
        return mapRecords(list, fallbackPrefix: "collect")
    }

    func fetchApartmentPreview(module: XGApartmentModuleItem) async -> (items: [XGRecordItem], note: String?) {
        for path in module.previewEndpoints {
            do {
                let obj = try await XGNet.getAPI(path)
                let code = int(obj["code"] ?? (obj["meta"] as? [String: Any])?["statusCode"])
                if code == 404 || code == 405 || code == 500 { continue }
                let list = extractList(from: obj, prefix: module.id)
                if !list.isEmpty {
                    return (list, nil)
                }
            } catch {
                continue
            }
        }
        return ([], "该公寓子模块暂未暴露只读 OpenAPI 摘要，下方支持本地筛选框架浏览，点击「打开移动网页」可直达 \(module.route)。")
    }

    // MARK: - 记录详情 & 公告正文

    private func isSyntheticRecordId(_ id: String) -> Bool {
        let prefixes = ["wait-", "apply-", "waitread-", "part-", "done-", "draft-", "holiday-", "collect-", "tz-", "msg-"]
        return prefixes.contains(where: { id.hasPrefix($0) })
    }

    func fetchRecordDetail(item: XGRecordItem, moduleHint: String) async -> [(String, String)] {
        var merged = item.rawFields
        let rid = item.id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? item.id
        let isSyntheticId = isSyntheticRecordId(item.id)

        if !isSyntheticId && !rid.isEmpty {
            let candidates: [String]
            if moduleHint.contains("请假") || moduleHint.contains("审批") {
                candidates = [
                    "/api/sm-holiday/openapi/getHolidayDetail?pkid=\(rid)",
                    "/api/sm-holiday/openapi/queryHolidayInfoById?id=\(rid)",
                ]
            } else if moduleHint.contains("通知") || moduleHint.contains("公告") {
                candidates = [
                    "/api/zhxg-fwgl/zhxgTzggGgb/getTzggById?pkid=\(rid)",
                    "/api/zhxg-fwgl/zhxgTzggGgb/getTzggDetail?id=\(rid)",
                ]
            } else {
                candidates = [
                    "/api/sm-mobile/processCenter/getProcessDetail?id=\(rid)",
                    "/api/sm-mobile/processCenter/queryBpmDetail?pkid=\(rid)",
                ]
            }
            for path in candidates {
                if let obj = try? await XGNet.getAPI(path),
                   let data = obj["data"] as? [String: Any], !data.isEmpty {
                    for (k, v) in data {
                        let s = str(v)
                        if !s.isEmpty { merged[k] = s }
                    }
                    break
                }
            }
        }

        let orderedLabels: [(String, String)] = [
            ("bt", "标题"), ("ggbt", "公告标题"), ("lcmc", "流程名称"), ("rwmc", "任务名称"),
            ("xm", "姓名"), ("xh", "学号"), ("fqr", "发起人"), ("fqrmc", "发起人"),
            ("fbr", "发布人"), ("fbrmc", "发布人"), ("fsr", "发送人"), ("fsrmc", "发送人"),
            ("bmmc", "学院/部门"), ("departmentName", "部门"), ("bjmc", "班级"),
            ("qjlxmc", "请假类型"), ("qjztmc", "审批状态"), ("ztmc", "当前状态"), ("hjmc", "当前环节"), ("nodeName", "节点"),
            ("kssj", "开始时间"), ("jssj", "结束时间"), ("qjts", "请假天数"), ("ts", "天数"),
            ("qjsy", "请假事由"), ("sy", "事由"), ("reason", "原因"),
            ("sqsj", "申请时间"), ("cjsj", "创建时间"), ("fbsj", "发布时间"), ("createTime", "时间"),
            ("lxdh", "联系电话"), ("sjh", "手机号"), ("bz", "备注"),
        ]

        var pairs: [(String, String)] = []
        var usedKeys = Set<String>()
        var usedLabels = Set<String>()

        for (key, label) in orderedLabels {
            if let val = merged[key], !val.isEmpty {
                let clean = Self.stripHTML(val)
                guard !clean.isEmpty, clean.count < 400 else { continue }
                if !usedLabels.contains(label) {
                    pairs.append((label, clean))
                    usedLabels.insert(label)
                }
                usedKeys.insert(key)
            }
        }

        let bodyKeys: Set<String> = ["nr", "ggnr", "content", "body", "xxnr", "zw", "msgContent", "remark"]
        let skipKeys: Set<String> = ["pkid", "id", "lcid", "taskId", "userId", "bmid", "tokenId", "sfyd", "ydzt", "isRead", "readFlag"]
        for (k, v) in merged.sorted(by: { $0.key < $1.key }) {
            if usedKeys.contains(k) || bodyKeys.contains(k) || skipKeys.contains(k) { continue }
            let clean = Self.stripHTML(v)
            if !clean.isEmpty && clean.count <= 120 && pairs.count < 18 {
                pairs.append((k, clean))
            }
        }

        if pairs.isEmpty {
            if !item.badge.isEmpty { pairs.append(("状态", item.badge)) }
            if !item.subtitle.isEmpty { pairs.append(("摘要", item.subtitle)) }
        }
        return pairs
    }

    func fetchNoticeContent(item: XGRecordItem) async -> (body: String, sender: String, date: String) {
        var merged = item.rawFields
        let rid = item.id.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? item.id
        let isSyntheticId = isSyntheticRecordId(item.id)

        if !isSyntheticId && !rid.isEmpty {
            let candidates = [
                "/api/zhxg-fwgl/zhxgTzggGgb/getTzggById?pkid=\(rid)",
                "/api/zhxg-fwgl/zhxgTzggGgb/getTzggDetail?id=\(rid)",
                "/api/zhxg-fwgl/zhxgTzggGgb/queryById?pkid=\(rid)",
                "/api/zhxg-fwgl/xxzxpt/getInnerMsgDetail?id=\(rid)",
            ]
            for path in candidates {
                if let obj = try? await XGNet.getAPI(path),
                   let data = obj["data"] as? [String: Any], !data.isEmpty {
                    for (k, v) in data {
                        let s = str(v)
                        if !s.isEmpty { merged[k] = s }
                    }
                    break
                }
            }
        }

        let rawBody = firstVal(merged, ["ggnr", "nr", "content", "xxnr", "msgContent", "body", "zw", "bz", "remark", "zy"])
        let cleanBody = Self.stripHTML(rawBody)
        let sender = firstVal(merged, ["fbr", "fbrmc", "fsr", "fsrmc", "departmentName", "bmmc", "createBy", "fqrmc"])
        let date = firstVal(merged, ["fbsj", "cjsj", "createTime", "sendTime", "updateTime", "sqsj"])
        let finalBody = cleanBody.isEmpty ? (item.subtitle.isEmpty ? "（暂无正文内容，请点击复制或前往学工移动网页查阅。）" : item.subtitle) : cleanBody
        return (finalBody, sender, date)
    }

    // MARK: - 安全护栏受控写操作

    func submitXGAction(
        path: String,
        method: String = "POST",
        jsonBody: [String: Any]? = nil
    ) async throws -> [String: Any] {
        guard AppSafetyUnlock.shared.isUnlocked else {
            throw XGActionError.safetyLocked
        }
        if method.uppercased() == "GET" {
            return try await XGNet.getAPI(path)
        }
        return try await XGNet.postAPI(path, jsonBody: jsonBody)
    }

    func submitApprovalAction(
        item: XGRecordItem,
        approved: Bool,
        comment: String,
        isHoliday: Bool
    ) async throws -> String {
        guard AppSafetyUnlock.shared.isUnlocked else {
            throw XGActionError.safetyLocked
        }
        let taskId = firstVal(item.rawFields, ["taskId", "pkid", "id", "lcid"])
        guard !taskId.isEmpty else {
            throw XGActionError.missingIdentifier("当前记录缺少审批任务 ID，请在移动网页办理。")
        }
        let path = isHoliday
            ? (approved ? "/api/sm-holiday/openapi/auditPass" : "/api/sm-holiday/openapi/auditReject")
            : (approved ? "/api/sm-mobile/processCenter/agreeProcess" : "/api/sm-mobile/processCenter/rejectProcess")
        let body: [String: Any] = [
            "taskId": taskId,
            "pkid": taskId,
            "id": taskId,
            "opinion": comment.isEmpty ? (approved ? "同意" : "驳回") : comment,
            "auditOpinion": comment.isEmpty ? (approved ? "同意" : "驳回") : comment,
            "status": approved ? "1" : "0",
        ]
        let obj = try await submitXGAction(path: path, method: "POST", jsonBody: body)
        let msg = str(obj["msg"] ?? obj["message"] ?? (obj["meta"] as? [String: Any])?["message"])
        return msg.isEmpty ? (approved ? "已提交审批通过" : "已提交驳回") : msg
    }

    // MARK: - 通用解析与清理工具

    static func stripHTML(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        var s = raw
            .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "</p>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "</div>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "</li>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<script[\\s\\S]*?</script>", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<style[\\s\\S]*?</style>", with: "", options: [.regularExpression, .caseInsensitive])
            .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
        s = s.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\n{3,}", with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func extractList(from obj: [String: Any], prefix: String) -> [XGRecordItem] {
        let list = ((obj["data"] as? [String: Any])?["list"] as? [[String: Any]])
            ?? ((obj["data"] as? [String: Any])?["records"] as? [[String: Any]])
            ?? (obj["data"] as? [[String: Any]])
            ?? []
        return mapRecords(list, fallbackPrefix: prefix)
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
                firstVal(flat, ["xh", "fqr", "fqrmc", "fbr", "fbrmc", "departmentName", "bmmc"]),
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

    private func firstNonEmpty(_ values: [String]) -> String {
        for v in values where !v.isEmpty { return v }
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
