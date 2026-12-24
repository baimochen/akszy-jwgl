import SwiftUI
#if os(macOS)
import AppKit

final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        OANotificationHelper.configure()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        OANotificationHelper.configure()
    }
}
#endif

#if os(macOS)
@main
enum AppLauncher {
    static func main() {
        let args = CommandLine.arguments
        if args.contains("--mcp") {
            MCPServer.runBlocking()
        } else if let aiIdx = args.firstIndex(of: "--ai") {
            let prompt = args.dropFirst(aiIdx + 1).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            if prompt.isEmpty {
                FileHandle.standardError.write(Data("用法: AkszyJW --ai \"你的问题\"\n".utf8))
                exit(2)
            }
            AIAssistantClient.runCLIBlocking(prompt: prompt)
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
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif

    private func applyFont() {
        let v = UserDefaults.standard.double(forKey: "fontScale")
        AppFont.scale = v > 0 ? v : 1.0
    }

    var body: some Scene {
        WindowGroup {
            let _ = applyFont()
            let _ = OANotificationHelper.configure()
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
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch auth.phase {
            case .booting:
                #if os(macOS)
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
                #else
                VStack(spacing: 14) {
                    IOSSchoolCrestIcon(size: 74)
                    ProgressView()
                        .controlSize(.regular)
                    Text("正在检查会话 Cookie…")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .padding(24)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background { IOSAuroraBackdrop() }
                #endif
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
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await auth.keepAliveIfNeeded() }
            }
        }
    }
}
