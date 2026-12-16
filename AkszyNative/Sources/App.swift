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
#else
@main
struct AkszyIOSApp: App {
    var body: some Scene { AkszyApp().body }
}
#endif

struct AkszyApp: App {
    private func applyFont() {
        let v = UserDefaults.standard.double(forKey: "fontScale")
        AppFont.scale = v > 0 ? v : 1.0
    }

    @StateObject private var auth = Auth()

    var body: some Scene {
        WindowGroup {
            let _ = applyFont()
            Group {
                switch auth.phase {
                case .booting:
                    ZStack { LoginBackdrop(); ProgressView() }
                        .desktopMinFrame(width: 860, height: 620)
                case .login:
                    LoginView().environmentObject(auth)
                case .ready:
                    ContentView()
                        .environmentObject(auth)
                        .id(auth.sessionEpoch)
                }
            }
            .task { await auth.bootstrapOnce() }
        }
        #if os(macOS)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact)
        #endif
    }
}
