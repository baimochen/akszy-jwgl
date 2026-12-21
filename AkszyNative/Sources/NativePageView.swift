import SwiftUI

/// 通用原生页面渲染器（表格 + 表单 + 页内链接下钻 + 历史返回栈）
struct NativePageView: View {
    struct Entry {
        let title: String
        let path: String
        let page: ParsedPage
    }

    @EnvironmentObject var auth: Auth
    let initialTitle: String
    let initialPage: ParsedPage
    var onOpenWeb: (String) -> Void

    @State private var stack: [Entry] = []
    @State private var current: Entry?
    @State private var busy = false
    @State private var error: String?
    @State private var sessionExpired = false

    private var activeEntry: Entry {
        current ?? Entry(title: initialTitle, path: initialPage.path, page: initialPage)
    }

    var body: some View {
        let entry = activeEntry
        let page = entry.page
        let forms = page.usableForms

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if !stack.isEmpty {
                    Button {
                        goBack()
                    } label: {
                        Label("返回", systemImage: "chevron.left")
                    }
                    .buttonStyle(.bordered)
                }

                Text(entry.title).font(AppFont.f(20, .bold))

                if let t = page.table, t.headers.count >= 2 {
                    Text("\(t.headers.count) 列 · \(t.rows.count) 条")
                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                }
                if !forms.isEmpty {
                    Text("\(forms.count) 个表单")
                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                }

                Spacer()

                Button {
                    onOpenWeb(entry.path)
                } label: {
                    Label("网页模式", systemImage: "globe")
                }
                .buttonStyle(.bordered)

                Button {
                    Task { await reloadCurrent() }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(busy)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            if let e = error {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(e).font(AppFont.f(12))
                    Spacer()
                    if sessionExpired {
                        Button("重新登录") { auth.logout() }
                            .buttonStyle(.borderedProminent)
                    } else {
                        Button("网页打开") { onOpenWeb(entry.path) }
                            .buttonStyle(.bordered)
                    }
                }
                .padding(12)
                .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal, 20)
            }

            if page.isIllegalAccessPage && !page.hasNativeContent {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "lock.shield").font(AppFont.f(30)).foregroundStyle(.secondary)
                    Text("该页面需要从教务网页菜单上下文进入或缺少参数").font(AppFont.f(13)).foregroundStyle(.secondary)
                    Button("在网页中打开") { onOpenWeb(entry.path) }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(forms) { form in
                            NativeFormCard(form: form, busy: busy) { values, files in
                                Task { await submitForm(form, values: values, files: files) }
                            } onOpenWeb: {
                                onOpenWeb(entry.path)
                            }
                        }

                        if let t = page.table, t.headers.count >= 2 {
                            NativeTableView(
                                title: entry.title,
                                table: t,
                                showHeader: false,
                                onRefresh: { Task { await reloadCurrent() } },
                                onOpenLink: { href, linkTitle in
                                    Task { await navigate(to: href, title: linkTitle) }
                                }
                            )
                        }

