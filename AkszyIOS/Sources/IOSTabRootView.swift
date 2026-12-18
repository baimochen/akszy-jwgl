import SwiftUI

enum IOSTab: Hashable {
    case home
    case oaChat
    case timetable
    case modules
    case settings
}

private struct LookupSheetPayload: Identifiable {
    let id = UUID()
    let kind: LookupKind
}

/// iOS 主框架：底部原生浮层液态玻璃 TabView（工作台 · OA 消息 · 课表 · 教务 · 我的）
struct IOSTabRootView: View {
    @EnvironmentObject var auth: Auth
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = AppStore()
    @StateObject private var oaStore = OAStore()
    @StateObject private var xgStore = XGStore()
    @StateObject private var shortcutStore = CustomShortcutStore()

    @State private var tab: IOSTab = .home
    @State private var lookupSheet: LookupSheetPayload?
    @State private var requestedModulePath: String?

    var body: some View {
        TabView(selection: $tab) {
            IOSHomeView(
                store: store,
                oaStore: oaStore,
                xgStore: xgStore,
                shortcutStore: shortcutStore,
                onSelectTab: { target in tab = target },
                onOpenLookup: { kind in
                    lookupSheet = LookupSheetPayload(kind: kind)
                },
                onOpenPath: { path in
                    if path.contains("jskb_list") {
                        tab = .timetable
                    } else {
                        requestedModulePath = path
                        tab = .modules
                    }
                }
            )
            .tabItem {
                Label("工作台", systemImage: "house.fill")
            }
            .tag(IOSTab.home)

            NavigationStack {
                OAChatWorkspaceView(store: oaStore)
            }
            .tabItem {
                Label("OA 消息", systemImage: "bubble.left.and.bubble.right.fill")
            }
            .badge(oaStore.unreadChatCount)
            .tag(IOSTab.oaChat)

            IOSTimetableView()
                .tabItem {
                    Label("课表", systemImage: "calendar")
                }
                .tag(IOSTab.timetable)

            IOSModulesHubView(store: store, oaStore: oaStore, xgStore: xgStore, shortcutStore: shortcutStore, deepLinkPath: $requestedModulePath)
                .tabItem {
                    Label("教务", systemImage: "square.grid.2x2.fill")
                }
                .tag(IOSTab.modules)

            IOSSettingsView(oaStore: oaStore)
                .tabItem {
                    Label("我的", systemImage: "person.crop.circle.fill")
                }
                .tag(IOSTab.settings)
        }
        .iosMinimizeTabBarOnScroll()
        .task {
            if !store.loadedMenu {
                await store.loadMenuNatively()
            }
            await oaStore.loadOverview()
        }
        .onChange(of: auth.activeUsername) { _, _ in
            store.loadedMenu = false
            oaStore.reset()
            xgStore.reset()
            Task {
                await store.loadMenuNatively()
                await oaStore.loadOverview()
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await oaStore.chat.handleAppBecameActive() }
            }
        }
        .sheet(item: $lookupSheet) { item in
            NavigationStack {
                IOSLookupView(initialKind: item.kind, embedded: true)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("完成") { lookupSheet = nil }
                        }
                    }
            }
        }
    }
}
