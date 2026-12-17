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
    case oa(OADestination)
    case xg(XGDestination)
    case item(UUID)
}

enum DetailMode {
    case home
    case web
    case loading          // 先转圈，探测完再决定原生还是网页（避免闪一下网页）
    case module(ModuleRoute, path: String)
    case oa(OADestination)
    case xg(XGDestination)
    case nativePage(ParsedPage)
    case expired
}

struct ContentView: View {
    @EnvironmentObject var auth: Auth
    @StateObject private var store = AppStore()
    @StateObject private var oaStore = OAStore()
    @StateObject private var xgStore = XGStore()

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
        case .oa(let d): return d.rawValue
        case .xg(let d): return d.rawValue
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

                        Section {
                            ForEach([OADestination.workbench, .todo, .contacts, .messages]) { dest in
                                Label {
                                    Text(dest.rawValue)
                                        .font(AppFont.f(13.5, .medium))
                                } icon: {
                                    Image(systemName: dest.icon)
                                        .font(AppFont.f(13.5, .medium))
                                        .foregroundStyle(dest.tint)
                                }
                                .padding(.vertical, 2)
                                .tag(SidebarSelection.oa(dest))
                            }
                        } header: {
                            Text("办公 OA")
                                .font(AppFont.f(11.5, .semibold))
                                .foregroundStyle(.secondary)
                        }

                        Section {
                            ForEach([XGDestination.home, .affairs, .processCenter, .holiday, .studentStats, .contacts]) { dest in
                                Label {
                                    Text(dest.rawValue)
                                        .font(AppFont.f(13.5, .medium))
                                } icon: {
                                    Image(systemName: dest.icon)
                                        .font(AppFont.f(13.5, .medium))
                                        .foregroundStyle(dest.tint)
                                }
                                .padding(.vertical, 2)
                                .tag(SidebarSelection.xg(dest))
                            }
                        } header: {
                            Text("移动学工")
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
                        oaStore: oaStore,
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
                case .loading:
                    ProgressView("正在打开…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                case .module(let route, let srcPath):
                    ModuleDomainDestination(route: route, sourcePath: srcPath) { path in
                        openInWeb(path)
                    }
                case .oa(let dest):
                    OAMacDetailContainer(destination: dest, store: oaStore)
                case .xg(let dest):
                    XGMacDetailContainer(destination: dest, store: xgStore)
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
        if stripped.contains("grsz_xggrxx") { mode = .module(.profile(.account), path: path); return }
        if stripped.contains("queryjsxxjb") { mode = .module(.profile(.teacherDossier), path: path); return }
        openInWeb(path)
    }

    private func openInWeb(_ path: String) {
        mode = .web
        goTo = path
    }

    private func refresh(force: Bool) {
        if case .oa(let dest) = selection {
            mode = .oa(dest)
            return
        }
        if case .xg(let dest) = selection {
            mode = .xg(dest)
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
