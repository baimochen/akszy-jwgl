import SwiftUI

/// iOS 教务全部功能大厅（8 大分组原生 insetGrouped List + 搜索 + 59 项专属路由 Push 下钻 + 网页兜底）
struct IOSModulesHubView: View {
    @ObservedObject var store: AppStore
    @ObservedObject var oaStore: OAStore
    @ObservedObject var xgStore: XGStore
    @Binding var deepLinkPath: String?

    enum Destination: Hashable {
        case dedicated(title: String, route: ModuleRoute, path: String)
        case web(title: String, path: String)
        case oa(OADestination)
        case xg(XGDestination)
    }

    @State private var navPath: [Destination] = []
    @State private var searchText = ""
    @State private var nativePageSheet: NativeSheetPayload?
    @State private var loadingGeneric = false

    struct NativeSheetPayload: Identifiable {
        let id = UUID()
        let title: String
        let page: ParsedPage
    }

    private var filteredGroups: [MenuGroup] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return store.groups }
        return store.groups.compactMap { g in
            let hits = g.items.filter { $0.name.lowercased().contains(q) || $0.path.lowercased().contains(q) }
            return hits.isEmpty ? nil : MenuGroup(name: g.name, items: hits)
        }
    }

    var body: some View {
        NavigationStack(path: $navPath) {
            Group {
                if store.groups.isEmpty {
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
                } else {
                    List {
                        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Section {
                                ForEach(OADestination.allCases) { dest in
                                    Button {
                                        navPath.append(.oa(dest))
                                    } label: {
                                        oaRow(dest)
                                    }
                                    .buttonStyle(.plain)
                                }
                            } header: {
                                Label("办公 OA（泛微）", systemImage: "briefcase.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.blue)
                            }

                            Section {
                                ForEach(XGDestination.allCases) { dest in
                                    Button {
                                        navPath.append(.xg(dest))
                                    } label: {
                                        hubSpecialRow(title: dest.rawValue, icon: dest.icon, tint: dest.tint, badge: "学工")
                                    }
                                    .buttonStyle(.plain)
                                }
                            } header: {
                                Label("移动学工（联奕）", systemImage: "graduationcap.fill")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.indigo)
                            }
                        }
                        ForEach(filteredGroups) { group in
                            Section {
                                ForEach(group.items) { item in
                                    Button {
                                        openItem(title: item.name, path: item.path)
                                    } label: {
                                        moduleRow(item: item, groupName: group.name)
                                    }
                                    .buttonStyle(.plain)
                                }
                            } header: {
                                Label(group.name, systemImage: ModuleRoute.groupIcon(for: group.name))
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(ModuleRoute.groupTint(for: group.name))
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("教务大厅")
            .searchable(text: $searchText, prompt: "搜索 60+ 项教务功能…")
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
                case .xg(let dest):
                    xgDestinationView(dest)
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
