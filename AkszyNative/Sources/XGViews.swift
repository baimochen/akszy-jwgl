import SwiftUI
import WebKit

// MARK: - 移动学工首页

struct XGHomeView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject var store: XGStore
    var onOpenModule: (String, XGNativeModule) -> Void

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
                            if err.contains("重新登录") {
                                Button("重新登录") { auth.logout() }
                                    .buttonStyle(.borderedProminent)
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
                    onOpenModule("事务中心", .processCenter(initialTab: 0))
                }
                auditCell("我的参与", count: store.audit.participatedCount, tint: .teal) {
                    onOpenModule("事务中心", .processCenter(initialTab: 1))
                }
                auditCell("我的已办", count: store.audit.businessCount, tint: .green) {
                    onOpenModule("事务中心", .processCenter(initialTab: 1))
                }
                auditCell("我的草稿", count: store.audit.draftCount, tint: .gray) {
                    onOpenModule("事务中心", .processCenter(initialTab: 1))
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

// MARK: - 学工应用列表与学院通讯录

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
                    quickRow("事务中心（待办 / 申请）", route: "#/processCenter/index")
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

struct XGContactsView: View {
    @ObservedObject var store: XGStore
    @State private var searchText = ""

    private var filtered: [XGCollegeContact] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return store.colleges }
        return store.colleges.filter { $0.name.localizedCaseInsensitiveContains(q) }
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
                        HStack(spacing: 12) {
                            Image(systemName: "building.2.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.blue)
                                .frame(width: 32, height: 32)
                                .background(Color.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(col.name).font(AppFont.f(14.5, .medium))
                                if !col.classes.isEmpty {
                                    Text("\(col.classes.count) 个班级")
                                        .font(AppFont.f(11.5))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Text("\(col.count) 人")
                                .font(AppFont.f(13, .semibold))
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .searchable(text: $searchText, prompt: "搜索二级学院…")
        .refreshable {
            await store.loadColleges()
        }
        .task {
            await store.loadOverview()
            if store.colleges.isEmpty {
                await store.loadColleges()
            }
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
                XGHolidayListView(title: title, waitingOnly: true, store: store) { url in
                    webSheet = XGWebSheetItem(title: title, url: url)
                }
            case .holidayStats:
                XGHolidayListView(title: title, waitingOnly: false, store: store) { url in
                    webSheet = XGWebSheetItem(title: title, url: url)
                }
            case .studentStats:
                XGStudentStatsView(store: store)
            case .studentCollect:
                XGStudentCollectView(store: store) { url in
                    webSheet = XGWebSheetItem(title: title, url: url)
                }
            case .apartment:
                XGApartmentHubView { subTitle, route in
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

private struct XGProcessCenterView: View {
    @State private var tabIndex: Int
    @ObservedObject var store: XGStore
    var onOpenWeb: (URL) -> Void

    @State private var items: [XGRecordItem] = []
    @State private var loading = true
    @State private var errorMsg: String?

    init(initialTab: Int, store: XGStore, onOpenWeb: @escaping (URL) -> Void) {
        _tabIndex = State(initialValue: initialTab)
        self.store = store
        self.onOpenWeb = onOpenWeb
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("事务分类", selection: $tabIndex) {
                Text("我的待办 (\(store.audit.todoCount))").tag(0)
                Text("我的申请 (\(store.audit.applyCount))").tag(1)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .onChange(of: tabIndex) { _, _ in Task { await load() } }

            List {
                if loading {
                    HStack { Spacer(); ProgressView("正在加载事务…"); Spacer() }
                } else if let errorMsg {
                    Text(errorMsg).font(AppFont.f(12)).foregroundStyle(.red)
                } else if items.isEmpty {
                    VStack(spacing: 8) {
                        Text(tabIndex == 0 ? "当前暂无待办事务" : "当前暂无申请记录")
                            .font(AppFont.f(13)).foregroundStyle(.secondary)
                        Button("在移动网页查看全部 7 个页签") {
                            if let u = URL(string: "\(XGNet.xgBase.absoluteString)/#/processCenter/index?tabIndex=\(tabIndex)") {
                                onOpenWeb(u)
                            }
                        }
                        .font(AppFont.f(12))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    ForEach(items) { it in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(it.title).font(AppFont.f(14, .medium))
                            if !it.subtitle.isEmpty {
                                Text(it.subtitle).font(AppFont.f(12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
        }
        .task {
            await store.loadOverview()
            await load()
        }
    }

    private func load() async {
        loading = true
        errorMsg = nil
        defer { loading = false }
        do {
            items = try await store.fetchProcessList(isWaiting: tabIndex == 0)
        } catch {
            errorMsg = error.localizedDescription
        }
    }
}

private struct XGHolidayListView: View {
    let title: String
    @State private var waitingOnly: Bool
    @ObservedObject var store: XGStore
    var onOpenWeb: (URL) -> Void

    @State private var items: [XGRecordItem] = []
    @State private var loading = true
    @State private var errorMsg: String?

    init(title: String, waitingOnly: Bool, store: XGStore, onOpenWeb: @escaping (URL) -> Void) {
        self.title = title
        _waitingOnly = State(initialValue: waitingOnly)
        self.store = store
        self.onOpenWeb = onOpenWeb
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("请假视图", selection: $waitingOnly) {
                Text("待我审批").tag(true)
                Text("请假记录").tag(false)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .onChange(of: waitingOnly) { _, _ in Task { await load() } }

            List {
                if loading {
                    HStack { Spacer(); ProgressView("正在读取请假数据…"); Spacer() }
                } else if let errorMsg {
                    Text(errorMsg).font(AppFont.f(12)).foregroundStyle(.red)
                } else if items.isEmpty {
                    VStack(spacing: 8) {
                        Text(waitingOnly ? "当前暂无待审批请假单" : "当前暂无请假记录")
                            .font(AppFont.f(13)).foregroundStyle(.secondary)
                        Button("打开移动网页处理") {
                            let route = waitingOnly ? "#/sm-holiday/teacher/main" : "#/sm-holiday/teacher/index"
                            if let u = URL(string: "\(XGNet.xgBase.absoluteString)/\(route)") {
                                onOpenWeb(u)
                            }
                        }
                        .font(AppFont.f(12))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                } else {
                    ForEach(items) { it in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(it.title).font(AppFont.f(14, .medium))
                                Spacer()
                                if !it.badge.isEmpty {
                                    Text(it.badge).font(AppFont.f(11, .semibold)).foregroundStyle(.orange)
                                }
                            }
                            if !it.subtitle.isEmpty {
                                Text(it.subtitle).font(AppFont.f(12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            #if os(iOS)
            .listStyle(.insetGrouped)
            #endif
        }
        .task {
            await store.loadOverview()
            await load()
        }
    }

    private func load() async {
        loading = true
        errorMsg = nil
        defer { loading = false }
        do {
            items = try await store.fetchHolidayRecords(waitingOnly: waitingOnly)
        } catch {
            errorMsg = error.localizedDescription
        }
    }
}

private struct XGStudentStatsView: View {
    @ObservedObject var store: XGStore

    var body: some View {
        List {
            Section("全校在校学生统计") {
                LabeledContent("在校总人数", value: "\(store.studentStats.total) 人")
                LabeledContent("女生人数", value: "\(store.studentStats.girls) 人")
                LabeledContent("男生人数", value: "\(store.studentStats.boys) 人")
            }

            Section("按二级学院分布") {
                ForEach(store.colleges) { col in
                    HStack {
                        Text(col.name).font(AppFont.f(14))
                        Spacer()
                        Text("\(col.count) 人")
                            .font(AppFont.f(13, .semibold))
                            .foregroundStyle(.blue)
                            .monospacedDigit()
                    }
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
                    VStack(alignment: .leading, spacing: 4) {
                        Text(it.title).font(AppFont.f(14, .medium))
                        if !it.subtitle.isEmpty {
                            Text(it.subtitle).font(AppFont.f(12)).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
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

private struct XGApartmentHubView: View {
    var onSelect: (String, String) -> Void

    private let sections: [(String, [(String, String, String)])] = [
        ("信息查询", [
            ("住宿信息", "#/apartment/queryInfo", "bed.double.fill"),
            ("床源信息", "#/apartment", "square.grid.2x2.fill"),
        ]),
        ("公寓管理", [
            ("假期留宿申请", "#/apartment", "calendar.badge.plus"),
            ("宿舍卫生检查评比", "#/apartment", "checkmark.seal.fill"),
            ("宿舍卫生检查统计", "#/apartment", "chart.bar.fill"),
        ]),
        ("违纪登记", [
            ("宿舍违纪登记", "#/apartment", "exclamationmark.triangle.fill"),
            ("违纪统计", "#/apartment", "chart.pie.fill"),
            ("晚归情况统计", "#/apartment", "moon.stars.fill"),
        ]),
    ]

    var body: some View {
        List {
            ForEach(sections, id: \.0) { sec in
                Section(sec.0) {
                    ForEach(sec.1, id: \.0) { item in
                        Button {
                            onSelect(item.0, item.1)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: item.2)
                                    .foregroundStyle(.teal)
                                    .frame(width: 26)
                                Text(item.0).font(AppFont.f(14))
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
    }
}

private struct XGNoticesDetailView: View {
    @ObservedObject var store: XGStore

    var body: some View {
        List {
            Section("通知公告") {
                if store.notices.isEmpty {
                    Text("暂无通知公告").font(AppFont.f(13)).foregroundStyle(.secondary)
                } else {
                    ForEach(store.notices) { it in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(it.title).font(AppFont.f(14, .medium))
                            if !it.subtitle.isEmpty {
                                Text(it.subtitle).font(AppFont.f(12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            Section("提醒通知") {
                if store.reminds.isEmpty {
                    Text("暂无站内提醒").font(AppFont.f(13)).foregroundStyle(.secondary)
                } else {
                    ForEach(store.reminds) { it in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(it.title).font(AppFont.f(14, .medium))
                            if !it.subtitle.isEmpty {
                                Text(it.subtitle).font(AppFont.f(12)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        #if os(iOS)
        .listStyle(.insetGrouped)
        #endif
        .refreshable {
            await store.refreshDashboardData()
        }
    }
}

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
