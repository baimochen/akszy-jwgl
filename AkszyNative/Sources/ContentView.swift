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
    case dingTalkChat
    case aiAssistant
    case oa(OADestination)
    case oaWorkbench(OAWorkbenchItem)
    case xg(XGDestination)
    case xgApp(title: String, module: XGNativeModule)
    case item(UUID)
}

enum DetailMode {
    case home
    case dingTalkChat
    case aiAssistant
    case web
    case loading          // 先转圈，探测完再决定原生还是网页（避免闪一下网页）
    case module(ModuleRoute, path: String)
    case oa(OADestination)
    case oaWorkbench(OAWorkbenchItem)
    case xg(XGDestination)
    case xgApp(title: String, module: XGNativeModule)
    case nativePage(ParsedPage)
    case expired
}

struct ContentView: View {
    @EnvironmentObject var auth: Auth
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = AppStore()
    @StateObject private var oaStore = OAStore()
    @StateObject private var xgStore = XGStore()
    @StateObject private var shortcutStore = CustomShortcutStore()
    #if os(macOS)
    @StateObject private var dingTalkStore = DingTalkChatStore()
    @StateObject private var aiStore = AIAssistantStore()
    #endif

    @State private var selection: SidebarSelection? = .shortcut(.home)
    @State private var query = ""
    @State private var goTo: String?
    @State private var mode: DetailMode = .home
    @State private var cache: [String: ParsedPage] = [:]
    @State private var notNative: Set<String> = []
    @AppStorage("macos_menu_expanded_v3") private var expandedRaw = ""
    @State private var showSettings = false
    @AppStorage("fontScale") private var fontScale: Double = 1.0

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearching: Bool { !trimmedQuery.isEmpty }

    private var expanded: Set<String> {
        guard !expandedRaw.isEmpty, expandedRaw != "__NONE__" else { return [] }
        return Set(expandedRaw.components(separatedBy: "\u{1F}").filter { !$0.isEmpty })
    }

    private func isExpanded(_ sectionName: String) -> Bool {
        isSearching || expanded.contains(sectionName)
    }

    private func toggleExpanded(_ sectionName: String) {
        var next = expanded
        if next.contains(sectionName) {
            next.remove(sectionName)
        } else {
            next.insert(sectionName)
        }
        withAnimation(.easeInOut(duration: 0.18)) {
            expandedRaw = MenuSectionFold.encode(next)
        }
    }

    private var selectedItem: MenuItem? {
        guard case .item(let id) = selection else { return nil }
        return store.groups.flatMap { $0.items }.first { $0.id == id }
    }

