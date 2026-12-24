import SwiftUI

/// 全端（macOS 侧栏 & iOS 教务大厅）共用的 59 项专属路由映射、图标语义及页面构建器
enum ModuleRoute: Hashable {
    case timetable
    case lookup(LookupKind)
    case weeks
    case attendance
    case profile(ProfileView.Mode)
    case reschedule
    case scoreBook
    case classroomBorrow(ClassroomBorrowView.Tab)
    case teachingOps(TeachingOpsMode)
    case exam(ExamMode)
    case grades(GradesMode)
    case trainingPlan(TrainingPlanMode)
    case qualityResources(QualityResourcesMode)
    case graduation(GraduationMode)
    case messagesSecurity(MessagesSecurityMode)

    private static let table: [(needle: String, route: ModuleRoute)] = [
        // 原 13 项核心专属
        ("jskb_list", .timetable),
        ("jxzl", .weeks),
        ("kbxx_teacher", .lookup(.teacher)),
        ("kbxx_xzb", .lookup(.klass)),
        ("kbxx_classroom", .lookup(.classroom)),
        ("kbxx_kc", .lookup(.course)),
        ("kqglfind", .attendance),
        ("grsz_xggrxx", .profile(.account)),
        ("queryjsxxjb", .profile(.teacherDossier)),
        ("jstksqcx_sd", .reschedule),
        ("cjdfccx", .scoreBook),
        ("jsjyjl_query", .classroomBorrow(.records)),
        ("jsjy_query", .classroomBorrow(.apply)),
        // 授课与课务拓展 (8，补全原漏映射的 4 项)
        ("xkxszj_list", .teachingOps(.courseSelectionAdd)),
        ("xstksh_list", .teachingOps(.dropAudit)),
        ("skjhcx", .teachingOps(.teachingProgress)),
        ("jxapcx", .teachingOps(.teachingArrangement)),
        ("grjxrw", .teachingOps(.personalTasks)),
        ("llsykb", .teachingOps(.labTheorySchedule)),
        ("isYxMeeting", .teachingOps(.deptMeetingCheck)),
        ("creatMeeting", .teachingOps(.createMeeting)),
        // 考试事务 (5)
        ("stkssqxx", .exam(.classroomExamApply)),
        ("jskwap_query", .exam(.invigilationPlan)),
        ("jskckwap_query", .exam(.courseExamPlan)),
        ("jsxxap_query", .exam(.examInfoQuery)),
        ("stk_query", .exam(.classroomExamQuery)),
        // 学生成绩 (5)
        ("cjlrcx", .grades(.gradeEntry)),
        ("cjxggl_query", .grades(.gradeModify)),
        ("bjcjck_query", .grades(.classGradeLookup)),
        ("js_cjqr_query", .grades(.gradeConfirmReview)),
        ("pscjlr_list", .grades(.processGradeManage)),
        // 培养方案与开课/专业申请 (7)
        ("pyfadg_query", .trainingPlan(.versions)),
        ("pyfa_find", .trainingPlan(.majorPlan)),
        ("zyjxjc_query", .trainingPlan(.majorProgress)),
        ("jxjh_query", .trainingPlan(.teachingPlan)),
        ("szkksq_query", .trainingPlan(.electiveOpenApply)),
        ("tskk_list", .trainingPlan(.specialCourseApply)),
        ("zysq_list", .trainingPlan(.majorApply)),
        // 评价、工作量、教材、项目与实习 (9)
        ("jspj_find", .qualityResources(.evaluationTasks)),
        ("pjjg_list", .qualityResources(.evaluationResults)),
        ("jsgzl_find", .qualityResources(.workloadQuery)),
        ("jcsm_sq", .qualityResources(.textbookCatalog)),
        ("njsjcxy", .qualityResources(.teacherTextbook)),
        ("njcxy", .qualityResources(.orderTextbook)),
        ("xmsbsq_list", .qualityResources(.projectDeclare)),
        ("xmjlsq_list", .qualityResources(.projectAward)),
        ("sxjdcxjs", .qualityResources(.internshipBase)),
        // 毕业设计全流程 (11)
        ("bysj/jskt", .graduation(.topics)),
        ("xsxt_find", .graduation(.studentSelection)),
        ("rws_find", .graduation(.taskBook)),
        ("ktbg_find", .graduation(.openingReport)),
        ("sjzd_find", .graduation(.guidanceProcess)),
        ("zqbg_find", .graduation(.midtermReport)),
        ("sjpy_find", .graduation(.openReviewAudit)),
        ("sjmpzd_find", .graduation(.blindReviewAudit)),
        ("gkpy_query", .graduation(.openPaperEvaluate)),
        ("mppy_query", .graduation(.blindPaperEvaluate)),
        ("bysjcjlr_find", .graduation(.thesisGradeEntry)),
        // 公告留言、在线问答与安全设置 (5)
        ("ysgg_query", .messagesSecurity(.notices)),
        ("ysly_query", .messagesSecurity(.messages)),
        ("xxtz_query", .messagesSecurity(.notifications)),
        ("zxwd_opt", .messagesSecurity(.onlineQA)),
        ("grsz_xgmm", .messagesSecurity(.changePassword)),
    ]

