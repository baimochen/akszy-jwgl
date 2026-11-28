import SwiftUI

/// 培养方案、教学计划与开课/专业申请专属原生套件（覆盖 7 项）：
/// 1) 培养方案版本 (/jspyfa/pyfadg_query) —— 25 级方案版本浏览 + 详情下钻
/// 2) 专业培养方案 (/jspyfa/pyfa_find -> /jsxsd/jspyfa/zypyfa_query)
/// 3) 专业教学进程 (/jspyfa/zyjxjc_query -> /jsxsd/jspyfa/zyjxjc_list)
/// 4) 教学计划 (/jspyfa/jxjh_query -> /jsxsd/jspyfa/jxjh_list)
/// 5) 通选开课申请 (/jspyfa/szkksq_query)
/// 6) 课程开课申请 (/view/tskk/tskk_list.jsp)
/// 7) 专业申请 (/view/zysq/zysq_list.jsp)

enum TrainingPlanMode: Hashable {
    case versions
    case majorPlan
    case majorProgress
    case teachingPlan
    case electiveOpenApply
    case specialCourseApply
    case majorApply
}

struct TrainingPlanView: View {
    let mode: TrainingPlanMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .versions:
            TrainingPlanVersionsView(onOpenWeb: onOpenWeb)
        case .majorPlan:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "专业培养方案",
                    subtitle: "按学院、年级与专业级联查询人才培养方案",
                    icon: "map",
                    tint: .indigo,
                    entryPath: "/jspyfa/pyfa_find",
                    queryPath: "/jsxsd/jspyfa/zypyfa_query",
                    cascadeFields: ["xsyx", "xsnj"],
                    requiredFields: ["xszy": "专业"],
                    autoQueryOnLoad: false
                ),
                onOpenWeb: onOpenWeb
            )
        case .majorProgress:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "专业教学进程",
                    subtitle: "按学年学期、学院、年级与专业查看开课进程安排",
                    icon: "list.bullet.indent",
                    tint: .indigo,
                    entryPath: "/jspyfa/zyjxjc_query",
                    queryPath: "/jsxsd/jspyfa/zyjxjc_list",
                    cascadeFields: ["xsyx", "xsnj", "xszy"],
                    requiredFields: ["xszy": "专业"],
                    autoQueryOnLoad: false
                ),
                onOpenWeb: onOpenWeb
            )
        case .teachingPlan:
            DomainQueryView(
                spec: DomainQuerySpec(
                    title: "教学计划",
                    subtitle: "按学院、年级与专业查询课程教学计划学时与学分",
                    icon: "list.bullet.rectangle",
                    tint: .indigo,
                    entryPath: "/jspyfa/jxjh_query",
                    queryPath: "/jsxsd/jspyfa/jxjh_list",
                    cascadeFields: ["xsyx", "xsnj"],
                    requiredFields: ["xszy": "专业"],
                    autoQueryOnLoad: false
                ),
                onOpenWeb: onOpenWeb
            )
        case .electiveOpenApply:
            PaginatedApplicationListView(
                title: "通选开课申请",
                subtitle: "查看通识选修课开课申请状态、学时及审核结果",
                icon: "plus.square.on.square",
                tint: .indigo,
                entryPath: "/jspyfa/szkksq_query",
                readOnlyNotice: "安全保护：通选开课送审与新增操作已在原生端锁定为只读，仅展示列表与详情。",
                onOpenWeb: onOpenWeb
            )
        case .specialCourseApply:
            SpecialCourseApplyView(onOpenWeb: onOpenWeb)
        case .majorApply:
            MajorApplyView(onOpenWeb: onOpenWeb)
        }
    }
}