    private var activeTitle: String {
        if showWeb { return store.currentTitle }
        switch selection {
        case .shortcut(let s): return s.rawValue
        case .dingTalkChat: return "钉钉消息"
        case .aiAssistant: return "AI 助手"
        case .oa(let d): return d.rawValue
        case .oaWorkbench(let item): return item.title
        case .xg(let d): return d.rawValue
        case .xgApp(let title, _): return title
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

    private var filteredShortcuts: [SidebarShortcut] {
        guard isSearching else {
            return SidebarShortcut.allCases.filter { $0 != .home }
        }
        return SidebarShortcut.allCases.filter {
            FuzzySearch.matches(trimmedQuery, in: [$0.rawValue, "常用功能", "工作台"])
        }
    }

    private var filteredOADestinations: [OADestination] {
        guard isSearching else {
            return OADestination.allCases.filter { $0 != .chat }
        }
        return OADestination.allCases.filter {
            FuzzySearch.matches(trimmedQuery, in: [$0.rawValue, "办公 OA", "oa"])
        }
    }

    private var filteredOAExtraItems: [OAWorkbenchItem] {
        guard isSearching else { return [] }
        let existing = Set(OADestination.allCases.map(\.rawValue))
        return OAWorkbenchItem.allItems.filter {
            !existing.contains($0.title) && FuzzySearch.matches(trimmedQuery, in: [$0.title, "办公 OA", "oa", "工作台"])
        }
    }

    private var filteredXGDestinations: [XGDestination] {
        guard isSearching else { return XGDestination.allCases }
        return XGDestination.allCases.filter {
            FuzzySearch.matches(trimmedQuery, in: [$0.rawValue, "移动学工", "学工", "xg"])
        }
    }

    private var filteredXGExtraApps: [(title: String, module: XGNativeModule)] {
        guard isSearching else { return [] }
        var seen = Set(XGDestination.allCases.map(\.rawValue))
        var pool: [(String, String, XGNativeModule)] = xgStore.appCategories.flatMap { cat in
            cat.items.map { ($0.name, cat.name, XGIconMapper.resolveModule(name: $0.name, route: $0.route)) }
        }
        pool.append(contentsOf: [
            ("请假统计", "移动学工", .holidayStats),
            ("学生信息采集", "移动学工", .studentCollect),
            ("公寓管理", "移动学工", .apartment),
            ("通知公告", "移动学工", .notices),
        ])
        var unique: [(String, String, XGNativeModule)] = []
        for entry in pool where seen.insert(entry.0).inserted {
            unique.append(entry)
        }
        return unique
            .filter { FuzzySearch.matches(trimmedQuery, in: [$0.0, $0.1, "移动学工", "学工", "xg"]) }
            .map { ($0.0, $0.2) }
    }

    private var filtered: [MenuGroup] {
        guard isSearching else { return store.groups }
        return store.groups.compactMap { g in
            let items = g.items.filter {
                FuzzySearch.matches(trimmedQuery, in: [$0.name, g.name, $0.path])
            }
            return items.isEmpty ? nil : MenuGroup(name: g.name, items: items)
        }
    }

    var body: some View {
        NavigationSplitView {
            VStack(spacing: 0) {
                header
                List(selection: $selection) {
                    if !isSearching {
                        Section {
                            Label {
                                Text("工作台主页")
                                    .font(AppFont.f(13, .semibold))
                            } icon: {
                                Image(systemName: "house.fill")
                                    .font(AppFont.f(12.5, .semibold))
                                    .foregroundStyle(.blue)
                            }
                            .tag(SidebarSelection.shortcut(.home))

                            HStack(spacing: 6) {
                                Label {
                                    Text("OA 即时消息")
                                        .font(AppFont.f(13, .semibold))
                                } icon: {
                                    Image(systemName: "bubble.left.and.bubble.right.fill")
                                        .font(AppFont.f(12.5, .semibold))
                                        .foregroundStyle(.cyan)
                                }
                                Spacer()
                                if oaStore.unreadChatCount > 0 {
                                    Text("\(oaStore.unreadChatCount)")
                                        .font(AppFont.f(10, .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Color.red, in: Capsule())
                                }
                            }
                            .tag(SidebarSelection.oa(.chat))

                            #if os(macOS)
                            HStack(spacing: 6) {
                                Label {
                                    Text("钉钉消息")
                                        .font(AppFont.f(13, .semibold))
                                } icon: {
                                    Image(systemName: "message.fill")
                                        .font(AppFont.f(12.5, .semibold))
                                        .foregroundStyle(.blue)
                                }
                                Spacer()
                                if dingTalkStore.unreadCount > 0 {
                                    Text("\(dingTalkStore.unreadCount)")
                                        .font(AppFont.f(10, .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1)
                                        .background(Color.red, in: Capsule())
                                }
                            }
                            .tag(SidebarSelection.dingTalkChat)

                            Label {
                                Text("AI 助手")
                                    .font(AppFont.f(13, .semibold))
                            } icon: {
                                Image(systemName: "sparkles")
                                    .font(AppFont.f(12.5, .semibold))
                                    .foregroundStyle(.purple)
                            }
                            .tag(SidebarSelection.aiAssistant)
                            #endif
                        }
                    }

                    Section {
                        if !filteredShortcuts.isEmpty {
                            sectionToggleHeader(title: "常用功能", icon: "star.fill", tint: .orange, count: filteredShortcuts.count)
                            if isExpanded("常用功能") {
                                ForEach(filteredShortcuts, id: \.self) { s in
                                    sidebarSubRow(title: s.rawValue, icon: s.icon, tint: s.tint)
                                        .tag(SidebarSelection.shortcut(s))
                                }
                            }
                        }

                        let oaTotal = filteredOADestinations.count + filteredOAExtraItems.count
                        if oaTotal > 0 {
                            sectionToggleHeader(title: "办公 OA", icon: "briefcase.fill", tint: .blue, count: oaTotal)
                            if isExpanded("办公 OA") {
                                ForEach(filteredOADestinations) { dest in
                                    sidebarSubRow(title: dest.rawValue, icon: dest.icon, tint: dest.tint)
                                        .tag(SidebarSelection.oa(dest))
                                }
                                ForEach(filteredOAExtraItems) { item in
                                    sidebarSubRow(title: item.title, icon: item.icon, tint: item.tint)
                                        .tag(SidebarSelection.oaWorkbench(item))
                                }
                            }
                        }

                        let xgTotal = filteredXGDestinations.count + filteredXGExtraApps.count
                        if xgTotal > 0 {
                            sectionToggleHeader(title: "移动学工", icon: "graduationcap.fill", tint: .indigo, count: xgTotal)
                            if isExpanded("移动学工") {
                                ForEach(filteredXGDestinations) { dest in
                                    sidebarSubRow(title: dest.rawValue, icon: dest.icon, tint: dest.tint)
                                        .tag(SidebarSelection.xg(dest))
                                }
                                ForEach(filteredXGExtraApps, id: \.title) { app in
                                    sidebarSubRow(
                                        title: app.title,
                                        icon: XGIconMapper.icon(for: app.title),
                                        tint: XGIconMapper.tint(for: app.title)
                                    )
                                    .tag(SidebarSelection.xgApp(title: app.title, module: app.module))
                                }
                            }
                        }
                    }

                    Section {
                        ForEach(filtered) { group in
                            groupHeader(group)

                            if isExpanded(group.name) {
                                ForEach(group.items) { item in
                                    sidebarSubRow(title: item.name, icon: icon(for: item), tint: .secondary)
                                        .tag(SidebarSelection.item(item.id))
                                }
                            }
                        }
                    } header: {
                        Text("教务模块")
                            .font(AppFont.f(11, .medium))
                            .foregroundStyle(.tertiary)
                    }
                }
                .listStyle(.sidebar)
                .environment(\.defaultMinListRowHeight, 22)
                .scrollContentBackground(.hidden)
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
                        oaStore: oaStore,
                        xgStore: xgStore,
                        shortcutStore: shortcutStore,
                        groups: store.groups,
                        onNavigatePath: { path in navigateByPath(path) },
                        onOpenLookup: { kind in
                            if kind == .teacher {
                                selection = .shortcut(.lookup)
                            } else {
                                navigateByPath("/kbcx/kbxx_xzb")
                            }
                        },
                        onOpenOA: { dest in
                            selection = .oa(dest)
                        },
                        onOpenXG: { dest in
                            selection = .xg(dest)
                        }
                    )
                case .dingTalkChat:
                    #if os(macOS)
                    DingTalkChatView(store: dingTalkStore)
                    #else
                    EmptyView()
                    #endif
                case .aiAssistant:
                    #if os(macOS)
                    AIAssistantView(store: aiStore)
                    #else
                    EmptyView()
                    #endif
                case .loading:
                    ProgressView("正在打开…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .module(let route, let srcPath):
                    ModuleDomainDestination(route: route, sourcePath: srcPath) { path in
                        openInWeb(path)
                    }
                case .oa(let dest):
                    OAMacDetailContainer(destination: dest, store: oaStore)
                case .oaWorkbench(let item):
                    OAModuleDetailView(title: item.title, route: item.route, store: oaStore)
                case .xg(let dest):
                    XGMacDetailContainer(destination: dest, store: xgStore)
                case .xgApp(let title, let mod):
                    XGModuleDetailView(title: title, module: mod, store: xgStore)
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
        .searchable(text: $query, placement: .sidebar, prompt: "模糊搜索全部功能（教务 / OA / 学工）")
        .sheet(isPresented: $showSettings) { SettingsView(fontScale: $fontScale, oaStore: oaStore) }
        .onChange(of: fontScale) { _, v in AppFont.scale = v }
        .onAppear { AppFont.scale = fontScale }
        .onChange(of: selection) { _, _ in refresh(force: false) }
        .onChange(of: auth.activeUsername) { _, _ in
            cache.removeAll()
            notNative.removeAll()
            store.loadedMenu = false
            oaStore.reset()
            xgStore.reset()
            selection = .shortcut(.home)
            mode = .home
            goTo = "/jsxsd/"
            Task { await store.loadMenuNatively() }
        }
        .task {
            if !store.loadedMenu {
                await store.loadMenuNatively()
            }
            await oaStore.loadOverview()
            #if os(macOS)
            Task { await dingTalkStore.refreshUnreadSilently() }
            #endif
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await oaStore.chat.handleAppBecameActive() }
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

    // MARK: 侧栏分组头（一级折叠菜单：13pt 粗体标题 + 紧凑行距；子项统一 11.5pt）
    private func sectionToggleHeader(title: String, icon: String, tint: Color, count: Int) -> some View {
        let open = isExpanded(title)
        return Button {
            toggleExpanded(title)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: open ? "chevron.down" : "chevron.right")
                    .font(AppFont.f(9.5, .bold))
                    .foregroundStyle(.secondary)
                    .frame(width: 10)
                Image(systemName: icon)
                    .font(AppFont.f(12.5, .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 16)
                Text(title)
                    .font(AppFont.f(13, .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                Text("\(count)")
                    .font(AppFont.f(10, .medium))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 8))
    }

    private func sidebarSubRow(title: String, icon: String, tint: Color) -> some View {
        Label {
            Text(title)
                .font(AppFont.f(11.5))
                .lineLimit(1)
        } icon: {
            Image(systemName: icon)
                .font(AppFont.f(11))
                .foregroundStyle(tint)
        }
        .padding(.leading, 14)
        .listRowInsets(EdgeInsets(top: 1, leading: 6, bottom: 1, trailing: 8))
    }

    private func groupHeader(_ group: MenuGroup) -> some View {
        sectionToggleHeader(
            title: group.name,
            icon: groupIcon(for: group.name),
            tint: groupTint(for: group.name),
            count: group.items.count
        )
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
                var next = expanded
                next.insert(g.name)
                expandedRaw = MenuSectionFold.encode(next)
                selection = .item(hit.id)
                return
            }
        }
        if stripped.contains("grsz_xggrxx") { mode = .module(.profile(.account), path: path); return }
        if stripped.contains("queryjsxxjb") { mode = .module(.profile(.teacherDossier), path: path); return }
        openInWeb(path)
    }

    private func openInWeb(_ path: String) {
        mode = .web
        goTo = path
    }

    private func refresh(force: Bool) {
        if case .dingTalkChat = selection {
            mode = .dingTalkChat
            #if os(macOS)
            if force {
                Task { await dingTalkStore.refreshAll() }
            }
            #endif
            return
        }
        if case .aiAssistant = selection {
            mode = .aiAssistant
            return
        }
        if case .oa(let dest) = selection {
            mode = .oa(dest)
            return
        }
        if case .oaWorkbench(let item) = selection {
            mode = .oaWorkbench(item)
            return
        }
        if case .xg(let dest) = selection {
            mode = .xg(dest)
            return
        }
        if case .xgApp(let title, let mod) = selection {
            mode = .xgApp(title: title, module: mod)
            return
        }
        if case .shortcut(let s) = selection {
            switch s {
            case .home: mode = .home
            case .timetable: mode = .module(.timetable, path: "/jskb/jskb_list.do")
            case .lookup: mode = .module(.lookup(.teacher), path: "/kbcx/kbxx_teacher")
            case .weeks: mode = .module(.weeks, path: "/jxzl/jxzl_query")
            case .reschedule: mode = .module(.reschedule, path: "/kbxx/jstksqcx_sd")
            case .attendance: mode = .module(.attendance, path: "/kqgl/kqglfind.do")
            }
            return
        }
        guard let item = selectedItem else {
            mode = .home
            return
        }
        let path = item.path

        if let route = ModuleRoute.resolve(for: path) {
            mode = .module(route, path: path)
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

    private func groupIcon(for name: String) -> String { ModuleRoute.groupIcon(for: name) }
    private func groupTint(for name: String) -> Color { ModuleRoute.groupTint(for: name) }
    private func icon(for item: MenuItem) -> String { ModuleRoute.itemIcon(for: item) }
}