    static func resolve(for path: String) -> ModuleRoute? {
        table.first(where: { path.contains($0.needle) })?.route
    }

    static func groupIcon(for name: String) -> String {
        if name.contains("授课") { return "calendar.badge.plus" }
        if name.contains("课表") || name.contains("周历") { return "magnifyingglass.circle" }
        if name.contains("成绩") { return "chart.bar.doc.horizontal" }
        if name.contains("考试") || name.contains("考务") { return "doc.text.magnifyingglass" }
        if name.contains("培养") || name.contains("开课") { return "map" }
        if name.contains("评价") || name.contains("教材") || name.contains("科研") { return "books.vertical" }
        if name.contains("毕业") { return "graduationcap" }
        if name.contains("消息") || name.contains("个人") { return "person.crop.circle" }
        return "folder"
    }

    static func groupTint(for name: String) -> Color {
        if name.contains("授课") { return .blue }
        if name.contains("课表") || name.contains("周历") { return .teal }
        if name.contains("成绩") { return .pink }
        if name.contains("考试") || name.contains("考务") { return .orange }
        if name.contains("培养") || name.contains("开课") { return .indigo }
        if name.contains("评价") || name.contains("教材") || name.contains("科研") { return .green }
        if name.contains("毕业") { return .purple }
        if name.contains("消息") || name.contains("个人") { return .cyan }
        return .secondary
    }

    static func itemIcon(for item: MenuItem) -> String {
        let p = item.path
        let n = item.name

        if p.contains("jskb_list") { return "calendar" }
        if p.contains("xkxszj") { return "person.badge.plus" }
        if p.contains("xstksh") { return "person.crop.circle.badge.minus" }
        if p.contains("grjxrw") { return "list.number" }
        if p.contains("jstksqcx") { return "arrow.left.arrow.right.square" }
        if p.contains("jsjy_query") { return "building" }
        if p.contains("jsjyjl") { return "clock.arrow.circlepath" }
        if p.contains("skjhcx") { return "chart.line.uptrend.xyaxis" }
        if p.contains("kbxx_xzb") { return "person.3" }
        if p.contains("kbxx_teacher") { return "person.text.rectangle" }
        if p.contains("kbxx_classroom") { return "building.2" }
        if p.contains("kbxx_kc") { return "book.closed" }
        if p.contains("jxapcx") { return "calendar.day.timeline.left" }
        if p.contains("llsykb") { return "square.grid.2x2" }
        if p.contains("isYxMeeting") { return "checkmark.shield" }
        if p.contains("creatMeeting") { return "video" }

        if p.contains("xmsbsq") { return "doc.badge.plus" }
        if p.contains("xmjlsq") { return "rosette" }
        if p.contains("pyfadg") { return "doc.on.doc" }
        if p.contains("pyfa_find") { return "map" }
        if p.contains("zyjxjc") { return "list.bullet.indent" }
        if p.contains("jxjh") { return "list.bullet.rectangle" }
        if p.contains("szkksq") || p.contains("tskk") { return "plus.square.on.square" }
        if p.contains("zysq") { return "building.columns" }

        if p.contains("kqgl") { return "checkmark.seal" }
        if p.contains("jcsm_sq") { return "text.badge.plus" }
        if p.contains("njsjcxy") { return "book" }
        if p.contains("njcxy") { return "cart" }
        if p.contains("jspj_find") { return "star.leadinghalf.filled" }
        if p.contains("pjjg_list") { return "chart.pie" }
        if p.contains("jsgzl") { return "hourglass" }

        if p.contains("jskwap") { return "eye" }
        if p.contains("jskckwap") { return "doc.plaintext" }
        if p.contains("stkssq") { return "square.and.pencil" }
        if p.contains("jsxxap") { return "info.circle" }
        if p.contains("stk_query") { return "magnifyingglass" }

        if p.contains("cjdfccx") { return "list.bullet.clipboard" }
        if p.contains("cjlrcx") || p.contains("bysjcjlr") { return "square.and.pencil" }
        if p.contains("cjxggl") { return "pencil.and.outline" }
        if p.contains("bjcjck") { return "tablecells" }
        if p.contains("js_cjqr") { return "checkmark.rectangle" }
        if p.contains("pscjlr") { return "slider.horizontal.below.rectangle" }

        if p.contains("jskt") { return "lightbulb" }
        if p.contains("xsxt") { return "person.2.circle" }
        if p.contains("rws_find") { return "doc.text" }
        if p.contains("ktbg") { return "doc.richtext" }
        if p.contains("sjzd") { return "person.2" }
        if p.contains("zqbg") { return "flag" }
        if p.contains("sjpy") || p.contains("gkpy") { return "eye.circle" }
        if p.contains("sjmpzd") || p.contains("mppy") { return "eye.slash.circle" }

        if p.contains("sxjdcxjs") { return "briefcase" }
        if p.contains("ysgg") { return "megaphone" }
        if p.contains("ysly") { return "envelope.open" }
        if p.contains("xxtz") { return "bell.badge" }
        if p.contains("xggrxx") { return "person.crop.circle" }
        if p.contains("xgmm") { return "key" }
        if p.contains("zxwd") { return "bubble.left.and.bubble.right" }
        if p.contains("queryjsxxjb") { return "person.text.rectangle" }
        if p.contains("jxzl") { return "calendar.badge.clock" }

        if n.contains("课表") { return "calendar" }
        if n.contains("成绩") { return "chart.bar.doc.horizontal" }
        if n.contains("评价") { return "star" }
        if n.contains("公告") || n.contains("消息") { return "bell" }
        return "doc"
    }
}

