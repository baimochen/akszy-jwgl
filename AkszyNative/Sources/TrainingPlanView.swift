import SwiftUI

/// 培养方案、教学计划与开课/专业申请专属原生套件（覆盖 7 项）：
/// 1) 培养方案版本 (/jspyfa/pyfadg_query) —— 方案版本卡片浏览 + 详情下钻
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
            TrainingPlanQueryView(
                config: TrainingPlanQueryConfig(
                    title: "专业培养方案",
                    subtitle: "按学院、年级与专业级联查询人才培养方案",
                    icon: "map",
                    entryPath: "/jspyfa/pyfa_find",
                    queryPath: "/jsxsd/jspyfa/zypyfa_query",
                    cascadeFields: ["xsyx", "xsnj"],
                    requiredFields: ["xszy": "专业"],
                    emptyHint: "请先选择学院、年级与专业后查询人才培养方案",
                    kind: .majorPlan
                ),
                onOpenWeb: onOpenWeb
            )
        case .majorProgress:
            TrainingPlanQueryView(
                config: TrainingPlanQueryConfig(
                    title: "专业教学进程",
                    subtitle: "按学年学期、学院、年级与专业查看开课进程安排",
                    icon: "list.bullet.indent",
                    entryPath: "/jspyfa/zyjxjc_query",
                    queryPath: "/jsxsd/jspyfa/zyjxjc_list",
                    cascadeFields: ["xsyx", "xsnj", "xszy"],
                    requiredFields: ["xszy": "专业"],
                    emptyHint: "请选择学期与专业后查看各学期开课进程",
                    kind: .majorProgress
                ),
                onOpenWeb: onOpenWeb
            )
        case .teachingPlan:
            TrainingPlanQueryView(
                config: TrainingPlanQueryConfig(
                    title: "教学计划",
                    subtitle: "按学院、年级与专业查询课程教学计划学时与学分",
                    icon: "list.bullet.rectangle",
                    entryPath: "/jspyfa/jxjh_query",
                    queryPath: "/jsxsd/jspyfa/jxjh_list",
                    cascadeFields: ["xsyx", "xsnj"],
                    requiredFields: ["xszy": "专业"],
                    emptyHint: "请选择学院、年级与专业后加载教学计划学分学时",
                    kind: .teachingPlan
                ),
                onOpenWeb: onOpenWeb
            )
        case .electiveOpenApply:
            ElectiveOpenApplyView(onOpenWeb: onOpenWeb)
        case .specialCourseApply:
            SpecialCourseApplyView(onOpenWeb: onOpenWeb)
        case .majorApply:
            MajorApplyView(onOpenWeb: onOpenWeb)
        }
    }
}

// MARK: - 1. 培养方案版本

private struct TrainingPlanVersionsView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?
    @State private var searchText = ""
    @State private var showCards = true
    @State private var selectedGrade = "全部"

    private var gradeCol: Int? {
        TPHelper.findColumn(in: table.headers, keywords: ["年级", "届", "版本", "年份"])
    }

    private var availableGrades: [String] {
        var set = Set<String>()
        for row in table.rows {
            if let g = extractGrade(from: row) {
                set.insert(g)
            }
        }
        return ["全部"] + set.sorted(by: >)
    }

    private var filteredRows: [(index: Int, row: [String])] {
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        return table.rows.enumerated().compactMap { idx, row in
            if selectedGrade != "全部" {
                guard extractGrade(from: row) == selectedGrade else { return nil }
            }
            if !q.isEmpty && !row.contains(where: { $0.lowercased().contains(q) }) {
                return nil
            }
            return (idx, row)
        }
    }

    private var summaryChips: [TPMetric] {
        let gradeCount = max(0, availableGrades.count - 1)
        let collegeCol = TPHelper.findColumn(in: table.headers, keywords: ["学院", "院系", "部门"])
        let majorCol = TPHelper.findColumn(in: table.headers, keywords: ["专业"])
        var colleges = Set<String>()
        var majors = Set<String>()
        for row in table.rows {
            if let c = collegeCol, let v = row[safe: c]?.trimmingCharacters(in: .whitespaces), !v.isEmpty {
                colleges.insert(v)
            }
            if let m = majorCol, let v = row[safe: m]?.trimmingCharacters(in: .whitespaces), !v.isEmpty {
                majors.insert(v)
            }
        }
        var chips: [TPMetric] = [
            TPMetric(label: "方案版本", value: "\(table.rows.count)", tint: .indigo, icon: "doc.on.doc"),
        ]
        if gradeCount > 0 {
            chips.append(TPMetric(label: "涵盖年级", value: "\(gradeCount)", tint: .blue, icon: "calendar"))
        }
        if !colleges.isEmpty {
            chips.append(TPMetric(label: "涉及学院", value: "\(colleges.count)", tint: .teal, icon: "building.2"))
        }
        if !majors.isEmpty {
            chips.append(TPMetric(label: "涉及专业", value: "\(majors.count)", tint: .purple, icon: "graduationcap"))
        }
        return chips
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "培养方案版本",
                subtitle: "各年级人才培养方案大纲总览（点击卡片或「查看」可打开方案详情）",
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
                if !table.rows.isEmpty {
                    TPMetricStrip(metrics: summaryChips)
                    toolbarRow
                }

                if table.rows.isEmpty {
                    TPEmptyState(icon: "doc.on.doc", title: "暂无培养方案版本", subtitle: "当前账号下未查询到已发布的培养方案大纲。")
                } else if showCards {
                    ScrollView {
                        if filteredRows.isEmpty {
                            TPEmptyState(icon: "magnifyingglass", title: "无匹配版本", subtitle: "请调整筛选关键词或年级标签。")
                                .padding(.top, 40)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 12)], alignment: .leading, spacing: 12) {
                                ForEach(filteredRows, id: \.index) { item in
                                    TPVersionCard(
                                        headers: table.headers,
                                        row: item.row,
                                        gradeTag: extractGrade(from: item.row),
                                        links: table.allRowLinks(at: item.index),
                                        onOpenLink: { href, linkTitle in
                                            drilldown = DrilldownTarget(title: linkTitle, path: href)
                                        }
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 16)
                        }
                    }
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await load() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var toolbarRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                gradeFilterChips
                Spacer(minLength: 8)
                searchAndToggle
            }
            VStack(alignment: .leading, spacing: 8) {
                gradeFilterChips
                searchAndToggle
            }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private var gradeFilterChips: some View {
        if availableGrades.count > 2 {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(availableGrades, id: \.self) { g in
                        Button(g) {
                            selectedGrade = g
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(selectedGrade == g ? .indigo : .secondary)
                    }
                }
            }
        }
    }

    private var searchAndToggle: some View {
        HStack(spacing: 8) {
            TPSearchField(placeholder: "搜索方案名称/专业/学院…", text: $searchText)
            TPViewToggle(showCards: $showCards)
        }
    }

    private func extractGrade(from row: [String]) -> String? {
        if let gc = gradeCol, let val = row[safe: gc], !val.isEmpty {
            if let g = TPHelper.extractYearGrade(val) { return g }
            if val.count <= 10 { return val }
        }
        for cell in row {
            if let g = TPHelper.extractYearGrade(cell) { return g }
        }
        return nil
    }

    private func load() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/jspyfa/pyfadg_query")
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
            selectedGrade = "全部"
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

