import SwiftUI

/// 毕业设计全流程专属原生套件（覆盖全部 11 项 /bysj/ 模块）：
/// 1)  课题申报管理 (/bysj/jskt.do)
/// 2)  学生选题处理 (/view/bysj/xsxt_find.jsp -> /jsxsd/bysj/xsxtcl.do)
/// 3)  任务书填报   (/view/bysj/rws_find.jsp -> /jsxsd/bysj/findrws.do)
/// 4)  开题报告查看 (/view/bysj/ktbg_find.jsp -> /jsxsd/bysj/findktbg.do)
/// 5)  过程指导情况 (/view/bysj/sjzd_find.jsp -> /jsxsd/bysj/toFindGczd.do)
/// 6)  中期报告填报 (/view/bysj/zqbg_find.jsp -> /jsxsd/bysj/fingzqbg.do)
/// 7)  明评论文审核 (/view/bysj/sjpy_find.jsp -> /jsxsd/bysj/toFindBysj.do)
/// 8)  盲评论文审核 (/view/bysj/sjmpzd_find.jsp -> /jsxsd/bysj/toFindBysjmpzd.do)
/// 9)  明评论文评阅 (/view/bysj/gkpy_query.jsp -> /jsxsd/bysj/toFindBysjpy.do)
/// 10) 盲评论文评阅 (/view/bysj/mppy_query.jsp -> /jsxsd/bysj/toFindBysjmp.do)
/// 11) 成绩录入     (/view/bysj/bysjcjlr_find.jsp -> /jsxsd/bysj/toFindCjlr.do)

enum GraduationMode: Hashable, CaseIterable {
    case topics
    case studentSelection
    case taskBook
    case openingReport
    case guidanceProcess
    case midtermReport
    case openReviewAudit
    case blindReviewAudit
    case openPaperEvaluate
    case blindPaperEvaluate
    case thesisGradeEntry

    var stepIndex: Int {
        switch self {
        case .topics: return 0
        case .studentSelection: return 1
        case .taskBook: return 2
        case .openingReport: return 3
        case .guidanceProcess: return 4
        case .midtermReport: return 5
        case .openReviewAudit: return 6
        case .blindReviewAudit: return 7
        case .openPaperEvaluate: return 8
        case .blindPaperEvaluate: return 9
        case .thesisGradeEntry: return 10
        }
    }

    var shortStageName: String {
        switch self {
        case .topics: return "课题申报"
        case .studentSelection: return "学生选题"
        case .taskBook: return "任务书"
        case .openingReport: return "开题"
        case .guidanceProcess: return "过程指导"
        case .midtermReport: return "中期"
        case .openReviewAudit: return "明评审核"
        case .blindReviewAudit: return "盲评审核"
        case .openPaperEvaluate: return "明评评阅"
        case .blindPaperEvaluate: return "盲评评阅"
        case .thesisGradeEntry: return "成绩录入"
        }
    }

    var stageIcon: String {
        switch self {
        case .topics: return "lightbulb"
        case .studentSelection: return "person.2.circle"
        case .taskBook: return "doc.text"
        case .openingReport: return "doc.richtext"
        case .guidanceProcess: return "person.2"
        case .midtermReport: return "flag"
        case .openReviewAudit: return "eye.circle"
        case .blindReviewAudit: return "eye.slash.circle"
        case .openPaperEvaluate: return "doc.text.magnifyingglass"
        case .blindPaperEvaluate: return "lock.doc"
        case .thesisGradeEntry: return "graduationcap"
        }
    }