/// 共用的子模块页面构建器（供 Mac 侧栏与 iOS NavigationStack 共同调用）
struct ModuleDomainDestination: View {
    let route: ModuleRoute
    let sourcePath: String
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch route {
        case .timetable:
            #if os(macOS)
            TimetableView(onOpenWeb: onOpenWeb)
            #else
            IOSTimetableView(embedded: true)
            #endif
        case .lookup(let kind):
            #if os(macOS)
            LookupView(initialKind: kind)
            #else
            IOSLookupView(initialKind: kind, embedded: true)
            #endif
        case .weeks:
            WeeksView(onOpenWeb: onOpenWeb)
        case .attendance:
            AttendanceView(onOpenWeb: onOpenWeb)
        case .profile(let mode):
            ProfileView(mode: mode) { onOpenWeb(sourcePath) }
        case .reschedule:
            RescheduleView { path in onOpenWeb(path) }
        case .scoreBook:
            ScoreBookView { path in onOpenWeb(path) }
        case .classroomBorrow(let tab):
            ClassroomBorrowView(initialTab: tab) { path in onOpenWeb(path) }
        case .teachingOps(let ops):
            TeachingOpsView(mode: ops) { path in onOpenWeb(path) }
        case .exam(let ex):
            ExamSuiteView(mode: ex) { path in onOpenWeb(path) }
        case .grades(let g):
            GradesSuiteView(mode: g) { path in onOpenWeb(path) }
        case .trainingPlan(let tp):
            TrainingPlanView(mode: tp) { path in onOpenWeb(path) }
        case .qualityResources(let qr):
            QualityAndResourcesView(mode: qr) { path in onOpenWeb(path) }
        case .graduation(let grad):
            GraduationView(mode: grad) { path in onOpenWeb(path) }
        case .messagesSecurity(let msg):
            MessagesAndSecurityView(mode: msg) { path in onOpenWeb(path) }
        }
    }
}

/// 跨端共用的功能模糊搜索（支持多词、跳字序列、拼音全拼与首字母匹配）
enum FuzzySearch {
    private static let lock = NSLock()
    private static var pinyinCache: [String: (compact: String, initials: String)] = [:]

    static func matches(_ query: String, in fields: [String]) -> Bool {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return true }
        let tokens = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !tokens.isEmpty else { return true }

