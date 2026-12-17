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
        // 授课与课务拓展 (4)
        ("xkxszj_list", .teachingOps(.courseSelectionAdd)),
        ("xstksh_list", .teachingOps(.dropAudit)),
        ("skjhcx", .teachingOps(.teachingProgress)),
        ("jxapcx", .teachingOps(.teachingArrangement)),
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
            TimetableView()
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
            WeeksView()
        case .attendance:
            AttendanceView()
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
