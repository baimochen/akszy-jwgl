import SwiftUI

/// iOS 教务全部功能大厅（8 大分组原生 insetGrouped List + 搜索 + 59 项专属路由 Push 下钻 + 网页兜底）
struct IOSModulesHubView: View {
    @ObservedObject var store: AppStore
    @ObservedObject var oaStore: OAStore
    @ObservedObject var xgStore: XGStore
    @ObservedObject var shortcutStore: CustomShortcutStore
    @Binding var deepLinkPath: String?

    enum Destination: Hashable {
        case dedicated(title: String, route: ModuleRoute, path: String)
        case web(title: String, path: String)
        case oa(OADestination)
        case oaItem(OAWorkbenchItem)
        case xg(XGDestination)
        case xgApp(title: String, module: XGNativeModule)
    }

    @State private var navPath: [Destination] = []
    @State private var searchText = ""
    @AppStorage(MenuSectionFold.storageKey) private var expandedRaw = ""
    @State private var nativePageSheet: NativeSheetPayload?
    @State private var selectedGroupSheet: MenuGroup?
    @State private var showShortcutEditor = false
    @State private var loadingGeneric = false

    struct NativeSheetPayload: Identifiable {
        let id = UUID()
        let title: String
        let page: ParsedPage
    }

    private var trimmedSearch: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearching: Bool { !trimmedSearch.isEmpty }

    private var expandedSections: Set<String> {
        MenuSectionFold.decode(expandedRaw)
    }

    private func isExpanded(_ sectionName: String) -> Bool {
        isSearching || expandedSections.contains(sectionName)
    }

    private func toggleSection(_ sectionName: String) {
        var next = expandedSections
        if next.contains(sectionName) {
            next.remove(sectionName)
        } else {
            next.insert(sectionName)
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            expandedRaw = MenuSectionFold.encode(next)
        }
    }

    private var filteredOADestinations: [OADestination] {
        guard isSearching else { return OADestination.allCases }
        return OADestination.allCases.filter {
            FuzzySearch.matches(trimmedSearch, in: [$0.rawValue, "办公 OA", "oa"])
        }
    }

    private var filteredOAExtraItems: [OAWorkbenchItem] {
        guard isSearching else { return [] }
        let existing = Set(OADestination.allCases.map(\.rawValue))
        return OAWorkbenchItem.allItems.filter {
            !existing.contains($0.title) && FuzzySearch.matches(trimmedSearch, in: [$0.title, "办公 OA", "oa", "工作台"])
        }
    }

    private var filteredXGDestinations: [XGDestination] {
        guard isSearching else { return XGDestination.allCases }
        return XGDestination.allCases.filter {
            FuzzySearch.matches(trimmedSearch, in: [$0.rawValue, "移动学工", "学工", "xg"])
        }
    }

    private var allXGSearchableApps: [(title: String, category: String, module: XGNativeModule)] {
        var seen = Set(XGDestination.allCases.map(\.rawValue))
        var out: [(String, String, XGNativeModule)] = []
        let dynamic = xgStore.appCategories.flatMap { cat in
            cat.items.map { ($0.name, cat.name, XGIconMapper.resolveModule(name: $0.name, route: $0.route)) }
        }
        let defaults: [(String, String, XGNativeModule)] = [
            ("请假统计", "移动学工", .holidayStats),
            ("学生信息采集", "移动学工", .studentCollect),
            ("公寓管理", "移动学工", .apartment),
            ("通知公告", "移动学工", .notices),
        ]
        for entry in dynamic + defaults {
            if seen.insert(entry.0).inserted {
                out.append(entry)
            }
        }
        return out
    }

    private var filteredXGExtraApps: [(title: String, category: String, module: XGNativeModule)] {
        guard isSearching else { return [] }
        return allXGSearchableApps.filter {
            FuzzySearch.matches(trimmedSearch, in: [$0.title, $0.category, "移动学工", "学工", "xg"])
        }
    }