    var emptySubtitle: String {
        switch self {
        case .topics: return "当前页暂无已申报的毕业设计课题，可尝试切换届别或翻页查看。"
        case .studentSelection: return "当前届别暂无待确认或已选课题的学生记录。"
        case .taskBook: return "暂无需要下达或已填报的任务书记录。"
        case .openingReport: return "当前筛选下暂无学生开题报告。"
        case .guidanceProcess: return "暂无过程指导记录与学生提问。"
        case .midtermReport: return "当前届别暂无中期检查报告记录。"
        case .openReviewAudit: return "暂无待审核的明评论文初稿。"
        case .blindReviewAudit: return "暂无待审核的盲评论文。"
        case .openPaperEvaluate: return "暂无分配给本人的公开评阅论文。"
        case .blindPaperEvaluate: return "暂无分配给本人的盲评论文。"
        case .thesisGradeEntry: return "当前届别暂无可录入或已录入的毕业设计成绩。"
        }
    }

    var querySpec: DomainQuerySpec? {
        switch self {
        case .topics:
            return nil
        case .studentSelection:
            return DomainQuerySpec(
                title: "学生选题处理",
                subtitle: "按届别、院系、来源与题目类别筛选学生毕业设计选题",
                icon: "person.2.circle",
                tint: .purple,
                entryPath: "/view/bysj/xsxt_find.jsp",
                queryPath: "/jsxsd/bysj/xsxtcl.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：确认/驳回学生选题操作已锁定为只读预览，支持按届别实时查询。"
            )
        case .taskBook:
            return DomainQuerySpec(
                title: "任务书填报",
                subtitle: "查询本人指导课题任务书下达情况",
                icon: "doc.text",
                tint: .purple,
                entryPath: "/view/bysj/rws_find.jsp",
                queryPath: "/jsxsd/bysj/findrws.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：任务书保存与下发在原生端锁定为只读预览，请确认后切网页提交。"
            )
        case .openingReport:
            return DomainQuerySpec(
                title: "开题报告查看",
                subtitle: "查询并审阅指导学生的开题报告列表",
                icon: "doc.richtext",
                tint: .purple,
                entryPath: "/view/bysj/ktbg_find.jsp",
                queryPath: "/jsxsd/bysj/findktbg.do",
                autoQueryOnLoad: true
            )
        case .guidanceProcess:
            return DomainQuerySpec(
                title: "过程指导情况",
                subtitle: "查看毕业设计过程指导提问与记录状态",
                icon: "person.2",
                tint: .purple,
                entryPath: "/view/bysj/sjzd_find.jsp",
                queryPath: "/jsxsd/bysj/toFindGczd.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：新增过程指导评语或提问已锁定为只读预览。"
            )
        case .midtermReport:
            return DomainQuerySpec(
                title: "中期报告填报",
                subtitle: "按届别、课题名称与学生姓名查询中期检查情况",
                icon: "flag",
                tint: .purple,
                entryPath: "/view/bysj/zqbg_find.jsp",
                queryPath: "/jsxsd/bysj/fingzqbg.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：中期检查填报保存操作已在原生端锁定为只读预览。"
            )
        case .openReviewAudit:
            return DomainQuerySpec(
                title: "明评论文审核",
                subtitle: "查询指导学生明评论文初稿提交与指导教师审核状态",
                icon: "eye.circle",
                tint: .purple,
                entryPath: "/view/bysj/sjpy_find.jsp",
                queryPath: "/jsxsd/bysj/toFindBysj.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：明评论文审核意见提交已锁定为只读预览。"
            )
        case .blindReviewAudit:
            return DomainQuerySpec(
                title: "盲评论文审核",
                subtitle: "查询盲评论文指导教师审核列表与状态",
                icon: "eye.slash.circle",
                tint: .purple,
                entryPath: "/view/bysj/sjmpzd_find.jsp",
                queryPath: "/jsxsd/bysj/toFindBysjmpzd.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：盲评审核意见提交已锁定为只读预览。"
            )
        case .openPaperEvaluate:
            return DomainQuerySpec(
                title: "明评论文评阅",
                subtitle: "查询待评阅的公开评阅论文清单",
                icon: "eye.circle",
                tint: .purple,
                entryPath: "/view/bysj/gkpy_query.jsp",
                queryPath: "/jsxsd/bysj/toFindBysjpy.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：论文评分与评阅结论提交已在原生端锁定为只读预览。"
            )
        case .blindPaperEvaluate:
            return DomainQuerySpec(
                title: "盲评论文评阅",
                subtitle: "查询分配至本人的盲评毕业论文清单",
                icon: "eye.slash.circle",
                tint: .purple,
                entryPath: "/view/bysj/mppy_query.jsp",
                queryPath: "/jsxsd/bysj/toFindBysjmp.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：盲评论文评分与提交操作已在原生端锁定为只读预览。"
            )
        case .thesisGradeEntry:
            return DomainQuerySpec(
                title: "毕业设计成绩录入",
                subtitle: "按届别查询指导/答辩学生毕业设计成绩清单",
                icon: "graduationcap",
                tint: .purple,
                entryPath: "/view/bysj/bysjcjlr_find.jsp",
                queryPath: "/jsxsd/bysj/toFindCjlr.do",
                autoQueryOnLoad: true,
                readOnlyNotice: "安全保护：毕业设计最终成绩保存与送审已锁定为只读预览，不发起真实写入。"
            )
        }
    }
}

