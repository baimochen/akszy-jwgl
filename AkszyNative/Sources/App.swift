import SwiftUI

#if os(macOS)
@main
enum AppLauncher {
    static func main() {
        if CommandLine.arguments.contains("--mcp") {
            MCPServer.runBlocking()
        } else {
            AkszyApp.main()
        }
    }
}
#endif

#if !os(macOS)
@main
#endif
struct AkszyApp: App {
    private func applyFont() {
        let v = UserDefaults.standard.double(forKey: "fontScale")
        AppFont.scale = v > 0 ? v : 1.0
    }

    var body: some Scene {
        WindowGroup {
            let _ = applyFont()
            AppRootView()
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact)
        #endif
    }
}

private struct AppRootView: View {
    @StateObject private var auth = Auth()

    var body: some View {
        Group {
            switch auth.phase {
            case .booting:
                VStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.large)
                    Text("正在检查登录状态…")
                        .font(AppFont.f(13))
                        .foregroundStyle(.secondary)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { LoginBackdrop() }
                .desktopMinFrame(width: 860, height: 620)
            case .login:
                #if os(macOS)
                LoginView().environmentObject(auth)
                #else
                IOSLoginView().environmentObject(auth)
                #endif
            case .ready:
                #if os(macOS)
                ContentView()
                    .environmentObject(auth)
                    .id(auth.sessionEpoch)
                #else
                IOSTabRootView()
                    .environmentObject(auth)
                    .id(auth.sessionEpoch)
                #endif
            }
        }
        .task { await auth.bootstrapOnce() }
    }
}
