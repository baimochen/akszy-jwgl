import SwiftUI

/// 评价、工作量、教材、教学成果与实习实训专属原生套件（覆盖 9 项）：
/// 1) 教师教学评价 (/jspj/jspj_find.do)
/// 2) 评价结果查询 (/jspj/pjjg_list.do) —— 双表联动展示（课程类别统计 + 课程明细）
/// 3) 工作量查询 (/jxgzl/jsgzl_find -> /jsxsd/jxgzl/jsgzl_list) —— 学期级联计算范围 + 非教学工作量预览
/// 4) 教材书目增加 (/view/njcgl/jcsm_sq.jsp)
/// 5) 教师教材选用 (/njsjc/njsjcxy.do)
/// 6) 征订教材选用 (/njsjc/njcxy.do)
/// 7) 项目申报管理 (/xmjl/xmsbsq_list)
/// 8) 项目奖励申请 (/xmjl/xmjlsq_list)
/// 9) 实习基地申请 (/sxsxgl/sxjdcxjs.do -> /jsxsd/sxsxgl/sxjd.do)

enum QualityResourcesMode: Hashable {
    case evaluationTasks
    case evaluationResults
    case workloadQuery
    case textbookCatalog
    case teacherTextbook
    case orderTextbook
    case projectDeclare
    case projectAward
    case internshipBase
}

struct QualityAndResourcesView: View {
    let mode: QualityResourcesMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .evaluationTasks:
            QRPaginatedView(
                config: QRPaginatedConfig(
                    title: "教师教学评价",
                    subtitle: "查看当前学年学期教学质量评价批次与开放时间",
                    icon: "star.leadinghalf.filled",
                    tint: .green,
                    entryPath: "/jspj/jspj_find.do",
                    readOnlyNotice: "安全保护：教学评价填报提交已在原生端锁定为只读，如需参评请点击「切到网页模式操作」。",
                    kind: .evaluationTasks
                ),
                onOpenWeb: onOpenWeb
            )
        case .evaluationResults:
            QRQueryView(
                config: QRQueryConfig(
                    title: "评价结果查询",
                    subtitle: "按学期查看课程类别汇总得分与分课程学生评教明细",
                    icon: "chart.pie",
                    tint: .green,
                    entryPath: "/jspj/pjjg_list.do",
                    queryPath: "/jsxsd/jspj/pjjg_list.do",
                    autoQueryOnLoad: true,
                    supportsMultiTable: true,
                    kind: .evaluationResults
                ),
                onOpenWeb: onOpenWeb
            )
        case .workloadQuery:
            QRQueryView(
                config: QRQueryConfig(
                    title: "工作量查询",
                    subtitle: "按学年学期级联选择计算范围，统计教学工作量",
                    icon: "hourglass",
                    tint: .green,
                    entryPath: "/jxgzl/jsgzl_find",
                    queryPath: "/jsxsd/jxgzl/jsgzl_list",
                    cascadeFields: ["xnxq01id"],
                    requiredFields: ["xnxq01id": "学年学期", "jsfwdm": "计算范围"],
                    autoQueryOnLoad: false,
                    extraPreviewLabel: "非教学工作量申报预览",
                    extraPreviewPathBuilder: { payload in
                        let sem = payload["xnxq01id"] ?? ""
                        let scope = payload["jsfwdm"] ?? ""
                        guard !sem.isEmpty, !scope.isEmpty else { return nil }
                        return "/jsxsd/jxgzl/jsgzl_fjxgzlSb?jsfwdm=\(scope)&xnxqh=\(sem)"
                    },
                    kind: .workload
                ),
                onOpenWeb: onOpenWeb
            )
        case .textbookCatalog:
            QRPaginatedView(
                config: QRPaginatedConfig(
                    title: "教材书目增加",
                    subtitle: "查看已申报教材 ISBN、版次、出版社与审核状态",
                    icon: "text.badge.plus",
                    tint: .green,
                    entryPath: "/view/njcgl/jcsm_sq.jsp",
                    readOnlyNotice: "安全保护：教材书目新增、编辑与批量送审已锁定为只读预览，不发送写请求。",
                    previewBasePath: "/jsxsd/view/njcgl/zyxxgl_jcsm_add.jsp",
                    previewQueryKey: "xnxq",
                    previewTitle: "新增书目表单预览",
                    kind: .textbookCatalog
                ),
                onOpenWeb: onOpenWeb
            )
        case .teacherTextbook:
            QRPaginatedView(
                config: QRPaginatedConfig(
                    title: "教师教材选用",
                    subtitle: "查看所授课程教材选用清单、订价与订购册数",
                    icon: "book",
                    tint: .green,
                    entryPath: "/njsjc/njsjcxy.do",
                    readOnlyNotice: "安全保护：新增与修改教师选用教材操作已锁定为只读预览。",
                    previewBasePath: "/jsxsd/view/njcgl/njcxy_zj.jsp",
                    previewQueryKey: "xnxq01id",
                    previewTitle: "新增教材选用预览",
                    kind: .teacherTextbook
                ),
                onOpenWeb: onOpenWeb
            )
        case .orderTextbook:
            QRQueryView(
                config: QRQueryConfig(
                    title: "征订教材选用",
                    subtitle: "按班级与课程检索教学班级征订教材及审核状态",
                    icon: "cart",
                    tint: .green,
                    entryPath: "/njsjc/njcxy.do",
                    queryPath: "/jsxsd/njsjc/njcxy.do",
                    autoQueryOnLoad: true,
                    readOnlyNotice: "安全保护：批量更改征订数量、清空或送审已锁定为只读，支持条件筛选查询。",
                    kind: .orderTextbook
                ),
                onOpenWeb: onOpenWeb
            )
        case .projectDeclare:
            QRPaginatedView(
                config: QRPaginatedConfig(
                    title: "项目申报管理",
                    subtitle: "管理教学成果与教改项目申报记录、附件与审核进度",
                    icon: "doc.badge.plus",
                    tint: .green,
                    entryPath: "/xmjl/xmsbsq_list",
                    readOnlyNotice: "安全保护：新增、修改与项目送审已锁定为只读预览，选中行可预览详情，否则可打开空白申报表单。",
                    previewBasePath: "/jsxsd/view/project/jxcggl/xmsbsq_edit.jsp",
                    previewQueryKey: "id",
                    previewTitle: "项目申报表单预览",
                    kind: .projectDeclare
                ),
                onOpenWeb: onOpenWeb
            )
        case .projectAward:
            QRPaginatedView(
                config: QRPaginatedConfig(
                    title: "项目奖励申请",
                    subtitle: "查看教学成果奖励申报记录、参与人员与佐证预览",
                    icon: "rosette",
                    tint: .green,
                    entryPath: "/xmjl/xmjlsq_list",
                    readOnlyNotice: "安全保护：奖励申请填报、修改与送审已在原生端锁定为只读预览。",
                    previewBasePath: "/jsxsd/view/project/jxcggl/xmjlsq_edit.jsp",
                    previewQueryKey: "id",
                    previewTitle: "项目奖励表单预览",
                    kind: .projectAward
                ),
                onOpenWeb: onOpenWeb
            )
        case .internshipBase:
            QRQueryView(
                config: QRQueryConfig(
                    title: "实习基地申请",
                    subtitle: "按基地类别、名称、单位及建成时间多条件检索实习实训基地",
                    icon: "briefcase",
                    tint: .green,
                    entryPath: "/sxsxgl/sxjdcxjs.do",
                    queryPath: "/jsxsd/sxsxgl/sxjd.do",
                    autoQueryOnLoad: true,
                    readOnlyNotice: "安全保护：查询为真实只读请求；如需新增基地申报或修改，请切网页模式操作。",
                    kind: .internshipBase
                ),
                onOpenWeb: onOpenWeb
            )
        }
    }
}