    private var filteredGroups: [MenuGroup] {
        guard isSearching else { return store.groups }
        return store.groups.compactMap { g in
            let hits = g.items.filter { FuzzySearch.matches(trimmedSearch, in: [$0.name, g.name, $0.path]) }
            return hits.isEmpty ? nil : MenuGroup(name: g.name, items: hits)
        }
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            Group {
                if store.groups.isEmpty && !isSearching {
                    ContentUnavailableView {
                        Label("正在加载教务功能目录", systemImage: "square.grid.2x2")
                    } description: {
                        Text("下拉刷新或点击重新获取后台菜单")
                    } actions: {
                        Button("重新加载") {
                            Task { await store.loadMenuNatively() }
                        }
                        .liquidGlassProminentButton()
                    }
                } else if isSearching && filteredOADestinations.isEmpty && filteredOAExtraItems.isEmpty
                            && filteredXGDestinations.isEmpty && filteredXGExtraApps.isEmpty && filteredGroups.isEmpty {
                    ContentUnavailableView.search(text: searchText)
                } else {
                    List {
                        if !isSearching {
                            Section {
                                hubShortcutsBento
                                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                                    .listRowBackground(Color.clear)
                            } header: {
                                HStack {
                                    Text("常用功能")
                                        .font(.footnote.weight(.semibold))
                                    Spacer()
                                    Button {
                                        showShortcutEditor = true
                                    } label: {
                                        Label("自定义 (\(shortcutStore.items.count))", systemImage: "slider.horizontal.3")
                                            .font(.caption.weight(.medium))
                                    }
                                    .textCase(nil)
                                }
                            }

                            Section {
                                hubPlatformBento
                                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                                    .listRowBackground(Color.clear)
                            } header: {
                                Text("校务平台")
                                    .font(.footnote.weight(.semibold))
                            }

                            if !store.groups.isEmpty {
                                Section {
                                    hubAcademicBentoGrid
                                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                                        .listRowBackground(Color.clear)
                                } header: {
                                    Text("教务板块概览")
                                        .font(.footnote.weight(.semibold))
                                }
                            }
                        }

                        let oaCount = filteredOADestinations.count + filteredOAExtraItems.count
                        if oaCount > 0 {
                            Section {
                                if isExpanded("办公 OA") {
                                    ForEach(filteredOADestinations) { dest in
                                        Button {
                                            navPath.append(.oa(dest))
                                        } label: {
                                            oaRow(dest)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    ForEach(filteredOAExtraItems) { item in
                                        Button {
                                            navPath.append(.oaItem(item))
                                        } label: {
                                            hubSpecialRow(title: item.title, icon: item.icon, tint: item.tint, badge: "OA")
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            } header: {
                                collapsibleHeader(title: "办公 OA", icon: "briefcase.fill", tint: .blue, count: oaCount)
                            }
                        }

                        let xgCount = filteredXGDestinations.count + filteredXGExtraApps.count
                        if xgCount > 0 {
                            Section {
                                if isExpanded("移动学工") {
                                    ForEach(filteredXGDestinations) { dest in
                                        Button {
                                            navPath.append(.xg(dest))
                                        } label: {
                                            hubSpecialRow(title: dest.rawValue, icon: dest.icon, tint: dest.tint, badge: "学工")
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    ForEach(filteredXGExtraApps, id: \.title) { app in
                                        Button {
                                            navPath.append(.xgApp(title: app.title, module: app.module))
                                        } label: {
                                            hubSpecialRow(
                                                title: app.title,
                                                icon: XGIconMapper.icon(for: app.title),
                                                tint: XGIconMapper.tint(for: app.title),
                                                badge: "学工"
                                            )
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            } header: {
                                collapsibleHeader(title: "移动学工", icon: "graduationcap.fill", tint: .indigo, count: xgCount)
                            }
                        }

                        ForEach(filteredGroups) { group in
                            Section {
                                if isExpanded(group.name) {
                                    ForEach(group.items) { item in
                                        Button {
                                            openItem(title: item.name, path: item.path)
                                        } label: {
                                            moduleRow(item: item, groupName: group.name)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                            } header: {
                                collapsibleHeader(
                                    title: group.name,
                                    icon: ModuleRoute.groupIcon(for: group.name),
                                    tint: ModuleRoute.groupTint(for: group.name),
                                    count: group.items.count
                                )
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("教务大厅")
            .searchable(text: $searchText, prompt: "模糊搜索全部功能（教务 / OA / 学工）…")
            .refreshable {
                await store.loadMenuNatively()
            }
            .overlay {
                if loadingGeneric {
                    ProgressView("正在加载页面…")
                        .padding(18)
                        .liquidGlassCard(cornerRadius: 16)
                }
            }
            .navigationDestination(for: Destination.self) { dest in
                switch dest {
                case .dedicated(let title, let route, let path):
                    ModuleDomainDestination(route: route, sourcePath: path) { webPath in
                        navPath.append(.web(title: title, path: webPath))
                    }
                    .navigationTitle(title)
                    .navigationBarTitleDisplayMode(.inline)
                case .web(let title, let path):
                    IOSWebContainerView(store: store, title: title, path: path)
                case .oa(let dest):
                    oaDestinationView(dest)
                case .oaItem(let item):
                    OAModuleDetailView(title: item.title, route: item.route, store: oaStore)
                case .xg(let dest):
                    xgDestinationView(dest)
                case .xgApp(let title, let module):
                    XGModuleDetailView(title: title, module: module, store: xgStore)
                }
            }
            .sheet(item: $nativePageSheet) { payload in
                NavigationStack {
                    NativePageView(initialTitle: payload.title, initialPage: payload.page) { webPath in
                        nativePageSheet = nil
                        navPath.append(.web(title: payload.title, path: webPath))
                    }
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { nativePageSheet = nil }
                        }
                    }
                }
            }
            .sheet(item: $selectedGroupSheet) { grp in
                NavigationStack {
                    List {
                        ForEach(grp.items) { item in
                            Button {
                                selectedGroupSheet = nil
                                openItem(title: item.name, path: item.path)
                            } label: {
                                moduleRow(item: item, groupName: grp.name)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listStyle(.insetGrouped)
                    .navigationTitle(grp.name)
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("关闭") { selectedGroupSheet = nil }
                        }
                    }
                }
            }
            .sheet(isPresented: $showShortcutEditor) {
                QuickShortcutsEditorSheet(
                    shortcutStore: shortcutStore,
                    groups: store.groups,
                    xgCategories: xgStore.appCategories
                )
            }
            .onChange(of: deepLinkPath) { _, path in
                guard let path else { return }
                deepLinkPath = nil
                let title = store.groups
                    .flatMap(\.items)
                    .first(where: { path.contains($0.path) || $0.path.contains(path) })?
                    .name ?? "教务功能"
                openItem(title: title, path: path)
            }
        }
    }

    private var hubShortcutsBento: some View {
        let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
        return Group {
            if shortcutStore.items.isEmpty {
                Button {
                    showShortcutEditor = true
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(Color.accentColor)
                        Text("点击自定义常用功能入口（可放任意数量）")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                    .padding(14)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            } else {
                LazyVGrid(columns: cols, spacing: 10) {
                    ForEach(shortcutStore.items) { sc in
                        Button {
                            openCustomShortcut(sc)
                        } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                    .fill(sc.color.opacity(0.14))
                                    .frame(width: 40, height: 40)
                                    .overlay {
                                        Image(systemName: sc.icon)
                                            .font(.system(size: 17, weight: .semibold))
                                            .foregroundStyle(sc.color)
                                    }
                                Text(sc.title)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 4)
                            .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var hubPlatformBento: some View {
        let oaTodo = oaStore.flowCounts["1"] ?? 0
        let xgTodo = xgStore.audit.todoCount
        return HStack(spacing: 10) {
            Button {
                navPath.append(.oa(.workbench))
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "briefcase.fill")
                            .foregroundStyle(.blue)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Text("办公 OA")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(oaTodo > 0 ? "待办 \(oaTodo) 项" : "工作台 · 通讯录 · 消息")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.blue.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            Button {
                navPath.append(.xg(.home))
            } label: {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Image(systemName: "graduationcap.fill")
                            .foregroundStyle(.indigo)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                    Text("移动学工")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text(xgTodo > 0 ? "待办 \(xgTodo) 项" : "学工首页 · 请假 · 统计")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.indigo.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    private var hubAcademicBentoGrid: some View {
        let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: cols, spacing: 10) {
            ForEach(store.groups) { grp in
                let tint = ModuleRoute.groupTint(for: grp.name)
                let preview = grp.items.prefix(3).map(\.name).joined(separator: " · ")
                Button {
                    selectedGroupSheet = grp
                } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: ModuleRoute.groupIcon(for: grp.name))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(tint)
                                .frame(width: 28, height: 28)
                                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            Spacer()
                            Text("\(grp.items.count)")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(tint)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(tint.opacity(0.12), in: Capsule())
                        }
                        Text(grp.name)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(preview)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
                    .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func openCustomShortcut(_ sc: CustomShortcutItem) {
        switch sc.kind {
        case .timetable:
            openItem(title: "我的课表", path: "/jsxsd/jskb/jskb_list.do")
        case .lookup:
            let kind = LookupKind(rawValue: sc.target) ?? .teacher
            navPath.append(.dedicated(title: sc.title, route: .lookup(kind), path: ""))
        case .academicPath:
            openItem(title: sc.title, path: sc.target)
        case .oaDest:
            navPath.append(.oa(OADestination(rawValue: sc.target) ?? .workbench))
        case .oaItem:
            if let item = OAWorkbenchItem.allItems.first(where: { $0.id == sc.target }) {
                navPath.append(.oaItem(item))
            } else {
                navPath.append(.oa(.workbench))
            }
        case .xgDest:
            navPath.append(.xg(XGDestination(rawValue: sc.target) ?? .home))
        case .xgApp:
            let parts = sc.target.split(separator: "|", maxSplits: 1).map(String.init)
            let name = parts.first ?? sc.title
            let route = parts.count > 1 ? parts[1] : "#/index"
            navPath.append(.xgApp(title: name, module: XGIconMapper.resolveModule(name: name, route: route)))
        }
    }

    private func collapsibleHeader(title: String, icon: String, tint: Color, count: Int) -> some View {
        let open = isExpanded(title)
        return Button {
            toggleSection(title)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(tint)
                Spacer()
                Text("\(count)")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(Color.secondary.opacity(0.14), in: Capsule())
                Image(systemName: open ? "chevron.down" : "chevron.right")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .textCase(nil)
    }

    private func moduleRow(item: MenuItem, groupName: String) -> some View {
        let isDedicated = ModuleRoute.resolve(for: item.path) != nil
        let tint = ModuleRoute.groupTint(for: groupName)

        return HStack(spacing: 12) {
            Image(systemName: ModuleRoute.itemIcon(for: item))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Text(item.name)
                .font(.body)
                .foregroundStyle(.primary)

            Spacer()

            Text(isDedicated ? "原生" : "通用")
                .font(.caption2.weight(.medium))
                .foregroundStyle(isDedicated ? tint : .secondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(
                    (isDedicated ? tint : Color.secondary).opacity(0.12),
                    in: Capsule()
                )

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }

    private func oaRow(_ dest: OADestination) -> some View {
        hubSpecialRow(title: dest.rawValue, icon: dest.icon, tint: dest.tint, badge: "OA")
    }

    private func hubSpecialRow(title: String, icon: String, tint: Color, badge: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 30, height: 30)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8, style: .continuous))

            Text(title)
                .font(.body)
                .foregroundStyle(.primary)

            Spacer()

            Text(badge)
                .font(.caption2.weight(.medium))
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(tint.opacity(0.12), in: Capsule())

            Image(systemName: "chevron.right")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private func xgDestinationView(_ dest: XGDestination) -> some View {
        switch dest {
        case .home:
            IOSXGHubView(store: xgStore, initialSegment: .home)
        case .affairs:
            IOSXGHubView(store: xgStore, initialSegment: .affairs)
        case .processCenter:
            XGModuleDetailView(title: "事务中心", module: .processCenter(initialTab: 0), store: xgStore)
        case .holiday:
            XGModuleDetailView(title: "请假管理", module: .holidayManage, store: xgStore)
        case .studentStats:
            XGModuleDetailView(title: "学生信息统计", module: .studentStats, store: xgStore)
        case .contacts:
            XGContactsView(store: xgStore)
                .navigationTitle("学院通讯录")
        }
    }

    @ViewBuilder
    private func oaDestinationView(_ dest: OADestination) -> some View {
        switch dest {
        case .workbench:
            IOSOAHubView(store: oaStore, initialSegment: .workbench)
        case .todo:
            OAModuleDetailView(title: "待办事宜", route: .workflow(.doing), store: oaStore)
        case .contacts:
            OAContactsView(store: oaStore)
                .navigationTitle("单位通讯录")
        case .myDepartment:
            OAMyDepartmentView(store: oaStore)
        case .orgTree:
            OAOrgTreeView(store: oaStore)
        case .messages:
            OAMessagesView(store: oaStore) {
                navPath.append(.oa(.todo))
            }
            .navigationTitle("OA 消息")
        }
    }

    private func openItem(title: String, path: String) {
        if let route = ModuleRoute.resolve(for: path) {
            navPath.append(.dedicated(title: title, route: route, path: path))
            return
        }

        Task {
            loadingGeneric = true
            defer { loadingGeneric = false }
            do {
                let html = try await Net.get(path)
                let parsed = HTMLFormParser.parsePage(html, path: path)
                if parsed.hasNativeContent && !parsed.isIllegalAccessPage {
                    nativePageSheet = NativeSheetPayload(title: title, page: parsed)
                } else {
                    navPath.append(.web(title: title, path: path))
                }
            } catch {
                navPath.append(.web(title: title, path: path))
            }
        }
    }
}

private struct IOSWebContainerView: View {
    @ObservedObject var store: AppStore
    let title: String
    let path: String
    @State private var target: String?

    var body: some View {
        WebView(store: store, goTo: $target)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if let url = AppStore.absURL(path) {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            PlatformActions.openURL(url)
                        } label: {
                            Image(systemName: "safari")
                        }
                    }
                }
            }
            .onAppear {
                target = path
            }
    }
}
