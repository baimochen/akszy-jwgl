import SwiftUI

enum SidebarShortcut: String, CaseIterable, Hashable {
    case home = "工作台主页"
    case timetable = "我的课表"
    case lookup = "查课表"
    case weeks = "教学周历"
    case reschedule = "个人调课"
    case attendance = "考勤管理"

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .timetable: return "calendar"
        case .lookup: return "person.text.rectangle"
        case .weeks: return "calendar.badge.clock"
        case .reschedule: return "arrow.left.arrow.right.square"
        case .attendance: return "checkmark.seal"
        }
    }

    var tint: Color {
        switch self {
        case .home: return .blue
        case .timetable: return .indigo
        case .lookup: return .teal
        case .weeks: return .purple
        case .reschedule: return .orange
        case .attendance: return .green
        }
    }
}

enum SidebarSelection: Hashable {
    case shortcut(SidebarShortcut)
    case item(UUID)
}

enum DetailMode {
    case home
    case web
    case loading          // 先转圈，探测完再决定原生还是网页（避免闪一下网页）
    case timetable
    case lookup(LookupView.Kind)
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
    case nativePage(ParsedPage)
    case expired
}

struct ContentView: View {
    @EnvironmentObject var auth: Auth
    @StateObject private var store = AppStore()

    @State private var selection: SidebarSelection? = .shortcut(.home)
    @State private var query = ""
    @State private var goTo: String?
    @State private var mode: DetailMode = .home
    @State private var cache: [String: ParsedPage] = [:]
    @State private var notNative: Set<String> = []
    @State private var expanded: Set<String> = []             // 默认全收起（空集 = 一个都没展开）
    @State private var showSettings = false
    @AppStorage("fontScale") private var fontScale: Double = 1.0

    private var selectedItem: MenuItem? {
        guard case .item(let id) = selection else { return nil }
        return store.groups.flatMap { $0.items }.first { $0.id == id }
    }

    private var activeTitle: String {
        if showWeb { return store.currentTitle }
        switch selection {
        case .shortcut(let s): return s.rawValue
        case .item: return selectedItem?.name ?? "工作台主页"
        case .none: return "工作台主页"
        }
    }

    private var isNative: Bool {
        if case .web = mode { return false }
        return true
    }

    private var showWeb: Bool {
        if case .web = mode { return true }
        return false
    }