private struct TrainingPlanVersionsView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "培养方案版本",
                subtitle: "各年级人才培养方案大纲总览（点击「查看」可打开方案详情）",
                icon: "doc.on.doc",
                tint: .indigo,
                busy: loading,
                webPath: "/jspyfa/pyfadg_query",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await load() } }
            )

            if loading {
                Spacer()
                ProgressView("正在加载培养方案版本…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/jspyfa/pyfadg_query",
                    onRetry: { Task { await load() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                NativeTableView(
                    title: "培养方案版本",
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await load() } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                    }
                )
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await load() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private func load() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/jspyfa/pyfadg_query")
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

private struct SpecialCourseApplyView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var semesters: [FormOption] = []
    @State private var selectedSemester = ""
    @State private var pageIndex = 1
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "课程开课申请",
                subtitle: "查看学期开课申请表、班级配额及审核状态",
                icon: "plus.square.on.square",
                tint: .indigo,
                busy: loading,
                webPath: "/view/tskk/tskk_list.jsp",
                extraButtonTitle: "新申请表预览",
                extraButtonIcon: "doc.badge.plus",
                onExtraButton: {
                    drilldown = DrilldownTarget(
                        title: "课程开课申请表（只读预览）",
                        path: "/jsxsd/view/tskk/tskk_sq.jsp",
                        readOnlyReason: "安全保护：当前仅展示开课申请填报字段与参数结构，不会真实发起开课申报。"
                    )
                },
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await query(page: pageIndex) } }
            )

            ReadOnlySafetyBanner(message: "安全保护：新增开课申请、送审与调课配额修改已在原生端锁定为只读，真实提交请使用网页模式。") {
                onOpenWeb("/view/tskk/tskk_list.jsp")
            }
            .padding(.horizontal, 20)

            HStack(spacing: 10) {
                if !semesters.isEmpty {
                    Picker("开课学期", selection: $selectedSemester) {
                        ForEach(semesters) { opt in
                            Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 160)
                    .onChange(of: selectedSemester) { _, _ in Task { await query(page: 1) } }
                }
                Button("查询") { Task { await query(page: 1) } }
                    .buttonStyle(.borderedProminent)
                    .disabled(loading)
                Spacer()
                PaginationStepper(pageIndex: pageIndex, busy: loading) { next in
                    Task { await query(page: next) }
                }
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载课程开课申请…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/view/tskk/tskk_list.jsp",
                    onRetry: { Task { await loadInitial() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                NativeTableView(
                    title: "课程开课申请",
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await query(page: pageIndex) } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                    }
                )
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await loadInitial() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private func loadInitial() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/view/tskk/tskk_list.jsp")
            apply(html)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }

    private func query(page: Int) async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/view/tskk/tskk_list.jsp", form: [
                "xnxq": selectedSemester,
                "xnxq01id": selectedSemester,
                "userids": "",
                "jx0404tskkid": "",
                "pageIndex": "\(page)",
            ])
            pageIndex = page
            apply(html)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }

    private func apply(_ html: String) {
        if let f = HTMLFormParser.parseForms(html).first,
           let sem = f.fields.first(where: { $0.name == "xnxq" }), !sem.options.isEmpty {
            semesters = sem.options
            if selectedSemester.isEmpty { selectedSemester = sem.value }
        }
        table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
    }
}