struct GraduationView: View {
    let mode: GraduationMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        if let spec = mode.querySpec {
            GraduationQueryView(mode: mode, spec: spec, onOpenWeb: onOpenWeb)
        } else {
            GraduationTopicsView(onOpenWeb: onOpenWeb)
        }
    }
}

// MARK: - 毕业设计全流程 11 步进度条 / 阶段标识

private struct GraduationStageHeader: View {
    let currentMode: GraduationMode

    private var progressFraction: Double {
        Double(currentMode.stepIndex + 1) / Double(GraduationMode.allCases.count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Label("毕业设计全流程", systemImage: "point.topleft.down.curvedto.point.bottomright.up")
                    .font(AppFont.f(11.5, .semibold))
                    .foregroundStyle(.purple)
                Text("阶段 \(currentMode.stepIndex + 1) / \(GraduationMode.allCases.count) · \(currentMode.shortStageName)")
                    .font(AppFont.f(11, .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%.0f%%", progressFraction * 100))
                    .font(AppFont.f(11, .bold))
                    .foregroundStyle(.purple)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.purple.opacity(0.12))
                    Capsule()
                        .fill(LinearGradient(colors: [.purple.opacity(0.75), .indigo], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(12, geo.size.width * progressFraction))
                }
            }
            .frame(height: 5)

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(GraduationMode.allCases, id: \.self) { step in
                            let isCurrent = step == currentMode
                            let isPast = step.stepIndex < currentMode.stepIndex
                            HStack(spacing: 4) {
                                Image(systemName: isPast ? "checkmark.circle.fill" : step.stageIcon)
                                    .font(AppFont.f(10.5))
                                Text(step.shortStageName)
                                    .font(AppFont.f(10.5, isCurrent ? .bold : .medium))
                            }
                            .foregroundStyle(isCurrent ? .white : (isPast ? .purple : .secondary))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                isCurrent ? Color.purple : (isPast ? Color.purple.opacity(0.12) : Color.primary.opacity(0.05)),
                                in: Capsule()
                            )
                            .id(step)

                            if step.stepIndex < GraduationMode.allCases.count - 1 {
                                Image(systemName: "chevron.right")
                                    .font(AppFont.f(8.5, .semibold))
                                    .foregroundStyle(.tertiary)
                            }
                        }
                    }
                }
                .onAppear {
                    proxy.scrollTo(currentMode, anchor: .center)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(PlatformColor.cardBg.opacity(0.72), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.purple.opacity(0.16)))
        .padding(.horizontal, 20)
    }
}

// MARK: - 1. 课题申报管理

