import SwiftUI

/// 登录后第一屏：教师教务工作台主页（自适应窗口缩放）
struct HomeView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject var oaStore: OAStore
    @ObservedObject var xgStore: XGStore
    @ObservedObject var shortcutStore: CustomShortcutStore
    var groups: [MenuGroup]
    var onNavigatePath: (String) -> Void
    var onOpenLookup: (LookupView.Kind) -> Void
    var onOpenOA: (OADestination) -> Void = { _ in }
    var onOpenXG: (XGDestination) -> Void = { _ in }

    @State private var showShortcutEditor = false
    @State private var secretTapCount = 0
    @State private var lastSecretTapAt = Date.distantPast
    @State private var showSecretDialog = false
    @State private var secretPassword = ""
    @State private var secretFeedback: String? = nil

    @State private var realName = ""
    @State private var table = KBTable()
    @State private var week1: Date?
    @State private var termName = ""
    @State private var notices: [[String]] = []
    @State private var noticeTitle = "最近公告 / 消息"
    @State private var rescheduleCount = 0
    @State private var pendingRescheduleCount = 0
    @State private var loading = true
    @State private var sessionExpired = false

    private var currentWeek: Int {
        guard let d = week1 else { return 1 }
        let days = Calendar.current.dateComponents([.day], from: d, to: Date()).day ?? 0
        return max(1, days / 7 + 1)
    }

    private var todayWeekday: Int {
        let w = Calendar.current.component(.weekday, from: Date())
        return w == 1 ? 7 : w - 1
    }

    private var tomorrowWeekday: Int {
        todayWeekday == 7 ? 1 : todayWeekday + 1
    }

    private var tomorrowWeek: Int {
        todayWeekday == 7 ? currentWeek + 1 : currentWeek
    }

    private var todayCourses: [KBCourse] {
        table.courses
            .filter { $0.day == todayWeekday && (week1 == nil || $0.weekSet.contains(currentWeek)) }
            .sorted { $0.period < $1.period }
    }

    private var tomorrowCourses: [KBCourse] {
        table.courses
            .filter { $0.day == tomorrowWeekday && (week1 == nil || $0.weekSet.contains(tomorrowWeek)) }
            .sorted { $0.period < $1.period }
    }

    private var weekCoursesCount: Int {
        guard week1 != nil else { return table.courses.count }
        return table.courses.filter { $0.weekSet.contains(currentWeek) }.count
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        if hour < 12 { return "早上好" }
        if hour < 18 { return "下午好" }
        return "晚上好"
    }

    private var todayString: String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = "yyyy年M月d日 EEEE"
        return fmt.string(from: Date())
    }

    var body: some View {
        GeometryReader { geo in
            let wide = geo.size.width >= 760
            let compact = geo.size.width < 560

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    heroBanner(compact: compact)

                    if sessionExpired {
                        HStack(spacing: 12) {
                            Image(systemName: "clock.badge.exclamationmark").foregroundStyle(.orange)
                            Text(NetError.sessionExpired.localizedDescription)
                                .font(AppFont.f(12))
                            Spacer()
                            Button("重新登录") { auth.logout() }
                                .buttonStyle(.borderedProminent)
                        }
                        .padding(14)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    }

                    // 统计概览卡片：自适应列数（4 -> 2 -> 1）
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 165, maximum: 280), spacing: 12)],
                        spacing: 12
                    ) {
                        statCard(title: "当前教学周",
                                 value: week1 != nil ? "第 \(currentWeek) 周" : "--",
                                 sub: termName.isEmpty ? "教学周历" : termName,
                                 icon: "calendar.badge.clock",
                                 tint: .blue) {
                            onNavigatePath("/jxzl/jxzl_query")
                        }
                        statCard(title: "今日排课",
                                 value: "\(todayCourses.count) 节大课",
                                 sub: "本周共 \(weekCoursesCount) 个排课",
                                 icon: "clock.fill",
                                 tint: .green) {
                            onNavigatePath("/jskb/jskb_list.do")
                        }
                        statCard(title: "本学期课程",
                                 value: "\(Set(table.courses.map { $0.name }).count) 门",
                                 sub: "共 \(table.courses.count) 个教学时段",
                                 icon: "books.vertical.fill",
                                 tint: .purple) {
                            onNavigatePath("/jskb/jskb_list.do")
                        }
                        statCard(title: "个人调课记录",
                                 value: "\(rescheduleCount) 条",
                                 sub: pendingRescheduleCount > 0 ? "\(pendingRescheduleCount) 条审核中" : "支持安全只读预览",
                                 icon: "arrow.left.arrow.right.circle.fill",
                                 tint: .orange) {
                            onNavigatePath("/kbxx/jstksqcx_sd")
                        }
                    }

                    // 主体自适应布局：宽屏左右两栏，窄屏上下堆叠
                    if wide {
                        HStack(alignment: .top, spacing: 16) {
                            todayScheduleCard(compact: false)
                                .frame(maxWidth: .infinity)

                            VStack(spacing: 16) {
                                quickActionsCard
                                recentNoticesCard
                            }
                            .frame(width: 295)
                        }
                    } else {
                        VStack(spacing: 16) {
                            todayScheduleCard(compact: compact)

                            if compact {
                                quickActionsCard
                                recentNoticesCard
                            } else {
                                HStack(alignment: .top, spacing: 14) {
                                    quickActionsCard
                                        .frame(maxWidth: .infinity)
                                    recentNoticesCard
                                        .frame(maxWidth: .infinity)
                                }
                            }
                        }
                    }
                }
                .padding(compact ? 14 : 20)
                .frame(width: geo.size.width, alignment: .topLeading)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await loadDashboard() }
        .sheet(isPresented: $showShortcutEditor) {
            QuickShortcutsEditorSheet(
                shortcutStore: shortcutStore,
                groups: groups,
                xgCategories: xgStore.appCategories
            )
        }
        .sheet(isPresented: $showSecretDialog) {
            VStack(alignment: .leading, spacing: 14) {
                Text(oaStore.chat.secretRecallUnlocked ? "实验室模式" : "验证口令")
                    .font(AppFont.f(16, .bold))
                if oaStore.chat.secretRecallUnlocked {
                    Text("当前已开启隐藏功能，可点击下方按钮立即重新隐藏。")
                        .font(AppFont.f(12.5))
                        .foregroundStyle(.secondary)
                    HStack {
                        Spacer()
                        Button("取消") { showSecretDialog = false }
                        Button("重新隐藏") {
                            oaStore.chat.lockSecretRecall()
                            showSecretDialog = false
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    SecureField("请输入口令", text: $secretPassword)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { submitSecretUnlock() }
                    if let fb = secretFeedback, !fb.isEmpty {
                        Text(fb)
                            .font(AppFont.f(11.5))
                            .foregroundStyle(.red)
                    }
                    HStack {
                        Spacer()
                        Button("取消") {
                            secretPassword = ""
                            secretFeedback = nil
                            showSecretDialog = false
                        }
                        Button("确认") { submitSecretUnlock() }
                            .buttonStyle(.borderedProminent)
                    }
                }
            }
            .padding(20)
            .frame(width: 300)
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
            secretFeedback = nil
            showSecretDialog = true
        }
    }

    private func submitSecretUnlock() {
        let ok = oaStore.chat.verifyAndUnlockSecretRecall(
            input: secretPassword,
            candidateWorkCodes: [
                auth.activeUsername,
                oaStore.user.loginId,
                oaStore.chat.myEmpProfile?.workCode ?? "",
            ]
        )
        if ok {
            secretPassword = ""
            secretFeedback = nil
            showSecretDialog = false
        } else {
            secretFeedback = "口令不正确"
        }
    }

    private func heroBanner(compact: Bool) -> some View {
        let displayUser = realName.isEmpty ? (auth.activeUsername.isEmpty ? "老师" : auth.activeUsername) : realName
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(greeting)，\(displayUser)")
                        .font(AppFont.f(compact ? 20 : 24, .bold))
                        .lineLimit(2)
                    Text("\(todayString)\(week1 != nil ? " · 第 \(currentWeek) 周" : "")\(termName.isEmpty ? "" : " · \(termName)")")
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                .contentShape(Rectangle())
                .onTapGesture { handleSecretTap() }

                Spacer(minLength: 8)

                if loading {
                    ProgressView().controlSize(.small)
                }
                Button {
                    Task { await loadDashboard() }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(compact ? 14 : 18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color.accentColor.opacity(0.14), Color.accentColor.opacity(0.04)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 16)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.accentColor.opacity(0.18), lineWidth: 1)
        )
    }

    private func statCard(title: String, value: String, sub: String,
                          icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title).font(AppFont.f(11, .medium)).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: icon)
                        .font(AppFont.f(14))
                        .foregroundStyle(tint)
                }
                Text(value).font(AppFont.f(20, .bold)).foregroundStyle(.primary).lineLimit(1)
                Text(sub).font(AppFont.f(10)).foregroundStyle(.tertiary).lineLimit(1)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlatformColor.cardBg.opacity(0.7),
                        in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
        }
        .buttonStyle(.plain)
    }

    private func todayScheduleCard(compact: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("今日课程", systemImage: "calendar.day.timeline.left")
                    .font(AppFont.f(15, .bold))
                Spacer()
                Button("查看完整课表 ›") {
                    onNavigatePath("/jskb/jskb_list.do")
                }
                .adaptiveLinkButton()
                .font(AppFont.f(11))
            }

            if loading && table.courses.isEmpty {
                HStack { Spacer(); ProgressView("正在读取课表…"); Spacer() }
                    .padding(.vertical, 36)
            } else if todayCourses.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "sun.max.fill")
                            .font(AppFont.f(22))
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("今天没有排课").font(AppFont.f(13, .semibold))
                            Text(tomorrowCourses.isEmpty ? "明天也暂无排课" : "明天共有 \(tomorrowCourses.count) 个教学时段")
                                .font(AppFont.f(11)).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 6)

                    if !tomorrowCourses.isEmpty {
                        Divider()
                        Text("明日课程预告").font(AppFont.f(11, .semibold)).foregroundStyle(.secondary)
                        ForEach(tomorrowCourses) { c in
                            courseRow(c, highlight: false, compact: compact)
                        }
                    }
                }
                .padding(.vertical, 8)
            } else {
                VStack(spacing: 8) {
                    ForEach(todayCourses) { c in
                        courseRow(c, highlight: true, compact: compact)
                    }
                }

                if !tomorrowCourses.isEmpty {
                    Divider().padding(.top, 4)
                    Text("明日预告（\(tomorrowCourses.count) 节）")
                        .font(AppFont.f(11, .semibold))
                        .foregroundStyle(.secondary)
                    ForEach(tomorrowCourses.prefix(2)) { c in
                        courseRow(c, highlight: false, compact: compact)
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.65),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
    }

    private func courseRow(_ c: KBCourse, highlight: Bool, compact: Bool) -> some View {
        let p = table.periods[safe: c.period]
        let pName = p?.0 ?? "第\(c.period + 1)大节"
        let pTime = p?.1 ?? ""
        let cleanRoom = c.room.replacingOccurrences(of: "\\[[^\\]]*\\]节?$", with: "", options: .regularExpression)
        let meta = [c.classes, cleanRoom, c.weeks, c.extra].filter { !$0.isEmpty }.joined(separator: " · ")

        return HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .trailing, spacing: 2) {
                Text(pName)
                    .font(AppFont.f(12, .semibold))
                    .fixedSize(horizontal: true, vertical: false)
                if !pTime.isEmpty {
                    Text(pTime)
                        .font(AppFont.f(10))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .frame(minWidth: compact ? 64 : 74, alignment: .trailing)

            RoundedRectangle(cornerRadius: 2)
                .fill(highlight ? Color.accentColor : Color.secondary.opacity(0.4))
                .frame(width: 3)

            VStack(alignment: .leading, spacing: 4) {
                Text(c.name)
                    .font(AppFont.f(13, .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                if !meta.isEmpty {
                    Text(meta)
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.primary.opacity(highlight ? 0.04 : 0.02),
                    in: RoundedRectangle(cornerRadius: 10))
    }

    private var quickActionsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("常用功能").font(AppFont.f(14, .bold))
                Spacer()
                Button {
                    showShortcutEditor = true
                } label: {
                    Label("自定义", systemImage: "slider.horizontal.3")
                        .font(AppFont.f(11, .medium))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 118, maximum: 180), spacing: 8)], spacing: 8) {
                ForEach(shortcutStore.items) { sc in
                    quickBtn(sc.title, icon: sc.icon, tint: sc.color) {
                        openShortcut(sc)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.65),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
    }

    private func openShortcut(_ sc: CustomShortcutItem) {
        switch sc.kind {
        case .timetable:
            onNavigatePath("/jskb/jskb_list.do")
        case .lookup:
            onOpenLookup(sc.target == "klass" ? .klass : .teacher)
        case .academicPath:
            onNavigatePath(sc.target)
        case .oaDest:
            onOpenOA(OADestination(rawValue: sc.target) ?? .workbench)
        case .oaItem:
            // 优先匹配目标 OA 入口（保留 sc.target）
            if let dest = OADestination(rawValue: sc.target) {
                onOpenOA(dest)
            } else {
                onOpenOA(.workbench)
            }
        case .xgDest:
            onOpenXG(XGDestination(rawValue: sc.target) ?? .home)
        case .xgApp:
            if let dest = XGDestination(rawValue: sc.target) {
                onOpenXG(dest)
            } else {
                onOpenXG(.affairs)
            }
        }
    }

    private func quickBtn(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(AppFont.f(12))
                    .foregroundStyle(tint)
                    .frame(width: 18)
                Text(title).font(AppFont.f(11, .medium)).lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var recentNoticesCard: some View {
        let todoCount = oaStore.flowCounts["1"] ?? 0
        let activeMsgGroups = oaStore.msgGroups.filter { $0.count > 0 }
        let xgTodoCount = xgStore.audit.todoCount
        let xgUnread = xgStore.msgBadgeCount

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("最近公告与消息").font(AppFont.f(14, .bold))
                Spacer()
                Button("OA 即时 ›") {
                    onOpenOA(.chat)
                }
                .adaptiveLinkButton()
                .font(AppFont.f(11))
                Button("OA 通知 ›") {
                    onOpenOA(.messages)
                }
                .adaptiveLinkButton()
                .font(AppFont.f(11))
                Button("学工 ›") {
                    onOpenXG(.home)
                }
                .adaptiveLinkButton()
                .font(AppFont.f(11))
                Button("教务公告 ›") {
                    onNavigatePath("/ggly/ysgg_query")
                }
                .adaptiveLinkButton()
                .font(AppFont.f(11))
            }

            VStack(alignment: .leading, spacing: 6) {
                // OA 即时私信（来自 E-Mobile 7 IM 网关）
                if !oaStore.chat.conversations.isEmpty {
                    ForEach(oaStore.chat.conversations.prefix(2)) { conv in
                        Button {
                            onOpenOA(.chat)
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: conv.unreadCount > 0 ? "bubble.left.and.exclamationmark.bubble.right.fill" : "bubble.left.and.bubble.right.fill")
                                    .font(AppFont.f(12))
                                    .foregroundStyle(conv.unreadCount > 0 ? .red : .blue)
                                Text("\(conv.title)：\(conv.lastContent)")
                                    .font(AppFont.f(11.5, .medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Spacer()
                                if conv.unreadCount > 0 {
                                    Text("\(conv.unreadCount) 未读")
                                        .font(AppFont.f(10, .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.red, in: Capsule())
                                } else {
                                    Text("OA 私信")
                                        .font(AppFont.f(10, .semibold))
                                        .foregroundStyle(.blue)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Color.blue.opacity(0.12), in: Capsule())
                                }
                            }
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }

                // OA 待办与未读消息入口
                Button {
                    onOpenOA(todoCount > 0 ? .todo : .messages)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: todoCount > 0 ? "doc.badge.clock.fill" : "bell.badge.fill")
                            .font(AppFont.f(12))
                            .foregroundStyle(todoCount > 0 ? .orange : .blue)
                        Text(todoCount > 0
                             ? "OA 待办事宜（\(todoCount) 项）"
                             : (oaStore.msgCount > 0 ? "OA 未读消息（\(oaStore.msgCount) 条）" : "OA 暂无待办与未读消息"))
                            .font(AppFont.f(11.5, .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("办公 OA")
                            .font(AppFont.f(10, .semibold))
                            .foregroundStyle(.blue)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.blue.opacity(0.12), in: Capsule())
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                // 移动学工待办与通知入口
                Button {
                    onOpenXG(xgTodoCount > 0 ? .processCenter : .home)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: xgTodoCount > 0 ? "doc.badge.clock.fill" : "graduationcap.fill")
                            .font(AppFont.f(12))
                            .foregroundStyle(xgTodoCount > 0 ? .orange : .indigo)
                        Text(xgTodoCount > 0
                             ? "学工待办事务（\(xgTodoCount) 项）"
                             : (xgUnread > 0 ? "学工未读提醒（\(xgUnread) 条）" : "学工暂无待办与新消息"))
                            .font(AppFont.f(11.5, .medium))
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("移动学工")
                            .font(AppFont.f(10, .semibold))
                            .foregroundStyle(.indigo)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.indigo.opacity(0.12), in: Capsule())
                    }
                    .padding(.vertical, 3)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                ForEach(xgStore.notices.prefix(2)) { item in
                    Button {
                        onOpenXG(.home)
                    } label: {
                        homeNoticeRow(badge: "学工公告", tint: .indigo, title: item.title, sub: item.subtitle)
                    }
                    .buttonStyle(.plain)
                }

                ForEach(xgStore.reminds.prefix(2)) { item in
                    Button {
                        onOpenXG(.home)
                    } label: {
                        homeNoticeRow(badge: "学工提醒", tint: .cyan, title: item.title, sub: item.subtitle)
                    }
                    .buttonStyle(.plain)
                }

                ForEach(oaStore.recentTodoItems.prefix(2)) { row in
                    Button {
                        onOpenOA(.todo)
                    } label: {
                        homeNoticeRow(
                            badge: "OA待办",
                            tint: .orange,
                            title: row.firstValue(for: ["requestname", "requestnamenew", "workflowname"]),
                            sub: [row.firstValue(for: ["creater", "creatername", "creator"]),
                                  row.firstValue(for: ["createdate"])].filter { !$0.isEmpty }.joined(separator: " · ")
                        )
                    }
                    .buttonStyle(.plain)
                }

                ForEach(activeMsgGroups.prefix(2)) { grp in
                    Button {
                        onOpenOA(.messages)
                    } label: {
                        homeNoticeRow(badge: "OA消息", tint: .pink, title: "\(grp.title)（\(grp.count) 条未读）", sub: "")
                    }
                    .buttonStyle(.plain)
                }

                ForEach(oaStore.recentNewsItems.prefix(2)) { news in
                    Button {
                        onOpenOA(.workbench)
                    } label: {
                        homeNoticeRow(
                            badge: "OA新闻",
                            tint: .purple,
                            title: news.firstValue(for: ["subject", "docsubject", "title", "name"]),
                            sub: news.firstValue(for: ["doclastmoddate", "createdate"])
                        )
                    }
                    .buttonStyle(.plain)
                }

                if notices.isEmpty && oaStore.recentTodoItems.isEmpty && oaStore.recentNewsItems.isEmpty
                    && activeMsgGroups.isEmpty && xgStore.notices.isEmpty && xgStore.reminds.isEmpty {
                    Text("暂无最新教务公告、OA 新闻或学工消息")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .padding(.vertical, 4)
                } else {
                    ForEach(Array(notices.prefix(3).enumerated()), id: \.offset) { _, row in
                        let title = row[safe: 1] ?? row.first ?? ""
                        let sub = row[safe: 2] ?? ""
                        Button {
                            onNavigatePath("/ggly/ysgg_query")
                        } label: {
                            homeNoticeRow(badge: noticeTitle, tint: .teal, title: title, sub: sub)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.65),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
    }

    private func homeNoticeRow(badge: String, tint: Color, title: String, sub: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(badge)
                .font(AppFont.f(9.5, .semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 5)
                .padding(.vertical, 2)
                .background(tint.opacity(0.12), in: Capsule())
                .padding(.top, 1)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(AppFont.f(11, .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                if !sub.isEmpty {
                    Text(sub).font(AppFont.f(10)).foregroundStyle(.tertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .contentShape(Rectangle())
    }

    // MARK: 并发只读拉取

    private func loadDashboard() async {
        loading = true
        sessionExpired = false
        defer { loading = false }

        do {
            async let oaTask: Void = oaStore.loadOverview()
            async let xgTask: Void = xgStore.loadOverview()
            async let kbReq = Net.get("/jsxsd/jskb/jskb_list.do")
            async let wkReq = Net.get("/jsxsd/jxzl/jxzl_query")
            async let pfReq = Net.get("/jsxsd/grsz/grsz_xggrxx.do")
            async let ggReq = Net.get("/jsxsd/ggly/ysgg_query")
            async let xxReq = Net.get("/jsxsd/ggly/xxtz_query")

            let kbHTML = try await kbReq
            _ = await (oaTask, xgTask)
            table = TimetableParse.parse(kbHTML)

            if let whtml = try? await wkReq {
                week1 = TimetableParse.week1(whtml)
                let flat = whtml.replacingOccurrences(of: "&nbsp;", with: " ")
                if let m = HTMLTable.groupMatches("(\\d{4}-\\d{4})\\s*学年\\s*第\\s*(\\d)\\s*学期", flat).first,
                   m.count >= 3 {
                    termName = "\(m[1]) 学年第 \(m[2]) 学期"
                }
            }

            if let phtml = try? await pfReq {
                if let m = HTMLTable.groupMatches("<input[^>]*name=[\"']realName[\"'][^>]*value=[\"']([^\"']*)[\"']", phtml).first,
                   m.count > 1, !m[1].isEmpty {
                    realName = HTMLTable.decodeEntities(m[1])
                }
            }

            if let xhtml = try? await xxReq, let xt = HTMLTable.parse(xhtml), !xt.rows.isEmpty {
                notices = xt.rows
                noticeTitle = "消息通知"
            } else if let ghtml = try? await ggReq, let gt = HTMLTable.parse(ghtml), !gt.rows.isEmpty {
                notices = gt.rows
                noticeTitle = "已收公告"
            } else {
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
                        pendingRescheduleCount = rows.filter { !$0[1].contains("通过") }.count
                    }
                }
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
        } catch {
            diag("HomeView 加载异常: \(error.localizedDescription)")
        }
    }
}
