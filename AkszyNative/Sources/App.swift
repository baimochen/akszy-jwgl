import SwiftUI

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
                        .frame(minWidth: 860, minHeight: 620)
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
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unifiedCompact)
    }
}
