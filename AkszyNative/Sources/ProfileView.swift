import SwiftUI

/// 个人信息与教师基础档案页（整合 grsz_xggrxx.do 与 queryjsxxjb.do，只读展示 + 一键复制/导出）
struct ProfileView: View {
    enum Mode {
        case account
        case teacherDossier
    }

    @EnvironmentObject var auth: Auth
    var mode: Mode = .account
    @State private var items: [(String, String)] = []
    @State private var fellBackToAccount = false
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var copiedKey: String? = nil
    @State private var exportMsg = ""
    @State private var showExportMsg = false
    var onOpenWeb: () -> Void = {}

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 12) {
                    Text(mode == .teacherDossier ? "教师信息档案" : "个人信息")
                        .font(AppFont.f(20, .bold))
                    Spacer()
                    headerButtons
                }
                VStack(alignment: .leading, spacing: 8) {
                    Text(mode == .teacherDossier ? "教师信息档案" : "个人信息")
                        .font(AppFont.f(20, .bold))
                    ScrollView(.horizontal, showsIndicators: false) {
                        headerButtons
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            if fellBackToAccount {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill").foregroundStyle(.orange)
                    Text("未在教务端检测到完整教师基础档案表，当前暂以账号摘要信息代替显示。")
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 20)
            }

            if loading {
                Spacer(); ProgressView("正在读取…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "person.crop.circle.badge.exclamationmark").font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await load() } }
                        if sessionExpired {
                            Button("重新登录") { auth.logout() }.buttonStyle(.borderedProminent)
                        }
                    }
                }.frame(maxWidth: .infinity)
                Spacer()
            } else if items.isEmpty {
                Spacer()
                Text("没读到个人信息").font(AppFont.f(13)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.offset) { idx, pair in
                            #if os(iOS)
                            HStack(spacing: 10) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(pair.0)
                                        .font(AppFont.f(11, .medium))
                                        .foregroundStyle(.secondary)
                                    Text(pair.1)
                                        .font(AppFont.f(13.5))
                                        .textSelection(.enabled)
                                }
                                Spacer(minLength: 6)
                                Button {
                                    PlatformPasteboard.copy(pair.1)
                                    copiedKey = pair.0
                                } label: {
                                    Image(systemName: copiedKey == pair.0 ? "checkmark" : "doc.on.doc")
                                        .font(AppFont.f(12))
                                        .foregroundStyle(copiedKey == pair.0 ? .green : .secondary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 10)
                            #else
                            HStack(spacing: 14) {
                                Text(pair.0)
                                    .font(AppFont.f(12, .semibold))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 120, alignment: .trailing)
                                Text(pair.1)
                                    .font(AppFont.f(13))
                                    .textSelection(.enabled)
                                Spacer()
                                Button {
                                    PlatformPasteboard.copy(pair.1)
                                    copiedKey = pair.0
                                } label: {
                                    Image(systemName: copiedKey == pair.0 ? "checkmark" : "doc.on.doc")
                                        .font(AppFont.f(11))
                                        .foregroundStyle(copiedKey == pair.0 ? .green : .secondary)
                                }
                                .buttonStyle(.plain)
                                .desktopHelp("复制此项")
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            #endif
                            if idx < items.count - 1 { Divider() }
                        }
                    }
                    .background(PlatformColor.cardBg.opacity(0.65),
                                in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await load() }
        .onChange(of: mode) { _, _ in Task { await load() } }
        .alert(exportMsg, isPresented: $showExportMsg) { Button("好") {} }
    }

    private var headerButtons: some View {
        HStack(spacing: 8) {
            if !items.isEmpty {
                Button { exportCSV() } label: {
                    Label("导出 CSV", systemImage: "tablecells")
                }
                .buttonStyle(.bordered)
            }
            Button { onOpenWeb() } label: {
                Label("网页模式", systemImage: "globe")
            }
            .buttonStyle(.bordered)
            Button { Task { await load() } } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
        }
    }

    private func exportCSV() {
        let esc: (String) -> String = { "\"\($0.replacingOccurrences(of: "\"", with: "\"\""))\"" }
        let csv = "\u{FEFF}\"字段\",\"值\"\r\n" + items.map { "\(esc($0.0)),\(esc($0.1))" }.joined(separator: "\r\n")
        if let url = Export.save(csv, suggested: mode == .teacherDossier ? "教师信息档案.csv" : "个人信息.csv") {
            exportMsg = "已导出 \(url.lastPathComponent)"
            showExportMsg = true
            PlatformActions.revealOrShareFile(url)
        }
    }

    private func load() async {
        loading = true
        error = nil
        sessionExpired = false
        fellBackToAccount = false
        defer { loading = false }
        do {
            var pairs: [(String, String)] = []
            if mode == .teacherDossier {
                let html = try await Net.get("/jsxsd/jsxx/queryjsxxjb.do")
                pairs = parseDossierTable(html)
            }
            if pairs.isEmpty {
                if mode == .teacherDossier { fellBackToAccount = true }
                let html = try await Net.get("/jsxsd/grsz/grsz_xggrxx.do")
                pairs = parseAccountProfile(html)
            }
            items = pairs
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "读取失败：\(error.localizedDescription)"
        }
    }

    private func parseAccountProfile(_ html: String) -> [(String, String)] {
        var map: [String: String] = [:]
        var order: [String] = []
        for m in HTMLTable.groupMatches("<input[^>]*name=[\"']([^\"']+)[\"'][^>]*value=[\"']([^\"']*)[\"']", html) {
            guard m.count >= 3 else { continue }
            let key = m[1]
            let val = HTMLTable.decodeEntities(m[2]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !val.isEmpty, key != "pageSize", map[key] == nil {
                map[key] = val
                order.append(key)
            }
        }
        let flat = HTMLTable.strip(html)
        for (k, lbl) in [("zjftxt", "总积分"), ("kyjftxt", "可用积分")] where map[k] == nil {
            if let m = HTMLTable.groupMatches("\(lbl)\\s*[:：]\\s*([0-9.]+)", flat).first, m.count > 1 {
                map[k] = m[1]
                order.append(k)
            }
        }
        let labels: [String: String] = [
            "account": "登录帐号",
            "realName": "姓名",
            "zjftxt": "总积分",
            "kyjftxt": "可用积分",
        ]
        return order.compactMap { k in
            guard let v = map[k] else { return nil }
            return (labels[k] ?? k, v)
        }
    }

    private func parseDossierTable(_ html: String) -> [(String, String)] {
        guard let block = HTMLTable.wholeMatches("<table[^>]*class=[\"']?no_border_table[\"']?[^>]*>[\\s\\S]*?</table>", html).first else {
            return []
        }
        var out: [(String, String)] = []
        var seen = Set<String>()
        for tr in HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", block) where tr.count > 1 {
            let tds = HTMLTable.groupMatches("<td[^>]*>([\\s\\S]*?)</td>", tr[1])
                .map { HTMLTable.strip($0.count > 1 ? $0[1] : "").replacingOccurrences(of: "*", with: "").trimmingCharacters(in: .whitespaces) }
            var i = 0
            while i + 1 < tds.count {
                let kRaw = tds[i]
                if kRaw.hasSuffix("：") || kRaw.hasSuffix(":") {
                    let key = String(kRaw.dropLast()).trimmingCharacters(in: .whitespaces)
                    let val = tds[i + 1].trimmingCharacters(in: .whitespaces)
                    if !key.isEmpty && !val.isEmpty && !seen.contains(key) {
                        seen.insert(key)
                        out.append((key, val))
                    }
                    i += 2
                } else {
                    i += 1
                }
            }
        }
        return out
    }
}