                        if !page.links.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("页面链接").font(AppFont.f(11, .semibold)).foregroundStyle(.secondary)
                                FlowLinkBar(links: page.links) { link in
                                    Task { await navigate(to: link.path, title: link.title) }
                                }
                            }
                            .padding(.top, 4)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 18)
                }
            }
        }
        .overlay {
            if busy {
                ProgressView("正在加载…")
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .onChange(of: initialPage.path) { _, _ in
            stack.removeAll()
            current = Entry(title: initialTitle, path: initialPage.path, page: initialPage)
            error = nil
            sessionExpired = false
        }
    }

    private func goBack() {
        guard let prev = stack.popLast() else { return }
        current = prev
        error = nil
        sessionExpired = false
    }

    private func reloadCurrent() async {
        let entry = activeEntry
        busy = true
        error = nil
        sessionExpired = false
        defer { busy = false }
        do {
            let html = try await Net.get(entry.path)
            let parsed = HTMLFormParser.parsePage(html, path: entry.path)
            current = Entry(title: entry.title, path: entry.path, page: parsed)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }

    private func navigate(to path: String, title: String) async {
        let prev = activeEntry
        busy = true
        error = nil
        sessionExpired = false
        defer { busy = false }
        do {
            let html = try await Net.get(path, relativeTo: prev.path)
            let parsed = HTMLFormParser.parsePage(html, path: path)
            if parsed.hasNativeContent {
                stack.append(prev)
                current = Entry(title: title, path: path, page: parsed)
            } else {
                onOpenWeb(path)
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "打开失败：\(error.localizedDescription)"
        }
    }

    private func submitForm(_ form: HTMLForm,
                            values: [String: String],
                            files: [(String, URL)]) async {
        let prev = activeEntry
        busy = true
        error = nil
        sessionExpired = false
        defer { busy = false }

        let target: String
        if !form.jsTarget.isEmpty {
            target = form.jsTarget
        } else if !form.action.isEmpty {
            target = form.action
        } else {
            target = prev.path
        }

        do {
            let html: String
            if form.method == "get" {
                html = try await Net.get(target, query: values, relativeTo: prev.path)
            } else if form.isMultipart || !files.isEmpty {
                html = try await Net.postMultipart(target, fields: values, files: files, relativeTo: prev.path)
            } else {
                html = try await Net.post(target, form: values, relativeTo: prev.path)
            }
            let parsed = HTMLFormParser.parsePage(html, path: target)
            if parsed.isIllegalAccessPage && !parsed.hasNativeContent {
                error = "服务端返回限制页面（可能依赖网页 JS 状态），可改用网页模式打开"
                return
            }
            stack.append(prev)
            current = Entry(title: prev.title, path: target, page: parsed)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "提交失败：\(error.localizedDescription)"
        }
    }
}

private struct NativeFormCard: View {
    let form: HTMLForm
    let busy: Bool
    var onSubmit: ([String: String], [(String, URL)]) -> Void
    var onOpenWeb: () -> Void

    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    @State private var textValues: [String: String] = [:]
    @State private var boolValues: [String: Bool] = [:]
    @State private var fileURLs: [String: URL] = [:]
    @State private var previewItems: [(String, String)]?
    @State private var showSubmitConfirm = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !form.isReadOnlyQuery {
                if safetyUnlock.isUnlocked {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.open.fill").foregroundStyle(.orange)
                        Text("已通过隐藏口令临时解锁写操作：可预览或直接提交到教务，请核对参数后谨慎操作。")
                            .font(AppFont.f(10.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "lock.fill").foregroundStyle(.blue)
                        Text("安全保护：当前表单属于数据提交/修改操作，原生模式仅预览参数，不发送真实请求；如需提交请点「网页模式」或先解锁隐藏口令。")
                            .font(AppFont.f(10.5))
                            .foregroundStyle(.secondary)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
            }

            ForEach(form.visibleFields) { f in
                #if os(macOS)
                HStack(alignment: .center, spacing: 10) {
                    Text(f.label.isEmpty ? f.name : f.label)
                        .font(AppFont.f(12))
                        .foregroundStyle(.secondary)
                        .frame(width: 110, alignment: .trailing)
                        .lineLimit(1)

                    controlView(for: f)
                }
                #else
                VStack(alignment: .leading, spacing: 4) {
                    Text(f.label.isEmpty ? f.name : f.label)
                        .font(AppFont.f(12, .medium))
                        .foregroundStyle(.secondary)
                    controlView(for: f)
                }
                #endif
            }

            HStack(spacing: 10) {
                #if os(macOS)
                Spacer().frame(width: 110)
                #endif
                if form.isReadOnlyQuery {
                    Button(form.submitLabel) {
                        submit()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(busy)
                } else if safetyUnlock.isUnlocked {
                    Button(form.submitLabel.isEmpty ? "提交" : form.submitLabel) {
                        showSubmitConfirm = true
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(busy)
                    Button("预览参数") {
                        previewOnly()
                    }
                    .buttonStyle(.bordered)
                    .alert("确认发送真实写请求？", isPresented: $showSubmitConfirm) {
                        Button("确认提交", role: .destructive) { submit() }
                        Button("取消", role: .cancel) {}
                    } message: {
                        Text("即将向教务系统提交表单（\(form.jsTarget.isEmpty ? form.action : form.jsTarget)），请确认所有参数无误。")
                    }
                } else {
                    Button("预览参数（不提交）") {
                        previewOnly()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("在网页模式提交") { onOpenWeb() }
                        .buttonStyle(.bordered)
                }

                if form.hasJS && form.jsTarget.isEmpty {
                    Text("含 JS 联动逻辑，若无结果可切")
                        .font(AppFont.f(10))
                        .foregroundStyle(.orange)
                    Button("网页模式") { onOpenWeb() }
                        .adaptiveLinkButton()
                        .font(AppFont.f(10))
                }
            }

            if let items = previewItems {
                GroupBox("模拟提交参数预览（未发送）") {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(items.enumerated()), id: \.offset) { _, pair in
                            HStack(alignment: .top) {
                                Text(pair.0)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .frame(width: 120, alignment: .trailing)
                                Text(pair.1)
                                    .font(.system(size: 11, design: .monospaced))
                                    .textSelection(.enabled)
                            }
                        }
                    }
                    .padding(4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.6),
                    in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
        .onAppear { seedInitialValues() }
        .onChange(of: form.id) { _, _ in seedInitialValues() }
    }

    @ViewBuilder
    private func controlView(for f: FormField) -> some View {
        switch f.type {
        case "select":
            Picker("", selection: binding(for: f.name, default: f.value)) {
                ForEach(f.options) { opt in
                    Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                }
            }
            .labelsHidden()
            .frame(maxWidth: 320, alignment: .leading)

        case "textarea":
            TextEditor(text: binding(for: f.name, default: f.value))
                .font(AppFont.f(12))
                .frame(maxWidth: 360, minHeight: 68, maxHeight: 110)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.12)))

        case "checkbox":
            Toggle("", isOn: Binding(
                get: { boolValues[f.name] ?? f.checked },
                set: { boolValues[f.name] = $0 }
            ))
            .labelsHidden()

        case "password":
            SecureField("", text: binding(for: f.name, default: f.value))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 260)

        case "file":
            HStack(spacing: 8) {
                Button("选择文件…") { pickFile(for: f.name) }
                    .buttonStyle(.bordered)
                Text(fileURLs[f.name]?.lastPathComponent ?? "未选择")
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

        default:
            TextField("", text: binding(for: f.name, default: f.value))
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
        }
    }

    private func binding(for name: String, default def: String) -> Binding<String> {
        Binding(
            get: { textValues[name] ?? def },
            set: { textValues[name] = $0 }
        )
    }

    private func seedInitialValues() {
        var tv: [String: String] = [:]
        var bv: [String: Bool] = [:]
        for f in form.fields {
            if f.type == "checkbox" {
                bv[f.name] = f.checked
            } else {
                tv[f.name] = f.value
            }
        }
        textValues = tv
        boolValues = bv
        fileURLs = [:]
    }

    private func pickFile(for name: String) {
        #if os(macOS)
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            fileURLs[name] = url
        }
        #else
        // iOS 下写入类表单处于只读预览模式，如需上传真实附件可切网页模式
        #endif
    }

    private func collectPayload() -> ([String: String], [(String, URL)]) {
        var out: [String: String] = [:]
        var files: [(String, URL)] = []
        for f in form.fields {
            if f.isHidden {
                out[f.name] = f.value
            } else if f.type == "checkbox" {
                if boolValues[f.name] ?? f.checked {
                    out[f.name] = f.value.isEmpty ? "on" : f.value
                }
            } else if f.type == "file" {
                if let u = fileURLs[f.name] {
                    files.append((f.name, u))
                }
            } else {
                out[f.name] = textValues[f.name] ?? f.value
            }
        }
        return (out, files)
    }

    private func previewOnly() {
        let (out, files) = collectPayload()
        let target = !form.jsTarget.isEmpty ? form.jsTarget : (!form.action.isEmpty ? form.action : "(当前页面)")
        var rows: [(String, String)] = [
            ("目标(未发送)", "\(form.method.uppercased()) \(target)"),
        ]
        for k in out.keys.sorted() {
            rows.append((k, out[k] ?? ""))
        }
        for (k, u) in files {
            rows.append((k, u.lastPathComponent))
        }
        previewItems = rows
    }

    private func submit() {
        let (out, files) = collectPayload()
        onSubmit(out, files)
    }
}

private struct FlowLinkBar: View {
    let links: [PageLink]
    var onTap: (PageLink) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(links) { link in
                    Button(link.title) { onTap(link) }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                }
            }
        }
    }
}