private struct GraduationTopicsView: View {
    @EnvironmentObject var auth: Auth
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
        GradHelper.filterRows(table.rows, search: searchText)
    }

    private var previewInfo: (title: String, path: String) {
        if let idx = selectedRowIndex, let id = GradHelper.extractID(from: table.allRowLinks(at: idx)) {
            return ("预览选中课题详情", "/jsxsd/view/bysj/kt_Mx.jsp?id=\(id)")
        }
        return ("新建空白课题预览", "/jsxsd/view/bysj/kt_Mx.jsp")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "课题申报管理",
                subtitle: "管理毕业设计申报题目、第二指导老师与审核状态",
                icon: "lightbulb",
                tint: .purple,
                busy: loading,
                webPath: "/bysj/jskt.do",
                extraButtonTitle: previewInfo.title,
                extraButtonIcon: selectedRowIndex != nil ? "doc.text.magnifyingglass" : "doc.badge.plus",
                onExtraButton: {
                    let info = previewInfo
                    drilldown = DrilldownTarget(
                        title: info.title,
                        path: info.path,
                        readOnlyReason: "安全保护：当前以只读 GET 预览课题申报表单结构，不会真实提交或修改课题。"
                    )
                },
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await fetch(page: pageIndex) } }
            )

            GraduationStageHeader(currentMode: .topics)

            ReadOnlySafetyBanner(message: "安全保护：新课题申报、修改与送审在原生端锁定为只读预览；选中列表项可预览详情，或打开新建空白表单预览。") {
                onOpenWeb("/bysj/jskt.do")
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载课题列表…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/bysj/jskt.do",
                    onRetry: { Task { await fetch(page: pageIndex) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                if !table.rows.isEmpty {
                    GradMetricStrip(metrics: GradHelper.metrics(for: table, mode: .topics))
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await fetch(page: next) }
                        }
                        if selectedRowIndex != nil {
                            Button("取消选中") { selectedRowIndex = nil }
                                .buttonStyle(.borderless)
                                .font(AppFont.f(11))
                        }
                        Spacer()
                        if !table.rows.isEmpty {
                            GradSearchField(placeholder: "筛选课题名称/类别/状态…", text: $searchText)
                            GradViewToggle(showCards: $showCards)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await fetch(page: next) }
                        }
                        if !table.rows.isEmpty {
                            HStack(spacing: 8) {
                                GradSearchField(placeholder: "筛选课题名称/类别/状态…", text: $searchText)
                                GradViewToggle(showCards: $showCards)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)

                if table.rows.isEmpty {
                    GradEmptyState(icon: "lightbulb", title: "暂无课题记录", subtitle: GraduationMode.topics.emptySubtitle)
                } else if showCards {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(filteredRows, id: \.index) { item in
                                GradItemCard(
                                    mode: .topics,
                                    headers: table.headers,
                                    row: item.row,
                                    links: table.allRowLinks(at: item.index),
                                    isSelected: selectedRowIndex == item.index,
                                    onTapCard: {
                                        selectedRowIndex = (selectedRowIndex == item.index) ? nil : item.index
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
                        title: "课题申报管理",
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
        .task { await fetch(page: 1) }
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
                html = try await Net.get("/bysj/jskt.do")
                savedFormFields = GradHelper.captureFormFields(from: html, mergingInto: [:])
            } else {
                var payload = savedFormFields
                payload["pageIndex"] = "\(page)"
                html = try await Net.post("/bysj/jskt.do", form: payload)
                savedFormFields = GradHelper.captureFormFields(from: html, mergingInto: savedFormFields)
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

// MARK: - 2~11. 毕业设计查询流程阶段通用专属视图

private struct GraduationQueryView: View {
    @EnvironmentObject var auth: Auth
    let mode: GraduationMode
    let spec: DomainQuerySpec
    var onOpenWeb: (String) -> Void

    @State private var fields: [FormField] = []
    @State private var values: [String: String] = [:]
    @State private var table: HTMLTable? = nil
    @State private var loadingInit = true
    @State private var querying = false
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?
    @State private var searchText = ""
    @State private var showCards = true

    private var visibleFields: [FormField] { fields.filter { !$0.isHidden } }

    private var filteredRows: [(index: Int, row: [String])] {
        guard let tb = table else { return [] }
        return GradHelper.filterRows(tb.rows, search: searchText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: spec.title,
                subtitle: spec.subtitle,
                icon: spec.icon,
                tint: .purple,
                busy: loadingInit || querying,
                webPath: spec.entryPath,
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await loadInitial(forceQuery: true) } }
            )

            GraduationStageHeader(currentMode: mode)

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
                if !visibleFields.isEmpty {
                    filterCard.padding(.horizontal, 20)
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
                    ProgressView("正在查询\(spec.title)…").frame(maxWidth: .infinity)
                    Spacer()
                } else if let tb = table {
                    if !tb.rows.isEmpty {
                        GradMetricStrip(metrics: GradHelper.metrics(for: tb, mode: mode))
                        HStack(spacing: 8) {
                            Text("共 \(filteredRows.count) / \(tb.rows.count) 条")
                                .font(AppFont.f(11))
                                .foregroundStyle(.secondary)
                            Spacer()
                            GradSearchField(placeholder: "筛选课题/学生/学号/状态…", text: $searchText)
                            GradViewToggle(showCards: $showCards)
                        }
                        .padding(.horizontal, 20)
                    }

                    if tb.rows.isEmpty {
                        GradEmptyState(icon: mode.stageIcon, title: "暂无\(mode.shortStageName)记录", subtitle: mode.emptySubtitle)
                    } else if showCards {
                        ScrollView {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 10)], alignment: .leading, spacing: 10) {
                                ForEach(filteredRows, id: \.index) { item in
                                    GradItemCard(
                                        mode: mode,
                                        headers: tb.headers,
                                        row: item.row,
                                        links: tb.allRowLinks(at: item.index),
                                        isSelected: false,
                                        onTapCard: {},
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
                            title: spec.title,
                            table: tb,
                            showHeader: false,
                            onRefresh: { Task { await runQuery() } },
                            onOpenLink: { href, linkTitle in
                                drilldown = DrilldownTarget(title: linkTitle, path: href)
                            }
                        )
                        .padding(.horizontal, 20)
                    }
                } else {
                    GradEmptyState(icon: mode.stageIcon, title: "点击「查询」加载数据", subtitle: mode.emptySubtitle)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: spec.entryPath) { await loadInitial(forceQuery: true) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var filterCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 320), spacing: 12)], alignment: .leading, spacing: 10) {
                ForEach(visibleFields) { f in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(f.label.isEmpty ? f.name : f.label)
                            .font(AppFont.f(11, .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if f.type == "select" {
                            Picker("", selection: Binding(
                                get: { values[f.name] ?? f.value },
                                set: { values[f.name] = $0 }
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
                }
            }

            HStack(spacing: 8) {
                Button {
                    Task { await runQuery() }
                } label: {
                    Label("查询", systemImage: "magnifyingglass")
                }
                .buttonStyle(.borderedProminent)
                .tint(.purple)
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

    private func loadInitial(forceQuery: Bool) async {
        loadingInit = true
        error = nil
        sessionExpired = false
        defer { loadingInit = false }
        do {
            let html = try await Net.get(spec.entryPath)
            let forms = HTMLFormParser.parseForms(html)
            let primary = forms.first(where: { !$0.visibleFields.isEmpty }) ?? forms.first
            fields = primary?.fields ?? []
            var next: [String: String] = [:]
            for f in fields where !f.name.isEmpty { next[f.name] = f.value }
            values = next
            loadingInit = false
            if forceQuery && spec.autoQueryOnLoad {
                await runQuery()
            } else {
                table = nil
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载筛选条件失败：\(error.localizedDescription)"
        }
    }

    private func runQuery() async {
        querying = true
        error = nil
        sessionExpired = false
        defer { querying = false }
        do {
            var payload: [String: String] = [:]
            for f in fields where !f.name.isEmpty {
                payload[f.name] = values[f.name] ?? f.value
            }
            let html = try await Net.post(spec.queryPath, form: payload, relativeTo: spec.entryPath)
            let parsed = HTMLTable.parse(html) ?? HTMLFormParser.parsePage(html, path: spec.queryPath).table
            table = parsed ?? HTMLTable(headers: ["状态"], rows: [], isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 毕业设计专属卡片与组件

private struct GradItemCard: View {
    let mode: GraduationMode
    let headers: [String]
    let row: [String]
    let links: [HTMLTableLink]
    let isSelected: Bool
    var onTapCard: () -> Void
    var onOpenLink: (String, String) -> Void

    private var topicTitle: String {
        if let col = GradHelper.findColumn(in: headers, keywords: ["课题名称", "题目名称", "题目", "课题", "论文题目", "名称"]),
           let v = row[safe: col], !v.isEmpty { return v }
        return row.first(where: { !$0.isEmpty && $0.count > 2 && Int($0) == nil }) ?? mode.shortStageName
    }

    private var studentText: String? {
        let name = GradHelper.findColumn(in: headers, keywords: ["学生姓名", "姓名", "学生"]).flatMap { row[safe: $0] }?.trimmingCharacters(in: .whitespaces)
        let sid = GradHelper.findColumn(in: headers, keywords: ["学号"]).flatMap { row[safe: $0] }?.trimmingCharacters(in: .whitespaces)
        switch (name, sid) {
        case let (n?, s?) where !n.isEmpty && !s.isEmpty && n != s: return "\(n)（\(s)）"
        case let (n?, _) where !n.isEmpty: return n
        case let (_, s?) where !s.isEmpty: return s
        default: return nil
        }
    }

    private var cohortText: String? {
        guard let col = GradHelper.findColumn(in: headers, keywords: ["届别", "届", "年级", "学年"]),
              let v = row[safe: col]?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        return v
    }

    private var statusText: String? {
        guard let col = GradHelper.findColumn(in: headers, keywords: ["审核状态", "状态", "结果", "结论", "选题状态"]),
              let v = row[safe: col]?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        return v
    }

    private var scoreValue: Double? {
        guard let col = GradHelper.findColumn(in: headers, keywords: ["总成绩", "最终成绩", "成绩", "评分", "得分", "分值"]) else { return nil }
        return GradHelper.parseNumber(row[safe: col])
    }

    private var statusTint: Color {
        guard let s = statusText else { return .purple }
        if s.contains("驳回") || s.contains("退回") || s.contains("不通过") || s.contains("未通过") || s.contains("不及格") { return .red }
        if s.contains("通过") || s.contains("完成") || s.contains("已确认") || s.contains("已评") || s.contains("已录入") || s.contains("已选") { return .green }
        if s.contains("待") || s.contains("审") || s.contains("未") { return .orange }
        return .purple
    }

    private var detailPairs: [(String, String)] {
        headers.enumerated().compactMap { idx, h in
            guard let v = row[safe: idx]?.trimmingCharacters(in: .whitespaces), !v.isEmpty,
                  v != topicTitle, v != statusText, v != cohortText, !h.contains("操作") else { return nil }
            if h.contains("学生姓名") || h.contains("学号") { return nil }
            return (h.isEmpty ? "字段\(idx + 1)" : h, v)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(topicTitle)
                        .font(AppFont.f(13, .semibold))
                        .lineLimit(2)
                        .textSelection(.enabled)
                    HStack(spacing: 6) {
                        if let st = studentText {
                            Label(st, systemImage: "person")
                                .font(AppFont.f(11))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        if let co = cohortText {
                            GradPill(text: co, tint: .indigo)
                        }
                    }
                }
                Spacer(minLength: 4)
                if let score = scoreValue {
                    Text(GradHelper.formatNumber(score))
                        .font(AppFont.f(15, .bold))
                        .foregroundStyle(score >= 85 ? .green : (score >= 60 ? .blue : .red))
                } else if let s = statusText {
                    GradPill(text: s, tint: statusTint)
                }
            }

            if scoreValue != nil, let s = statusText {
                GradPill(text: s, tint: statusTint)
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
                            onOpenLink(link.url, "\(topicTitle) - \(link.label)")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .tint(.purple)
                    }
                    Spacer()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            isSelected ? Color.purple.opacity(0.10) : PlatformColor.cardBg.opacity(0.85),
            in: RoundedRectangle(cornerRadius: 12)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isSelected ? Color.purple.opacity(0.6) : Color.primary.opacity(0.08), lineWidth: isSelected ? 1.5 : 1)
        )
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture(perform: onTapCard)
    }
}

private struct GradMetric: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let tint: Color
    let icon: String
}

private struct GradMetricStrip: View {
    let metrics: [GradMetric]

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

private struct GradPill: View {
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

private struct GradSearchField: View {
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

private struct GradViewToggle: View {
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

private struct GradEmptyState: View {
    let icon: String
    let title: String
    let subtitle: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(AppFont.f(30)).foregroundStyle(.purple.opacity(0.7))
            Text(title).font(AppFont.f(13.5, .medium)).foregroundStyle(.secondary)
            Text(subtitle).font(AppFont.f(11.5)).foregroundStyle(.tertiary).multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private enum GradHelper {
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
            .replacingOccurrences(of: "分", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned)
    }

    static func formatNumber(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }

    static func metrics(for table: HTMLTable, mode: GraduationMode) -> [GradMetric] {
        let totalLabel: String
        switch mode {
        case .topics: totalLabel = "题目数"
        case .studentSelection: totalLabel = "选题记录"
        case .openPaperEvaluate, .blindPaperEvaluate: totalLabel = "论文数"
        case .thesisGradeEntry: totalLabel = "成绩条数"
        default: totalLabel = "记录数"
        }

        let statusCol = findColumn(in: table.headers, keywords: ["审核状态", "状态", "结论", "结果", "选题状态"])
        var selected = 0, pending = 0, done = 0, rejected = 0
        for row in table.rows {
            let txt = statusCol.flatMap { row[safe: $0] } ?? row.joined(separator: " ")
            if txt.contains("驳回") || txt.contains("退回") || txt.contains("不通过") || txt.contains("未通过") {
                rejected += 1
            } else if txt.contains("已选") || txt.contains("确认") {
                selected += 1
            } else if txt.contains("通过") || txt.contains("完成") || txt.contains("已评") || txt.contains("已录入") || txt.contains("已提交") {
                done += 1
            } else if txt.contains("待审") || txt.contains("审核中") || txt.contains("待评") || txt.contains("待处理") || txt.contains("未提交") || txt.contains("待确认") {
                pending += 1
            }
        }

        var list = [GradMetric(label: totalLabel, value: "\(table.rows.count)", tint: .purple, icon: mode.stageIcon)]
        if selected > 0 { list.append(GradMetric(label: "已选/已确认", value: "\(selected)", tint: .blue, icon: "person.badge.plus")) }
        if pending > 0 { list.append(GradMetric(label: "待审核/待办", value: "\(pending)", tint: .orange, icon: "clock")) }
        if done > 0 { list.append(GradMetric(label: "已完成/通过", value: "\(done)", tint: .green, icon: "checkmark.circle")) }
        if rejected > 0 { list.append(GradMetric(label: "驳回/退回", value: "\(rejected)", tint: .red, icon: "xmark.circle")) }

        if let scoreCol = findColumn(in: table.headers, keywords: ["总成绩", "最终成绩", "成绩", "评分", "得分", "分值"]) {
            let nums = table.rows.compactMap { parseNumber($0[safe: scoreCol]) }.filter { $0 > 0 && $0 <= 100 }
            if !nums.isEmpty {
                let avg = nums.reduce(0, +) / Double(nums.count)
                list.append(GradMetric(label: "平均成绩", value: String(format: "%.1f", avg), tint: .indigo, icon: "chart.line.uptrend.xyaxis"))
            }
        }
        return list
    }
}
