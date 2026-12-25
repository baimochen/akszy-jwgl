import SwiftUI

/// 领域专属视图的共用安全与交互组件：
/// 1) 响应式标题栏（DomainHeaderBar）
/// 2) 写操作只读保护横幅（ReadOnlySafetyBanner）
/// 3) 只读下钻详情弹窗（RemoteDrilldownSheet：仅 GET 拉取详情，所有写入/申请表单锁定为只读参数预览）
/// 4) 级联筛选 + 自动查询视图引擎（DomainQueryView：支持前端 JS 隐藏的 fcenter 目标接口与级联下拉）

struct DrilldownTarget: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let path: String
    var readOnlyReason: String? = nil
}

struct DomainHeaderBar: View {
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    var busy: Bool = false
    var webPath: String? = nil
    var extraButtonTitle: String? = nil
    var extraButtonIcon: String? = nil
    var onExtraButton: (() -> Void)? = nil
    var onOpenWeb: ((String) -> Void)? = nil
    var onRefresh: () -> Void

    var body: some View {
        #if os(macOS)
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                titleCluster
                Spacer(minLength: 8)
                actionCluster
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    titleCluster
                    Spacer()
                }
                HStack(spacing: 8) {
                    actionCluster
                    Spacer()
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
        #else
        VStack(alignment: .leading, spacing: 8) {
            if !subtitle.isEmpty {
                Text(subtitle)
                    .font(AppFont.f(12))
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                actionCluster
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private var titleCluster: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(AppFont.f(15, .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(AppFont.f(19, .bold)).lineLimit(1)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var actionCluster: some View {
        HStack(spacing: 8) {
            if let extraButtonTitle, let onExtraButton {
                Button(action: onExtraButton) {
                    Label(extraButtonTitle, systemImage: extraButtonIcon ?? "doc.text.magnifyingglass")
                }
                .buttonStyle(.bordered)
            }
            if let webPath, let onOpenWeb {
                Button {
                    onOpenWeb(webPath)
                } label: {
                    Label("网页模式", systemImage: "globe")
                }
                .buttonStyle(.bordered)
            }
            Button(action: onRefresh) {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(busy)
        }
    }
}

struct ReadOnlySafetyBanner: View {
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    let message: String
    var unlockedMessage: String? = nil
    var onOpenWeb: (() -> Void)? = nil

    var body: some View {
        let isUnlocked = safetyUnlock.isUnlocked
        let activeTint: Color = isUnlocked ? .orange : .blue
        let activeIcon = isUnlocked ? "lock.open.fill" : "lock.shield.fill"
        let activeText = isUnlocked
            ? (unlockedMessage ?? "已通过隐藏口令临时解锁写操作：打开具体详情或申请表单后，确认参数无误可直接提交到教务。")
            : message

        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                Image(systemName: activeIcon)
                    .foregroundStyle(activeTint)
                Text(activeText)
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                if let onOpenWeb {
                    Button(isUnlocked ? "网页模式" : "切到网页模式操作", action: onOpenWeb)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: activeIcon)
                        .foregroundStyle(activeTint)
                    Text(activeText)
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let onOpenWeb {
                    Button(isUnlocked ? "网页模式" : "切到网页模式操作", action: onOpenWeb)
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(activeTint.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
    }
}

struct ErrorStateCard: View {
    @EnvironmentObject var auth: Auth
    let error: String
    let sessionExpired: Bool
    var webPath: String? = nil
    var onRetry: () -> Void
    var onOpenWeb: ((String) -> Void)? = nil

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: sessionExpired ? "clock.badge.exclamationmark" : "exclamationmark.triangle")
                .font(AppFont.f(28))
                .foregroundStyle(.orange)
            Text(error)
                .font(AppFont.f(12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 20)
            HStack(spacing: 10) {
                Button("重试", action: onRetry)
                    .buttonStyle(.bordered)
                if sessionExpired {
                    Button("重新登录") { auth.logout() }
                        .buttonStyle(.borderedProminent)
                } else if let webPath, let onOpenWeb {
                    Button("在网页中打开") { onOpenWeb(webPath) }
                        .buttonStyle(.bordered)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// 详情弹窗：严格只执行 GET 拉取详情并展示表格与表单参数预览，永不向教务提交任何真实写入请求
struct RemoteDrilldownSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var auth: Auth

    let target: DrilldownTarget
    var onOpenWeb: (String) -> Void

    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var tables: [HTMLTable] = []
    @State private var forms: [HTMLForm] = []
    @State private var summaryPairs: [(String, String)] = []
    @State private var nestedTarget: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text(target.title)
                    .font(AppFont.f(17, .bold))
                    .lineLimit(1)
                Spacer()
                Button("网页打开") {
                    dismiss()
                    onOpenWeb(target.path)
                }
                .buttonStyle(.bordered)
                Button("关闭") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)

            if let reason = target.readOnlyReason ?? (!forms.isEmpty ? "当前处于安全只读预览模式：可查看并试填表单字段，不会向教务发送任何写入/保存/审批请求。" : nil) {
                ReadOnlySafetyBanner(message: reason) {
                    dismiss()
                    onOpenWeb(target.path)
                }
                .padding(.horizontal, 18)
            }

            if loading {
                Spacer()
                ProgressView("正在只读加载详情…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: target.path,
                    onRetry: { Task { await load() } },
                    onOpenWeb: { p in dismiss(); onOpenWeb(p) }
                )
            } else if tables.isEmpty && forms.isEmpty && summaryPairs.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "doc.text").font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text("该详情页暂无可原生解析的表格或表单内容").font(AppFont.f(12)).foregroundStyle(.secondary)
                    Button("在网页中查看") {
                        dismiss()
                        onOpenWeb(target.path)
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if !summaryPairs.isEmpty {
                            GroupBox("页面关键信息") {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 10)], alignment: .leading, spacing: 8) {
                                    ForEach(Array(summaryPairs.enumerated()), id: \.offset) { _, pair in
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(pair.0).font(AppFont.f(10.5)).foregroundStyle(.secondary)
                                            Text(pair.1.isEmpty ? "—" : pair.1).font(AppFont.f(12, .medium)).textSelection(.enabled)
                                        }
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                    }
                                }
                                .padding(6)
                            }
                        }

                        ForEach(Array(tables.enumerated()), id: \.offset) { idx, tb in
                            VStack(alignment: .leading, spacing: 6) {
                                if tables.count > 1 {
                                    Text("数据表 \(idx + 1)").font(AppFont.f(12, .semibold)).foregroundStyle(.secondary)
                                }
                                NativeTableView(
                                    title: "\(target.title)-\(idx + 1)",
                                    table: tb,
                                    showHeader: false,
                                    onOpenLink: { href, linkTitle in
                                        nestedTarget = DrilldownTarget(title: linkTitle, path: href)
                                    }
                                )
                                .frame(minHeight: min(CGFloat(max(tb.rows.count, 2)) * 34 + 60, 420))
                            }
                        }

                        ForEach(forms) { f in
                            ReadOnlyFormInspectorCard(form: f, basePath: target.path) {
                                Task { await load() }
                            }
                        }
                    }
                    .padding(.horizontal, 18)
                    .padding(.bottom, 18)
                }
            }
        }
        .desktopSheetMinFrame(width: 680, height: 460)
        .task(id: target.path) { await load() }
        .sheet(item: $nestedTarget) { sub in
            RemoteDrilldownSheet(target: sub, onOpenWeb: onOpenWeb)
        }
    }