// MARK: - 领域分类

private enum QRKind {
    case evaluationTasks
    case evaluationResults
    case workload
    case textbookCatalog
    case teacherTextbook
    case orderTextbook
    case projectDeclare
    case projectAward
    case internshipBase
}

// MARK: - 分页列表视图（教学评价任务 / 教材书目 / 教师教材 / 项目申报 / 项目奖励）

private struct QRPaginatedConfig {
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let entryPath: String
    var readOnlyNotice: String? = nil
    var previewBasePath: String? = nil
    var previewQueryKey: String? = nil
    var previewTitle: String? = nil
    let kind: QRKind
}

private struct QRPaginatedView: View {
    @EnvironmentObject var auth: Auth
    let config: QRPaginatedConfig
    var onOpenWeb: (String) -> Void

    @State private var pageIndex = 1
    @State private var totalPages: Int? = nil
    @State private var savedFormFields: [String: String] = [:]
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?
    @State private var searchText = ""
    @State private var showCards = true
    @State private var selectedRowIndex: Int? = nil

    private var filteredRows: [(index: Int, row: [String])] {
        QRHelper.filterRows(table.rows, search: searchText)
    }

    private var resolvedPreview: (title: String, path: String)? {
        guard let base = config.previewBasePath else { return nil }
        guard let key = config.previewQueryKey else {
            return (config.previewTitle ?? "表单预览", base)
        }
        if key == "id" {
            if let idx = selectedRowIndex, let rowID = QRHelper.extractID(from: table.allRowLinks(at: idx)) {
                return ("预览选中项详情", "\(base)?id=\(rowID)")
            }
            return ("新建空白表单预览", base)
        }
        let sem = savedFormFields[key]
            ?? savedFormFields["xnxq"]
            ?? savedFormFields["xnxq01id"]
            ?? savedFormFields["xnxqh"]
            ?? ""
        if !sem.isEmpty {
            return (config.previewTitle ?? "表单预览", "\(base)?\(key)=\(sem)")
        }
        return ("新建空白表单预览", base)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: config.title,
                subtitle: config.subtitle,
                icon: config.icon,
                tint: config.tint,
                busy: loading,
                webPath: config.entryPath,
                extraButtonTitle: resolvedPreview?.title,
                extraButtonIcon: selectedRowIndex != nil && config.previewQueryKey == "id" ? "doc.text.magnifyingglass" : "doc.badge.plus",
                onExtraButton: resolvedPreview.map { info in
                    {
                        drilldown = DrilldownTarget(
                            title: info.title,
                            path: info.path,
                            readOnlyReason: "安全保护：当前以只读 GET 预览申报表单字段；若已解锁隐藏口令，确认参数后可直接提交。"
                        )
                    }
                },
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await fetch(page: pageIndex) } }
            )

            if let notice = config.readOnlyNotice {
                ReadOnlySafetyBanner(message: notice) {
                    onOpenWeb(config.entryPath)
                }
                .padding(.horizontal, 20)
            }

            if loading {
                Spacer()
                ProgressView("正在加载\(config.title)…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: config.entryPath,
                    onRetry: { Task { await fetch(page: pageIndex) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                if !table.rows.isEmpty {
                    QRMetricStrip(metrics: QRHelper.metrics(for: table, kind: config.kind))
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await fetch(page: next) }
                        }
                        if config.previewQueryKey == "id" && selectedRowIndex != nil {
                            Button("取消选中") { selectedRowIndex = nil }
                                .buttonStyle(.borderless)
                                .font(AppFont.f(11))
                        }
                        Spacer()
                        if !table.rows.isEmpty {
                            QRSearchField(placeholder: "筛选名称/ISBN/状态…", text: $searchText)
                            QRViewToggle(showCards: $showCards)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await fetch(page: next) }
                        }
                        if !table.rows.isEmpty {
                            HStack(spacing: 8) {
                                QRSearchField(placeholder: "筛选名称/ISBN/状态…", text: $searchText)
                                QRViewToggle(showCards: $showCards)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)

                if table.rows.isEmpty {
                    QREmptyState(icon: config.icon, title: "暂无\(config.title)记录", subtitle: "当前学期或页码下未查询到数据。")
                } else if showCards {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(filteredRows, id: \.index) { item in
                                QRDomainCard(
                                    headers: table.headers,
                                    row: item.row,
                                    links: table.allRowLinks(at: item.index),
                                    kind: config.kind,
                                    isSelected: selectedRowIndex == item.index,
                                    onTapCard: {
                                        if config.previewQueryKey == "id" {
                                            selectedRowIndex = (selectedRowIndex == item.index) ? nil : item.index
                                        }
                                    },
                                    onOpenLink: { href, linkTitle in
                                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 16)
                    }
                } else {
                    NativeTableView(
                        title: config.title,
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: config.entryPath) { await fetch(page: 1) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private func fetch(page: Int) async {
        loading = true
        error = nil
        sessionExpired = false
        selectedRowIndex = nil
        defer { loading = false }
        do {
            let html: String
            if page == 1 {
                html = try await Net.get(config.entryPath)
                savedFormFields = QRHelper.captureFormFields(from: html, mergingInto: [:])
            } else {
                var payload = savedFormFields
                payload["pageIndex"] = "\(page)"
                html = try await Net.post(config.entryPath, form: payload)
                savedFormFields = QRHelper.captureFormFields(from: html, mergingInto: savedFormFields)
            }
            pageIndex = page
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
            if let parsedTotal = PaginationStepper.parseTotalPages(from: html) {
                totalPages = parsedTotal
            } else if table.rows.isEmpty && page > 1 {
                totalPages = max(1, page - 1)
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 查询型视图（评价结果双表 / 工作量 / 征订教材 / 实习基地）

private struct QRQueryConfig {
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let entryPath: String
    let queryPath: String
    var cascadeFields: Set<String> = []
    var requiredFields: [String: String] = [:]
    var autoQueryOnLoad: Bool = true
    var supportsMultiTable: Bool = false
    var readOnlyNotice: String? = nil
    var extraPreviewLabel: String? = nil
    var extraPreviewPathBuilder: (([String: String]) -> String?)? = nil
    let kind: QRKind
}

private struct QRQueryView: View {
    @EnvironmentObject var auth: Auth
    let config: QRQueryConfig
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
    @State private var searchText = ""
    @State private var showCards = true

    private var visibleFields: [FormField] { fields.filter { !$0.isHidden } }

    private var missingRequiredLabel: String? {
        for (name, label) in config.requiredFields {
            if (values[name] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                return label
            }
        }
        return nil
    }

    /// 对于评价结果双表，优先用行数最多/含得分列的表作为明细表来计算 KPI
    private var primaryTable: HTMLTable? {
        guard !tables.isEmpty else { return nil }
        if tables.count == 1 { return tables[0] }
        return tables.max { a, b in
            let aScore = QRHelper.findColumn(in: a.headers, keywords: ["得分", "评分", "总分", "平均", "分值"]) != nil ? 1 : 0
            let bScore = QRHelper.findColumn(in: b.headers, keywords: ["得分", "评分", "总分", "平均", "分值"]) != nil ? 1 : 0
            if aScore != bScore { return aScore < bScore }
            return a.rows.count < b.rows.count
        }
    }

    private var extraPreviewAction: (() -> Void)? {
        guard let builder = config.extraPreviewPathBuilder else { return nil }
        return {
            guard let path = builder(buildPayload()) else {
                validationHint = "请先选择完整条件（学年学期与计算范围）再打开预览"
                return
            }
            drilldown = DrilldownTarget(
                title: config.extraPreviewLabel ?? "只读预览",
                path: path,
                readOnlyReason: "安全只读模式：当前窗口仅用于查看与预览表单参数，不会向教务系统发送提交请求。"
            )
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: config.title,
                subtitle: config.subtitle,
                icon: config.icon,
                tint: config.tint,
                busy: loadingInit || querying,
                webPath: config.entryPath,
                extraButtonTitle: config.extraPreviewLabel,
                extraButtonIcon: "doc.text.magnifyingglass",
                onExtraButton: extraPreviewAction,
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await loadInitial(forceQuery: true) } }
            )

            if let notice = config.readOnlyNotice {
                ReadOnlySafetyBanner(message: notice) {
                    onOpenWeb(config.entryPath)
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
                    webPath: config.entryPath,
                    onRetry: { Task { await loadInitial(forceQuery: true) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                if !visibleFields.isEmpty {
                    filterCard.padding(.horizontal, 20)
                }

                if let hint = validationHint {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill").foregroundStyle(.blue)
                        Text(hint).font(AppFont.f(11.5)).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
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
                    QREmptyState(
                        icon: config.icon,
                        title: missingRequiredLabel != nil ? "请先选择「\(missingRequiredLabel!)」后再点击查询" : "点击「查询」加载结果",
                        subtitle: "切换上方筛选条件后点击查询即可实时更新。"
                    )
                } else {
                    resultsArea
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: config.entryPath) { await loadInitial(forceQuery: true) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    @ViewBuilder
    private var resultsArea: some View {
        if let pt = primaryTable, !pt.rows.isEmpty {
            QRMetricStrip(metrics: QRHelper.metrics(for: pt, kind: config.kind))
            HStack(spacing: 8) {
                if tables.count > 1 && config.supportsMultiTable {
                    Text("共解析到 \(tables.count) 张结果表")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                QRSearchField(placeholder: "筛选结果关键词…", text: $searchText)
                QRViewToggle(showCards: $showCards)
            }
            .padding(.horizontal, 20)
        }

        if let pt = primaryTable, pt.rows.isEmpty && tables.count == 1 {
            QREmptyState(icon: config.icon, title: "未查询到符合条件的数据", subtitle: "可尝试更换学年学期或放宽筛选条件。")
        } else if showCards {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(tables.enumerated()), id: \.offset) { idx, tb in
                        if !tb.rows.isEmpty {
                            let rows = QRHelper.filterRows(tb.rows, search: searchText)
                            if config.supportsMultiTable && tables.count > 1 {
                                Text(idx == 0 ? "汇总统计表（\(rows.count) 行）" : "明细列表（\(rows.count) 行）")
                                    .font(AppFont.f(12.5, .semibold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 20)
                            }
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 10)], alignment: .leading, spacing: 10) {
                                ForEach(rows, id: \.index) { item in
                                    QRDomainCard(
                                        headers: tb.headers,
                                        row: item.row,
                                        links: tb.allRowLinks(at: item.index),
                                        kind: config.kind,
                                        isSelected: false,
                                        onTapCard: {},
                                        onOpenLink: { href, linkTitle in
                                            drilldown = DrilldownTarget(title: linkTitle, path: href)
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }
                .padding(.bottom, 16)
            }
        } else if tables.count == 1 || !config.supportsMultiTable {
            NativeTableView(
                title: config.title,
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
                        GroupBox(idx == 0 ? "汇总统计" : "课程明细 \(idx)") {
                            NativeTableView(
                                title: "\(config.title)-\(idx + 1)",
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

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 320), spacing: 12)], alignment: .leading, spacing: 10) {
                ForEach(visibleFields) { f in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Text(f.label.isEmpty ? f.name : f.label)
                                .font(AppFont.f(11, .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if config.requiredFields[f.name] != nil {
                                Text("*").font(AppFont.f(11, .bold)).foregroundStyle(.red)
                            }
                        }
                        filterControl(for: f)
                    }
                }
            }

            HStack(spacing: 8) {
                Button {
                    Task { await runQuery() }
                } label: {
                    Label("查询", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .tint(.green)
                .disabled(querying || loadingInit)

                Button("重置条件") {
                    Task { await loadInitial(forceQuery: false) }
                }
                .buttonStyle(.bordered)
                .disabled(querying || loadingInit)
                Spacer()
            }
        }
        .padding(14)
        .background(PlatformColor.cardBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }

    @ViewBuilder
    private func filterControl(for f: FormField) -> some View {
        if f.type == "select" {
            Picker("", selection: Binding(
                get: { values[f.name] ?? f.value },
                set: { newVal in
                    let changed = (values[f.name] ?? f.value) != newVal
                    values[f.name] = newVal
                    if changed && config.cascadeFields.contains(f.name) {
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
            let html = try await Net.get(config.entryPath)
            applyParsedForm(html, preservingValues: false)
            loadingInit = false
            if forceQuery && config.autoQueryOnLoad && missingRequiredLabel == nil {
                await runQuery()
            } else if !forceQuery {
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
            let html = try await Net.post(config.entryPath, form: buildPayload())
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
            let html = try await Net.post(config.queryPath, form: buildPayload(), relativeTo: config.entryPath)
            let parsedTables = HTMLTable.parseAll(html)
            if parsedTables.isEmpty {
                let page = HTMLFormParser.parsePage(html, path: config.queryPath)
                if let single = page.table {
                    tables = [single]
                } else {
                    tables = [HTMLTable(headers: ["状态"], rows: [], isEmptyResult: true)]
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
        var next = preservingValues ? values : [:]
        for f in extracted where !f.name.isEmpty {
            if !preservingValues || next[f.name] == nil {
                next[f.name] = f.value
            }
        }
        values = next
        if !config.supportsMultiTable {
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
        return out
    }
}

// MARK: - 领域卡片

private struct QRDomainCard: View {
    let headers: [String]
    let row: [String]
    let links: [HTMLTableLink]
    let kind: QRKind
    let isSelected: Bool
    var onTapCard: () -> Void
    var onOpenLink: (String, String) -> Void

    private var isTextbook: Bool {
        kind == .textbookCatalog || kind == .teacherTextbook || kind == .orderTextbook
    }

    private var titleText: String {
        let keys: [String]
        switch kind {
        case .evaluationTasks: keys = ["批次", "名称", "评价", "标题"]
        case .evaluationResults: keys = ["课程名称", "课程", "类别", "名称"]
        case .workload: keys = ["课程名称", "项目", "工作量类别", "名称", "类别"]
        case .textbookCatalog, .teacherTextbook, .orderTextbook: keys = ["教材名称", "书名", "教材", "课程名称", "名称"]
        case .projectDeclare, .projectAward: keys = ["项目名称", "成果名称", "奖励名称", "名称", "标题"]
        case .internshipBase: keys = ["基地名称", "名称", "单位", "企业"]
        }
        if let col = QRHelper.findColumn(in: headers, keywords: keys),
           let v = row[safe: col], !v.isEmpty { return v }
        return row.first(where: { !$0.isEmpty && $0.count > 1 && Int($0) == nil }) ?? "记录"
    }

    private var scoreValue: Double? {
        guard kind == .evaluationResults else { return nil }
        guard let col = QRHelper.findColumn(in: headers, keywords: ["得分", "评分", "总分", "平均分", "分值", "成绩"]) else { return nil }
        return QRHelper.parseNumber(row[safe: col])
    }

    private var isbnText: String? {
        guard isTextbook,
              let col = QRHelper.findColumn(in: headers, keywords: ["ISBN", "isbn", "书号"]),
              let v = row[safe: col]?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        return v
    }

    private var priceText: String? {
        guard isTextbook,
              let col = QRHelper.findColumn(in: headers, keywords: ["定价", "单价", "价格", "金额"]),
              let n = QRHelper.parseNumber(row[safe: col]) else { return nil }
        return String(format: "¥%.2f", n)
    }

    private var qtyText: String? {
        guard isTextbook,
              let col = QRHelper.findColumn(in: headers, keywords: ["册数", "征订数", "数量", "订购"]),
              let n = QRHelper.parseNumber(row[safe: col]) else { return nil }
        return "\(QRHelper.formatNumber(n)) 册"
    }

    private var workloadText: String? {
        guard kind == .workload,
              let col = QRHelper.findColumn(in: headers, keywords: ["总工作量", "工作量", "合计", "总学时"]),
              let n = QRHelper.parseNumber(row[safe: col]) else { return nil }
        return "\(QRHelper.formatNumber(n)) 学时"
    }

    private var statusText: String? {
        guard let col = QRHelper.findColumn(in: headers, keywords: ["审核状态", "审批状态", "状态", "进度", "结果"]),
              let v = row[safe: col]?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        return v
    }

    private var statusTint: Color {
        guard let s = statusText else { return .green }
        if s.contains("驳回") || s.contains("退回") || s.contains("不通过") || s.contains("结束") { return .red }
        if s.contains("通过") || s.contains("已评") || s.contains("完成") || s.contains("有效") || s.contains("开放") || s.contains("进行") { return .green }
        if s.contains("待") || s.contains("审") || s.contains("未开始") { return .orange }
        return .secondary
    }

    private var detailPairs: [(String, String)] {
        headers.enumerated().compactMap { idx, h in
            guard let v = row[safe: idx]?.trimmingCharacters(in: .whitespaces), !v.isEmpty,
                  v != titleText, v != statusText, v != isbnText, !h.contains("操作") else { return nil }
            return (h.isEmpty ? "字段\(idx + 1)" : h, v)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(titleText)
                        .font(AppFont.f(13, .semibold))
                        .lineLimit(2)
                        .textSelection(.enabled)

                    if let isbn = isbnText {
                        HStack(spacing: 4) {
                            Text("ISBN \(isbn)")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Button {
                                PlatformPasteboard.copy(isbn)
                            } label: {
                                Image(systemName: "doc.on.doc")
                                    .font(AppFont.f(10))
                            }
                            .buttonStyle(.borderless)
                            .foregroundStyle(.secondary)
                            .desktopHelp("复制 ISBN")
                        }
                    }
                }
                Spacer(minLength: 4)
                if let score = scoreValue {
                    Text(QRHelper.formatNumber(score))
                        .font(AppFont.f(15, .bold))
                        .foregroundStyle(score >= 90 ? .green : (score >= 80 ? .blue : .orange))
                } else if let wl = workloadText {
                    QRPill(text: wl, tint: .green)
                } else if let s = statusText {
                    QRPill(text: s, tint: statusTint)
                }
            }

            if let score = scoreValue {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.08))
                        Capsule()
                            .fill(score >= 90 ? Color.green : (score >= 80 ? Color.blue : Color.orange))
                            .frame(width: geo.size.width * min(max(score / 100.0, 0), 1))
                    }
                }
                .frame(height: 5)
            }

            if priceText != nil || qtyText != nil || (scoreValue != nil && statusText != nil) {
                HStack(spacing: 6) {
                    if let p = priceText { QRPill(text: p, tint: .orange) }
                    if let q = qtyText { QRPill(text: q, tint: .teal) }
                    if scoreValue != nil, let s = statusText { QRPill(text: s, tint: statusTint) }
                    Spacer()
                }
            }

            if !detailPairs.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 6)], alignment: .leading, spacing: 4) {
                    ForEach(Array(detailPairs.prefix(6).enumerated()), id: \.offset) { _, pair in
                        VStack(alignment: .leading, spacing: 1) {
                            Text(pair.0).font(AppFont.f(10)).foregroundStyle(.secondary).lineLimit(1)
                            Text(pair.1).font(AppFont.f(11.5, .medium)).lineLimit(1)
                        }
                    }
                }
            }

            if !links.isEmpty {
                HStack(spacing: 8) {
                    ForEach(links) { link in
                        Button(link.label) {
                            onOpenLink(link.url, "\(titleText) - \(link.label)")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .tint(.green)
                    }
                    Spacer()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isSelected ? Color.green.opacity(0.10) : PlatformColor.cardBg.opacity(0.85),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? Color.green.opacity(0.6) : Color.primary.opacity(0.08), lineWidth: isSelected ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture(perform: onTapCard)
    }
}

// MARK: - 文件内私有辅助组件与统计计算

private struct QRMetric: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let tint: Color
    let icon: String
}

private struct QRMetricStrip: View {
    let metrics: [QRMetric]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(metrics) { m in
                    HStack(spacing: 6) {
                        Image(systemName: m.icon).font(AppFont.f(11)).foregroundStyle(m.tint)
                        Text(m.label).font(AppFont.f(11)).foregroundStyle(.secondary)
                        Text(m.value).font(AppFont.f(12.5, .bold)).foregroundStyle(m.tint)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(m.tint.opacity(0.10), in: Capsule())
                }
            }
            .padding(.horizontal, 20)
        }
    }
}

private struct QRPill: View {
    let text: String
    let tint: Color

    var body: some View {
        Text(text)
            .font(AppFont.f(10.5, .medium))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(tint.opacity(0.12), in: Capsule())
            .lineLimit(1)
    }
}

private struct QRSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(AppFont.f(11)).foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(AppFont.f(12))
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill").font(AppFont.f(11)).foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(maxWidth: 250)
        .background(PlatformColor.fieldBg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.10)))
    }
}

private struct QRViewToggle: View {
    @Binding var showCards: Bool

    var body: some View {
        Picker("视图模式", selection: $showCards) {
            Image(systemName: "square.grid.2x2").tag(true)
            Image(systemName: "tablecells").tag(false)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 72)
        .desktopHelp("切换卡片 / 表格视图")
    }
}

private struct QREmptyState: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(AppFont.f(30)).foregroundStyle(.secondary)
            Text(title).font(AppFont.f(13.5, .medium)).foregroundStyle(.secondary)
            Text(subtitle).font(AppFont.f(11.5)).foregroundStyle(.tertiary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private enum QRHelper {
    static func findColumn(in headers: [String], keywords: [String]) -> Int? {
        for kw in keywords {
            if let idx = headers.firstIndex(where: { $0.contains(kw) }) {
                return idx
            }
        }
        return nil
    }

    static func filterRows(_ rows: [[String]], search: String) -> [(index: Int, row: [String])] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return rows.enumerated().compactMap { idx, row in
            if !q.isEmpty && !row.contains(where: { $0.lowercased().contains(q) }) {
                return nil
            }
            return (idx, row)
        }
    }

    static func captureFormFields(from html: String, mergingInto existing: [String: String]) -> [String: String] {
        var next = existing
        for f in HTMLFormParser.parseForms(html) {
            for field in f.fields where !field.name.isEmpty {
                next[field.name] = field.value
            }
        }
        return next
    }

    static func extractID(from links: [HTMLTableLink]) -> String? {
        guard let re = try? NSRegularExpression(pattern: #"[?&]id=([^&]+)"#) else { return nil }
        for link in links {
            let ns = link.url as NSString
            if let m = re.firstMatch(in: link.url, range: NSRange(location: 0, length: ns.length)), m.numberOfRanges > 1 {
                let id = ns.substring(with: m.range(at: 1))
                if !id.isEmpty { return id }
            }
        }
        return nil
    }

    static func parseNumber(_ raw: String?) -> Double? {
        guard let raw else { return nil }
        let cleaned = raw
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "¥", with: "")
            .replacingOccurrences(of: "￥", with: "")
            .replacingOccurrences(of: "元", with: "")
            .replacingOccurrences(of: "分", with: "")
            .replacingOccurrences(of: "学时", with: "")
            .replacingOccurrences(of: "册", with: "")
            .replacingOccurrences(of: "本", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned)
    }

    static func formatNumber(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }

    static func metrics(for table: HTMLTable, kind: QRKind) -> [QRMetric] {
        var list: [QRMetric] = []
        switch kind {
        case .evaluationTasks:
            list.append(QRMetric(label: "评价批次", value: "\(table.rows.count)", tint: .green, icon: "star.leadinghalf.filled"))
            let open = table.rows.filter { $0.joined(separator: " ").contains("开放") || $0.joined(separator: " ").contains("进行") }.count
            let ended = table.rows.filter { $0.joined(separator: " ").contains("结束") || $0.joined(separator: " ").contains("关闭") }.count
            if open > 0 { list.append(QRMetric(label: "进行中", value: "\(open)", tint: .blue, icon: "play.circle")) }
            if ended > 0 { list.append(QRMetric(label: "已结束", value: "\(ended)", tint: .secondary, icon: "checkmark.circle")) }

        case .evaluationResults:
            list.append(QRMetric(label: "记录数", value: "\(table.rows.count)", tint: .green, icon: "chart.pie"))
            if let col = findColumn(in: table.headers, keywords: ["得分", "评分", "总分", "平均分", "分值", "成绩"]) {
                let nums = table.rows.compactMap { parseNumber($0[safe: col]) }.filter { $0 > 0 }
                if !nums.isEmpty {
                    let avg = nums.reduce(0, +) / Double(nums.count)
                    list.append(QRMetric(label: "平均分", value: String(format: "%.2f", avg), tint: .blue, icon: "chart.line.uptrend.xyaxis"))
                    list.append(QRMetric(label: "最高分", value: formatNumber(nums.max()!), tint: .green, icon: "arrow.up.circle"))
                    list.append(QRMetric(label: "最低分", value: formatNumber(nums.min()!), tint: .orange, icon: "arrow.down.circle"))
                }
            }

        case .workload:
            list.append(QRMetric(label: "条目数", value: "\(table.rows.count)", tint: .green, icon: "hourglass"))
            if let col = findColumn(in: table.headers, keywords: ["总工作量", "工作量合计", "合计", "工作量", "总学时"]) {
                let nums = table.rows.compactMap { parseNumber($0[safe: col]) }
                if !nums.isEmpty {
                    let sum = nums.reduce(0, +)
                    list.append(QRMetric(label: "总工作量", value: formatNumber(sum), tint: .blue, icon: "sum"))
                }
            }
            if let tCol = findColumn(in: table.headers, keywords: ["理论学时", "理论"]) {
                let sum = table.rows.compactMap { parseNumber($0[safe: tCol]) }.reduce(0, +)
                if sum > 0 { list.append(QRMetric(label: "理论学时", value: formatNumber(sum), tint: .teal, icon: "book")) }
            }
            if let pCol = findColumn(in: table.headers, keywords: ["实践学时", "实验学时", "实践", "实验"]) {
                let sum = table.rows.compactMap { parseNumber($0[safe: pCol]) }.reduce(0, +)
                if sum > 0 { list.append(QRMetric(label: "实践学时", value: formatNumber(sum), tint: .orange, icon: "wrench.and.screwdriver")) }
            }

        case .textbookCatalog, .teacherTextbook, .orderTextbook:
            let label = kind == .textbookCatalog ? "书目数" : (kind == .teacherTextbook ? "选用数" : "征订条数")
            list.append(QRMetric(label: label, value: "\(table.rows.count)", tint: .green, icon: "book"))
            if let isbnCol = findColumn(in: table.headers, keywords: ["ISBN", "isbn", "书号"]) {
                let c = table.rows.filter { !($0[safe: isbnCol] ?? "").trimmingCharacters(in: .whitespaces).isEmpty }.count
                if c > 0 { list.append(QRMetric(label: "含 ISBN", value: "\(c)", tint: .blue, icon: "barcode")) }
            }
            if let qtyCol = findColumn(in: table.headers, keywords: ["册数", "征订数", "数量", "订购"]) {
                let totalQty = table.rows.compactMap { parseNumber($0[safe: qtyCol]) }.reduce(0, +)
                if totalQty > 0 { list.append(QRMetric(label: "总册数", value: formatNumber(totalQty), tint: .teal, icon: "shippingbox")) }
            }
            if let priceCol = findColumn(in: table.headers, keywords: ["定价", "单价", "价格"]) {
                let prices = table.rows.compactMap { parseNumber($0[safe: priceCol]) }.filter { $0 > 0 }
                if !prices.isEmpty {
                    let avg = prices.reduce(0, +) / Double(prices.count)
                    list.append(QRMetric(label: "均价", value: String(format: "¥%.1f", avg), tint: .orange, icon: "yensign.circle"))
                }
            }
            list.append(contentsOf: statusMetrics(from: table))

        case .projectDeclare, .projectAward:
            list.append(QRMetric(label: kind == .projectDeclare ? "项目申报" : "奖励申请", value: "\(table.rows.count)", tint: .green, icon: kind == .projectDeclare ? "doc.badge.plus" : "rosette"))
            list.append(contentsOf: statusMetrics(from: table))

        case .internshipBase:
            list.append(QRMetric(label: "基地数", value: "\(table.rows.count)", tint: .green, icon: "briefcase"))
            if let catCol = findColumn(in: table.headers, keywords: ["类别", "类型"]) {
                let cats = Set(table.rows.compactMap { $0[safe: catCol]?.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
                if !cats.isEmpty { list.append(QRMetric(label: "基地类别", value: "\(cats.count)", tint: .blue, icon: "square.grid.2x2")) }
            }
            list.append(contentsOf: statusMetrics(from: table))
        }
        return list
    }

    private static func statusMetrics(from table: HTMLTable) -> [QRMetric] {
        let col = findColumn(in: table.headers, keywords: ["审核状态", "审批状态", "状态", "结果"])
        var approved = 0, pending = 0, rejected = 0
        for row in table.rows {
            let txt = col.flatMap { row[safe: $0] } ?? row.joined(separator: " ")
            if txt.contains("驳回") || txt.contains("退回") || txt.contains("不通过") { rejected += 1 }
            else if txt.contains("通过") || txt.contains("同意") || txt.contains("完成") || txt.contains("已审核") { approved += 1 }
            else if txt.contains("待审") || txt.contains("审核中") || txt.contains("待处理") { pending += 1 }
        }
        var out: [QRMetric] = []
        if pending > 0 { out.append(QRMetric(label: "待审核", value: "\(pending)", tint: .orange, icon: "clock")) }
        if approved > 0 { out.append(QRMetric(label: "已通过", value: "\(approved)", tint: .green, icon: "checkmark.circle")) }
        if rejected > 0 { out.append(QRMetric(label: "已驳回", value: "\(rejected)", tint: .red, icon: "xmark.circle")) }
        return out
    }
}
