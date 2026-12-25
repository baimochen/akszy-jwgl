import SwiftUI
import WebKit

// MARK: - 移动学工首页

struct XGHomeView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject var store: XGStore
    var onOpenModule: (String, XGNativeModule) -> Void
    @State private var showQuickCASLogin = false

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 16) {
                heroCard

                if let err = store.errorMsg {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Text(err)
                                .font(AppFont.f(12))
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        HStack(spacing: 10) {
                            Button("重试") { Task { await store.loadOverview(force: true) } }
                                .buttonStyle(.bordered)
                            if err.contains("CAS") || err.contains("统一认证") || err.contains("重新登录") {
                                Button("输入验证码重登") { showQuickCASLogin = true }
                                    .buttonStyle(.borderedProminent)
                                Button("完整重登") { auth.logout() }
                                    .buttonStyle(.bordered)
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
                }

                auditGrid
                shortcutsCard
                noticesCard
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .refreshable {
            await store.loadOverview(force: true)
        }
        .task {
            await store.loadOverview()
        }
        .sheet(isPresented: $showQuickCASLogin) {
            QuickCASCaptchaSheet(title: "恢复智慧学工登录（CAS 续期）") {
                await store.loadOverview(force: true)
            }
        }
    }

    private var heroCard: some View {
        HStack(spacing: 14) {
            Circle()
                .fill(Color.indigo.opacity(0.14))
                .frame(width: 48, height: 48)
                .overlay {
                    Image(systemName: "graduationcap.fill")
                        .font(.title3)
                        .foregroundStyle(.indigo)
                }
            VStack(alignment: .leading, spacing: 3) {
                Text(store.user.displayName.isEmpty ? "阿克苏移动学工" : "你好，\(store.user.displayName)")
                    .font(AppFont.f(17, .bold))
                let dept = store.user.departmentName.isEmpty ? "智慧学工平台" : store.user.departmentName
                let stuCount = store.studentStats.total > 0 ? " · 全校学生 \(store.studentStats.total) 人" : ""
                Text("\(dept)\(stuCount)")
                    .font(AppFont.f(12))
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(14)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.06)))
    }

    private var auditGrid: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("我的事务").font(AppFont.f(14, .bold))
                Spacer()
                Button("事务中心 ›") {
                    onOpenModule("事务中心", .processCenter(initialTab: 0))
                }
                .font(AppFont.f(11.5))
            }

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                auditCell("我的待办", count: store.audit.todoCount, tint: .orange) {
                    onOpenModule("我的待办", .processCenter(initialTab: 0))
                }
                auditCell("我的申请", count: store.audit.applyCount, tint: .blue) {
                    onOpenModule("我的申请", .processCenter(initialTab: 1))
                }
                auditCell("我的待阅", count: store.audit.waitReadCount, tint: .pink) {
                    onOpenModule("我的待阅", .processCenter(initialTab: 2))
                }
                auditCell("我的参与", count: store.audit.participatedCount, tint: .teal) {
                    onOpenModule("我的参与", .processCenter(initialTab: 3))
                }
                auditCell("我的已办", count: store.audit.businessCount, tint: .green) {
                    onOpenModule("我的已办", .processCenter(initialTab: 4))
                }
                auditCell("我的草稿", count: store.audit.draftCount, tint: .gray) {
                    onOpenModule("我的草稿", .processCenter(initialTab: 5))
                }
            }
        }
    }

    private func auditCell(_ title: String, count: Int, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Text("\(count)")
                    .font(AppFont.f(18, .bold))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                Text(title)
                    .font(AppFont.f(11.5))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.06)))
        }
        .buttonStyle(.plain)
    }

    private var shortcutsCard: some View {
        let merged = store.collects + store.recommends
        let cols: [GridItem] = {
            #if os(iOS)
            return Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
            #else
            return [GridItem(.adaptive(minimum: 95, maximum: 145), spacing: 10)]
            #endif
        }()
        return VStack(alignment: .leading, spacing: 10) {
            Text("常用与推荐应用").font(AppFont.f(14, .bold))
            LazyVGrid(columns: cols, spacing: 10) {
                if merged.isEmpty {
                    shortcutTile("请假管理", icon: "calendar.badge.clock", tint: .orange) {
                        onOpenModule("请假管理", .holidayManage)
                    }
                    shortcutTile("请假统计", icon: "chart.bar.doc.horizontal", tint: .pink) {
                        onOpenModule("请假统计", .holidayStats)
                    }
                    shortcutTile("学生信息统计", icon: "chart.pie.fill", tint: .blue) {
                        onOpenModule("学生信息统计", .studentStats)
                    }
                    shortcutTile("公寓管理", icon: "bed.double.fill", tint: .teal) {
                        onOpenModule("公寓管理", .apartment)
                    }
                } else {
                    ForEach(merged) { item in
                        shortcutTile(
                            item.name,
                            icon: XGIconMapper.icon(for: item.name, route: item.route),
                            tint: XGIconMapper.tint(for: item.name)
                        ) {
                            onOpenModule(item.name, XGIconMapper.resolveModule(name: item.name, route: item.route))
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.06)))
    }

    private func shortcutTile(_ title: String, icon: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 6) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(tint.opacity(0.14))
                    .frame(width: 44, height: 44)
                    .overlay {
                        Image(systemName: icon)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                Text(title)
                    .font(AppFont.f(11.5, .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    private var noticesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("学工通知与提醒").font(AppFont.f(14, .bold))
                Spacer()
                if store.msgBadgeCount > 0 && !(store.notices.isEmpty && store.reminds.isEmpty) {
                    Text("消息 \(store.msgBadgeCount)")
                        .font(AppFont.f(10.5, .semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Color.red, in: Capsule())
                }
                Button("全部 ›") {
                    onOpenModule("通知公告", .notices)
                }
                .font(AppFont.f(11.5))
            }

            if store.notices.isEmpty && store.reminds.isEmpty {
                Text("当前暂无新通知公告或站内提醒")
                    .font(AppFont.f(12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            } else {
                ForEach((store.notices + store.reminds).prefix(5)) { item in
                    Button {
                        onOpenModule("通知公告", .notices)
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "megaphone.fill")
                                .font(.caption)
                                .foregroundStyle(.indigo)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(AppFont.f(12.5, .medium)).foregroundStyle(.primary).lineLimit(2)
                                if !item.subtitle.isEmpty {
                                    Text(item.subtitle).font(AppFont.f(11)).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }
                            Spacer()
                        }
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.06)))
    }
}

// MARK: - 学工应用列表

struct XGAffairsView: View {
    @ObservedObject var store: XGStore
    var onOpenModule: (String, XGNativeModule) -> Void

    @State private var searchText = ""

    private var filteredCategories: [XGAppCategory] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.appCategories }
        return store.appCategories.compactMap { cat in
            let hits = cat.items.filter { FuzzySearch.matches(q, in: [$0.name, cat.name]) }
            return hits.isEmpty ? nil : XGAppCategory(id: cat.id, name: cat.name, items: hits)
        }
    }

    var body: some View {
        List {
            if filteredCategories.isEmpty {
                Section("学工常用服务") {
                    quickRow("事务中心（7 页签）", route: "#/processCenter/index")
                    quickRow("请假管理", route: "#/sm-holiday/teacher/main")
                    quickRow("请假统计", route: "#/sm-holiday/teacher/index")
                    quickRow("学生信息统计", route: "#/sm-student/stuInforStatis")
                    quickRow("学生信息采集", route: "#/studentInfoCollect/record")
                    quickRow("公寓管理", route: "#/apartment")
                }
            } else {
                ForEach(filteredCategories) { cat in
                    Section(cat.name) {
                        ForEach(cat.items) { item in
                            Button {
                                onOpenModule(item.name, XGIconMapper.resolveModule(name: item.name, route: item.route))
                            } label: {
                                appRow(name: item.name, route: item.route, hot: item.hot)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "搜索学工应用…")
        .refreshable {
            await store.refreshDashboardData()
        }
        .task {
            await store.loadOverview()
        }
    }

    private func quickRow(_ name: String, route: String) -> some View {
        Button {
            onOpenModule(name, XGIconMapper.resolveModule(name: name, route: route))
        } label: {
            appRow(name: name, route: route, hot: false)
        }
        .buttonStyle(.plain)
    }

    private func appRow(name: String, route: String, hot: Bool) -> some View {
        let icon = XGIconMapper.icon(for: name, route: route)
        let tint = XGIconMapper.tint(for: name)
        return HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            Text(name)
                .font(AppFont.f(14.5, .medium))
                .foregroundStyle(.primary)
            Spacer()
            if hot {
                Text("HOT")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.12), in: Capsule())
            }
            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}

// MARK: - 学院通讯录（支持点击下钻班级 / 辅导员详情）

struct XGContactsView: View {
    @ObservedObject var store: XGStore
    @State private var searchText = ""
    @State private var selectedCollege: XGCollegeContact?

    private var filtered: [XGCollegeContact] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.colleges }
        return store.colleges.filter {
            $0.name.localizedCaseInsensitiveContains(q)
                || $0.classes.contains(where: { $0.localizedCaseInsensitiveContains(q) })
        }
    }

    var body: some View {
        List {
            if !store.colleges.isEmpty {
                Section {
                    HStack {
                        Label("全校学院汇总", systemImage: "building.columns.fill")
                            .font(AppFont.f(14, .semibold))
                        Spacer()
                        Text("\(store.colleges.reduce(0) { $0 + $1.count }) 人")
                            .font(AppFont.f(13, .bold))
                            .foregroundStyle(.blue)
                            .monospacedDigit()
                    }
                }
            }

            Section("二级学院（\(filtered.count)）") {
                if filtered.isEmpty {
                    Text("暂无学院通讯录数据")
                        .font(AppFont.f(13))
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(filtered) { col in
                        Button {
                            selectedCollege = col
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: "building.2.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.blue)
                                    .frame(width: 32, height: 32)
                                    .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(col.name)
                                        .font(AppFont.f(14.5, .medium))
                                        .foregroundStyle(.primary)
                                    let detailText: String = {
                                        var parts: [String] = []
                                        if !col.classes.isEmpty { parts.append("\(col.classes.count) 个班级") }
                                        if !col.counselors.isEmpty { parts.append("\(col.counselors.count) 位辅导员") }
                                        return parts.joined(separator: " · ")
                                    }()
                                    if !detailText.isEmpty {
                                        Text(detailText)
                                            .font(AppFont.f(11.5))
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text("\(col.count) 人")
                                    .font(AppFont.f(13, .semibold))
                                    .foregroundStyle(.secondary)
                                    .monospacedDigit()
                                Image(systemName: "chevron.right")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "搜索二级学院或班级…")
        .refreshable {
            await store.loadColleges()
        }
        .sheet(item: $selectedCollege) { col in
            XGCollegeDetailSheet(college: col, store: store)
        }
        .task {
            await store.loadOverview()
            if store.colleges.isEmpty {
                await store.loadColleges()
            }
        }
    }
}

private struct XGCollegeDetailSheet: View {
    let college: XGCollegeContact
    @ObservedObject var store: XGStore
    @Environment(\.dismiss) private var dismiss

    @State private var members: [XGCollegeMember] = []
    @State private var note: String?
    @State private var loading = true
    @State private var query = ""
    @State private var copiedTip = false

    private var filteredMembers: [XGCollegeMember] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return members }
        return members.filter {
            FuzzySearch.matches(q, in: [$0.name, $0.role, $0.phone, $0.className, $0.extra])
        }
    }

    private var filteredClasses: [String] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return college.classes }
        return college.classes.filter { $0.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "building.2.fill")
                            .font(.title3)
                            .foregroundStyle(.blue)
                            .frame(width: 44, height: 44)
                            .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(college.name)
                                .font(AppFont.f(16, .bold))
                            Text("学院人数 \(college.count) 人 · 班级 \(college.classes.count) 个")
                                .font(AppFont.f(12))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 2)
                }

                Section("辅导员与成员") {
                    if loading {
                        HStack {
                            Spacer()
                            ProgressView("正在拉取学院成员…")
                            Spacer()
                        }
                    } else if !filteredMembers.isEmpty {
                        ForEach(filteredMembers) { m in
                            HStack(spacing: 10) {
                                Image(systemName: "person.crop.circle.fill")
                                    .font(.title3)
                                    .foregroundStyle(.indigo)
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(m.name).font(AppFont.f(14, .medium))
                                        Text(m.role)
                                            .font(AppFont.f(10.5, .semibold))
                                            .foregroundStyle(.indigo)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1)
                                            .background(Color.indigo.opacity(0.12), in: Capsule())
                                    }
                                    let sub = [m.className, m.phone, m.extra].filter { !$0.isEmpty }.joined(separator: " · ")
                                    if !sub.isEmpty {
                                        Text(sub)
                                            .font(AppFont.f(11.5))
                                            .foregroundStyle(.secondary)
                                            .textSelection(.enabled)
                                    }
                                }
                                Spacer()
                                if !m.phone.isEmpty {
                                    Button {
                                        PlatformPasteboard.copy(m.phone)
                                        copiedTip = true
                                    } label: {
                                        Image(systemName: "doc.on.doc")
                                            .font(.caption)
                                    }
                                    .buttonStyle(.bordered)
                                    .controlSize(.small)
                                }
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(note ?? "暂无成员明细", systemImage: "info.circle")
                                .font(AppFont.f(12))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section {
                    if filteredClasses.isEmpty {
                        Text(college.classes.isEmpty ? "当前学院暂无下属班级数据" : "未找到匹配班级")
                            .font(AppFont.f(12.5))
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(filteredClasses, id: \.self) { cls in
                            HStack {
                                Image(systemName: "person.3.fill")
                                    .font(.caption)
                                    .foregroundStyle(.teal)
                                Text(cls)
                                    .font(AppFont.f(13.5))
                                    .textSelection(.enabled)
                                Spacer()
                                Button("复制") {
                                    PlatformPasteboard.copy(cls)
                                    copiedTip = true
                                }
                                .font(AppFont.f(11))
                                .buttonStyle(.borderless)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("下属班级（\(filteredClasses.count)）")
                        Spacer()
                        if !filteredClasses.isEmpty {
                            Button(copiedTip ? "已复制" : "复制全部") {
                                PlatformPasteboard.copy(filteredClasses.joined(separator: "\n"))
                                copiedTip = true
                            }
                            .font(AppFont.f(11))
                            .textCase(nil)
                        }
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
            .searchable(text: $query, prompt: "筛选成员或班级…")
            .navigationTitle(college.name)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(width: 520, height: 500)
        #endif
        .task {
            loading = true
            let res = await store.fetchCollegeMembers(college: college)
            members = res.members
            note = res.note
            loading = false
        }
    }
}

// MARK: - 学工子模块详情与移动网页兜底

struct XGWebSheetItem: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let url: URL
}

struct XGModuleDetailView: View {
    let title: String
    let module: XGNativeModule
    @ObservedObject var store: XGStore

    @State private var webSheet: XGWebSheetItem?

    var body: some View {
        Group {
            switch module {
            case .processCenter(let initialTab):
                XGProcessCenterView(initialTab: initialTab, store: store) { url in
                    webSheet = XGWebSheetItem(title: title, url: url)
                }
            case .holidayManage:
                XGHolidayListView(title: title, initialMode: .waiting, store: store) { url in
                    webSheet = XGWebSheetItem(title: title, url: url)
                }
            case .holidayStats:
                XGHolidayStatsView(store: store) { url in
                    webSheet = XGWebSheetItem(title: "请假统计", url: url)
                }
            case .studentStats:
                XGStudentStatsView(store: store)
            case .studentCollect:
                XGStudentCollectView(store: store) { url in
                    webSheet = XGWebSheetItem(title: title, url: url)
                }
            case .apartment:
                XGApartmentHubView(store: store) { subTitle, route in
                    if let u = resolveXGURL(route) {
                        webSheet = XGWebSheetItem(title: subTitle, url: u)
                    }
                }
            case .notices:
                XGNoticesDetailView(store: store)
            case .webFallback(let t, let route):
                if let u = resolveXGURL(route) {
                    XGWebContainerView(title: t, targetURL: u)
                } else {
                    Text("无效路由：\(route)").foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(title)
        .sheet(item: $webSheet) { item in
            NavigationStack {
                XGWebContainerView(title: item.title, targetURL: item.url)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { webSheet = nil }
                        }
                    }
            }
            .desktopMinFrame(width: 760, height: 580)
        }
    }

    private func resolveXGURL(_ route: String) -> URL? {
        if route.hasPrefix("http") { return URL(string: route) }
        let suffix = route.hasPrefix("#") ? route : "#\(route)"
        return URL(string: "\(XGNet.xgBase.absoluteString)/\(suffix)")
    }
}

// MARK: - 事务中心（7 页签可滚动分段栏 + 搜索 + 语义徽章 + 详情审批弹窗）

private struct XGProcessCenterView: View {
    @State private var tabIndex: Int
    @ObservedObject var store: XGStore
    var onOpenWeb: (URL) -> Void

    @State private var items: [XGRecordItem] = []
    @State private var loading = true
    @State private var errorMsg: String?
    @State private var infoNote: String?
    @State private var searchText = ""
    @State private var selectedItem: XGRecordItem? = nil

    init(initialTab: Int, store: XGStore, onOpenWeb: @escaping (URL) -> Void) {
        let clamped = max(0, min(XGProcessTab.allTabs.count - 1, initialTab))
        _tabIndex = State(initialValue: clamped)
        self.store = store
        self.onOpenWeb = onOpenWeb
    }

    private var currentTab: XGProcessTab {
        XGProcessTab.allTabs.first(where: { $0.id == tabIndex }) ?? XGProcessTab.allTabs[0]
    }

    private var filteredItems: [XGRecordItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            FuzzySearch.matches(q, in: [$0.title, $0.subtitle, $0.badge] + Array($0.rawFields.values.prefix(6)))
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            tabStrip
            Divider()
            searchBar

            List {
                if loading {
                    HStack { Spacer(); ProgressView("正在加载\(currentTab.title)…"); Spacer() }
                } else if let errorMsg {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(errorMsg, systemImage: "exclamationmark.triangle.fill")
                            .font(AppFont.f(12))
                            .foregroundStyle(.red)
                        Button("重试") { Task { await load() } }
                            .buttonStyle(.bordered)
                    }
                    .padding(.vertical, 6)
                } else if filteredItems.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: currentTab.icon)
                            .font(.title2)
                            .foregroundStyle(currentTab.tint.opacity(0.7))
                        Text(infoNote ?? (searchText.isEmpty ? "当前「\(currentTab.title)」暂无记录" : "未找到匹配的事务记录"))
                            .font(AppFont.f(12.5))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        Button {
                            if let u = URL(string: "\(XGNet.xgBase.absoluteString)/#/processCenter/index?tabIndex=\(tabIndex)") {
                                onOpenWeb(u)
                            }
                        } label: {
                            Label("在移动网页查看全部 7 个页签", systemImage: "safari")
                                .font(AppFont.f(12))
                        }
                        .buttonStyle(.bordered)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    if let infoNote {
                        Section {
                            Label(infoNote, systemImage: "info.circle")
                                .font(AppFont.f(11.5))
                                .foregroundStyle(.secondary)
                        }
                    }

                    Section("\(currentTab.title)（\(filteredItems.count)）") {
                        ForEach(filteredItems) { it in
                            Button {
                                selectedItem = it
                            } label: {
                                XGRecordRowView(item: it)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
            .refreshable {
                await store.refreshDashboardData()
                await load()
            }
        }
        .sheet(item: $selectedItem) { item in
            XGRecordDetailSheet(
                item: item,
                sectionTitle: currentTab.title,
                store: store,
                allowApprovalActions: tabIndex == 0,
                isHoliday: false,
                onActionCompleted: {
                    selectedItem = nil
                    await store.refreshDashboardData()
                    await load()
                },
                onOpenWeb: {
                    if let u = URL(string: "\(XGNet.xgBase.absoluteString)/#/processCenter/index?tabIndex=\(tabIndex)") {
                        selectedItem = nil
                        onOpenWeb(u)
                    }
                }
            )
        }
        .task {
            await store.loadOverview()
            await load()
        }
    }

    private var tabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(XGProcessTab.allTabs) { tab in
                    let isSelected = tab.id == tabIndex
                    let count = store.audit.count(for: tab.id)
                    Button {
                        guard tabIndex != tab.id else { return }
                        tabIndex = tab.id
                        Task { await load() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: tab.icon)
                                .font(.system(size: 11, weight: .semibold))
                            Text(tab.shortTitle)
                                .font(AppFont.f(12.5, isSelected ? .bold : .medium))
                            Text("\(count)")
                                .font(AppFont.f(11, .semibold))
                                .monospacedDigit()
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    isSelected ? Color.white.opacity(0.25) : tab.tint.opacity(0.14),
                                    in: Capsule()
                                )
                        }
                        .foregroundStyle(isSelected ? Color.white : Color.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            isSelected ? tab.tint : PlatformColor.cardBg,
                            in: Capsule()
                        )
                        .overlay(
                            Capsule().stroke(isSelected ? Color.clear : Color.primary.opacity(0.08))
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .background(PlatformColor.cardBg.opacity(0.6))
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .font(.caption)
            TextField("筛选当前页签事务标题、发起人、状态…", text: $searchText)
                .textFieldStyle(.plain)
                .font(AppFont.f(13))
            if !searchText.isEmpty {
                Button {
                    searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(PlatformColor.fieldBg)
        .overlay(Divider(), alignment: .bottom)
    }

    private func load() async {
        loading = true
        errorMsg = nil
        infoNote = nil
        defer { loading = false }
        do {
            let res = try await store.fetchProcessListWithNote(tab: tabIndex)
            items = res.items
            infoNote = res.note
        } catch {
            items = []
            errorMsg = error.localizedDescription
        }
    }
}

// MARK: - 请假管理 & 请假统计（KPI 卡片 + 原生水平柱状图 + 筛选胶囊）

private enum XGLeaveFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case pending = "待审批"
    case approved = "已通过"
    case rejected = "已驳回"

    var id: String { rawValue }

    var tint: Color {
        switch self {
        case .all: return .indigo
        case .pending: return .orange
        case .approved: return .green
        case .rejected: return .red
        }
    }

    func matches(_ item: XGRecordItem) -> Bool {
        switch self {
        case .all: return true
        case .pending: return item.semanticStatus == .pending
        case .approved: return item.semanticStatus == .approved
        case .rejected: return item.semanticStatus == .rejected
        }
    }
}

private struct XGHolidayListView: View {
    enum Mode: Int, CaseIterable, Identifiable {
        case waiting = 0
        case records = 1
        case stats = 2

        var id: Int { rawValue }
        var title: String {
            switch self {
            case .waiting: return "待我审批"
            case .records: return "请假记录"
            case .stats: return "请假统计"
            }
        }
    }

    let title: String
    @State private var mode: Mode
    @ObservedObject var store: XGStore
    var onOpenWeb: (URL) -> Void

    @State private var items: [XGRecordItem] = []
    @State private var loading = true
    @State private var errorMsg: String?
    @State private var statusFilter: XGLeaveFilter = .all
    @State private var searchText = ""
    @State private var selectedItem: XGRecordItem? = nil

    init(title: String, initialMode: Mode, store: XGStore, onOpenWeb: @escaping (URL) -> Void) {
        self.title = title
        _mode = State(initialValue: initialMode)
        self.store = store
        self.onOpenWeb = onOpenWeb
    }

    private var stats: XGLeaveStats {
        XGStore.computeLeaveStats(from: items)
    }

    private var filteredItems: [XGRecordItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            guard statusFilter.matches(item) else { return false }
            guard !q.isEmpty else { return true }
            return FuzzySearch.matches(q, in: [item.title, item.subtitle, item.badge, item.leaveCategory])
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("请假视图", selection: $mode) {
                ForEach(Mode.allCases) { m in
                    Text(m.title).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .onChange(of: mode) { _, newMode in
                if newMode != .stats {
                    statusFilter = .all
                    Task { await load() }
                }
            }

            if mode == .stats {
                XGHolidayStatsView(store: store, onOpenWeb: onOpenWeb)
            } else {
                XGLeaveFilterBar(selected: $statusFilter, stats: stats)
                List {
                    if loading {
                        HStack { Spacer(); ProgressView("正在读取请假数据…"); Spacer() }
                    } else if let errorMsg {
                        Text(errorMsg).font(AppFont.f(12)).foregroundStyle(.red)
                    } else {
                        if !items.isEmpty {
                            Section {
                                XGLeaveKPIGrid(stats: stats, compact: true)
                                    .listRowInsets(EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6))
                                    .listRowBackground(Color.clear)
                            }
                        }

                        if filteredItems.isEmpty {
                            VStack(spacing: 8) {
                                Text(mode == .waiting ? "当前暂无待审批请假单" : "当前筛选下暂无请假记录")
                                    .font(AppFont.f(13)).foregroundStyle(.secondary)
                                Button("打开移动网页处理") {
                                    let route = mode == .waiting ? "#/sm-holiday/teacher/main" : "#/sm-holiday/teacher/index"
                                    if let u = URL(string: "\(XGNet.xgBase.absoluteString)/\(route)") {
                                        onOpenWeb(u)
                                    }
                                }
                                .font(AppFont.f(12))
                                .buttonStyle(.bordered)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 24)
                        } else {
                            Section("\(mode.title)（\(filteredItems.count)）") {
                                ForEach(filteredItems) { it in
                                    Button {
                                        selectedItem = it
                                    } label: {
                                        XGRecordRowView(item: it)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                #if os(iOS)
                .listStyle(.insetGrouped)
                #endif
                .searchable(text: $searchText, prompt: "搜索学生、学号或请假类型…")
                .refreshable {
                    await load()
                }
            }
        }
        .sheet(item: $selectedItem) { item in
            XGRecordDetailSheet(
                item: item,
                sectionTitle: mode == .waiting ? "待我审批" : "请假记录",
                store: store,
                allowApprovalActions: mode == .waiting,
                isHoliday: true,
                onActionCompleted: {
                    selectedItem = nil
                    await load()
                },
                onOpenWeb: {
                    let route = mode == .waiting ? "#/sm-holiday/teacher/main" : "#/sm-holiday/teacher/index"
                    if let u = URL(string: "\(XGNet.xgBase.absoluteString)/\(route)") {
                        selectedItem = nil
                        onOpenWeb(u)
                    }
                }
            )
        }
        .task {
            await store.loadOverview()
            if mode != .stats {
                await load()
            }
        }
    }

    private func load() async {
        loading = true
        errorMsg = nil
        defer { loading = false }
        do {
            items = try await store.fetchHolidayRecords(waitingOnly: mode == .waiting)
        } catch {
            errorMsg = error.localizedDescription
        }
    }
}

private struct XGHolidayStatsView: View {
    @ObservedObject var store: XGStore
    var onOpenWeb: (URL) -> Void

    @State private var allRecords: [XGRecordItem] = []
    @State private var waitingRecords: [XGRecordItem] = []
    @State private var loading = true
    @State private var errorMsg: String?
    @State private var filter: XGLeaveFilter = .all
    @State private var selectedItem: XGRecordItem? = nil

    private var combinedRecords: [XGRecordItem] {
        var seen = Set<String>()
        var out: [XGRecordItem] = []
        for it in waitingRecords + allRecords {
            if seen.insert(it.id).inserted {
                out.append(it)
            }
        }
        return out
    }

    private var stats: XGLeaveStats {
        XGStore.computeLeaveStats(from: combinedRecords)
    }

    private var filteredRecords: [XGRecordItem] {
        combinedRecords.filter { filter.matches($0) }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 14) {
                if loading {
                    HStack { Spacer(); ProgressView("正在汇总请假统计…").padding(.vertical, 32); Spacer() }
                } else if let errorMsg {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(errorMsg, systemImage: "exclamationmark.triangle.fill")
                            .font(AppFont.f(12))
                            .foregroundStyle(.red)
                        Button("重试") { Task { await load() } }
                            .buttonStyle(.bordered)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
                } else {
                    XGLeaveKPIGrid(stats: stats, compact: false)

                    statusBreakdownCard
                    typeBreakdownCard

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("请假明细（\(filteredRecords.count)）")
                                .font(AppFont.f(14, .bold))
                            Spacer()
                            Button {
                                if let u = URL(string: "\(XGNet.xgBase.absoluteString)/#/sm-holiday/teacher/index") {
                                    onOpenWeb(u)
                                }
                            } label: {
                                Label("移动网页", systemImage: "safari")
                                    .font(AppFont.f(11.5))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        XGLeaveFilterBar(selected: $filter, stats: stats)
                            .padding(.horizontal, -12)

                        if filteredRecords.isEmpty {
                            Text("当前筛选条件下暂无请假记录")
                                .font(AppFont.f(12.5))
                                .foregroundStyle(.secondary)
                                .padding(.vertical, 12)
                        } else {
                            VStack(spacing: 0) {
                                ForEach(Array(filteredRecords.prefix(30).enumerated()), id: \.element.id) { idx, item in
                                    Button {
                                        selectedItem = item
                                    } label: {
                                        XGRecordRowView(item: item)
                                            .padding(.vertical, 8)
                                    }
                                    .buttonStyle(.plain)
                                    if idx < min(filteredRecords.count, 30) - 1 {
                                        Divider()
                                    }
                                }
                            }
                        }
                    }
                    .padding(14)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.06)))
                }
            }
            .padding(16)
        }
        .refreshable {
            await load()
        }
        .sheet(item: $selectedItem) { item in
            XGRecordDetailSheet(
                item: item,
                sectionTitle: "请假统计明细",
                store: store,
                allowApprovalActions: false,
                isHoliday: true,
                onActionCompleted: nil,
                onOpenWeb: {
                    if let u = URL(string: "\(XGNet.xgBase.absoluteString)/#/sm-holiday/teacher/index") {
                        selectedItem = nil
                        onOpenWeb(u)
                    }
                }
            )
        }
        .task {
            await store.loadOverview()
            await load()
        }
    }

    private var statusBreakdownCard: some View {
        XGHorizontalBarChartCard(
            title: "审批状态分布",
            subtitle: "总计 \(stats.total) 条",
            items: stats.byStatus,
            total: max(stats.total, 1)
        )
    }

    private var typeBreakdownCard: some View {
        XGHorizontalBarChartCard(
            title: "按请假类型统计",
            subtitle: "\(stats.byType.count) 类",
            items: stats.byType,
            total: max(stats.total, 1)
        )
    }

    private func load() async {
        loading = true
        errorMsg = nil
        defer { loading = false }
        do {
            async let wTask: [XGRecordItem] = (try? await store.fetchHolidayRecords(waitingOnly: true, pageSize: 50)) ?? []
            async let aTask: [XGRecordItem] = store.fetchHolidayRecords(waitingOnly: false, pageSize: 50)
            let (w, a) = try await (wTask, aTask)
            waitingRecords = w
            allRecords = a
        } catch {
            errorMsg = error.localizedDescription
        }
    }
}

private struct XGLeaveKPIGrid: View {
    let stats: XGLeaveStats
    let compact: Bool

    var body: some View {
        let cols = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
        LazyVGrid(columns: cols, spacing: 8) {
            kpiCard("总数", value: stats.total, tint: .indigo)
            kpiCard("待审批", value: stats.pending, tint: .orange)
            kpiCard("已通过", value: stats.approved, tint: .green)
            kpiCard("已驳回", value: stats.rejected, tint: .red)
        }
    }

    private func kpiCard(_ title: String, value: Int, tint: Color) -> some View {
        VStack(spacing: compact ? 2 : 4) {
            Text("\(value)")
                .font(AppFont.f(compact ? 17 : 20, .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
            Text(title)
                .font(AppFont.f(11))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 8 : 12)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(tint.opacity(0.18)))
    }
}

private struct XGHorizontalBarChartCard: View {
    let title: String
    let subtitle: String
    let items: [XGLeaveBreakdownItem]
    let total: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(title).font(AppFont.f(14, .bold))
                Spacer()
                Text(subtitle).font(AppFont.f(11.5)).foregroundStyle(.secondary)
            }

            if items.isEmpty || total <= 0 {
                Text("暂无可展示的统计数据")
                    .font(AppFont.f(12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else {
                ForEach(items) { bar in
                    let ratio = min(1.0, max(0.0, Double(bar.count) / Double(max(total, 1))))
                    let pct = Int(round(ratio * 100))
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(bar.label)
                                .font(AppFont.f(12.5, .medium))
                                .foregroundStyle(.primary)
                            Spacer()
                            Text("\(bar.count) 条 · \(pct)%")
                                .font(AppFont.f(11.5, .semibold))
                                .foregroundStyle(bar.tint)
                                .monospacedDigit()
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule()
                                    .fill(Color.secondary.opacity(0.12))
                                Capsule()
                                    .fill(bar.tint.gradient)
                                    .frame(width: max(bar.count > 0 ? 8 : 0, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 8)
                    }
                }
            }
        }
        .padding(14)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.06)))
    }
}

private struct XGLeaveFilterBar: View {
    @Binding var selected: XGLeaveFilter
    let stats: XGLeaveStats

    private func count(for f: XGLeaveFilter) -> Int {
        switch f {
        case .all: return stats.total
        case .pending: return stats.pending
        case .approved: return stats.approved
        case .rejected: return stats.rejected
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(XGLeaveFilter.allCases) { f in
                    let active = selected == f
                    Button {
                        selected = f
                    } label: {
                        HStack(spacing: 4) {
                            Text(f.rawValue)
                                .font(AppFont.f(12, active ? .bold : .medium))
                            Text("\(count(for: f))")
                                .font(AppFont.f(11, .semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(active ? Color.white : f.tint)
                        .padding(.horizontal, 11)
                        .padding(.vertical, 5)
                        .background(active ? f.tint : f.tint.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
        }
    }
}

// MARK: - 学生信息统计 & 信息采集

private struct XGStudentStatsView: View {
    @ObservedObject var store: XGStore

    private var maxCollegeCount: Int {
        max(1, store.colleges.map(\.count).max() ?? 1)
    }

    var body: some View {
        List {
            Section("全校在校学生统计") {
                LabeledContent("在校总人数", value: "\(store.studentStats.total) 人")
                LabeledContent("女生人数", value: "\(store.studentStats.girls) 人")
                LabeledContent("男生人数", value: "\(store.studentStats.boys) 人")
            }

            Section("按二级学院分布") {
                ForEach(store.colleges) { col in
                    let ratio = Double(col.count) / Double(maxCollegeCount)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(col.name).font(AppFont.f(14))
                            Spacer()
                            Text("\(col.count) 人")
                                .font(AppFont.f(13, .semibold))
                                .foregroundStyle(.blue)
                                .monospacedDigit()
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.blue.opacity(0.10))
                                Capsule()
                                    .fill(Color.blue.gradient)
                                    .frame(width: max(col.count > 0 ? 6 : 0, geo.size.width * ratio))
                            }
                        }
                        .frame(height: 6)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .refreshable {
            await store.loadStudentStats()
            await store.loadColleges()
        }
        .task {
            await store.loadOverview()
            if store.studentStats.total == 0 {
                await store.loadStudentStats()
                await store.loadColleges()
            }
        }
    }
}

private struct XGStudentCollectView: View {
    @ObservedObject var store: XGStore
    var onOpenWeb: (URL) -> Void

    @State private var items: [XGRecordItem] = []
    @State private var loading = true
    @State private var errorMsg: String?
    @State private var selectedItem: XGRecordItem? = nil

    var body: some View {
        List {
            if loading {
                HStack { Spacer(); ProgressView("正在读取采集任务…"); Spacer() }
            } else if let errorMsg {
                Text(errorMsg).font(AppFont.f(12)).foregroundStyle(.red)
            } else if items.isEmpty {
                VStack(spacing: 8) {
                    Text("当前暂无有效信息采集任务").font(AppFont.f(13)).foregroundStyle(.secondary)
                    Button("打开网页版") {
                        if let u = URL(string: "\(XGNet.xgBase.absoluteString)/#/studentInfoCollect/record") {
                            onOpenWeb(u)
                        }
                    }
                    .font(AppFont.f(12))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            } else {
                ForEach(items) { it in
                    Button {
                        selectedItem = it
                    } label: {
                        XGRecordRowView(item: it)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .sheet(item: $selectedItem) { item in
            XGRecordDetailSheet(
                item: item,
                sectionTitle: "学生信息采集",
                store: store,
                allowApprovalActions: false,
                isHoliday: false,
                onActionCompleted: nil,
                onOpenWeb: {
                    if let u = URL(string: "\(XGNet.xgBase.absoluteString)/#/studentInfoCollect/record") {
                        selectedItem = nil
                        onOpenWeb(u)
                    }
                }
            )
        }
        .task {
            await store.loadOverview()
            loading = true
            defer { loading = false }
            do {
                items = try await store.fetchCollectTasks()
            } catch {
                errorMsg = error.localizedDescription
            }
        }
    }
}

// MARK: - 公寓管理（8 条独立 hash 路由 + 定制原生子视图框架）

private struct XGApartmentHubView: View {
    @ObservedObject var store: XGStore
    var onSelect: (String, String) -> Void

    var body: some View {
        List {
            ForEach(XGApartmentModuleItem.groupedSections, id: \.0) { secName, items in
                Section(secName) {
                    ForEach(items) { item in
                        NavigationLink {
                            XGApartmentDetailView(module: item, store: store) {
                                onSelect(item.title, item.route)
                            }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: item.icon)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(item.tint)
                                    .frame(width: 30, height: 30)
                                    .background(item.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.title)
                                        .font(AppFont.f(14.5, .medium))
                                        .foregroundStyle(.primary)
                                    Text(item.route)
                                        .font(AppFont.f(10.5))
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .padding(.vertical, 2)
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
    }
}

private struct XGApartmentDetailView: View {
    let module: XGApartmentModuleItem
    @ObservedObject var store: XGStore
    var onOpenWeb: () -> Void

    @State private var selectedChip: String
    @State private var searchText = ""
    @State private var items: [XGRecordItem] = []
    @State private var note: String?
    @State private var loading = true
    @State private var selectedItem: XGRecordItem?

    init(module: XGApartmentModuleItem, store: XGStore, onOpenWeb: @escaping () -> Void) {
        self.module = module
        self.store = store
        self.onOpenWeb = onOpenWeb
        _selectedChip = State(initialValue: module.filterChips.first ?? "全部")
    }

    private var filteredItems: [XGRecordItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        return items.filter { item in
            let chipMatch = selectedChip == module.filterChips.first
                || item.title.localizedCaseInsensitiveContains(selectedChip)
                || item.subtitle.localizedCaseInsensitiveContains(selectedChip)
                || item.badge.localizedCaseInsensitiveContains(selectedChip)
            guard chipMatch else { return false }
            guard !q.isEmpty else { return true }
            return FuzzySearch.matches(q, in: [item.title, item.subtitle, item.badge])
        }
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 14) {
                headerCard
                filterChipsStrip
                contentCard
            }
            .padding(16)
        }
        .navigationTitle(module.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .searchable(text: $searchText, prompt: "筛选\(module.title)…")
        .refreshable {
            await load()
        }
        .sheet(item: $selectedItem) { item in
            XGRecordDetailSheet(
                item: item,
                sectionTitle: module.title,
                store: store,
                allowApprovalActions: false,
                isHoliday: false,
                onActionCompleted: nil,
                onOpenWeb: {
                    selectedItem = nil
                    onOpenWeb()
                }
            )
        }
        .task {
            await store.loadOverview()
            await load()
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: module.icon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(module.tint)
                    .frame(width: 46, height: 46)
                    .background(module.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))
                VStack(alignment: .leading, spacing: 3) {
                    Text(module.title).font(AppFont.f(16, .bold))
                    Text(module.section + " · " + module.route)
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                Spacer()
            }
            Text(module.summary)
                .font(AppFont.f(12.5))
                .foregroundStyle(.secondary)
            HStack(spacing: 10) {
                Button {
                    onOpenWeb()
                } label: {
                    Label("打开移动网页办理", systemImage: "safari")
                        .font(AppFont.f(12, .semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(module.tint)

                Button {
                    PlatformPasteboard.copy("\(XGNet.xgBase.absoluteString)/\(module.route)")
                } label: {
                    Label("复制路由", systemImage: "doc.on.doc")
                        .font(AppFont.f(12))
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(module.tint.opacity(0.16)))
    }

    private var filterChipsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(module.filterChips, id: \.self) { chip in
                    let active = selectedChip == chip
                    Button {
                        selectedChip = chip
                    } label: {
                        Text(chip)
                            .font(AppFont.f(12, active ? .bold : .medium))
                            .foregroundStyle(active ? Color.white : module.tint)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(active ? module.tint : module.tint.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var contentCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("数据视图（\(selectedChip)）")
                    .font(AppFont.f(14, .bold))
                Spacer()
                if !items.isEmpty {
                    Text("\(filteredItems.count) 条")
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            if loading {
                HStack { Spacer(); ProgressView("正在检测原生接口…").padding(.vertical, 20); Spacer() }
            } else if filteredItems.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "info.circle.fill")
                            .foregroundStyle(module.tint)
                        Text(note ?? "当前筛选条件下暂无公寓数据记录。")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Divider()
                    Text("快捷入口提示：该页已独立绑定路由 \(module.route)，不会与其他公寓功能冲突。")
                        .font(AppFont.f(11))
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 6)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(filteredItems.enumerated()), id: \.element.id) { idx, it in
                        Button {
                            selectedItem = it
                        } label: {
                            XGRecordRowView(item: it)
                                .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        if idx < filteredItems.count - 1 {
                            Divider()
                        }
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.06)))
    }

    private func load() async {
        loading = true
        let res = await store.fetchApartmentPreview(module: module)
        items = res.items
        note = res.note
        loading = false
    }
}

// MARK: - 通知公告与站内提醒（搜索 + 完整正文详情页）

private struct XGNoticesDetailView: View {
    @ObservedObject var store: XGStore
    @State private var searchText = ""
    @State private var selectedNotice: XGRecordItem? = nil

    private var filteredNotices: [XGRecordItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.notices }
        return store.notices.filter {
            FuzzySearch.matches(q, in: [$0.title, $0.subtitle, $0.senderText, $0.dateText])
        }
    }

    private var filteredReminds: [XGRecordItem] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.reminds }
        return store.reminds.filter {
            FuzzySearch.matches(q, in: [$0.title, $0.subtitle, $0.senderText, $0.dateText])
        }
    }

    var body: some View {
        List {
            Section("通知公告（\(filteredNotices.count)）") {
                if filteredNotices.isEmpty {
                    Text(searchText.isEmpty ? "暂无通知公告" : "未搜索到匹配公告")
                        .font(AppFont.f(13)).foregroundStyle(.secondary)
                } else {
                    ForEach(filteredNotices) { it in
                        Button {
                            selectedNotice = it
                        } label: {
                            noticeRow(it, tint: .indigo, icon: "megaphone.fill")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            Section("提醒通知（\(filteredReminds.count)）") {
                if filteredReminds.isEmpty {
                    Text(searchText.isEmpty ? "暂无站内提醒" : "未搜索到匹配提醒")
                        .font(AppFont.f(13)).foregroundStyle(.secondary)
                } else {
                    ForEach(filteredReminds) { it in
                        Button {
                            selectedNotice = it
                        } label: {
                            noticeRow(it, tint: .teal, icon: "bell.badge.fill")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "搜索通知标题、发布人或日期…")
        .refreshable {
            await store.refreshDashboardData()
        }
        .sheet(item: $selectedNotice) { item in
            XGNoticeDetailSheet(item: item, store: store)
        }
    }

    private func noticeRow(_ it: XGRecordItem, tint: Color, icon: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack(alignment: .topTrailing) {
                Image(systemName: icon)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 28, height: 28)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 7))
                if it.isUnread {
                    Circle()
                        .fill(Color.red)
                        .frame(width: 7, height: 7)
                        .offset(x: 2, y: -2)
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(it.title)
                    .font(AppFont.f(14, it.isUnread ? .bold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                let meta = [it.senderText, it.dateText].filter { !$0.isEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else if !it.subtitle.isEmpty {
                    Text(it.subtitle)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(AppFont.f(11))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
    }
}

private struct XGNoticeDetailSheet: View {
    let item: XGRecordItem
    @ObservedObject var store: XGStore
    @Environment(\.dismiss) private var dismiss

    @State private var bodyText = ""
    @State private var sender = ""
    @State private var date = ""
    @State private var loading = true
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Text(item.id.hasPrefix("msg") ? "站内提醒" : "通知公告")
                            .font(AppFont.f(11, .semibold))
                            .foregroundStyle(.indigo)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.indigo.opacity(0.12), in: Capsule())
                        if item.isUnread {
                            Text("未读")
                                .font(AppFont.f(11, .semibold))
                                .foregroundStyle(.red)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.red.opacity(0.12), in: Capsule())
                        }
                        Spacer()
                    }

                    Text(item.title)
                        .font(AppFont.f(17, .bold))
                        .textSelection(.enabled)

                    HStack(spacing: 14) {
                        let shownSender = sender.isEmpty ? item.senderText : sender
                        let shownDate = date.isEmpty ? item.dateText : date
                        if !shownSender.isEmpty {
                            Label(shownSender, systemImage: "person.fill")
                        }
                        if !shownDate.isEmpty {
                            Label(shownDate, systemImage: "calendar")
                        }
                    }
                    .font(AppFont.f(12))
                    .foregroundStyle(.secondary)

                    Divider()

                    if loading {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text("正在读取完整正文…")
                                .font(AppFont.f(12.5))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 10)
                    } else {
                        Text(bodyText)
                            .font(AppFont.f(14))
                            .lineSpacing(5)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    Spacer(minLength: 20)
                }
                .padding(18)
            }
            .navigationTitle("通知详情")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        let full = [item.title, sender.isEmpty ? nil : "发布人：\(sender)", date.isEmpty ? nil : "时间：\(date)", "", bodyText]
                            .compactMap { $0 }
                            .joined(separator: "\n")
                        PlatformPasteboard.copy(full)
                        copied = true
                    } label: {
                        Label(copied ? "已复制" : "复制正文", systemImage: copied ? "checkmark" : "doc.on.doc")
                    }
                }
            }
        }
        #if os(macOS)
        .frame(width: 520, height: 420)
        #endif
        .task {
            loading = true
            let content = await store.fetchNoticeContent(item: item)
            bodyText = content.body
            sender = content.sender
            date = content.date
            loading = false
        }
    }
}

// MARK: - 通用记录行与详情审批弹窗

private struct XGRecordRowView: View {
    let item: XGRecordItem

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.title)
                    .font(AppFont.f(14, .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                if !item.subtitle.isEmpty {
                    Text(item.subtitle)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if !item.badge.isEmpty {
                Text(item.badge)
                    .font(AppFont.f(11, .semibold))
                    .foregroundStyle(item.statusColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(item.statusColor.opacity(0.14), in: Capsule())
            }
            Image(systemName: "chevron.right")
                .font(AppFont.f(11, .semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }
}

private struct XGRecordDetailSheet: View {
    let item: XGRecordItem
    let sectionTitle: String
    @ObservedObject var store: XGStore
    var allowApprovalActions: Bool = false
    var isHoliday: Bool = false
    var onActionCompleted: (() async -> Void)? = nil
    let onOpenWeb: (() -> Void)?

    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    @Environment(\.dismiss) private var dismiss

    @State private var detailFields: [(String, String)] = []
    @State private var loadingDetail = true
    @State private var approvalComment = ""
    @State private var pendingApproveChoice: Bool? = nil
    @State private var showApprovalConfirm = false
    @State private var submitting = false
    @State private var actionFeedback: String? = nil
    @State private var actionFailed = false
    @State private var copied = false

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 8) {
                        Text(sectionTitle)
                            .font(AppFont.f(11.5, .semibold))
                            .foregroundStyle(.secondary)
                        if !item.badge.isEmpty {
                            Text(item.badge)
                                .font(AppFont.f(11, .semibold))
                                .foregroundStyle(item.statusColor)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(item.statusColor.opacity(0.14), in: Capsule())
                        }
                        Spacer()
                    }

                    Text(item.title)
                        .font(AppFont.f(17, .bold))
                        .textSelection(.enabled)

                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(AppFont.f(12.5))
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }

                    Divider()

                    if loadingDetail {
                        HStack {
                            ProgressView().controlSize(.small)
                            Text("正在加载详细字段…")
                                .font(AppFont.f(12))
                                .foregroundStyle(.secondary)
                        }
                    } else if !detailFields.isEmpty {
                        VStack(spacing: 8) {
                            ForEach(Array(detailFields.enumerated()), id: \.offset) { _, pair in
                                HStack(alignment: .top, spacing: 10) {
                                    Text(pair.0)
                                        .font(AppFont.f(12))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 84, alignment: .leading)
                                    Text(pair.1)
                                        .font(AppFont.f(12.5, .medium))
                                        .foregroundStyle(.primary)
                                        .textSelection(.enabled)
                                    Spacer(minLength: 0)
                                }
                                if pair.0 != detailFields.last?.0 {
                                    Divider().opacity(0.5)
                                }
                            }
                        }
                        .padding(12)
                        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
                    }

                    if allowApprovalActions {
                        approvalPanel
                    }

                    if let actionFeedback {
                        Label(actionFeedback, systemImage: actionFailed ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(AppFont.f(12))
                            .foregroundStyle(actionFailed ? .red : .green)
                    }

                    HStack {
                        Button(copied ? "已复制" : "复制内容") {
                            let lines = [item.title, item.subtitle] + detailFields.map { "\($0.0)：\($0.1)" }
                            PlatformPasteboard.copy(lines.filter { !$0.isEmpty }.joined(separator: "\n"))
                            copied = true
                        }
                        .buttonStyle(.bordered)
                        Spacer()
                        if let onOpenWeb {
                            Button {
                                onOpenWeb()
                            } label: {
                                Label("在移动网页办理", systemImage: "safari")
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(18)
            }
            .navigationTitle("记录详情")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .confirmationDialog(
                pendingApproveChoice == true ? "确认提交「审批通过」？" : "确认提交「驳回」？",
                isPresented: $showApprovalConfirm,
                titleVisibility: .visible
            ) {
                Button(
                    pendingApproveChoice == true ? "确认通过" : "确认驳回",
                    role: pendingApproveChoice == true ? nil : .destructive
                ) {
                    let approve = pendingApproveChoice ?? false
                    Task { await performApproval(approved: approve) }
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("将向学校学工服务器发送真实写操作请求。")
            }
        }
        #if os(macOS)
        .frame(width: 500, height: 460)
        #endif
        .task {
            loadingDetail = true
            detailFields = await store.fetchRecordDetail(item: item, moduleHint: sectionTitle)
            loadingDetail = false
        }
    }

    private var approvalPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            if safetyUnlock.isUnlocked {
                HStack(spacing: 6) {
                    Image(systemName: "lock.open.fill").foregroundStyle(.orange)
                    Text("审批操作（已临时解锁写保护）")
                        .font(AppFont.f(12.5, .semibold))
                }
                TextField("审批意见（选填）", text: $approvalComment)
                    .textFieldStyle(.roundedBorder)
                    .font(AppFont.f(12.5))
                HStack(spacing: 10) {
                    Button(role: .destructive) {
                        pendingApproveChoice = false
                        showApprovalConfirm = true
                    } label: {
                        Label("驳回", systemImage: "xmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .disabled(submitting)

                    Button {
                        pendingApproveChoice = true
                        showApprovalConfirm = true
                    } label: {
                        Label(submitting ? "提交中…" : "通过", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .disabled(submitting)
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "shield.checkered")
                        .foregroundStyle(.green)
                    Text("只读安全护栏已启用：默认隐藏原生「通过/驳回」写操作按钮，请点击右下角前往移动网页办理，或在工作台解锁后执行。")
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12)
        .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(safetyUnlock.isUnlocked ? Color.orange.opacity(0.35) : Color.green.opacity(0.25)))
    }

    private func performApproval(approved: Bool) async {
        submitting = true
        actionFeedback = nil
        actionFailed = false
        defer { submitting = false }
        do {
            let msg = try await store.submitApprovalAction(
                item: item,
                approved: approved,
                comment: approvalComment,
                isHoliday: isHoliday
            )
            actionFeedback = msg
            if let onActionCompleted {
                await onActionCompleted()
            }
        } catch {
            actionFailed = true
            actionFeedback = error.localizedDescription
        }
    }
}

// MARK: - 内置学工 Web 容器

struct XGWebContainerView: View {
    let title: String
    let targetURL: URL
    @State private var currentURL: URL?
    @State private var isLoading = true

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 10) {
                Text(title).font(AppFont.f(13, .semibold)).lineLimit(1)
                if isLoading { ProgressView().controlSize(.small) }
                Spacer()
                if let url = currentURL ?? Optional(targetURL) {
                    Button {
                        PlatformActions.openURL(url)
                    } label: {
                        Label("浏览器打开", systemImage: "safari").font(AppFont.f(12))
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(PlatformColor.cardBg)

            Divider()

            XGWebRepresentable(url: targetURL, isLoading: $isLoading, currentURL: $currentURL)
        }
        #if os(iOS)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

#if os(macOS)
private struct XGWebRepresentable: NSViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    @Binding var currentURL: URL?

    func makeCoordinator() -> XGWebCoordinator {
        XGWebCoordinator(isLoading: $isLoading, currentURL: $currentURL)
    }

    func makeNSView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        Task { @MainActor in
            await XGNet.syncCookiesToWebStore()
            wv.load(URLRequest(url: url))
        }
        return wv
    }

    func updateNSView(_ nsView: WKWebView, context: Context) {}
}
#else
private struct XGWebRepresentable: UIViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    @Binding var currentURL: URL?

    func makeCoordinator() -> XGWebCoordinator {
        XGWebCoordinator(isLoading: $isLoading, currentURL: $currentURL)
    }

    func makeUIView(context: Context) -> WKWebView {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        let wv = WKWebView(frame: .zero, configuration: cfg)
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        Task { @MainActor in
            await XGNet.syncCookiesToWebStore()
            wv.load(URLRequest(url: url))
        }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
#endif

private final class XGWebCoordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
    @Binding var isLoading: Bool
    @Binding var currentURL: URL?

    init(isLoading: Binding<Bool>, currentURL: Binding<URL?>) {
        _isLoading = isLoading
        _currentURL = currentURL
    }

    private static func isAllowed(_ url: URL) -> Bool {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
              let host = url.host?.lowercased() else { return false }
        return host == "akszy.com" || host.hasSuffix(".akszy.com")
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else { decisionHandler(.cancel); return }
        if url.absoluteString == "about:blank" || Self.isAllowed(url) {
            decisionHandler(.allow)
            return
        }
        if url.scheme?.lowercased() == "https" { PlatformActions.openURL(url) }
        decisionHandler(.cancel)
    }

    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, let url = navigationAction.request.url {
            if Self.isAllowed(url) {
                webView.load(navigationAction.request)
            } else if url.scheme?.lowercased() == "https" {
                PlatformActions.openURL(url)
            }
        }
        return nil
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        isLoading = true
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoading = false
        currentURL = webView.url
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        isLoading = false
    }
}

// MARK: - macOS 侧栏学工详情容器

struct XGMacDetailContainer: View {
    let destination: XGDestination
    @ObservedObject var store: XGStore
    @State private var navPath: [XGNavTarget] = []

    struct XGNavTarget: Hashable {
        let title: String
        let module: XGNativeModule
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            rootContent
                .navigationDestination(for: XGNavTarget.self) { target in
                    XGModuleDetailView(title: target.title, module: target.module, store: store)
                }
        }
        .onChange(of: destination) { _, _ in
            navPath.removeAll()
        }
    }

    @ViewBuilder
    private var rootContent: some View {
        switch destination {
        case .home:
            XGHomeView(store: store) { title, mod in
                navPath.append(XGNavTarget(title: title, module: mod))
            }
        case .affairs:
            XGAffairsView(store: store) { title, mod in
                navPath.append(XGNavTarget(title: title, module: mod))
            }
        case .processCenter:
            XGModuleDetailView(title: "事务中心", module: .processCenter(initialTab: 0), store: store)
        case .holiday:
            XGModuleDetailView(title: "请假管理", module: .holidayManage, store: store)
        case .studentStats:
            XGModuleDetailView(title: "学生信息统计", module: .studentStats, store: store)
        case .contacts:
            XGContactsView(store: store)
        }
    }
}

/// 智慧学工/OA 掉落 CAS 票据时的快捷续期弹窗：
/// 若本机已记住密码则只需填 4 位验证码直接重登，无需退出整个应用。
struct QuickCASCaptchaSheet: View {
    let title: String
    let onSuccess: () async -> Void

    @EnvironmentObject private var auth: Auth
    @Environment(\.dismiss) private var dismiss

    @State private var client = AkszyCASClient()
    @State private var execution = ""
    @State private var captchaImage: PlatformImage? = nil
    @State private var username = ""
    @State private var password = ""
    @State private var hasSavedPassword = false
    @State private var rememberPassword = true
    @State private var code = ""
    @State private var busy = false
    @State private var message = ""
    @FocusState private var codeFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(AppFont.f(15, .bold))
                    Text(hasSavedPassword ? "已读取已保存密码，只需输入验证码即可恢复" : "输入一次密码并勾选记住，下次掉线只需填验证码")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    Text("学号/工号")
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                        .frame(width: 68, alignment: .leading)
                    TextField("学号或工号", text: $username)
                        .textFieldStyle(.roundedBorder)
                }

                if !hasSavedPassword {
                    HStack(spacing: 8) {
                        Text("密码")
                            .font(AppFont.f(12))
                            .foregroundStyle(.secondary)
                            .frame(width: 68, alignment: .leading)
                        SecureField("请输入统一认证密码", text: $password)
                            .textFieldStyle(.roundedBorder)
                    }
                    Toggle("记住密码（下次只需填验证码）", isOn: $rememberPassword)
                        .font(AppFont.f(11.5))
                        .padding(.leading, 76)
                }

                HStack(spacing: 8) {
                    Text("验证码")
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                        .frame(width: 68, alignment: .leading)
                    TextField("4 位验证码", text: $code)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 110)
                        .focused($codeFocused)
                        .onSubmit { Task { await submit() } }

                    if let img = captchaImage {
                        Image(platformImage: img)
                            .interpolation(.high)
                            .resizable()
                            .frame(width: 118, height: 40)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                            .overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.12)))
                            .onTapGesture { Task { await loadCaptcha() } }
                    } else {
                        RoundedRectangle(cornerRadius: 7)
                            .fill(Color.primary.opacity(0.06))
                            .frame(width: 118, height: 40)
                            .overlay(ProgressView().controlSize(.small))
                    }

                    Button("换一张") {
                        Task { await loadCaptcha() }
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            if !message.isEmpty {
                Text(message)
                    .font(AppFont.f(11.5))
                    .foregroundStyle(message.contains("成功") ? Color.green : Color.red)
            }

            HStack {
                Spacer()
                Button(busy ? "登录中…" : "确认重登") {
                    Task { await submit() }
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(busy || captchaImage == nil || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || password.isEmpty)
            }
        }
        .padding(20)
        #if os(macOS)
        .frame(width: 460)
        #endif
        .task {
            let initialUser = auth.activeUsername.isEmpty ? (Credentials.usernames.first ?? "") : auth.activeUsername
            username = initialUser
            if !initialUser.isEmpty, let savedPwd = Credentials.password(for: initialUser), !savedPwd.isEmpty {
                password = savedPwd
                hasSavedPassword = true
            }
            await loadCaptcha()
            codeFocused = true
        }
    }

    private func loadCaptcha() async {
        captchaImage = nil
        do {
            let page = try await client.loadLoginPage()
            execution = page.execution
            captchaImage = PlatformImage(data: page.captcha)
        } catch {
            message = "验证码加载失败：\(error.localizedDescription)"
        }
    }

    private func submit() async {
        guard !busy else { return }
        let u = username.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = code.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !u.isEmpty, !password.isEmpty, !c.isEmpty else {
            message = "请填写完整信息"
            return
        }
        busy = true
        message = ""
        defer { busy = false }

        do {
            let ok = try await client.submit(username: u, password: password, captcha: c, execution: execution)
            if rememberPassword {
                Credentials.remember(username: u)
                Credentials.savePassword(password, for: u)
            }
            auth.applyRefreshedCookies(ok.cookies, username: u)
            XGNet.resetForFreshCASLogin()
            _ = try await XGNet.bootstrapFromCAS(forceRefresh: true)
            message = "续期成功，正在刷新学工…"
            await onSuccess()
            dismiss()
        } catch AkszyError.loginRejected {
            message = "验证码或密码有误，请重新输入"
            code = ""
            await loadCaptcha()
        } catch {
            message = "登录失败：\(error.localizedDescription)"
        }
    }
}