    private func load() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get(target.path)
            tables = HTMLTable.parseAll(html)
            forms = HTMLFormParser.parseForms(html).filter { !$0.visibleFields.isEmpty }
            summaryPairs = extractKeyValues(html)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }

    private func extractKeyValues(_ html: String) -> [(String, String)] {
        var pairs: [(String, String)] = []
        for tr in HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", html) {
            guard tr.count > 1 else { continue }
            let cells = HTMLTable.groupMatches("<t[dh][^>]*>([\\s\\S]*?)</t[dh]>", tr[1])
                .map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
            if cells.count == 2 || cells.count == 4 {
                var i = 0
                while i + 1 < cells.count {
                    let k = cells[i].replacingOccurrences(of: "：", with: "").replacingOccurrences(of: ":", with: "")
                    let v = cells[i + 1]
                    if !k.isEmpty, k.count <= 14, !v.isEmpty, !v.contains("function "), !pairs.contains(where: { $0.0 == k }) {
                        pairs.append((k, v))
                    }
                    i += 2
                }
            }
            if pairs.count >= 16 { break }
        }
        return pairs
    }
}

/// 详情页/申请页内使用的安全表单查看器（未解锁时仅只读预览；通过隐藏口令解锁后可确认真实提交）
private struct ReadOnlyFormInspectorCard: View {
    let form: HTMLForm
    let basePath: String
    var onSubmitted: () -> Void = {}

    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    @State private var draftValues: [String: String] = [:]
    @State private var showPayload = false
    @State private var showConfirm = false
    @State private var submitting = false
    @State private var submitMessage: String? = nil
    @State private var submitIsError = false