    private var filtered: [MenuGroup] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return store.groups }
        return store.groups.compactMap { g in
            let items = g.items.filter {
                $0.name.lowercased().contains(q) || g.name.lowercased().contains(q)
            }
            return items.isEmpty ? nil : MenuGroup(name: g.name, items: items)
        }
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                header
                List(selection: $selection) {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        Section {
                            ForEach(SidebarShortcut.allCases, id: \.self) { s in
                                Label {
                                    Text(s.rawValue)
                                        .font(AppFont.f(13.5, .medium))
                                } icon: {
                                    Image(systemName: s.icon)
                                        .font(AppFont.f(13.5, .medium))
                                        .foregroundStyle(s.tint)
                                }
                                .padding(.vertical, 2)
                                .tag(SidebarSelection.shortcut(s))
                            }
                        } header: {
                            Text("常用功能")
                                .font(AppFont.f(11.5, .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section {
                        ForEach(filtered) { group in
                            groupHeader(group)

                            if expanded.contains(group.name) || !query.trimmingCharacters(in: .whitespaces).isEmpty {
                                ForEach(group.items) { item in
                                    Label {
                                        Text(item.name)
                                            .font(AppFont.f(12.5))
                                            .lineLimit(1)
                                    } icon: {
                                        Image(systemName: icon(for: item))
                                            .font(AppFont.f(12))
                                            .foregroundStyle(.secondary)
                                    }
                                    .padding(.leading, 12)
                                    .tag(SidebarSelection.item(item.id))
                                }
                            }
                        }
                    } header: {
                        Text("全部教务模块")
                            .font(AppFont.f(11.5, .semibold))
                            .foregroundStyle(.secondary)
                            .padding(.top, 4)
                    }
                }
                .listStyle(.sidebar)
                .scrollContentBackground(.hidden)
                .animation(.easeInOut(duration: 0.18), value: expanded)
                footer
            }
            .background(.ultraThinMaterial)
            .navigationSplitViewColumnWidth(min: 224, ideal: 256, max: 330)
        } detail: {
            ZStack {
                WebView(store: store, goTo: $goTo)
                    .opacity(showWeb ? 1 : 0)
                    .allowsHitTesting(showWeb)

                switch mode {
                case .home:
                    HomeView(
                        onNavigatePath: { path in navigateByPath(path) },
                        onOpenLookup: { kind in
                            if kind == .teacher {
                                selection = .shortcut(.lookup)
                            } else {
                                navigateByPath("/kbcx/kbxx_xzb")
                            }
                        }
                    )
                case .loading:
                    ProgressView("正在打开…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .timetable:
                    TimetableView()
                case .lookup(let kind):
                    LookupView(initialKind: kind)
                case .weeks:
                    WeeksView()
                case .attendance:
                    AttendanceView()
                case .profile(let pMode):
                    ProfileView(mode: pMode) {
                        openInWeb(selectedItem?.path ?? "/grsz/grsz_xggrxx.do")
                    }
                case .reschedule:
                    RescheduleView { path in
                        openInWeb(path)
                    }
                case .scoreBook:
                    ScoreBookView { path in
                        openInWeb(path)
                    }
                case .classroomBorrow(let tab):
                    ClassroomBorrowView(initialTab: tab) { path in
                        openInWeb(path)
                    }
                case .teachingOps(let opsMode):
                    TeachingOpsView(mode: opsMode) { path in
                        openInWeb(path)
                    }
                case .exam(let examMode):
                    ExamSuiteView(mode: examMode) { path in
                        openInWeb(path)
                    }
                case .grades(let gradesMode):
                    GradesSuiteView(mode: gradesMode) { path in
                        openInWeb(path)
                    }
                case .trainingPlan(let tpMode):
                    TrainingPlanView(mode: tpMode) { path in
                        openInWeb(path)
                    }
                case .qualityResources(let qrMode):
                    QualityAndResourcesView(mode: qrMode) { path in
                        openInWeb(path)
                    }
                case .graduation(let gradMode):
                    GraduationView(mode: gradMode) { path in
                        openInWeb(path)
                    }
                case .messagesSecurity(let msgMode):
                    MessagesAndSecurityView(mode: msgMode) { path in
                        openInWeb(path)
                    }
                case .nativePage(let page):
                    NativePageView(
                        initialTitle: selectedItem?.name ?? "",
                        initialPage: page,
                        onOpenWeb: { path in openInWeb(path) }
                    )
                case .expired:
                    VStack(spacing: 12) {
                        Image(systemName: "clock.badge.exclamationmark")
                            .font(AppFont.f(34))
                            .foregroundStyle(.orange)
                        Text(NetError.sessionExpired.localizedDescription)
                            .font(AppFont.f(13))
                            .foregroundStyle(.secondary)
                        Button("重新登录") { auth.logout() }
                            .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .web:
                    EmptyView()
                }
            }
            .navigationTitle(activeTitle)
            .animation(.easeInOut(duration: 0.16), value: isNative)
            .toolbar {
                ToolbarItemGroup(placement: .primaryAction) {
                    #if os(macOS)
                    if let path = currentBrowserPath, let u = AppStore.absURL(path) {
                        Button {
                            PlatformActions.openURL(u)
                        } label: { Label("浏览器打开", systemImage: "safari") }
                    }

                    Button { refresh(force: true) } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }

                    Button { showSettings = true } label: {
                        Label("设置", systemImage: "slider.horizontal.3")
                    }

                    Button { auth.logout() } label: {
                        Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                    }
                    #else
                    Button { refresh(force: true) } label: {
                        Label("刷新", systemImage: "arrow.clockwise")
                    }

                    Menu {
                        if let path = currentBrowserPath, let u = AppStore.absURL(path) {
                            Button {
                                PlatformActions.openURL(u)
                            } label: { Label("浏览器打开", systemImage: "safari") }
                        }
                        Button { showSettings = true } label: {
                            Label("设置与账号切换", systemImage: "slider.horizontal.3")
                        }
                        Divider()
                        Button(role: .destructive) { auth.logout() } label: {
                            Label("退出登录", systemImage: "rectangle.portrait.and.arrow.right")
                        }
                    } label: {
                        Label("更多", systemImage: "ellipsis.circle")
                    }
                    #endif
                }
            }
        }
        .searchable(text: $query, placement: .sidebar, prompt: "搜索全部功能")
        .sheet(isPresented: $showSettings) { SettingsView(fontScale: $fontScale) }
        .onChange(of: fontScale) { _, v in AppFont.scale = v }
        .onAppear { AppFont.scale = fontScale }
        .onChange(of: selection) { _, _ in refresh(force: false) }
        .onChange(of: auth.activeUsername) { _, _ in
            cache.removeAll()
            notNative.removeAll()
            store.loadedMenu = false
            selection = .shortcut(.home)
            mode = .home
            goTo = "/jsxsd/"
            Task { await store.loadMenuNatively() }
        }
        .task {
            if !store.loadedMenu {
                await store.loadMenuNatively()
            }
        }
    }

    private var currentBrowserPath: String? {
        if let item = selectedItem { return item.path }
        guard case .shortcut(let s) = selection else { return nil }
        switch s {
        case .home: return "/jsxsd/"
        case .timetable: return "/jskb/jskb_list.do"
        case .lookup: return "/kbcx/kbxx_teacher"
        case .weeks: return "/jxzl/jxzl_query"
        case .reschedule: return "/kbxx/jstksqcx_sd"
        case .attendance: return "/kqgl/kqglfind.do"
        }
    }

    // MARK: 侧栏分组头（一级标题：明显字号与清晰层级）
    private func groupHeader(_ group: MenuGroup) -> some View {
        let open = expanded.contains(group.name) || !query.trimmingCharacters(in: .whitespaces).isEmpty
        return Button {
            if expanded.contains(group.name) { expanded.remove(group.name) } else { expanded.insert(group.name) }
        } label: {
            HStack(spacing: 7) {
                Image(systemName: open ? "chevron.down" : "chevron.right")
                    .font(AppFont.f(10, .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 11)
                Image(systemName: groupIcon(for: group.name))
                    .font(AppFont.f(13.5, .medium))
                    .foregroundStyle(groupTint(for: group.name))
                    .frame(width: 17)
                Text(group.name)
                    .font(AppFont.f(13.5, .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                Text("\(group.items.count)")
                    .font(AppFont.f(10.5, .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("阿克苏教务").font(AppFont.f(18, .bold))
            Text("教师端 · 统一身份认证").font(AppFont.f(11)).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 8)
    }

    private var footer: some View {
        HStack(spacing: 6) {
            Circle().fill(store.isLoggedIn ? Color.green : Color.secondary.opacity(0.4))
                .frame(width: 7, height: 7)
            Text(auth.activeUsername.isEmpty ? (store.isLoggedIn ? "已登录" : "未登录") : auth.activeUsername)
                .font(AppFont.f(11)).foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Text("\(store.groups.reduce(0) { $0 + $1.items.count }) 项")
                .font(AppFont.f(11)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(.thinMaterial)
    }

    // MARK: 导航与路由

    private func navigateByPath(_ path: String) {
        let stripped = path.replacingOccurrences(of: "/jsxsd", with: "")
        if stripped.contains("jskb_list") { selection = .shortcut(.timetable); return }
        if stripped.contains("jxzl") { selection = .shortcut(.weeks); return }
        if stripped.contains("jstksqcx_sd") { selection = .shortcut(.reschedule); return }
        if stripped.contains("kqglfind") { selection = .shortcut(.attendance); return }

        for g in store.groups {
            if let hit = g.items.first(where: { $0.path == stripped || $0.path.contains(stripped) || stripped.contains($0.path) }) {
                expanded.insert(g.name)
                selection = .item(hit.id)
                return
            }
        }
        if stripped.contains("grsz_xggrxx") { mode = .profile(.account); return }
        if stripped.contains("queryjsxxjb") { mode = .profile(.teacherDossier); return }
        openInWeb(path)
    }

    private func openInWeb(_ path: String) {
        mode = .web
        goTo = path
    }

    private func refresh(force: Bool) {
        if case .shortcut(let s) = selection {
            switch s {
            case .home: mode = .home
            case .timetable: mode = .timetable
            case .lookup: mode = .lookup(.teacher)
            case .weeks: mode = .weeks
            case .reschedule: mode = .reschedule
            case .attendance: mode = .attendance
            }
            return
        }
        guard let item = selectedItem else {
            mode = .home
            return
        }
        let path = item.path

        if let dedicated = Self.dedicatedMode(for: path) {
            mode = dedicated
            return
        }

        if !force, let cached = cache[path] {
            mode = .nativePage(cached)
            return
        }
        if !force, notNative.contains(path) {
            openInWeb(path)
            return
        }

        mode = .loading
        Task {
            do {
                let html = try await Net.get(path)
                let parsed = HTMLFormParser.parsePage(html, path: path)
                await MainActor.run {
                    if parsed.hasNativeContent {
                        cache[path] = parsed
                        if selectedItem?.id == item.id { mode = .nativePage(parsed) }
                    } else {
                        notNative.insert(path)
                        if selectedItem?.id == item.id { openInWeb(path) }
                    }
                }
            } catch NetError.sessionExpired {
                await MainActor.run {
                    if selectedItem?.id == item.id { mode = .expired }
                }
            } catch {
                await MainActor.run {
                    if selectedItem?.id == item.id { openInWeb(path) }
                }
            }
        }
    }

    // MARK: 分组与菜单项语义图标映射

    private func groupIcon(for name: String) -> String {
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

    private func groupTint(for name: String) -> Color {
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

    private func icon(for item: MenuItem) -> String {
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

    private static let routeTable: [(needle: String, mode: DetailMode)] = [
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

    static func dedicatedMode(for path: String) -> DetailMode? {
        routeTable.first(where: { path.contains($0.needle) })?.mode
    }
}
