import SwiftUI

enum IOSTab: Hashable {
    case home
    case timetable
    case lookup
    case modules
    case settings
}

/// iOS 主框架：底部原生浮层液态玻璃 TabView（整合教务与泛微办公 OA）
struct IOSTabRootView: View {
    @EnvironmentObject var auth: Auth
    @StateObject private var store = AppStore()
    @StateObject private var oaStore = OAStore()
    @StateObject private var xgStore = XGStore()
    @StateObject private var shortcutStore = CustomShortcutStore()

    @State private var tab: IOSTab = .home
    @State private var requestedLookupKind: LookupKind = .teacher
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
                    requestedLookupKind = kind
                    tab = .lookup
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

            IOSTimetableView()
                .tabItem {
                    Label("课表", systemImage: "calendar")
                }
                .tag(IOSTab.timetable)

            IOSLookupView(initialKind: requestedLookupKind)
                .tabItem {
                    Label("查课表", systemImage: "magnifyingglass")
                }
                .tag(IOSTab.lookup)

            IOSModulesHubView(store: store, oaStore: oaStore, xgStore: xgStore, shortcutStore: shortcutStore, deepLinkPath: $requestedModulePath)
                .tabItem {
                    Label("教务", systemImage: "square.grid.2x2.fill")
                }
                .tag(IOSTab.modules)

            IOSSettingsView()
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
        }
        .onChange(of: auth.activeUsername) { _, _ in
            store.loadedMenu = false
            oaStore.reset()
            xgStore.reset()
            Task { await store.loadMenuNatively() }
        }
    }
}
