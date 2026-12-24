import SwiftUI

/// iOS 工作台（Apple HIG 卡片布局 + iOS 26 液态玻璃快捷芯片）
struct IOSHomeView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject var store: AppStore
    @ObservedObject var oaStore: OAStore
    @ObservedObject var xgStore: XGStore
    @ObservedObject var shortcutStore: CustomShortcutStore
    var onSelectTab: (IOSTab) -> Void
    var onOpenLookup: (LookupKind) -> Void
    var onOpenPath: (String) -> Void

    @State private var pushedOA: IOSOAHubView.Segment?
    @State private var pushedXG: IOSXGHubView.Segment?
    @State private var showShortcutEditor = false
    @State private var secretTapCount = 0
    @State private var lastSecretTapAt = Date.distantPast
    @State private var showSecretAlert = false
    @State private var secretPassword = ""
    @State private var showSecretResultAlert = false
    @State private var secretResultMessage = ""

    @State private var userName = ""
    @State private var termName = ""
    @State private var currentWeek: Int?
    @State private var weekRangeText = ""
    @State private var courses: [KBCourse] = []
    @State private var tablePeriods: [(String, String)] = []
    @State private var notices: [NoticeRow] = []
    @State private var noticeTitle = "校园公告与通知"
    @State private var rescheduleCount = 0
    @State private var pendingReschedules = 0
    @State private var loading = false
    @State private var error: String?
    @State private var sessionExpired = false

    private struct NoticeRow: Identifiable {
        let id = UUID()
        let title: String
        let date: String
        let path: String
    }

    private var todayWeekday: Int {
        let w = Calendar.current.component(.weekday, from: Date())
        return w == 1 ? 7 : w - 1
    }

    private var tomorrowWeekday: Int {
        todayWeekday == 7 ? 1 : todayWeekday + 1
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let prefix = hour < 11 ? "上午好" : (hour < 14 ? "中午好" : (hour < 18 ? "下午好" : "晚上好"))
        let name = userName.isEmpty ? (auth.activeUsername.isEmpty ? "老师" : auth.activeUsername) : userName
        return "\(prefix)，\(name)"
    }

    private func coursesFor(weekday: Int, week: Int?) -> [KBCourse] {
        courses
            .filter { $0.day == weekday && (week == nil || $0.weekSet.contains(week!)) }
            .sorted { $0.period < $1.period }
    }

    private var thisWeekCoursesCount: Int {
        guard let w = currentWeek else { return courses.count }
        return courses.filter { $0.weekSet.contains(w) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    heroHeader
                    quickActionStrip
                    metricsGrid
                    todayScheduleCard
                    tomorrowScheduleCard
                    noticesCard
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
            .navigationTitle("工作台")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await load() }
                    } label: {
                        if loading {
                            ProgressView()
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(loading)
                }
            }
            .refreshable {
                await load()
            }
            .task(id: auth.sessionEpoch) {
                await load()
            }
            .navigationDestination(item: $pushedOA) { seg in
                IOSOAHubView(store: oaStore, initialSegment: seg)
            }
            .navigationDestination(item: $pushedXG) { seg in
                IOSXGHubView(store: xgStore, initialSegment: seg)
            }
            .sheet(isPresented: $showShortcutEditor) {
                QuickShortcutsEditorSheet(
                    shortcutStore: shortcutStore,
                    groups: store.groups,
                    xgCategories: xgStore.appCategories
                )
            }
            .alert(oaStore.chat.secretRecallUnlocked ? "实验室模式" : "验证口令", isPresented: $showSecretAlert) {
                if oaStore.chat.secretRecallUnlocked {
                    Button("重新隐藏", role: .destructive) {
                        oaStore.chat.lockSecretRecall()
                    }
                    Button("取消", role: .cancel) {}
                } else {
                    SecureField("请输入口令", text: $secretPassword)
                    Button("确认") {
                        let ok = oaStore.chat.verifyAndUnlockSecretRecall(
                            input: secretPassword,
                            candidateWorkCodes: [
                                auth.activeUsername,
                                oaStore.user.loginId,
                                oaStore.chat.myEmpProfile?.workCode ?? "",
                            ]
                        )
                        secretPassword = ""
                        secretResultMessage = ok ? "已开启" : "口令不正确"
                        showSecretResultAlert = true
                    }
                    Button("取消", role: .cancel) {
                        secretPassword = ""
                    }
                }
            } message: {
                Text(oaStore.chat.secretRecallUnlocked ? "当前已开启隐藏功能，是否重新隐藏？" : "请输入验证口令")
            }
            .alert(secretResultMessage, isPresented: $showSecretResultAlert) {
                Button("好", role: .cancel) {}
            }
        }
    }

    private func handleSecretTap() {
        let now = Date()
        if now.timeIntervalSince(lastSecretTapAt) > 1.5 {
            secretTapCount = 1
        } else {
            secretTapCount += 1
        }
        lastSecretTapAt = now
        if secretTapCount >= 5 {
            secretTapCount = 0
            secretPassword = ""
            showSecretAlert = true
        }
    }

    // MARK: - 顶部问候与学期状态胶囊
    private var heroHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(greeting)
                        .font(.title2.weight(.bold))
                    Text(termName.isEmpty ? "阿克苏职业技术学院 · 教务工作台" : termName)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
                .onTapGesture { handleSecretTap() }
                Spacer()
                if let wk = currentWeek {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("第 \(wk) 周")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.accentColor)
                        if !weekRangeText.isEmpty {
                            Text(weekRangeText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .liquidGlassPill(tint: .accentColor.opacity(0.14), interactive: false)
                }
            }

            if let err = error {
                VStack(alignment: .leading, spacing: 8) {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.orange)
                    if sessionExpired {
                        Button {
                            auth.logout(keepCachedAccountCookies: true)
                        } label: {
                            Label("重新登录", systemImage: "arrow.right.circle.fill")
                                .font(.caption.weight(.semibold))
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 液态玻璃快捷入口芯片栏（支持自定义）
    private var quickActionStrip: some View {
        LiquidGlassContainer(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(shortcutStore.items) { sc in
                        quickChip(sc.title, icon: sc.icon, tint: sc.color) {
                            openCustomShortcut(sc)
                        }
                    }
                    quickChip("自定义", icon: "slider.horizontal.3", tint: .secondary) {
                        showShortcutEditor = true
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func openCustomShortcut(_ sc: CustomShortcutItem) {
        switch sc.kind {
        case .timetable:
            onSelectTab(.timetable)
        case .lookup:
            let kind = LookupKind(rawValue: sc.target) ?? .teacher
            onOpenLookup(kind)
        case .academicPath:
            onOpenPath(sc.target)
        case .oaDest:
            switch OADestination(rawValue: sc.target) ?? .workbench {
            case .chat, .contacts, .myDepartment, .orgTree: onSelectTab(.oaChat)
            case .messages: pushedOA = .messages
            default: pushedOA = .workbench
            }
        case .oaItem:
            if let dest = OADestination(rawValue: sc.target) {
                switch dest {
                case .chat, .contacts, .myDepartment, .orgTree: onSelectTab(.oaChat)
                case .messages: pushedOA = .messages
                default: pushedOA = .workbench
                }
            } else {
                pushedOA = .workbench
            }
        case .xgDest:
            switch XGDestination(rawValue: sc.target) ?? .home {
            case .affairs: pushedXG = .affairs
            case .contacts: pushedXG = .contacts
            default: pushedXG = .home
            }
        case .xgApp:
            if let dest = XGDestination(rawValue: sc.target) {
                switch dest {
                case .contacts: pushedXG = .contacts
                case .affairs: pushedXG = .affairs
                default: pushedXG = .home
                }
            } else {
                pushedXG = .affairs
            }
        }
    }

    private func quickChip(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
        }
        .buttonStyle(.plain)
        .liquidGlassPill(tint: tint.opacity(0.14), interactive: true)
    }

    // MARK: - 四宫格核心数据概览
    private var metricsGrid: some View {
        let todayCount = coursesFor(weekday: todayWeekday, week: currentWeek).count
        let tomorrowWeek: Int? = {
            guard let cw = currentWeek else { return nil }
            return todayWeekday == 7 ? cw + 1 : cw
        }()
        let tomorrowCount = coursesFor(weekday: tomorrowWeekday, week: tomorrowWeek).count

        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            metricCard("今日课程", value: "\(todayCount) 节", icon: "sun.max.fill", tint: .orange) {
                onSelectTab(.timetable)
            }
            metricCard("明日课程", value: "\(tomorrowCount) 节", icon: "sunrise.fill", tint: .teal) {
                onSelectTab(.timetable)
            }
            metricCard("本周授课", value: "\(thisWeekCoursesCount) 节", icon: "calendar", tint: .blue) {
                onSelectTab(.timetable)
            }
            metricCard(
                "调课记录",
                value: pendingReschedules > 0 ? "待审 \(pendingReschedules)" : "\(rescheduleCount) 条",
                icon: "arrow.triangle.2.circlepath",
                tint: .purple
            ) {
                onOpenPath("/jsxsd/kbxx/jstksqcx_sd")
            }
        }
    }

    private func metricCard(_ title: String, value: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(tint)
                        .frame(width: 28, height: 28)
                        .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.tertiary)
                }
                Text(value)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - 今日课程
    private var todayScheduleCard: some View {
        let items = coursesFor(weekday: todayWeekday, week: currentWeek)
        return scheduleSectionCard(
            title: "今日课程",
            subtitle: weekdayLabel(todayWeekday),
            emptyText: "今天暂无排课安排",
            items: items
        )
    }

    // MARK: - 明日课程预告
    private var tomorrowScheduleCard: some View {
        let targetWeek: Int? = {
            guard let cw = currentWeek else { return nil }
            return todayWeekday == 7 ? cw + 1 : cw
        }()
        let items = coursesFor(weekday: tomorrowWeekday, week: targetWeek)
        return scheduleSectionCard(
            title: "明日预告",
            subtitle: weekdayLabel(tomorrowWeekday),
            emptyText: "明天暂无排课安排",
            items: items
        )
    }

    private func scheduleSectionCard(title: String, subtitle: String, emptyText: String, items: [KBCourse]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.headline)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.secondary.opacity(0.12), in: Capsule())
                Spacer()
                Button("全部课表") {
                    onSelectTab(.timetable)
                }
                .font(.caption.weight(.medium))
            }

            if items.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    Text(emptyText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 6)
            } else {
                VStack(spacing: 10) {
                    ForEach(items) { c in
                        let slot: (String, String) = {
                            if tablePeriods.indices.contains(c.period) {
                                return tablePeriods[c.period]
                            }
                            if TimetableParse.defaultPeriods.indices.contains(c.period) {
                                return TimetableParse.defaultPeriods[c.period]
                            }
                            return ("第\(c.period + 1)段", "")
                        }()
                        HStack(alignment: .top, spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(slot.0)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.accentColor)
                                if !slot.1.isEmpty {
                                    Text(slot.1)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .frame(width: 72, alignment: .leading)

                            VStack(alignment: .leading, spacing: 4) {
                                Text(c.name)
                                    .font(.subheadline.weight(.semibold))
                                if !c.shortClasses.isEmpty {
                                    Label(c.shortClasses, systemImage: "person.2")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                HStack(spacing: 10) {
                                    if !c.room.isEmpty {
                                        Label(c.room, systemImage: "mappin.and.ellipse")
                                    }
                                    if !c.weeks.isEmpty {
                                        Label(c.weeks, systemImage: "clock")
                                    }
                                }
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(10)
                        .background(Color(uiColor: .tertiarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - 公告、OA 与学工消息
    private var noticesCard: some View {
        let todoCount = oaStore.flowCounts["1"] ?? 0
        let activeMsgGroups = oaStore.msgGroups.filter { $0.count > 0 }
        let xgTodoCount = xgStore.audit.todoCount
        let xgUnread = xgStore.msgBadgeCount

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("公告与消息").font(.headline)
                Spacer()
                Button("OA 消息") {
                    onSelectTab(.oaChat)
                }
                .font(.caption.weight(.medium))
                Button("通知") {
                    pushedOA = .messages
                }
                .font(.caption.weight(.medium))
                Button("学工") {
                    pushedXG = .home
                }
                .font(.caption.weight(.medium))
                Button("教务") {
                    onOpenPath("/jsxsd/ggly/ysgg_query")
                }
                .font(.caption.weight(.medium))
            }

            VStack(spacing: 0) {
                ForEach(oaStore.chat.conversations.prefix(2)) { conv in
                    Button {
                        onSelectTab(.oaChat)
                    } label: {
                        iosNoticeRow(
                            icon: "bubble.left.and.bubble.right.fill",
                            tint: conv.unreadCount > 0 ? .red : .blue,
                            title: "\(conv.title)：\(conv.lastContent)",
                            date: conv.unreadCount > 0 ? "\(conv.unreadCount) 条未读" : conv.formattedTime
                        )
                    }
                    .buttonStyle(.plain)
                    Divider()
                }

                Button {
                    pushedOA = todoCount > 0 ? .workbench : .messages
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: todoCount > 0 ? "doc.badge.clock.fill" : "bell.badge.fill")
                            .font(.caption)
                            .foregroundStyle(todoCount > 0 ? .orange : .blue)
                        Text(todoCount > 0
                             ? "OA 待办事宜（\(todoCount) 项）"
                             : (oaStore.msgCount > 0 ? "OA 未读消息（\(oaStore.msgCount) 条）" : "OA 暂无待办与未读消息"))
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)

                Divider()

                Button {
                    pushedXG = .home
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: xgTodoCount > 0 ? "doc.badge.clock.fill" : "graduationcap.fill")
                            .font(.caption)
                            .foregroundStyle(xgTodoCount > 0 ? .orange : .indigo)
                        Text(xgTodoCount > 0
                             ? "学工待办事务（\(xgTodoCount) 项）"
                             : (xgUnread > 0 ? "学工未读提醒（\(xgUnread) 条）" : "学工暂无待办与新消息"))
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    .padding(.vertical, 10)
                }
                .buttonStyle(.plain)

                ForEach(xgStore.notices.prefix(2)) { item in
                    Divider()
                    Button {
                        pushedXG = .home
                    } label: {
                        iosNoticeRow(
                            icon: "megaphone.fill",
                            tint: .indigo,
                            title: item.title,
                            date: item.subtitle
                        )
                    }
                    .buttonStyle(.plain)
                }

                ForEach(xgStore.reminds.prefix(2)) { item in
                    Divider()
                    Button {
                        pushedXG = .home
                    } label: {
                        iosNoticeRow(
                            icon: "bell.badge.fill",
                            tint: .cyan,
                            title: item.title,
                            date: item.subtitle
                        )
                    }
                    .buttonStyle(.plain)
                }

                ForEach(oaStore.recentTodoItems.prefix(2)) { row in
                    Divider()
                    Button {
                        pushedOA = .workbench
                    } label: {
                        iosNoticeRow(
                            icon: "doc.badge.clock.fill",
                            tint: .orange,
                            title: row.firstValue(for: ["requestname", "requestnamenew", "workflowname"]),
                            date: row.firstValue(for: ["createdate"])
                        )
                    }
                    .buttonStyle(.plain)
                }

                ForEach(activeMsgGroups.prefix(2)) { grp in
                    Divider()
                    Button {
                        pushedOA = .messages
                    } label: {
                        iosNoticeRow(
                            icon: "envelope.badge.fill",
                            tint: .pink,
                            title: "\(grp.title)（\(grp.count) 条未读）",
                            date: ""
                        )
                    }
                    .buttonStyle(.plain)
                }

                ForEach(oaStore.recentNewsItems.prefix(2)) { news in
                    Divider()
                    Button {
                        pushedOA = .workbench
                    } label: {
                        iosNoticeRow(
                            icon: "newspaper.fill",
                            tint: .purple,
                            title: news.firstValue(for: ["subject", "docsubject", "title", "name"]),
                            date: news.firstValue(for: ["doclastmoddate", "createdate"])
                        )
                    }
                    .buttonStyle(.plain)
                }

                if !notices.isEmpty {
                    Divider()
                    HStack {
                        Text(noticeTitle)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 2)
                }

                ForEach(notices) { item in
                    Divider()
                    Button {
                        onOpenPath(item.path)
                    } label: {
                        iosNoticeRow(
                            icon: "megaphone.fill",
                            tint: .accentColor,
                            title: item.title,
                            date: item.date
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func iosNoticeRow(icon: String, tint: Color, title: String, date: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.caption)
                .foregroundStyle(tint)
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .lineLimit(1)
            Spacer()
            if !date.isEmpty {
                Text(date)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10)
    }

    private func weekdayLabel(_ day: Int) -> String {
        let map = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        return (1...7).contains(day) ? map[day - 1] : ""
    }

    // MARK: - 并行拉取原生数据
    private func load() async {
        loading = true
        error = nil
        sessionExpired = false
        do {
            async let oaTask: Void = oaStore.loadOverview()
            async let xgTask: Void = xgStore.loadOverview()
            async let kbReq = Net.get("/jsxsd/jskb/jskb_list.do")
            async let zlReq = Net.get("/jsxsd/jxzl/jxzl_query")
            async let profileReq = Net.get("/jsxsd/grsz/grsz_xggrxx.do")
            async let ggReq = Net.get("/jsxsd/ggly/ysgg_query")
            async let xxReq = Net.get("/jsxsd/ggly/xxtz_query")

            let kbHTML = try await kbReq
            _ = await (oaTask, xgTask)
            let kbTable = TimetableParse.parse(kbHTML)
            courses = kbTable.courses
            tablePeriods = kbTable.periods

            if let zlHTML = try? await zlReq {
                if let w1 = TimetableParse.week1(zlHTML) {
                    let cal = Calendar.current
                    let startDay = cal.startOfDay(for: w1)
                    let today = cal.startOfDay(for: Date())
                    let days = cal.dateComponents([.day], from: startDay, to: today).day ?? 0
                    let wk = max(1, days / 7 + 1)
                    currentWeek = wk
                    if let mon = cal.date(byAdding: .day, value: (wk - 1) * 7, to: startDay),
                       let sun = cal.date(byAdding: .day, value: 6, to: mon) {
                        let f = DateFormatter()
                        f.dateFormat = "M/d"
                        weekRangeText = "\(f.string(from: mon)) - \(f.string(from: sun))"
                    }
                }
                let flat = zlHTML.replacingOccurrences(of: "&nbsp;", with: " ")
                if let m = HTMLTable.groupMatches("(\\d{4}-\\d{4})\\s*学年\\s*第\\s*(\\d)\\s*学期", flat).first,
                   m.count >= 3 {
                    termName = "\(m[1]) 学年第 \(m[2]) 学期"
                }
            }

            if let profHTML = try? await profileReq,
               let m = HTMLTable.groupMatches("<input[^>]*name=[\"']realName[\"'][^>]*value=[\"']([^\"']*)[\"']", profHTML).first,
               m.count > 1, !m[1].isEmpty {
                userName = HTMLTable.decodeEntities(m[1])
            }

            if let xxHTML = try? await xxReq, let xt = HTMLTable.parse(xxHTML), !xt.rows.isEmpty {
                noticeTitle = "消息通知"
                notices = mapNotices(xt, fallbackPath: "/jsxsd/ggly/xxtz_query")
            } else if let ggHTML = try? await ggReq, let gt = HTMLTable.parse(ggHTML), !gt.rows.isEmpty {
                noticeTitle = "已收公告"
                notices = mapNotices(gt, fallbackPath: "/jsxsd/ggly/ysgg_query")
            } else {
                noticeTitle = "校园公告与通知"
                notices = []
            }

            if let tkHome = try? await Net.get("/jsxsd/kbxx/jstksqcx_sd") {
                let sems = TimetableParse.semesters(tkHome, selectName: "xnxqid")
                let modes = TimetableParse.semesters(tkHome, selectName: "kbjcmsid")
                let sem = HTMLTable.groupMatches("<option[^>]*value=\"([^\"]+)\"[^>]*selected", tkHome).first?[safe: 1]
                    ?? sems.first?.0 ?? ""
                let modeID = modes.first?.0 ?? ""
                if let listHTML = try? await Net.post("/jsxsd/kbxx/jstksqxx_sd", form: ["xnxqid": sem, "kbjcmsid": modeID]) {
                    let tbs = HTMLTable.wholeMatches("<table[\\s\\S]*?</table>", listHTML)
                    if let recTable = tbs.first(where: { $0.contains("id=\"lstkxx\"") || $0.contains("调前周次") }) {
                        let rows = HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", recTable)
                            .filter { $0.count > 1 && $0[1].contains("<td") }
                        rescheduleCount = rows.count
                        pendingReschedules = rows.filter { !$0[1].contains("通过") }.count
                    }
                }
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            self.error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func mapNotices(_ tb: HTMLTable, fallbackPath: String) -> [NoticeRow] {
        tb.rows.prefix(5).enumerated().compactMap { idx, r in
            let title = r.first(where: { $0.count > 4 }) ?? r.first ?? ""
            guard !title.isEmpty else { return nil }
            let date = r.last(where: { $0.contains("-") || $0.contains("202") }) ?? ""
            let link = tb.cellLinks.indices.contains(idx)
                ? (tb.cellLinks[idx].compactMap { $0 }.first ?? fallbackPath)
                : fallbackPath
            return NoticeRow(title: title, date: date, path: link)
        }
    }
}
