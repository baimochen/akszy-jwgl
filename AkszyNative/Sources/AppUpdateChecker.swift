import Foundation
import SwiftUI

#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// 全局安全解锁状态（与隐藏口令解锁状态同步：5 次点击工作台 + 输入倒序工号后临时开启写操作提交）
@MainActor
final class AppSafetyUnlock: ObservableObject {
    static let shared = AppSafetyUnlock()
    @Published var isUnlocked: Bool = false

    private init() {}
}

struct AppReleaseInfo: Identifiable {
    let tagName: String
    let version: String
    let notes: String
    let releasePageURL: URL
    let downloadURL: URL
    var id: String { tagName }
}

@MainActor
final class AppUpdateChecker: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate(current: String)
        case available(tag: String, notes: String, downloadURL: String, pageURL: String)
        case failed(String)
    }

    @Published var status: Status = .idle
    static let currentVersion: String = {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0.0"
    }()
    static let currentBuild: String = {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
    }()
    private static let latestAPI = URL(string: "https://api.github.com/repos/baimochen/akszy-jwgl/releases/latest")!

    func check() async {
        status = .checking
        do {
            var req = URLRequest(url: Self.latestAPI)
            req.timeoutInterval = 15
            req.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
            req.setValue("AkszyJW/\(Self.currentVersion)", forHTTPHeaderField: "User-Agent")

            let (data, resp) = try await URLSession.shared.data(for: req)
            guard let http = resp as? HTTPURLResponse, http.statusCode == 200 else {
                let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
                status = .failed("查询失败（HTTP \(code)）")
                return
            }
            guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let tag = json["tag_name"] as? String, !tag.isEmpty else {
                status = .failed("响应格式异常")
                return
            }
            let latestVer = tag.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: #"^[vV]"#, with: "", options: .regularExpression)
            let notes = (json["body"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let pageURL = (json["html_url"] as? String) ?? "https://github.com/baimochen/akszy-jwgl/releases/latest"

            var matchedAssetURL: String?
            #if os(macOS)
            let wantedExt = ".zip"
            #else
            let wantedExt = ".ipa"
            #endif
            if let assets = json["assets"] as? [[String: Any]] {
                for a in assets {
                    let name = (a["name"] as? String ?? "").lowercased()
                    if name.hasSuffix(wantedExt), let u = a["browser_download_url"] as? String {
                        matchedAssetURL = u
                        break
                    }
                }
            }

            if Self.isNewer(remote: latestVer, local: Self.currentVersion) {
                status = .available(
                    tag: tag,
                    notes: notes,
                    downloadURL: matchedAssetURL ?? pageURL,
                    pageURL: pageURL
                )
            } else {
                status = .upToDate(current: Self.currentVersion)
            }
        } catch {
            status = .failed("检查失败：\(error.localizedDescription)")
        }
    }

    static func isNewer(remote: String, local: String) -> Bool {
        let rParts = remote.split(separator: ".").map { Int($0) ?? 0 }
        let lParts = local.split(separator: ".").map { Int($0) ?? 0 }
        let count = max(rParts.count, lParts.count)
        for i in 0..<count {
            let rv = i < rParts.count ? rParts[i] : 0
            let lv = i < lParts.count ? lParts[i] : 0
            if rv != lv { return rv > lv }
        }
        return false
    }

    static func openURL(_ urlString: String) {
        guard let url = URL(string: urlString),
              url.scheme?.lowercased() == "https" else { return }
        #if os(macOS)
        NSWorkspace.shared.open(url)
        #else
        UIApplication.shared.open(url)
        #endif
    }
}

struct AppUpdateCheckRow: View {
    @StateObject private var checker = AppUpdateChecker()
    @State private var showNotesAlert = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Button {
                    Task { await checker.check() }
                } label: {
                    HStack(spacing: 6) {
                        if case .checking = checker.status {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.triangle.2.circlepath.circle")
                        }
                        Text("检查新版本")
                    }
                }
                .disabled(checker.status == .checking)

                Spacer()

                Text("当前 v\(AppUpdateChecker.currentVersion) (\(AppUpdateChecker.currentBuild))")
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }

            switch checker.status {
            case .idle:
                EmptyView()
            case .checking:
                Text("正在查询 GitHub Releases…")
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
            case .upToDate(let current):
                Label("当前已是最新版本（v\(current)）", systemImage: "checkmark.circle.fill")
                    .font(AppFont.f(11))
                    .foregroundStyle(.green)
            case .available(let tag, let notes, let downloadURL, _):
                VStack(alignment: .leading, spacing: 4) {
                    Label("发现新版本 \(tag)", systemImage: "sparkles")
                        .font(AppFont.f(12, .semibold))
                        .foregroundStyle(Color.accentColor)
                    if !notes.isEmpty {
                        Text(notes)
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                            .lineLimit(4)
                    }
                    HStack(spacing: 10) {
                        Button("下载新版本") {
                            AppUpdateChecker.openURL(downloadURL)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)

                        if !notes.isEmpty {
                            Button("查看说明") { showNotesAlert = true }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                    }
                    .alert("新版本 \(tag) 更新说明", isPresented: $showNotesAlert) {
                        Button("前往下载") { AppUpdateChecker.openURL(downloadURL) }
                        Button("关闭", role: .cancel) {}
                    } message: {
                        Text(notes)
                    }
                }
            case .failed(let msg):
                Text(msg)
                    .font(AppFont.f(11))
                    .foregroundStyle(.red)
            }
        }
    }
}