private struct MajorApplyView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var majorCode = ""
    @State private var majorName = ""
    @State private var collegeName = ""
    @State private var pageIndex = 1
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "专业申请",
                subtitle: "查询已有专业申报状态、修读年限与培养层次",
                icon: "building.columns",
                tint: .indigo,
                busy: loading,
                webPath: "/view/zysq/zysq_list.jsp",
                extraButtonTitle: "新增申请预览",
                extraButtonIcon: "doc.badge.plus",
                onExtraButton: {
                    drilldown = DrilldownTarget(
                        title: "新增专业申请（只读预览）",
                        path: "/jsxsd/view/zysq/zysq_add.jsp?kzid=",
                        readOnlyReason: "安全保护：当前仅展示专业申报字段结构，不发起真实新增提交。"
                    )
                },
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await query(page: pageIndex) } }
            )

            ReadOnlySafetyBanner(message: "安全保护：专业新增、编辑与送审操作已锁定为只读预览，不会向教务提交修改。") {
                onOpenWeb("/view/zysq/zysq_list.jsp")
            }
            .padding(.horizontal, 20)

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) { searchInputs; Spacer(); PaginationStepper(pageIndex: pageIndex, busy: loading) { next in Task { await query(page: next) } } }
                VStack(alignment: .leading, spacing: 8) {
                    searchInputs
                    PaginationStepper(pageIndex: pageIndex, busy: loading) { next in Task { await query(page: next) } }
                }
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载专业申请列表…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/view/zysq/zysq_list.jsp",
                    onRetry: { Task { await query(page: 1) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                NativeTableView(
                    title: "专业申请",
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await query(page: pageIndex) } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                    }
                )
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await loadInitial() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var searchInputs: some View {
        HStack(spacing: 8) {
            TextField("专业号", text: $majorCode).textFieldStyle(.roundedBorder).frame(width: 100)
            TextField("专业名称", text: $majorName).textFieldStyle(.roundedBorder).frame(width: 130)
            TextField("院系名称", text: $collegeName).textFieldStyle(.roundedBorder).frame(width: 130)
            Button("查询") { Task { await query(page: 1) } }
                .buttonStyle(.borderedProminent)
                .disabled(loading)
        }
    }

    private func loadInitial() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/view/zysq/zysq_list.jsp")
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }

    private func query(page: Int) async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/view/zysq/zysq_list.jsp", form: [
                "zyh": majorCode,
                "zymc": majorName,
                "yxmc": collegeName,
                "userids": "",
                "zysqid": "",
                "pageIndex": "\(page)",
            ])
            pageIndex = page
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

/// 共用的分页查询列表视图（适用于通选开课/项目申报/教材列表/公告留言等 GET+翻页 列表）
struct PaginatedApplicationListView: View {
    @EnvironmentObject var auth: Auth
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let entryPath: String
    var readOnlyNotice: String? = nil
    var extraPreviewTitle: String? = nil
    var extraPreviewPath: String? = nil
    var onOpenWeb: (String) -> Void

    @State private var pageIndex = 1
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: title,
                subtitle: subtitle,
                icon: icon,
                tint: tint,
                busy: loading,
                webPath: entryPath,
                extraButtonTitle: extraPreviewTitle,
                extraButtonIcon: "doc.badge.plus",
                onExtraButton: extraPreviewPath.map { path in
                    {
                        drilldown = DrilldownTarget(
                            title: extraPreviewTitle ?? "表单预览",
                            path: path,
                            readOnlyReason: "安全保护：当前以只读 GET 预览申报表单字段，不向教务提交任何修改。"
                        )
                    }
                },
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await fetch(page: pageIndex) } }
            )

            if let notice = readOnlyNotice {
                ReadOnlySafetyBanner(message: notice) {
                    onOpenWeb(entryPath)
                }
                .padding(.horizontal, 20)
            }

            if !loading && error == nil {
                HStack {
                    PaginationStepper(pageIndex: pageIndex, busy: loading) { next in
                        Task { await fetch(page: next) }
                    }
                    Spacer()
                }
                .padding(.horizontal, 20)
            }

            if loading {
                Spacer()
                ProgressView("正在加载\(title)…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: entryPath,
                    onRetry: { Task { await fetch(page: pageIndex) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                NativeTableView(
                    title: title,
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await fetch(page: pageIndex) } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                    }
                )
                .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: entryPath) { await fetch(page: 1) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private func fetch(page: Int) async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html: String
            if page == 1 {
                html = try await Net.get(entryPath)
            } else {
                html = try await Net.post(entryPath, form: ["pageIndex": "\(page)"])
            }
            pageIndex = page
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

struct PaginationStepper: View {
    let pageIndex: Int
    let busy: Bool
    var onPage: (Int) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button {
                onPage(max(1, pageIndex - 1))
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(busy || pageIndex <= 1)

            Text("第 \(pageIndex) 页")
                .font(AppFont.f(11.5, .medium))
                .foregroundStyle(.secondary)
                .frame(minWidth: 52)

            Button {
                onPage(pageIndex + 1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(busy)
        }
    }
}