        let joined = fields.joined(separator: " ")
        return tokens.allSatisfy { token in
            fields.contains { tokenMatches(token, in: $0) } || tokenMatches(token, in: joined)
        }
    }

    private static func tokenMatches(_ token: String, in rawField: String) -> Bool {
        let t = token.replacingOccurrences(of: " ", with: "")
        guard !t.isEmpty else { return true }
        let lower = rawField.lowercased()
        if lower.contains(t) { return true }

        let compact = lower.replacingOccurrences(of: "\\s+", with: "", options: .regularExpression)
        if isSubsequence(t, of: compact) { return true }

        // 纯 ASCII 字母/数字时尝试匹配拼音全拼与首字母
        if t.allSatisfy(\.isASCII) {
            let py = pinyin(for: rawField)
            if py.compact.contains(t) || py.initials.contains(t) { return true }
            if isSubsequence(t, of: py.initials) || isSubsequence(t, of: py.compact) { return true }
        }
        return false
    }

    private static func isSubsequence(_ needle: String, of haystack: String) -> Bool {
        guard !needle.isEmpty, needle.count <= haystack.count else { return needle.isEmpty }
        var i = needle.startIndex
        for ch in haystack {
            if ch == needle[i] {
                i = needle.index(after: i)
                if i == needle.endIndex { return true }
            }
        }
        return false
    }

    private static func pinyin(for text: String) -> (compact: String, initials: String) {
        lock.lock()
        if let hit = pinyinCache[text] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let spaced = text.unicodeScalars.map { s -> String in
            s.value > 0x7F ? " \(String(s)) " : String(s)
        }.joined()
        let latin = (spaced.applyingTransform(.toLatin, reverse: false)?
            .applyingTransform(.stripDiacritics, reverse: false) ?? spaced)
            .lowercased()
        let parts = latin.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        let result = (
            compact: parts.joined(),
            initials: String(parts.compactMap(\.first))
        )

        lock.lock()
        pinyinCache[text] = result
        lock.unlock()
        return result
    }
}

/// 跨端同步的折叠分组持久化工具
enum MenuSectionFold {
    static let storageKey = "menu_expanded_sections_v3"
    static let defaultExpanded: Set<String> = []

    static func decode(_ raw: String) -> Set<String> {
        guard !raw.isEmpty else { return defaultExpanded }
        if raw == "__NONE__" { return [] }
        return Set(raw.components(separatedBy: "\u{1F}").filter { !$0.isEmpty })
    }

    static func encode(_ set: Set<String>) -> String {
        set.isEmpty ? "__NONE__" : set.sorted().joined(separator: "\u{1F}")
    }
}

/// 跨端共享的自定义「常用功能」快捷入口（教务 + 办公 OA + 移动学工全量可选，支持任意数量）
struct CustomShortcutItem: Identifiable, Codable, Hashable {
    enum Kind: String, Codable, Hashable {
        case timetable
        case lookup
        case academicPath
        case oaDest
        case oaItem
        case xgDest
        case xgApp
    }

    let id: String
    let title: String
    let category: String
    let icon: String
    let tintName: String
    let kind: Kind
    let target: String

    var color: Color {
        switch tintName {
        case "blue": return .blue
        case "indigo": return .indigo
        case "teal": return .teal
        case "purple": return .purple
        case "orange": return .orange
        case "green": return .green
        case "pink": return .pink
        case "red": return .red
        case "cyan": return .cyan
        case "mint": return .mint
        default: return .gray
        }
    }

    static func colorName(_ tint: Color) -> String {
        if tint == .blue { return "blue" }
        if tint == .indigo { return "indigo" }
        if tint == .teal { return "teal" }
        if tint == .purple { return "purple" }
        if tint == .orange { return "orange" }
        if tint == .green { return "green" }
        if tint == .pink { return "pink" }
        if tint == .red { return "red" }
        if tint == .cyan { return "cyan" }
        if tint == .mint { return "mint" }
        return "blue"
    }
}

@MainActor
final class CustomShortcutStore: ObservableObject {
    private static let storageKey = "custom_quick_shortcuts_v1"