    private var targetPath: String {
        let candidate = !form.jsTarget.isEmpty ? form.jsTarget : form.action
        return candidate.isEmpty ? basePath : candidate
    }

    var body: some View {
        GroupBox(safetyUnlock.isUnlocked ? "表单操作（已解锁写权限，谨慎提交）" : "表单字段结构（只读预览，不发送提交）") {
            VStack(alignment: .leading, spacing: 10) {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 12)], alignment: .leading, spacing: 10) {
                    ForEach(form.visibleFields) { f in
                        VStack(alignment: .leading, spacing: 4) {
                            Text(f.label.isEmpty ? f.name : f.label)
                                .font(AppFont.f(11, .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if f.type == "select", !f.options.isEmpty {
                                Picker("", selection: binding(for: f.name, default: f.value)) {
                                    ForEach(f.options) { opt in
                                        Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                                    }
                                }
                                .labelsHidden()
                            } else if f.type == "textarea" {
                                TextEditor(text: binding(for: f.name, default: f.value))
                                    .font(AppFont.f(11.5))
                                    .frame(height: 56)
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.12)))
                            } else {
                                TextField(f.name, text: binding(for: f.name, default: f.value))
                                    .textFieldStyle(.roundedBorder)
                            }
                        }
                    }
                }

                if let msg = submitMessage {
                    HStack(spacing: 6) {
                        Image(systemName: submitIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(submitIsError ? .red : .green)
                        Text(msg)
                            .font(AppFont.f(11.5))
                            .textSelection(.enabled)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background((submitIsError ? Color.red : Color.green).opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                }

                HStack(spacing: 10) {
                    if safetyUnlock.isUnlocked {
                        Button {
                            showConfirm = true
                        } label: {
                            Label(submitting ? "提交中…" : (form.submitLabel.isEmpty ? "确认提交" : form.submitLabel), systemImage: "paperplane.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .disabled(submitting)
                        .alert("确认发送真实写请求？", isPresented: $showConfirm) {
                            Button("确认提交", role: .destructive) {
                                Task { await performSubmit() }
                            }
                            Button("取消", role: .cancel) {}
                        } message: {
                            Text("即将向教务接口提交表单：\(targetPath)，请核对参数后再确认。")
                        }
                    }

                    Button(showPayload ? "收起请求参数预览" : "预览拟提交参数") {
                        showPayload.toggle()
                    }
                    .buttonStyle(.bordered)
                    if !targetPath.isEmpty {
                        Text("目标：\(targetPath)")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.tertiary)
                            .lineLimit(1)
                    }
                }

                if showPayload {
                    VStack(alignment: .leading, spacing: 3) {
                        ForEach(form.fields) { f in
                            let val = draftValues[f.name] ?? f.value
                            if !f.name.isEmpty {
                                Text("\(f.name) = \(val)")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(6)
        }
        .onAppear {
            var d: [String: String] = [:]
            for f in form.fields where !f.name.isEmpty {
                d[f.name] = f.value
            }
            draftValues = d
        }
    }

    private func performSubmit() async {
        submitting = true
        submitMessage = nil
        submitIsError = false
        defer { submitting = false }
        var payload: [String: String] = [:]
        for f in form.fields where !f.name.isEmpty {
            payload[f.name] = draftValues[f.name] ?? f.value
        }
        do {
            let resp = try await Net.post(targetPath, form: payload, relativeTo: basePath)
            let flat = HTMLTable.strip(resp).trimmingCharacters(in: .whitespacesAndNewlines)
            let preview = flat.isEmpty ? "请求已返回（HTTP 200）" : String(flat.prefix(180))
            submitMessage = "提交已返回：\(preview)"
            onSubmitted()
        } catch {
            submitIsError = true
            submitMessage = "提交失败：\(error.localizedDescription)"
        }
    }

    private func binding(for name: String, default def: String) -> Binding<String> {
        Binding(get: { draftValues[name] ?? def }, set: { draftValues[name] = $0 })
    }
}

/// 领域筛选查询引擎配置（针对需要级联下拉或将查询提交到隐藏 iframe / 独立接口的页面）
struct DomainQuerySpec: Hashable {
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let entryPath: String
    let queryPath: String
    var cascadeFields: Set<String> = []
    var requiredFields: [String: String] = [:]   // fieldName : displayLabel
    var derivedLabelFields: [String: String] = [:] // hiddenTargetName : sourceSelectName
    var autoQueryOnLoad: Bool = true
    var supportsMultiTable: Bool = false
    var readOnlyNotice: String? = nil
    var hasFineReportNote: Bool = false
    var extraPreviewLabel: String? = nil
    var extraPreviewPathBuilder: (([String: String]) -> String?)? = nil

    static func == (lhs: DomainQuerySpec, rhs: DomainQuerySpec) -> Bool {
        lhs.entryPath == rhs.entryPath && lhs.queryPath == rhs.queryPath
    }
    func hash(into hasher: inout Hasher) {
        hasher.combine(entryPath)
        hasher.combine(queryPath)
    }
}

/// 统一的级联筛选 + 只读查询结果原生视图
struct DomainQueryView: View {
    @EnvironmentObject var auth: Auth
    let spec: DomainQuerySpec
    var onOpenWeb: (String) -> Void

    @State private var fields: [FormField] = []
    @State private var values: [String: String] = [:]
    @State private var tables: [HTMLTable] = []
    @State private var loadingInit = true
    @State private var querying = false
    @State private var error: String?
    @State private var validationHint: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    private var visibleFields: [FormField] { fields.filter { !$0.isHidden } }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: spec.title,
                subtitle: spec.subtitle,
                icon: spec.icon,
                tint: spec.tint,
                busy: loadingInit || querying,
                webPath: spec.entryPath,
                extraButtonTitle: spec.extraPreviewLabel,
                extraButtonIcon: "doc.text.magnifyingglass",
                onExtraButton: extraPreviewAction,
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await loadInitial(forceQuery: true) } }
            )

            if let notice = spec.readOnlyNotice {
                ReadOnlySafetyBanner(message: notice) {
                    onOpenWeb(spec.entryPath)
                }
                .padding(.horizontal, 20)
            }

            if loadingInit {
                Spacer()
                ProgressView("正在加载筛选条件…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error, fields.isEmpty {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: spec.entryPath,
                    onRetry: { Task { await loadInitial(forceQuery: true) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    if !visibleFields.isEmpty {
                        filterCard
                            .padding(.horizontal, 20)
                    }

                    if let hint = validationHint {
                        HStack(spacing: 6) {
                            Image(systemName: "info.circle.fill").foregroundStyle(.blue)
                            Text(hint).font(AppFont.f(11.5)).foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 20)
                    }

                    if let e = error {
                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                            Text(e).font(AppFont.f(12))
                            Spacer()
                            if sessionExpired {
                                Button("重新登录") { auth.logout() }.buttonStyle(.borderedProminent)
                            }
                        }
                        .padding(10)
                        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                        .padding(.horizontal, 20)
                    }

                    if querying {
                        Spacer()
                        ProgressView("正在查询数据…").frame(maxWidth: .infinity)
                        Spacer()
                    } else if tables.isEmpty {
                        Spacer()
                        VStack(spacing: 8) {
                            Image(systemName: spec.icon)
                                .font(AppFont.f(28))
                                .foregroundStyle(.secondary)
                            Text(missingRequiredLabel != nil
                                 ? "请先选择「\(missingRequiredLabel!)」后再点击查询"
                                 : "点击「查询」加载结果（或切换上方筛选条件）")
                                .font(AppFont.f(13))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        Spacer()
                    } else if tables.count == 1 || !spec.supportsMultiTable {
                        NativeTableView(
                            title: spec.title,
                            table: tables[0],
                            showHeader: false,
                            onRefresh: { Task { await runQuery() } },
                            onOpenLink: { href, linkTitle in
                                drilldown = DrilldownTarget(title: linkTitle, path: href)
                            }
                        )
                        .padding(.horizontal, 20)
                    } else {
                        ScrollView {
                            VStack(alignment: .leading, spacing: 14) {
                                ForEach(Array(tables.enumerated()), id: \.offset) { idx, tb in
                                    GroupBox("结果表 \(idx + 1)") {
                                        NativeTableView(
                                            title: "\(spec.title)-\(idx + 1)",
                                            table: tb,
                                            showHeader: false,
                                            onOpenLink: { href, linkTitle in
                                                drilldown = DrilldownTarget(title: linkTitle, path: href)
                                            }
                                        )
                                        .frame(minHeight: min(CGFloat(max(tb.rows.count, 2)) * 34 + 60, 380))
                                    }
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 16)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: spec.entryPath) { await loadInitial(forceQuery: true) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var extraPreviewAction: (() -> Void)? {
        guard let builder = spec.extraPreviewPathBuilder else { return nil }
        return {
            guard let path = builder(buildPayload()) else {
                validationHint = "请先选择完整条件再打开预览"
                return
            }
            drilldown = DrilldownTarget(
                title: spec.extraPreviewLabel ?? "只读预览",
                path: path,
                readOnlyReason: "安全只读模式：当前窗口仅用于查看与预览表单参数，不会向教务系统发送提交请求。"
            )
        }
    }

    private var missingRequiredLabel: String? {
        for (name, label) in spec.requiredFields {
            if (values[name] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                return label
            }
        }
        return nil
    }

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            if visibleFields.count <= 2 {
                #if os(macOS)
                HStack(alignment: .bottom, spacing: 12) {
                    ForEach(visibleFields) { f in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text(f.displayLabel)
                                    .font(AppFont.f(11, .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if spec.requiredFields[f.name] != nil {
                                    Text("*").font(AppFont.f(11, .bold)).foregroundStyle(.red)
                                }
                            }
                            filterControl(for: f)
                                .frame(minWidth: 160, maxWidth: 260)
                        }
                    }
                    queryButtons
                    Spacer()
                    if spec.hasFineReportNote {
                        Label("支持在网页模式中触发帆软打印", systemImage: "printer")
                            .font(AppFont.f(10.5))
                            .foregroundStyle(.secondary)
                    }
                }
                #else
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(visibleFields) { f in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text(f.displayLabel)
                                    .font(AppFont.f(11.5, .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if spec.requiredFields[f.name] != nil {
                                    Text("*").font(AppFont.f(11, .bold)).foregroundStyle(.red)
                                }
                            }
                            filterControl(for: f)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    queryButtons
                    if spec.hasFineReportNote {
                        Label("支持在网页模式中触发帆软打印", systemImage: "printer")
                            .font(AppFont.f(10.5))
                            .foregroundStyle(.secondary)
                    }
                }
                #endif
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: 12)], alignment: .leading, spacing: 10) {
                    ForEach(visibleFields) { f in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text(f.displayLabel)
                                    .font(AppFont.f(11, .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                if spec.requiredFields[f.name] != nil {
                                    Text("*").font(AppFont.f(11, .bold)).foregroundStyle(.red)
                                }
                            }
                            filterControl(for: f)
                        }
                    }
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        queryButtons
                        Spacer()
                        if spec.hasFineReportNote {
                            Label("支持在网页模式中触发帆软打印", systemImage: "printer")
                                .font(AppFont.f(10.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) { queryButtons }
                        if spec.hasFineReportNote {
                            Label("支持在网页模式中触发帆软打印", systemImage: "printer")
                                .font(AppFont.f(10.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .padding(14)
        .background(PlatformColor.cardBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }

    private var queryButtons: some View {
        HStack(spacing: 8) {
            Button {
                Task { await runQuery() }
            } label: {
                Label("查询", systemImage: "magnifyingglass")
            }
            .buttonStyle(.borderedProminent)
            .disabled(querying || loadingInit)

            Button("重置条件") {
                Task { await loadInitial(forceQuery: false) }
            }
            .buttonStyle(.bordered)
            .disabled(querying || loadingInit)
        }
    }

    @ViewBuilder
    private func filterControl(for f: FormField) -> some View {
        if f.type == "select" {
            Picker("", selection: Binding(
                get: { values[f.name] ?? f.value },
                set: { newVal in
                    let changed = (values[f.name] ?? f.value) != newVal
                    values[f.name] = newVal
                    if changed && spec.cascadeFields.contains(f.name) {
                        Task { await reloadCascade() }
                    }
                }
            )) {
                ForEach(f.options) { opt in
                    Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                }
            }
            .labelsHidden()
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            TextField("输入\(f.label.isEmpty ? f.name : f.label)", text: Binding(
                get: { values[f.name] ?? f.value },
                set: { values[f.name] = $0 }
            ))
            .textFieldStyle(.roundedBorder)
            .onSubmit { Task { await runQuery() } }
        }
    }

    private func loadInitial(forceQuery: Bool) async {
        loadingInit = true
        error = nil
        validationHint = nil
        sessionExpired = false
        defer { loadingInit = false }
        do {
            let html = try await Net.get(spec.entryPath)
            applyParsedForm(html, preservingValues: false)
            loadingInit = false
            if forceQuery && spec.autoQueryOnLoad && missingRequiredLabel == nil {
                await runQuery()
            } else if !tables.isEmpty {
                tables = []
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载筛选条件失败：\(error.localizedDescription)"
        }
    }

    private func reloadCascade() async {
        querying = true
        error = nil
        validationHint = nil
        defer { querying = false }
        do {
            let payload = buildPayload()
            let html = try await Net.post(spec.entryPath, form: payload)
            // 保留其他已选筛选条件与学期，避免级联刷新清空用户输入
            applyParsedForm(html, preservingValues: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "级联刷新失败：\(error.localizedDescription)"
        }
    }

    private func runQuery() async {
        if let missing = missingRequiredLabel {
            validationHint = "请先选择「\(missing)」再查询"
            return
        }
        validationHint = nil
        querying = true
        error = nil
        sessionExpired = false
        defer { querying = false }
        do {
            let payload = buildPayload()
            let html = try await Net.post(spec.queryPath, form: payload, relativeTo: spec.entryPath)
            let parsedTables = HTMLTable.parseAll(html)
            if parsedTables.isEmpty {
                let page = HTMLFormParser.parsePage(html, path: spec.queryPath)
                if let single = page.table {
                    tables = [single]
                } else {
                    tables = [HTMLTable(headers: ["状态"], rows: [["未查询到符合条件的数据"]], isEmptyResult: true)]
                }
            } else {
                tables = parsedTables
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }

    private func applyParsedForm(_ html: String, preservingValues: Bool) {
        let forms = HTMLFormParser.parseForms(html)
        let primary = forms.first(where: { !$0.visibleFields.isEmpty }) ?? forms.first
        let extracted = primary?.fields ?? []
        fields = extracted
        var next: [String: String] = preservingValues ? values : [:]
        for f in extracted where !f.name.isEmpty {
            if !preservingValues || next[f.name] == nil {
                next[f.name] = f.value
            }
        }
        values = next
        if !spec.supportsMultiTable {
            let existing = HTMLTable.parseAll(html)
            if let first = existing.first, first.headers.count >= 3, !first.rows.isEmpty {
                tables = existing
            }
        }
    }

    private func buildPayload() -> [String: String] {
        var out: [String: String] = [:]
        for f in fields where !f.name.isEmpty {
            out[f.name] = values[f.name] ?? f.value
        }
        for (target, sourceSelect) in spec.derivedLabelFields {
            let selectedVal = out[sourceSelect] ?? ""
            if let field = fields.first(where: { $0.name == sourceSelect }),
               let opt = field.options.first(where: { $0.value == selectedVal }),
               !selectedVal.isEmpty {
                out[target] = opt.label
            } else {
                out[target] = ""
            }
        }
        return out
    }
}