private struct TPVersionCard: View {
    let headers: [String]
    let row: [String]
    let gradeTag: String?
    let links: [HTMLTableLink]
    var onOpenLink: (String, String) -> Void

    private var titleText: String {
        let col = TPHelper.findColumn(in: headers, keywords: ["名称", "方案", "大纲", "标题", "专业"])
        if let col, let v = row[safe: col], !v.isEmpty { return v }
        return row.first(where: { !$0.isEmpty && $0.count > 2 }) ?? "培养方案版本"
    }

    private var detailPairs: [(String, String)] {
        headers.enumerated().compactMap { idx, h in
            guard let v = row[safe: idx]?.trimmingCharacters(in: .whitespaces),
                  !v.isEmpty, v != titleText,
                  !h.contains("操作") else { return nil }
            return (h.isEmpty ? "字段\(idx + 1)" : h, v)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "doc.text.fill")
                    .font(AppFont.f(14))
                    .foregroundStyle(.indigo)
                    .frame(width: 28, height: 28)
                    .background(Color.indigo.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                VStack(alignment: .leading, spacing: 3) {
                    Text(titleText)
                        .font(AppFont.f(13.5, .semibold))
                        .lineLimit(2)
                        .textSelection(.enabled)
                    if let gradeTag {
                        TPPill(text: gradeTag, tint: .indigo)
                    }
                }
                Spacer(minLength: 4)
                Button {
                    let summary = ([titleText] + detailPairs.map { "\($0.0)：\($0.1)" }).joined(separator: " | ")
                    PlatformPasteboard.copy(summary)
                } label: {
                    Image(systemName: "doc.on.doc")
                        .font(AppFont.f(11))
                }
                .buttonStyle(.borderless)
                .foregroundStyle(.secondary)
                .desktopHelp("复制版本摘要")
            }

            if !detailPairs.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 120), spacing: 8)], alignment: .leading, spacing: 6) {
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
                        Button {
                            onOpenLink(link.url, "\(titleText) - \(link.label)")
                        } label: {
                            Label(link.label, systemImage: "arrow.up.right.square")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .tint(.indigo)
                    }
                    Spacer()
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }
}

// MARK: - 2/3/4. 专业培养方案 / 专业教学进程 / 教学计划（级联筛选 + 课程学分学时汇总卡片）

private struct TrainingPlanQueryConfig {
    enum Kind { case majorPlan, majorProgress, teachingPlan }
    let title: String
    let subtitle: String
    let icon: String
    let entryPath: String
    let queryPath: String
    let cascadeFields: Set<String>
    let requiredFields: [String: String]
    let emptyHint: String
    let kind: Kind
}

private struct TrainingPlanQueryView: View {
    @EnvironmentObject var auth: Auth
    let config: TrainingPlanQueryConfig
    var onOpenWeb: (String) -> Void

    @State private var fields: [FormField] = []
    @State private var values: [String: String] = [:]
    @State private var table: HTMLTable? = nil
    @State private var loadingInit = true
    @State private var querying = false
    @State private var error: String?
    @State private var validationHint: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?
    @State private var searchText = ""
    @State private var showCards = true
    @State private var propertyFilter = "全部"

    private var visibleFields: [FormField] { fields.filter { !$0.isHidden } }

    private var missingRequiredLabel: String? {
        for (name, label) in config.requiredFields {
            if (values[name] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                return label
            }
        }
        return nil
    }