    static let defaults: [CustomShortcutItem] = [
        .init(id: "jw:timetable", title: "我的课表", category: "教务", icon: "calendar", tintName: "blue", kind: .timetable, target: ""),
        .init(id: "oa:workbench", title: "办公 OA", category: "办公 OA", icon: "briefcase.fill", tintName: "indigo", kind: .oaDest, target: OADestination.workbench.rawValue),
        .init(id: "oa:contacts", title: "单位通讯录", category: "办公 OA", icon: "person.2.fill", tintName: "teal", kind: .oaDest, target: OADestination.contacts.rawValue),
        .init(id: "xg:home", title: "移动学工", category: "移动学工", icon: "graduationcap.fill", tintName: "purple", kind: .xgDest, target: XGDestination.home.rawValue),
        .init(id: "jw:lookup_teacher", title: "查教师课表", category: "教务", icon: "person.text.rectangle", tintName: "teal", kind: .lookup, target: LookupKind.teacher.rawValue),
        .init(id: "jw:reschedule", title: "个人调课", category: "教务", icon: "arrow.left.arrow.right.square", tintName: "orange", kind: .academicPath, target: "/jsxsd/kbxx/jstksqcx_sd"),
        .init(id: "jw:weeks", title: "教学周历", category: "教务", icon: "calendar.badge.clock", tintName: "purple", kind: .academicPath, target: "/jsxsd/jxzl/jxzl_query"),
        .init(id: "jw:attendance", title: "考勤管理", category: "教务", icon: "checkmark.seal", tintName: "green", kind: .academicPath, target: "/jsxsd/kqgl/kqglfind.do"),
    ]

    @Published var items: [CustomShortcutItem]

    init() {
        if let data = UserDefaults.standard.data(forKey: Self.storageKey),
           let decoded = try? JSONDecoder().decode([CustomShortcutItem].self, from: data) {
            self.items = decoded
        } else {
            self.items = Self.defaults
        }
    }

    func save(_ next: [CustomShortcutItem]) {
        items = next
        if let data = try? JSONEncoder().encode(next) {
            UserDefaults.standard.set(data, forKey: Self.storageKey)
        }
    }

    func resetDefaults() {
        items = Self.defaults
        UserDefaults.standard.removeObject(forKey: Self.storageKey)
    }

    static func allCandidates(groups: [MenuGroup], xgCategories: [XGAppCategory]) -> [CustomShortcutItem] {
        var out: [CustomShortcutItem] = []
        var seen = Set<String>()
        func add(_ item: CustomShortcutItem) {
            if seen.insert(item.id).inserted { out.append(item) }
        }
        defaults.forEach(add)
        add(.init(id: "jw:lookup_klass", title: "查班级课表", category: "教务", icon: "person.3", tintName: "indigo", kind: .lookup, target: LookupKind.klass.rawValue))
        add(.init(id: "jw:lookup_room", title: "查教室课表", category: "教务", icon: "building.2.fill", tintName: "cyan", kind: .lookup, target: LookupKind.classroom.rawValue))
        add(.init(id: "jw:lookup_course", title: "查课程课表", category: "教务", icon: "book.closed.fill", tintName: "purple", kind: .lookup, target: LookupKind.course.rawValue))
        add(.init(id: "jw:scorebook", title: "成绩登分册", category: "教务", icon: "list.bullet.clipboard", tintName: "pink", kind: .academicPath, target: "/jsxsd/kbxx/cjdfccx"))
        add(.init(id: "jw:profile", title: "个人信息", category: "教务", icon: "person.crop.circle", tintName: "gray", kind: .academicPath, target: "/jsxsd/grsz/grsz_xggrxx.do"))
        add(.init(id: "jw:borrow", title: "教室借用", category: "教务", icon: "key.fill", tintName: "green", kind: .academicPath, target: "/jsxsd/jsjy/jsjy_query"))
        add(.init(id: "jw:notices", title: "教务公告", category: "教务", icon: "megaphone.fill", tintName: "teal", kind: .academicPath, target: "/jsxsd/ggly/ysgg_query"))

        for d in OADestination.allCases {
            add(.init(id: "oa_dest:\(d.rawValue)", title: d.rawValue, category: "办公 OA", icon: d.icon, tintName: CustomShortcutItem.colorName(d.tint), kind: .oaDest, target: d.rawValue))
        }
        for e in OAWorkbenchItem.allItems {
            add(.init(id: "oa_item:\(e.id)", title: e.title, category: "办公 OA", icon: e.icon, tintName: CustomShortcutItem.colorName(e.tint), kind: .oaItem, target: e.id))
        }
        for d in XGDestination.allCases {
            add(.init(id: "xg_dest:\(d.rawValue)", title: d.rawValue, category: "移动学工", icon: d.icon, tintName: CustomShortcutItem.colorName(d.tint), kind: .xgDest, target: d.rawValue))
        }
        let xgDefaults: [(String, String)] = [
            ("请假统计", "#/sm-holiday/teacher/index"),
            ("学生信息采集", "#/studentInfoCollect/record"),
            ("公寓管理", "#/apartment"),
            ("通知公告", "notices"),
        ]
        for (name, route) in xgDefaults {
            add(.init(id: "xg_app:\(name)", title: name, category: "移动学工", icon: XGIconMapper.icon(for: name, route: route), tintName: CustomShortcutItem.colorName(XGIconMapper.tint(for: name)), kind: .xgApp, target: "\(name)|\(route)"))
        }
        for cat in xgCategories {
            for app in cat.items {
                add(.init(id: "xg_app:\(app.name)", title: app.name, category: cat.name.isEmpty ? "移动学工" : cat.name, icon: XGIconMapper.icon(for: app.name, route: app.route), tintName: CustomShortcutItem.colorName(XGIconMapper.tint(for: app.name)), kind: .xgApp, target: "\(app.name)|\(app.route)"))
            }
        }
        for grp in groups {
            for item in grp.items {
                let p = item.path.hasPrefix("/jsxsd") || item.path.hasPrefix("http") ? item.path : "/jsxsd\(item.path)"
                add(.init(id: "jw_item:\(p)", title: item.name, category: grp.name, icon: ModuleRoute.itemIcon(for: item), tintName: CustomShortcutItem.colorName(ModuleRoute.groupTint(for: grp.name)), kind: .academicPath, target: p))
            }
        }
        return out
    }
}

struct QuickShortcutsEditorSheet: View {
    @ObservedObject var shortcutStore: CustomShortcutStore
    let groups: [MenuGroup]
    let xgCategories: [XGAppCategory]
    @Environment(\.dismiss) private var dismiss

    @State private var draft: [CustomShortcutItem] = []
    @State private var query = ""

    private var candidates: [CustomShortcutItem] {
        CustomShortcutStore.allCandidates(groups: groups, xgCategories: xgCategories)
    }

    private var filteredCandidates: [CustomShortcutItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return candidates }
        return candidates.filter { FuzzySearch.matches(q, in: [$0.title, $0.category]) }
    }

    private var selectedIds: Set<String> {
        Set(draft.map(\.id))
    }

    var body: some View {
        NavigationStack {
            List {
                if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Section {
                        if draft.isEmpty {
                            Text("当前暂无常用功能，可从下方任意勾选添加")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(Array(draft.enumerated()), id: \.element.id) { idx, item in
                                HStack(spacing: 10) {
                                    Image(systemName: item.icon)
                                        .foregroundStyle(item.color)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(item.title).font(.body)
                                        Text(item.category).font(.caption2).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    if idx > 0 {
                                        Button {
                                            draft.swapAt(idx, idx - 1)
                                        } label: {
                                            Image(systemName: "arrow.up.circle")
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                    if idx < draft.count - 1 {
                                        Button {
                                            draft.swapAt(idx, idx + 1)
                                        } label: {
                                            Image(systemName: "arrow.down.circle")
                                        }
                                        .buttonStyle(.borderless)
                                    }
                                    Button {
                                        draft.removeAll { $0.id == item.id }
                                    } label: {
                                        Image(systemName: "minus.circle.fill")
                                            .foregroundStyle(.red)
                                    }
                                    .buttonStyle(.borderless)
                                }
                            }
                        }
                    } header: {
                        Text("已选入口（\(draft.count) 项）")
                    }
                }

                Section {
                    ForEach(filteredCandidates) { item in
                        let added = selectedIds.contains(item.id)
                        Button {
                            if added {
                                draft.removeAll { $0.id == item.id }
                            } else {
                                draft.append(item)
                            }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.icon)
                                    .foregroundStyle(item.color)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title).foregroundStyle(.primary)
                                    Text(item.category).font(.caption2).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: added ? "checkmark.circle.fill" : "plus.circle")
                                    .foregroundStyle(added ? Color.accentColor : Color.secondary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("全部可选功能（\(filteredCandidates.count) 项）")
                }
            }
            .searchable(text: $query, prompt: "搜索功能")
            .navigationTitle("自定义常用功能")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItemGroup(placement: .confirmationAction) {
                    Button("恢复默认") {
                        draft = CustomShortcutStore.defaults
                    }
                    Button("保存") {
                        shortcutStore.save(draft)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            #if os(macOS)
            .frame(minWidth: 480, minHeight: 540)
            #endif
            .onAppear {
                draft = shortcutStore.items
            }
        }
    }
}