    private var propertyOptions: [String] {
        guard let tb = table,
              let col = TPHelper.findColumn(in: tb.headers, keywords: ["性质", "属性", "类别", "模块"]) else {
            return []
        }
        var set = Set<String>()
        for row in tb.rows {
            if let v = row[safe: col]?.trimmingCharacters(in: .whitespaces), !v.isEmpty, v.count <= 12 {
                set.insert(v)
            }
        }
        return set.count >= 2 ? ["全部"] + set.sorted() : []
    }

    private var filteredRows: [(index: Int, row: [String])] {
        guard let tb = table else { return [] }
        let q = searchText.trimmingCharacters(in: .whitespaces).lowercased()
        let propCol = TPHelper.findColumn(in: tb.headers, keywords: ["性质", "属性", "类别", "模块"])
        return tb.rows.enumerated().compactMap { idx, row in
            if propertyFilter != "全部", let col = propCol {
                guard row[safe: col]?.trimmingCharacters(in: .whitespaces) == propertyFilter else { return nil }
            }
            if !q.isEmpty && !row.contains(where: { $0.lowercased().contains(q) }) {
                return nil
            }
            return (idx, row)
        }
    }

    private var metrics: [TPMetric] {
        guard let tb = table, !tb.rows.isEmpty else { return [] }
        let creditCol = TPHelper.findColumn(in: tb.headers, keywords: ["学分"])
        let totalHourCol = TPHelper.findColumn(in: tb.headers, keywords: ["总学时", "学时"])
        let theoryHourCol = TPHelper.findColumn(in: tb.headers, keywords: ["理论学时", "讲授学时", "理论"])
        let practiceHourCol = TPHelper.findColumn(in: tb.headers, keywords: ["实践学时", "实验学时", "实训学时", "实验", "实践"])
        let propCol = TPHelper.findColumn(in: tb.headers, keywords: ["性质", "属性", "必修"])

        var sumCredits = 0.0, hasCredits = false
        var sumHours = 0.0, hasHours = false
        var sumTheory = 0.0, hasTheory = false
        var sumPractice = 0.0, hasPractice = false
        var requiredCount = 0, electiveCount = 0

        for row in tb.rows {
            if let c = creditCol, let n = TPHelper.parseNumber(row[safe: c]) {
                sumCredits += n; hasCredits = true
            }
            if let h = totalHourCol, let n = TPHelper.parseNumber(row[safe: h]) {
                sumHours += n; hasHours = true
            }
            if let th = theoryHourCol, th != totalHourCol, let n = TPHelper.parseNumber(row[safe: th]) {
                sumTheory += n; hasTheory = true
            }
            if let ph = practiceHourCol, ph != totalHourCol, let n = TPHelper.parseNumber(row[safe: ph]) {
                sumPractice += n; hasPractice = true
            }
            if let pc = propCol, let pv = row[safe: pc] {
                if pv.contains("必") { requiredCount += 1 }
                else if pv.contains("选") { electiveCount += 1 }
            }
        }

        var list: [TPMetric] = [
            TPMetric(label: "课程/条目", value: "\(tb.rows.count)", tint: .indigo, icon: "books.vertical"),
        ]
        if hasCredits {
            list.append(TPMetric(label: "总学分", value: TPHelper.formatNumber(sumCredits), tint: .blue, icon: "rosette"))
        }
        if hasHours {
            list.append(TPMetric(label: "总学时", value: TPHelper.formatNumber(sumHours), tint: .teal, icon: "clock"))
        }
        if hasTheory {
            list.append(TPMetric(label: "理论学时", value: TPHelper.formatNumber(sumTheory), tint: .cyan, icon: "book"))
        }
        if hasPractice {
            list.append(TPMetric(label: "实践/实验", value: TPHelper.formatNumber(sumPractice), tint: .orange, icon: "wrench.and.screwdriver"))
        }
        if requiredCount > 0 {
            list.append(TPMetric(label: "必修课", value: "\(requiredCount)", tint: .green, icon: "checkmark.seal"))
        }
        if electiveCount > 0 {
            list.append(TPMetric(label: "选修课", value: "\(electiveCount)", tint: .purple, icon: "sparkles"))
        }
        return list
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: config.title,
                subtitle: config.subtitle,
                icon: config.icon,
                tint: .indigo,
                busy: loadingInit || querying,
                webPath: config.entryPath,
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await loadInitial() } }
            )

            if loadingInit {
                Spacer()
                ProgressView("正在加载筛选条件…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error, fields.isEmpty {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: config.entryPath,
                    onRetry: { Task { await loadInitial() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                if !visibleFields.isEmpty {
                    filterCard.padding(.horizontal, 20)
                }

                if let hint = validationHint {
                    TPHintBanner(text: hint)
                        .padding(.horizontal, 20)
                }

                if let e = error {
                    TPErrorBanner(message: e, sessionExpired: sessionExpired, onRelogin: { auth.logout() })
                        .padding(.horizontal, 20)
                }

                if querying {
                    Spacer()
                    ProgressView("正在查询\(config.title)…").frame(maxWidth: .infinity)
                    Spacer()
                } else if let tb = table {
                    if !tb.rows.isEmpty {
                        TPMetricStrip(metrics: metrics)
                        resultsToolbar
                    }

                    if tb.rows.isEmpty {
                        TPEmptyState(icon: config.icon, title: tb.isEmptyResult ? "未查询到符合条件的记录" : "当前筛选下暂无数据", subtitle: "可尝试切换学院、年级或专业后重新查询。")
                    } else if showCards {
                        ScrollView {
                            if filteredRows.isEmpty {
                                TPEmptyState(icon: "magnifyingglass", title: "无匹配课程", subtitle: "请调整搜索关键字或课程性质筛选。")
                                    .padding(.top, 36)
                            } else {
                                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 10)], alignment: .leading, spacing: 10) {
                                    ForEach(filteredRows, id: \.index) { item in
                                        TPCoursePlanCard(
                                            headers: tb.headers,
                                            row: item.row,
                                            links: tb.allRowLinks(at: item.index),
                                            onOpenLink: { href, linkTitle in
                                                drilldown = DrilldownTarget(title: linkTitle, path: href)
                                            }
                                        )
                                    }
                                }
                                .padding(.horizontal, 20)
                                .padding(.bottom, 16)
                            }
                        }
                    } else {
                        NativeTableView(
                            title: config.title,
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
                    TPEmptyState(
                        icon: config.icon,
                        title: missingRequiredLabel != nil ? "请先选择「\(missingRequiredLabel!)」后再查询" : "准备就绪",
                        subtitle: config.emptyHint
                    )
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: config.entryPath) { await loadInitial() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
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
                .tint(.indigo)
                .disabled(querying || loadingInit)

                Button("重置条件") {
                    Task { await loadInitial() }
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

    private var resultsToolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                propertyChips
                Spacer(minLength: 8)
                TPSearchField(placeholder: "筛选课程名称/代码/学期…", text: $searchText)
                TPViewToggle(showCards: $showCards)
            }
            VStack(alignment: .leading, spacing: 8) {
                propertyChips
                HStack(spacing: 8) {
                    TPSearchField(placeholder: "筛选课程名称/代码/学期…", text: $searchText)
                    TPViewToggle(showCards: $showCards)
                }
            }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private var propertyChips: some View {
        if !propertyOptions.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(propertyOptions, id: \.self) { opt in
                        Button(opt) { propertyFilter = opt }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                            .tint(propertyFilter == opt ? .indigo : .secondary)
                    }
                }
            }
        }
    }

    private func loadInitial() async {
        loadingInit = true
        error = nil
        validationHint = nil
        sessionExpired = false
        table = nil
        propertyFilter = "全部"
        defer { loadingInit = false }
        do {
            let html = try await Net.get(config.entryPath)
            applyParsedForm(html, preservingValues: false)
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
        propertyFilter = "全部"
        defer { querying = false }
        do {
            let html = try await Net.post(config.queryPath, form: buildPayload(), relativeTo: config.entryPath)
            let parsed = HTMLTable.parse(html) ?? HTMLFormParser.parsePage(html, path: config.queryPath).table
            table = parsed ?? HTMLTable(headers: ["状态"], rows: [], isEmptyResult: true)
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
    }

    private func buildPayload() -> [String: String] {
        var out: [String: String] = [:]
        for f in fields where !f.name.isEmpty {
            out[f.name] = values[f.name] ?? f.value
        }
        return out
    }
}

private struct TPCoursePlanCard: View {
    let headers: [String]
    let row: [String]
    let links: [HTMLTableLink]
    var onOpenLink: (String, String) -> Void

    private var courseName: String {
        if let c = TPHelper.findColumn(in: headers, keywords: ["课程名称", "课程名", "课程", "名称"]),
           let v = row[safe: c], !v.isEmpty { return v }
        return row.first(where: { !$0.isEmpty && $0.count > 1 }) ?? "课程条目"
    }

    private var courseCode: String? {
        guard let c = TPHelper.findColumn(in: headers, keywords: ["课程编号", "课程号", "代码", "编号"]),
              let v = row[safe: c], !v.isEmpty, v != courseName else { return nil }
        return v
    }

    private var creditText: String? {
        guard let c = TPHelper.findColumn(in: headers, keywords: ["学分"]),
              let v = row[safe: c], !v.isEmpty else { return nil }
        return "\(v) 学分"
    }

    private var hoursText: String? {
        guard let c = TPHelper.findColumn(in: headers, keywords: ["总学时", "学时"]),
              let v = row[safe: c], !v.isEmpty else { return nil }
        return "\(v) 学时"
    }

    private var propertyText: String? {
        guard let c = TPHelper.findColumn(in: headers, keywords: ["性质", "属性", "类别", "模块"]),
              let v = row[safe: c], !v.isEmpty else { return nil }
        return v
    }

    private var termText: String? {
        guard let c = TPHelper.findColumn(in: headers, keywords: ["学期", "开课时间", "学年"]),
              let v = row[safe: c], !v.isEmpty else { return nil }
        return v
    }

    private var extraPairs: [(String, String)] {
        headers.enumerated().compactMap { idx, h in
            guard let v = row[safe: idx]?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
            if v == courseName || v == courseCode || v == propertyText || v == termText { return nil }
            if h.contains("学分") || h.contains("总学时") || h.contains("操作") { return nil }
            return (h.isEmpty ? "信息\(idx + 1)" : h, v)
        }
    }

    private var propTint: Color {
        guard let p = propertyText else { return .secondary }
        if p.contains("必") { return .green }
        if p.contains("限选") { return .orange }
        if p.contains("选") { return .purple }
        if p.contains("实践") || p.contains("实验") { return .teal }
        return .indigo
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(courseName)
                        .font(AppFont.f(13, .semibold))
                        .lineLimit(2)
                        .textSelection(.enabled)
                    if let code = courseCode {
                        Text(code)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                if let p = propertyText {
                    TPPill(text: p, tint: propTint)
                }
            }

            HStack(spacing: 6) {
                if let cr = creditText {
                    TPPill(text: cr, tint: .blue)
                }
                if let hr = hoursText {
                    TPPill(text: hr, tint: .teal)
                }
                if let tm = termText {
                    TPPill(text: tm, tint: .indigo)
                }
                Spacer()
            }

            if !extraPairs.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 6)], alignment: .leading, spacing: 4) {
                    ForEach(Array(extraPairs.prefix(4).enumerated()), id: \.offset) { _, pair in
                        HStack(spacing: 3) {
                            Text("\(pair.0):").font(AppFont.f(10.5)).foregroundStyle(.secondary)
                            Text(pair.1).font(AppFont.f(10.5, .medium)).lineLimit(1)
                        }
                    }
                }
            }

            if !links.isEmpty {
                HStack(spacing: 8) {
                    ForEach(links) { link in
                        Button(link.label) {
                            onOpenLink(link.url, "\(courseName) - \(link.label)")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                        .tint(.indigo)
                    }
                    Spacer()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }
}

// MARK: - 5. 通选开课申请

private struct ElectiveOpenApplyView: View {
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

    private var statusCounts: TPStatusSummary {
        TPHelper.summarizeStatuses(in: table)
    }

    private var filteredRows: [(index: Int, row: [String])] {
        TPHelper.filterRows(table.rows, search: searchText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "通选开课申请",
                subtitle: "查看通识选修课开课申请状态、学时及审核结果",
                icon: "plus.square.on.square",
                tint: .indigo,
                busy: loading,
                webPath: "/jspyfa/szkksq_query",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await fetch(page: pageIndex) } }
            )

            ReadOnlySafetyBanner(message: "安全保护：通选开课送审与新增操作已在原生端锁定为只读，仅展示列表与详情。") {
                onOpenWeb("/jspyfa/szkksq_query")
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载通选开课申请…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/jspyfa/szkksq_query",
                    onRetry: { Task { await fetch(page: pageIndex) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                if !table.rows.isEmpty {
                    TPMetricStrip(metrics: statusCounts.metrics(totalLabel: "申请总数", tint: .indigo))
                }

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await fetch(page: next) }
                        }
                        Spacer()
                        TPSearchField(placeholder: "筛选课程/申请人/状态…", text: $searchText)
                        TPViewToggle(showCards: $showCards)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await fetch(page: next) }
                        }
                        HStack(spacing: 8) {
                            TPSearchField(placeholder: "筛选课程/申请人/状态…", text: $searchText)
                            TPViewToggle(showCards: $showCards)
                        }
                    }
                }
                .padding(.horizontal, 20)

                if table.rows.isEmpty {
                    TPEmptyState(icon: "plus.square.on.square", title: "暂无通选开课申请", subtitle: "当前页未查询到通识选修课开课记录。")
                } else if showCards {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(filteredRows, id: \.index) { item in
                                TPApplicationCard(
                                    headers: table.headers,
                                    row: item.row,
                                    links: table.allRowLinks(at: item.index),
                                    accent: .indigo,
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
                        title: "通选开课申请",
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
        defer { loading = false }
        do {
            let html: String
            if page == 1 {
                html = try await Net.get("/jspyfa/szkksq_query")
                savedFormFields = TPHelper.captureFormFields(from: html, mergingInto: [:])
            } else {
                var payload = savedFormFields
                payload["pageIndex"] = "\(page)"
                html = try await Net.post("/jspyfa/szkksq_query", form: payload)
                savedFormFields = TPHelper.captureFormFields(from: html, mergingInto: savedFormFields)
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

// MARK: - 6. 课程开课申请

private struct SpecialCourseApplyView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var semesters: [FormOption] = []
    @State private var selectedSemester = ""
    @State private var savedFormFields: [String: String] = [:]
    @State private var pageIndex = 1
    @State private var totalPages: Int? = nil
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?
    @State private var searchText = ""
    @State private var showCards = true

    private var statusCounts: TPStatusSummary {
        TPHelper.summarizeStatuses(in: table)
    }

    private var filteredRows: [(index: Int, row: [String])] {
        TPHelper.filterRows(table.rows, search: searchText)
    }

    private var previewPath: String {
        let base = "/jsxsd/view/tskk/tskk_sq.jsp"
        let sem = selectedSemester.isEmpty
            ? (savedFormFields["xnxq"] ?? savedFormFields["xnxq01id"] ?? "")
            : selectedSemester
        return sem.isEmpty ? base : "\(base)?xnxq=\(sem)"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "课程开课申请",
                subtitle: "查看学期开课申请表、班级配额及审核状态",
                icon: "plus.square.on.square",
                tint: .indigo,
                busy: loading,
                webPath: "/view/tskk/tskk_list.jsp",
                extraButtonTitle: selectedSemester.isEmpty ? "新建空白表单预览" : "新申请表预览",
                extraButtonIcon: "doc.badge.plus",
                onExtraButton: {
                    drilldown = DrilldownTarget(
                        title: "课程开课申请表（只读预览）",
                        path: previewPath,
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

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    semesterControls
                    Spacer()
                    PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                        Task { await query(page: next) }
                    }
                    TPViewToggle(showCards: $showCards)
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        semesterControls
                        Spacer()
                        TPViewToggle(showCards: $showCards)
                    }
                    PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                        Task { await query(page: next) }
                    }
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
                if !table.rows.isEmpty {
                    TPMetricStrip(metrics: statusCounts.metrics(totalLabel: "开课申请", tint: .indigo))
                    TPSearchField(placeholder: "筛选课程/院系/状态…", text: $searchText)
                        .padding(.horizontal, 20)
                }

                if table.rows.isEmpty {
                    TPEmptyState(icon: "plus.square.on.square", title: "暂无课程开课申请", subtitle: "可切换开课学期后重新查询。")
                } else if showCards {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(filteredRows, id: \.index) { item in
                                TPApplicationCard(
                                    headers: table.headers,
                                    row: item.row,
                                    links: table.allRowLinks(at: item.index),
                                    accent: .indigo,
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await loadInitial() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var semesterControls: some View {
        HStack(spacing: 8) {
            if !semesters.isEmpty {
                Picker("开课学期", selection: $selectedSemester) {
                    ForEach(semesters) { opt in
                        Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                    }
                }
                .labelsHidden()
                .frame(width: 165)
                .onChange(of: selectedSemester) { _, _ in Task { await query(page: 1) } }
            }
            Button("查询") { Task { await query(page: 1) } }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
                .disabled(loading)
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
            // 完整保留表单原有字段（如 hidden 令牌/额外筛选参数），再覆盖当前学期与页码
            var payload = savedFormFields
            payload["xnxq"] = selectedSemester
            payload["xnxq01id"] = selectedSemester
            payload["userids"] = payload["userids"] ?? ""
            payload["jx0404tskkid"] = payload["jx0404tskkid"] ?? ""
            payload["pageIndex"] = "\(page)"
            let html = try await Net.post("/jsxsd/view/tskk/tskk_list.jsp", form: payload)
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
        savedFormFields = TPHelper.captureFormFields(from: html, mergingInto: savedFormFields)
        if let f = HTMLFormParser.parseForms(html).first,
           let sem = f.fields.first(where: { $0.name == "xnxq" || $0.name == "xnxq01id" }),
           !sem.options.isEmpty {
            semesters = sem.options
            if selectedSemester.isEmpty { selectedSemester = sem.value }
        }
        table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        if let parsedTotal = PaginationStepper.parseTotalPages(from: html) {
            totalPages = parsedTotal
        } else if table.rows.isEmpty && pageIndex > 1 {
            totalPages = max(1, pageIndex - 1)
        }
    }
}

// MARK: - 7. 专业申请

private struct MajorApplyView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void

    @State private var majorCode = ""
    @State private var majorName = ""
    @State private var collegeName = ""
    @State private var savedFormFields: [String: String] = [:]
    @State private var pageIndex = 1
    @State private var totalPages: Int? = nil
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?
    @State private var searchText = ""
    @State private var showCards = true

    private var statusCounts: TPStatusSummary {
        TPHelper.summarizeStatuses(in: table)
    }

    private var filteredRows: [(index: Int, row: [String])] {
        TPHelper.filterRows(table.rows, search: searchText)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "专业申请",
                subtitle: "查询已有专业申报状态、修读年限与培养层次",
                icon: "building.columns",
                tint: .indigo,
                busy: loading,
                webPath: "/view/zysq/zysq_list.jsp",
                extraButtonTitle: "新建空白表单预览",
                extraButtonIcon: "doc.badge.plus",
                onExtraButton: {
                    drilldown = DrilldownTarget(
                        title: "新增专业申请（只读预览）",
                        path: "/jsxsd/view/zysq/zysq_add.jsp",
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
                HStack(spacing: 8) {
                    searchInputs
                    Spacer()
                    PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                        Task { await query(page: next) }
                    }
                    TPViewToggle(showCards: $showCards)
                }
                VStack(alignment: .leading, spacing: 8) {
                    searchInputs
                    HStack(spacing: 8) {
                        PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await query(page: next) }
                        }
                        Spacer()
                        TPViewToggle(showCards: $showCards)
                    }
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
                if !table.rows.isEmpty {
                    TPMetricStrip(metrics: statusCounts.metrics(totalLabel: "专业申报", tint: .indigo))
                    TPSearchField(placeholder: "本地快速筛选专业/院系/状态…", text: $searchText)
                        .padding(.horizontal, 20)
                }

                if table.rows.isEmpty {
                    TPEmptyState(icon: "building.columns", title: "暂无专业申请记录", subtitle: "请调整专业号、专业名称或院系筛选条件。")
                } else if showCards {
                    ScrollView {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300, maximum: 520), spacing: 10)], alignment: .leading, spacing: 10) {
                            ForEach(filteredRows, id: \.index) { item in
                                TPApplicationCard(
                                    headers: table.headers,
                                    row: item.row,
                                    links: table.allRowLinks(at: item.index),
                                    accent: .indigo,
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await loadInitial() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var searchInputs: some View {
        HStack(spacing: 8) {
            TextField("专业号", text: $majorCode).textFieldStyle(.roundedBorder).frame(width: 96)
                .onSubmit { Task { await query(page: 1) } }
            TextField("专业名称", text: $majorName).textFieldStyle(.roundedBorder).frame(width: 126)
                .onSubmit { Task { await query(page: 1) } }
            TextField("院系名称", text: $collegeName).textFieldStyle(.roundedBorder).frame(width: 126)
                .onSubmit { Task { await query(page: 1) } }
            Button("查询") { Task { await query(page: 1) } }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)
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
            // 保留页面内隐藏字段与所有筛选字段，避免翻页时丢失状态
            var payload = savedFormFields
            payload["zyh"] = majorCode
            payload["zymc"] = majorName
            payload["yxmc"] = collegeName
            payload["userids"] = payload["userids"] ?? ""
            payload["zysqid"] = payload["zysqid"] ?? ""
            payload["pageIndex"] = "\(page)"
            let html = try await Net.post("/jsxsd/view/zysq/zysq_list.jsp", form: payload)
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
        savedFormFields = TPHelper.captureFormFields(from: html, mergingInto: savedFormFields)
        if let zyh = savedFormFields["zyh"], majorCode.isEmpty, !zyh.isEmpty { majorCode = zyh }
        if let zymc = savedFormFields["zymc"], majorName.isEmpty, !zymc.isEmpty { majorName = zymc }
        if let yxmc = savedFormFields["yxmc"], collegeName.isEmpty, !yxmc.isEmpty { collegeName = yxmc }
        table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        if let parsedTotal = PaginationStepper.parseTotalPages(from: html) {
            totalPages = parsedTotal
        } else if table.rows.isEmpty && pageIndex > 1 {
            totalPages = max(1, pageIndex - 1)
        }
    }
}

// MARK: - 共用分页列表视图 & 翻页组件（保持外部签名完全兼容）

/// 共用的分页查询列表视图（适用于通选开课/项目申报/教材列表/公告留言/教学任务等 GET+翻页 列表）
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
    @State private var totalPages: Int? = nil
    @State private var savedFormFields: [String: String] = [:]
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    private var resolvedExtraTitle: String? {
        guard let t = extraPreviewTitle else { return nil }
        guard let p = extraPreviewPath else { return t }
        if p.hasSuffix("xnxq=") || p.hasSuffix("xnxq01id=") {
            return activeSemester.isEmpty ? "新建空白表单预览" : t
        }
        if p.hasSuffix("id=") {
            return "新建空白表单预览"
        }
        return t
    }

    private var activeSemester: String {
        savedFormFields["xnxq"] ?? savedFormFields["xnxq01id"] ?? savedFormFields["xnxqh"] ?? ""
    }

    private func resolvePreviewPath(_ raw: String) -> String {
        if raw.hasSuffix("xnxq=") {
            return activeSemester.isEmpty ? String(raw.dropLast("?xnxq=".count)).trimmingTrailingQuestionMark() : raw + activeSemester
        }
        if raw.hasSuffix("xnxq01id=") {
            return activeSemester.isEmpty ? String(raw.dropLast("?xnxq01id=".count)).trimmingTrailingQuestionMark() : raw + activeSemester
        }
        if raw.hasSuffix("?id=") {
            return String(raw.dropLast("?id=".count))
        }
        if raw.hasSuffix("&id=") {
            return String(raw.dropLast("&id=".count))
        }
        return raw
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: title,
                subtitle: subtitle,
                icon: icon,
                tint: tint,
                busy: loading,
                webPath: entryPath,
                extraButtonTitle: resolvedExtraTitle,
                extraButtonIcon: "doc.badge.plus",
                onExtraButton: extraPreviewPath.map { path in
                    {
                        drilldown = DrilldownTarget(
                            title: resolvedExtraTitle ?? "表单预览",
                            path: resolvePreviewPath(path),
                            readOnlyReason: "安全保护：当前以只读 GET 预览申报表单字段；若已解锁隐藏口令，确认参数后可直接提交。"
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
                    PaginationStepper(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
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
                savedFormFields = TPHelper.captureFormFields(from: html, mergingInto: [:])
            } else {
                var payload = savedFormFields
                payload["pageIndex"] = "\(page)"
                html = try await Net.post(entryPath, form: payload)
                savedFormFields = TPHelper.captureFormFields(from: html, mergingInto: savedFormFields)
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

private extension String {
    func trimmingTrailingQuestionMark() -> String {
        hasSuffix("?") ? String(dropLast()) : self
    }
}

struct PaginationStepper: View {
    let pageIndex: Int
    var totalPages: Int? = nil
    let busy: Bool
    var onPage: (Int) -> Void

    static func parseTotalPages(from html: String) -> Int? {
        let patterns = [
            #"共\s*(\d+)\s*页"#,
            #"pageCount['"]?\s*[:=]\s*['"]?(\d+)"#,
            #"/\s*(\d+)\s*页"#,
        ]
        for pat in patterns {
            if let re = try? NSRegularExpression(pattern: pat, options: [.caseInsensitive]),
               let m = re.firstMatch(in: html, range: NSRange(location: 0, length: (html as NSString).length)),
               m.numberOfRanges > 1 {
                let s = (html as NSString).substring(with: m.range(at: 1))
                if let n = Int(s), n >= 1 { return n }
            }
        }
        return nil
    }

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

            Text(totalPages.map { "第 \(pageIndex) / \($0) 页" } ?? "第 \(pageIndex) 页")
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
            .disabled(busy || (totalPages.map { pageIndex >= $0 } ?? false))
        }
    }
}

// MARK: - 文件内私有视觉与解析辅助组件

private struct TPMetric: Identifiable {
    let id = UUID()
    let label: String
    let value: String
    let tint: Color
    var icon: String = "chart.bar"
}

private struct TPStatusSummary {
    let total: Int
    let approved: Int
    let pending: Int
    let rejected: Int
    let draft: Int

    func metrics(totalLabel: String, tint: Color) -> [TPMetric] {
        var list = [TPMetric(label: totalLabel, value: "\(total)", tint: tint, icon: "tray.full")]
        if pending > 0 { list.append(TPMetric(label: "待审核", value: "\(pending)", tint: .orange, icon: "clock")) }
        if approved > 0 { list.append(TPMetric(label: "已通过", value: "\(approved)", tint: .green, icon: "checkmark.circle")) }
        if rejected > 0 { list.append(TPMetric(label: "已驳回", value: "\(rejected)", tint: .red, icon: "xmark.circle")) }
        if draft > 0 { list.append(TPMetric(label: "未送审/草稿", value: "\(draft)", tint: .secondary, icon: "pencil.line")) }
        return list
    }
}

private struct TPMetricStrip: View {
    let metrics: [TPMetric]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(metrics) { m in
                    HStack(spacing: 6) {
                        Image(systemName: m.icon)
                            .font(AppFont.f(11))
                            .foregroundStyle(m.tint)
                        Text(m.label)
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                        Text(m.value)
                            .font(AppFont.f(12.5, .bold))
                            .foregroundStyle(m.tint)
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

private struct TPPill: View {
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

private struct TPSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(AppFont.f(11))
                .foregroundStyle(.secondary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(AppFont.f(12))
            if !text.isEmpty {
                Button { text = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(maxWidth: 260)
        .background(PlatformColor.fieldBg, in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.10)))
    }
}

private struct TPViewToggle: View {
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

private struct TPEmptyState: View {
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

private struct TPHintBanner: View {
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle.fill").foregroundStyle(.blue)
            Text(text).font(AppFont.f(11.5)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct TPErrorBanner: View {
    let message: String
    let sessionExpired: Bool
    var onRelogin: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(message).font(AppFont.f(12))
            Spacer()
            if sessionExpired {
                Button("重新登录", action: onRelogin).buttonStyle(.borderedProminent)
            }
        }
        .padding(10)
        .background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct TPApplicationCard: View {
    let headers: [String]
    let row: [String]
    let links: [HTMLTableLink]
    let accent: Color
    var onOpenLink: (String, String) -> Void

    private var titleText: String {
        if let c = TPHelper.findColumn(in: headers, keywords: ["课程名称", "专业名称", "名称", "标题", "课程"]),
           let v = row[safe: c], !v.isEmpty { return v }
        return row.first(where: { !$0.isEmpty && $0.count > 1 && Int($0) == nil }) ?? "申请记录"
    }

    private var statusText: String? {
        guard let c = TPHelper.findColumn(in: headers, keywords: ["审核状态", "审批状态", "状态", "结果"]),
              let v = row[safe: c]?.trimmingCharacters(in: .whitespaces), !v.isEmpty else { return nil }
        return v
    }

    private var statusTint: Color {
        guard let s = statusText else { return accent }
        if s.contains("通过") || s.contains("同意") || s.contains("已审") || s.contains("完成") { return .green }
        if s.contains("驳回") || s.contains("退回") || s.contains("不通过") || s.contains("拒绝") { return .red }
        if s.contains("待") || s.contains("审") || s.contains("中") { return .orange }
        return .secondary
    }

    private var detailPairs: [(String, String)] {
        headers.enumerated().compactMap { idx, h in
            guard let v = row[safe: idx]?.trimmingCharacters(in: .whitespaces), !v.isEmpty,
                  v != titleText, v != statusText, !h.contains("操作") else { return nil }
            return (h.isEmpty ? "字段\(idx + 1)" : h, v)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(titleText)
                    .font(AppFont.f(13, .semibold))
                    .lineLimit(2)
                    .textSelection(.enabled)
                Spacer(minLength: 4)
                if let s = statusText {
                    TPPill(text: s, tint: statusTint)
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
                        .tint(accent)
                    }
                    Spacer()
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.85), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }
}

private enum TPHelper {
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

    static func summarizeStatuses(in table: HTMLTable) -> TPStatusSummary {
        let statusCol = findColumn(in: table.headers, keywords: ["审核状态", "审批状态", "状态", "结果"])
        var approved = 0, pending = 0, rejected = 0, draft = 0
        for row in table.rows {
            let text = statusCol.flatMap { row[safe: $0] } ?? row.joined(separator: " ")
            if text.contains("驳回") || text.contains("退回") || text.contains("不通过") || text.contains("拒绝") {
                rejected += 1
            } else if text.contains("通过") || text.contains("同意") || text.contains("已完成") || text.contains("已审核") {
                approved += 1
            } else if text.contains("待审") || text.contains("审核中") || text.contains("待处理") || text.contains("已送审") {
                pending += 1
            } else if text.contains("未送审") || text.contains("草稿") || text.contains("未提交") || text.contains("暂存") {
                draft += 1
            }
        }
        return TPStatusSummary(total: table.rows.count, approved: approved, pending: pending, rejected: rejected, draft: draft)
    }

    static func parseNumber(_ raw: String?) -> Double? {
        guard let raw else { return nil }
        let cleaned = raw
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: "学分", with: "")
            .replacingOccurrences(of: "学时", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned)
    }

    static func formatNumber(_ value: Double) -> String {
        if value.rounded() == value {
            return String(Int(value))
        }
        return String(format: "%.1f", value)
    }

    static func extractYearGrade(_ text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: #"(20\d{2})\s*级?"#),
              let m = re.firstMatch(in: text, range: NSRange(location: 0, length: (text as NSString).length)),
              m.numberOfRanges > 1 else {
            return nil
        }
        let year = (text as NSString).substring(with: m.range(at: 1))
        return "\(year)级"
    }
}
