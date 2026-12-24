import SwiftUI

/// 学生成绩全模块专属原生套件（覆盖其余 5 项）：
/// 1) 学生成绩录入 (/cjgl/cjlrcx -> /jsxsd/cjgl/cjlr_list.do)
/// 2) 成绩修改管理 (/cjgl/cjxggl_query -> /jsxsd/cjgl/cjxggl_list)
/// 3) 班级成绩查看 (/cjgl/bjcjck_query -> /jsxsd/cjgl/bjcjck_list) —— 支持 院系/年级/专业/班级 级联
/// 4) 成绩确认初审 (/jsjx/js_cjqr_query -> /jsxsd/jsjx/js_cjqr_list)
/// 5) 过程成绩管理 (/cjgl/pscjlr_list.do)

enum GradesMode: Hashable {
    case gradeEntry
    case gradeModify
    case classGradeLookup
    case gradeConfirmReview
    case processGradeManage
}

struct GradesSuiteView: View {
    let mode: GradesMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .gradeEntry:
            GradeEntryHubView(onOpenWeb: onOpenWeb)
        case .gradeModify:
            GradeQuerySuiteView(config: .gradeModify, onOpenWeb: onOpenWeb)
        case .classGradeLookup:
            GradeQuerySuiteView(config: .classGradeLookup, onOpenWeb: onOpenWeb)
        case .gradeConfirmReview:
            GradeQuerySuiteView(config: .gradeConfirmReview, onOpenWeb: onOpenWeb)
        case .processGradeManage:
            ProcessGradeView(onOpenWeb: onOpenWeb)
        }
    }
}

// MARK: - 局内统计与通用 UI 组件

private struct GradeKPIItem: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let icon: String
    let tint: Color
}

private struct ScoreStatsSummary {
    let columnName: String
    let count: Int
    let avg: Double
    let maxScore: Double
    let minScore: Double
    let passRate: Double
    let buckets: [(label: String, count: Int, color: Color)]
}

private func computeScoreStats(in table: HTMLTable) -> ScoreStatsSummary? {
    let preferredKeys = ["总评", "最终成绩", "总成绩", "成绩", "分数", "得分", "期末"]
    guard let colIdx = preferredKeys.compactMap({ key in
        table.headers.firstIndex(where: { $0.contains(key) && !$0.contains("修改前") && !$0.contains("比例") })
    }).first else {
        return nil
    }
    let scores = table.rows.compactMap { row -> Double? in
        let raw = (row[safe: colIdx] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard let num = Double(raw), num >= 0, num <= 150 else { return nil }
        return num
    }
    guard scores.count >= 1 else { return nil }
    let avg = scores.reduce(0, +) / Double(scores.count)
    let pass = scores.filter { $0 >= 60 }.count
    let b90 = scores.filter { $0 >= 90 }.count
    let b80 = scores.filter { $0 >= 80 && $0 < 90 }.count
    let b70 = scores.filter { $0 >= 70 && $0 < 80 }.count
    let b60 = scores.filter { $0 >= 60 && $0 < 70 }.count
    let bLow = scores.filter { $0 < 60 }.count
    return ScoreStatsSummary(
        columnName: table.headers[safe: colIdx] ?? "成绩",
        count: scores.count,
        avg: avg,
        maxScore: scores.max() ?? 0,
        minScore: scores.min() ?? 0,
        passRate: Double(pass) / Double(scores.count) * 100.0,
        buckets: [
            ("90+", b90, .green),
            ("80-89", b80, .teal),
            ("70-79", b70, .blue),
            ("60-69", b60, .orange),
            ("<60", bLow, .red),
        ]
    )
}

private struct GradeKPIStrip: View {
    let items: [GradeKPIItem]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 132, maximum: 220), spacing: 10)], spacing: 10) {
            ForEach(items) { item in
                HStack(spacing: 8) {
                    Image(systemName: item.icon)
                        .font(AppFont.f(13, .semibold))
                        .foregroundStyle(item.tint)
                        .frame(width: 28, height: 28)
                        .background(item.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.value).font(AppFont.f(15, .bold)).lineLimit(1)
                        Text(item.title).font(AppFont.f(10.5)).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlatformColor.cardBg.opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(item.tint.opacity(0.22)))
            }
        }
    }
}

private struct ScoreDistributionCard: View {
    let stats: ScoreStatsSummary

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("「\(stats.columnName)」分数段分布（\(stats.count) 人次）")
                    .font(AppFont.f(11.5, .semibold))
                Spacer()
                Text(String(format: "均分 %.1f · 最高 %.1f · 最低 %.1f", stats.avg, stats.maxScore, stats.minScore))
                    .font(AppFont.f(10.5))
                    .foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(Array(stats.buckets.enumerated()), id: \.offset) { _, b in
                        if b.count > 0 {
                            let ratio = CGFloat(b.count) / CGFloat(max(stats.count, 1))
                            RoundedRectangle(cornerRadius: 4)
                                .fill(b.color.opacity(0.85))
                                .frame(width: max(geo.size.width * ratio - 2, 6))
                        }
                    }
                }
            }
            .frame(height: 10)
            HStack(spacing: 12) {
                ForEach(Array(stats.buckets.enumerated()), id: \.offset) { _, b in
                    HStack(spacing: 4) {
                        Circle().fill(b.color).frame(width: 7, height: 7)
                        Text("\(b.label): \(b.count)")
                            .font(AppFont.f(10.5))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
        }
        .padding(12)
        .background(PlatformColor.cardBg.opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.pink.opacity(0.18)))
    }
}

private struct GradeFilterToolbar: View {
    @Binding var keyword: String
    @Binding var cardMode: Bool
    var pills: [String] = []
    @Binding var selectedPill: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                searchBox
                if !pills.isEmpty { pillRow }
                Spacer()
                modeSwitch
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    searchBox
                    Spacer()
                    modeSwitch
                }
                if !pills.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) { pillRow }
                }
            }
        }
    }

    private var searchBox: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(AppFont.f(12)).foregroundStyle(.secondary)
            TextField("筛选课程、学号、姓名或状态", text: $keyword)
                .textFieldStyle(.plain)
                .font(AppFont.f(12))
            if !keyword.isEmpty {
                Button { keyword = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minWidth: 190, maxWidth: 270)
        .background(PlatformColor.fieldBg.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.10)))
    }

    private var pillRow: some View {
        HStack(spacing: 6) {
            ForEach(pills, id: \.self) { p in
                let active = selectedPill == p
                Button(p) { selectedPill = p }
                    .font(AppFont.f(11, active ? .semibold : .regular))
                    .foregroundStyle(active ? Color.white : Color.primary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(active ? Color.pink : Color.primary.opacity(0.07), in: Capsule())
                    .buttonStyle(.plain)
            }
        }
    }

    private var modeSwitch: some View {
        Picker("", selection: $cardMode) {
            Image(systemName: "rectangle.grid.1x2").tag(true)
            Image(systemName: "tablecells").tag(false)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 78)
        .desktopHelp("切换卡片 / 表格视图")
    }
}

private struct GradeCardView: View {
    let headers: [String]
    let row: [String]
    let actions: [HTMLTableLink]
    var onOpenLink: (String, String) -> Void

    private var titleIdx: Int {
        if let idx = headers.firstIndex(where: { $0.contains("课程") || $0.contains("姓名") || $0.contains("活动") || $0.contains("批次") || $0.contains("名称") }),
           row[safe: idx]?.isEmpty == false {
            return idx
        }
        return row.firstIndex(where: { !$0.isEmpty && Int($0) == nil }) ?? 0
    }

    private var scoreBadge: (text: String, color: Color)? {
        guard let idx = headers.firstIndex(where: { $0.contains("总评") || $0.contains("总成绩") || $0.contains("最终") || $0.contains("成绩") || $0.contains("得分") }),
              idx != titleIdx,
              let val = row[safe: idx], !val.isEmpty, val.count <= 8 else { return nil }
        if let num = Double(val) {
            if num >= 85 { return (val, .green) }
            if num >= 60 { return (val, .blue) }
            return (val, .red)
        }
        if val.contains("优秀") || val.contains("良好") || val.contains("合格") || val.contains("及格") { return (val, .green) }
        if val.contains("不及格") || val.contains("不合格") || val.contains("缺考") { return (val, .red) }
        return nil
    }

    private var statusBadge: (text: String, color: Color)? {
        guard let idx = headers.firstIndex(where: { $0.contains("状态") || $0.contains("审核") || $0.contains("确认") || $0.contains("开放") }),
              let val = row[safe: idx], !val.isEmpty, val.count <= 12 else { return nil }
        return (val, gradeStatusColor(val))
    }

    var body: some View {
        let primary = row[safe: titleIdx]?.isEmpty == false ? row[titleIdx] : "成绩记录"
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(primary)
                    .font(AppFont.f(13.5, .semibold))
                    .lineLimit(2)
                Spacer(minLength: 6)
                if let sb = scoreBadge {
                    Text(sb.text)
                        .font(AppFont.f(12, .bold))
                        .foregroundStyle(sb.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(sb.color.opacity(0.14), in: Capsule())
                }
                if let st = statusBadge {
                    Text(st.text)
                        .font(AppFont.f(10.5, .semibold))
                        .foregroundStyle(st.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(st.color.opacity(0.14), in: Capsule())
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 155, maximum: 270), spacing: 10)], alignment: .leading, spacing: 5) {
                ForEach(Array(row.enumerated()), id: \.offset) { cIdx, val in
                    let hdr = headers[safe: cIdx] ?? "字段 \(cIdx + 1)"
                    if cIdx != titleIdx, !val.isEmpty, !hdr.contains("操作"), cIdx < 10 {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(hdr).font(AppFont.f(10)).foregroundStyle(.tertiary)
                            Text(val).font(AppFont.f(11.5)).lineLimit(2)
                        }
                    }
                }
            }

            if !actions.isEmpty {
                Divider().opacity(0.45)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(actions) { link in
                            Button {
                                onOpenLink(link.url, link.label)
                            } label: {
                                Label(link.label, systemImage: "arrow.up.right.square")
                                    .font(AppFont.f(11, .medium))
                            }
                            .buttonStyle(.bordered)
                            .tint(.pink)
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.pink.opacity(0.15)))
    }
}

private func gradeStatusColor(_ raw: String) -> Color {
    if raw.contains("驳回") || raw.contains("退回") || raw.contains("不通过") || raw.contains("未通过") || raw.contains("关闭") || raw.contains("异常") || raw.contains("不及格") {
        return .red
    }
    if raw.contains("通过") || raw.contains("已确认") || raw.contains("已提交") || raw.contains("完成") || raw.contains("开放") || raw.contains("进行中") {
        return .green
    }
    return .orange
}

private func gradeCountMatching(_ table: HTMLTable, keys: [String]) -> Int {
    table.rows.filter { row in
        row.contains { cell in keys.contains { cell.contains($0) } }
    }.count
}

// MARK: - 1) 学生成绩录入

private struct GradeEntryHubView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    var onOpenWeb: (String) -> Void

    @State private var semesters: [FormOption] = []
    @State private var selectedSemester = ""
    @State private var table = HTMLTable()
    @State private var keyword = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    private var kpiItems: [GradeKPIItem] {
        let open = gradeCountMatching(table, keys: ["开放", "进行中", "录入中", "可录入"])
        let done = gradeCountMatching(table, keys: ["已关闭", "已结束", "已完成", "已提交", "审核通过"])
        let enterable = table.rows.indices.filter { !table.allRowLinks(at: $0).isEmpty }.count
        return [
            GradeKPIItem(title: "录入批次", value: "\(table.rows.count)", icon: "tray.full", tint: .pink),
            GradeKPIItem(title: "开放/进行中", value: "\(open)", icon: "lock.open", tint: .green),
            GradeKPIItem(title: "已结束/提交", value: "\(done)", icon: "checkmark.circle", tint: .blue),
            GradeKPIItem(title: "可进入批次数", value: "\(enterable)", icon: "arrow.right.circle", tint: .orange),
        ]
    }

    private var filteredIndices: [Int] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return table.rows.indices.filter { idx in
            let row = table.rows[idx]
            let joined = row.joined(separator: " ")
            switch selectedPill {
            case "开放中":
                guard ["开放", "进行中", "录入中", "可录入"].contains(where: joined.contains) else { return false }
            case "可进入":
                guard !table.allRowLinks(at: idx).isEmpty else { return false }
            case "已结束":
                guard ["已关闭", "已结束", "已完成"].contains(where: joined.contains) else { return false }
            default:
                break
            }
            guard !q.isEmpty else { return true }
            return row.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "学生成绩录入",
                subtitle: "查看当前开放的成绩录入批次与课程名单",
                icon: "square.and.pencil",
                tint: .pink,
                busy: loading,
                webPath: "/cjgl/cjlrcx",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await query() } }
            )

            ReadOnlySafetyBanner(
                message: "安全保护：成绩保存与送审会永久写入教务成绩库，未解锁口令时仅提供活动与待录课程的只读查阅。",
                unlockedMessage: "已临时解锁写权限：点击批次进入课程与成绩表单后，请反复核对分数再确认提交。"
            ) {
                onOpenWeb("/cjgl/cjlrcx")
            }
            .padding(.horizontal, 20)

            HStack(spacing: 10) {
                if !semesters.isEmpty {
                    Picker("学期", selection: $selectedSemester) {
                        ForEach(semesters) { opt in
                            Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 170)
                    .onChange(of: selectedSemester) { _, _ in Task { await query() } }
                }
                Button("查询开放活动") { Task { await query() } }
                    .buttonStyle(.borderedProminent)
                    .tint(.pink)
                    .disabled(loading)
                Spacer()
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在查询成绩录入活动…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/cjgl/cjlrcx",
                    onRetry: { Task { await loadInitial() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                GradeKPIStrip(items: kpiItems)
                    .padding(.horizontal, 20)

                GradeFilterToolbar(
                    keyword: $keyword,
                    cardMode: $cardMode,
                    pills: ["全部", "开放中", "可进入", "已结束"],
                    selectedPill: $selectedPill
                )
                .padding(.horizontal, 20)

                if cardMode {
                    ScrollView {
                        if filteredIndices.isEmpty {
                            gradeEmptyState(icon: "square.and.pencil", text: table.rows.isEmpty ? "当前学期暂无开放的成绩录入活动" : "没有符合筛选条件的录入批次")
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredIndices, id: \.self) { idx in
                                    GradeCardView(
                                        headers: table.headers,
                                        row: table.rows[idx],
                                        actions: table.allRowLinks(at: idx),
                                        onOpenLink: openLink
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 18)
                        }
                    }
                } else {
                    NativeTableView(
                        title: "成绩录入活动",
                        table: table,
                        showHeader: false,
                        onRefresh: { Task { await query() } },
                        onOpenLink: openLink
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

    private func openLink(_ href: String, _ linkTitle: String) {
        drilldown = DrilldownTarget(
            title: "录入课程列表（\(safetyUnlock.isUnlocked ? linkTitle : "只读")）",
            path: href,
            readOnlyReason: "当前以 GET 加载该成绩录入批次下的课程与学生结构，提交受全局安全锁保护。"
        )
    }

    private func loadInitial() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/cjgl/cjlrcx")
            if let f = HTMLFormParser.parseForms(html).first,
               let sem = f.fields.first(where: { $0.name == "xnxqid" }) {
                semesters = sem.options
                if selectedSemester.isEmpty {
                    selectedSemester = sem.options.first(where: { !$0.value.isEmpty })?.value ?? sem.value
                }
            }
            await query()
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }

    private func query() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/cjgl/cjlr_list.do", form: ["xnxqid": selectedSemester])
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 2,3,4) 查询类专属视图（成绩修改 / 班级成绩 / 成绩确认初审）

private struct GradeQueryConfig {
    let key: String
    let title: String
    let subtitle: String
    let icon: String
    let entryPath: String
    let queryPath: String
    let cascadeFields: Set<String>
    let requiredFields: [String: String]
    let autoQueryOnLoad: Bool
    let pills: [String]
    let kpiBuilder: (HTMLTable, ScoreStatsSummary?) -> [GradeKPIItem]

    static let gradeModify = GradeQueryConfig(
        key: "gradeModify",
        title: "成绩修改管理",
        subtitle: "检索成绩更正申请、修改前后分数与审批状态",
        icon: "pencil.and.outline",
        entryPath: "/cjgl/cjxggl_query",
        queryPath: "/jsxsd/cjgl/cjxggl_list",
        cascadeFields: [],
        requiredFields: [:],
        autoQueryOnLoad: true,
        pills: ["全部", "待审核", "已通过", "已驳回"],
        kpiBuilder: { tb, stats in
            let pending = gradeCountMatching(tb, keys: ["待审", "审核中", "未审"])
            let approved = gradeCountMatching(tb, keys: ["通过", "同意"])
            let rejected = gradeCountMatching(tb, keys: ["驳回", "退回", "不通过", "未通过"])
            return [
                GradeKPIItem(title: "修改申请数", value: "\(tb.rows.count)", icon: "pencil.and.outline", tint: .pink),
                GradeKPIItem(title: "待审核", value: "\(pending)", icon: "clock.badge.exclamationmark", tint: .orange),
                GradeKPIItem(title: "审核通过", value: "\(approved)", icon: "checkmark.circle", tint: .green),
                GradeKPIItem(title: stats != nil ? "当前均分" : "退回/驳回",
                             value: stats != nil ? String(format: "%.1f", stats!.avg) : "\(rejected)",
                             icon: stats != nil ? "chart.bar" : "xmark.circle",
                             tint: stats != nil ? .blue : .red),
            ]
        }
    )

    static let classGradeLookup = GradeQueryConfig(
        key: "classGradeLookup",
        title: "班级成绩查看",
        subtitle: "按院系、年级、专业与行政班联查班级成绩与分布",
        icon: "tablecells",
        entryPath: "/cjgl/bjcjck_query",
        queryPath: "/jsxsd/cjgl/bjcjck_list",
        cascadeFields: ["xsyx", "xsnj", "xszy"],
        requiredFields: ["xzbh": "行政班"],
        autoQueryOnLoad: false,
        pills: ["全部", "及格", "不及格"],
        kpiBuilder: { tb, stats in
            let passRateStr = stats.map { String(format: "%.1f%%", $0.passRate) } ?? "—"
            let avgStr = stats.map { String(format: "%.1f", $0.avg) } ?? "—"
            let maxStr = stats.map { String(format: "%.1f", $0.maxScore) } ?? "—"
            return [
                GradeKPIItem(title: "记录/人次", value: "\(tb.rows.count)", icon: "person.3.fill", tint: .pink),
                GradeKPIItem(title: "及格率", value: passRateStr, icon: "checkmark.shield", tint: .green),
                GradeKPIItem(title: "平均分", value: avgStr, icon: "chart.line.uptrend.xyaxis", tint: .blue),
                GradeKPIItem(title: "最高分", value: maxStr, icon: "trophy", tint: .orange),
            ]
        }
    )

    static let gradeConfirmReview = GradeQueryConfig(
        key: "gradeConfirmReview",
        title: "成绩确认初审",
        subtitle: "按学年学期及学号/姓名查询成绩确认初审记录",
        icon: "checkmark.rectangle",
        entryPath: "/jsjx/js_cjqr_query",
        queryPath: "/jsxsd/jsjx/js_cjqr_list",
        cascadeFields: [],
        requiredFields: [:],
        autoQueryOnLoad: true,
        pills: ["全部", "已确认", "待确认", "退回/异常"],
        kpiBuilder: { tb, stats in
            let confirmed = gradeCountMatching(tb, keys: ["已确认", "通过", "同意"])
            let pending = gradeCountMatching(tb, keys: ["待确认", "待审", "未确认", "审核中"])
            let abnormal = gradeCountMatching(tb, keys: ["退回", "驳回", "异常", "不通过"])
            return [
                GradeKPIItem(title: "确认记录数", value: "\(tb.rows.count)", icon: "list.clipboard", tint: .pink),
                GradeKPIItem(title: "已确认/通过", value: "\(confirmed)", icon: "checkmark.circle", tint: .green),
                GradeKPIItem(title: "待确认/待审", value: "\(pending)", icon: "clock", tint: .orange),
                GradeKPIItem(title: stats != nil ? "均分" : "退回/异常",
                             value: stats != nil ? String(format: "%.1f", stats!.avg) : "\(abnormal)",
                             icon: stats != nil ? "chart.bar" : "exclamationmark.triangle",
                             tint: stats != nil ? .blue : .red),
            ]
        }
    )
}

private struct GradeQuerySuiteView: View {
    @EnvironmentObject var auth: Auth
    let config: GradeQueryConfig
    var onOpenWeb: (String) -> Void

    @State private var fields: [FormField] = []
    @State private var values: [String: String] = [:]
    @State private var table = HTMLTable()
    @State private var hasQueried = false
    @State private var loadingInit = true
    @State private var querying = false
    @State private var error: String?
    @State private var validationHint: String?
    @State private var sessionExpired = false
    @State private var showFilters = true
    @State private var keyword = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
    @State private var drilldown: DrilldownTarget?

    private var visibleFields: [FormField] { fields.filter { !$0.isHidden } }

    private var scoreStats: ScoreStatsSummary? {
        computeScoreStats(in: table)
    }

    private var missingRequiredLabel: String? {
        for (name, label) in config.requiredFields {
            if (values[name] ?? "").trimmingCharacters(in: .whitespaces).isEmpty {
                return label
            }
        }
        return nil
    }

    private var filteredIndices: [Int] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return table.rows.indices.filter { idx in
            let row = table.rows[idx]
            let joined = row.joined(separator: " ")
            if selectedPill != "全部" {
                switch selectedPill {
                case "待审核":
                    guard ["待审", "审核中", "未审"].contains(where: joined.contains) else { return false }
                case "已通过":
                    guard joined.contains("通过") || joined.contains("同意") else { return false }
                case "已驳回":
                    guard ["驳回", "退回", "不通过", "未通过"].contains(where: joined.contains) else { return false }
                case "已确认":
                    guard ["已确认", "通过", "同意"].contains(where: joined.contains) else { return false }
                case "待确认":
                    guard ["待确认", "待审", "未确认", "审核中"].contains(where: joined.contains) else { return false }
                case "退回/异常":
                    guard ["退回", "驳回", "异常", "不通过"].contains(where: joined.contains) else { return false }
                case "及格":
                    let hasPass = row.contains { Double($0).map { $0 >= 60 && $0 <= 150 } ?? false } || joined.contains("合格") || joined.contains("及格")
                    guard hasPass && !joined.contains("不及格") else { return false }
                case "不及格":
                    let hasFail = row.contains { Double($0).map { $0 >= 0 && $0 < 60 } ?? false } || joined.contains("不及格") || joined.contains("不合格")
                    guard hasFail else { return false }
                default:
                    break
                }
            }
            guard !q.isEmpty else { return true }
            return row.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: config.title,
                subtitle: config.subtitle,
                icon: config.icon,
                tint: .pink,
                busy: loadingInit || querying,
                webPath: config.entryPath,
                extraButtonTitle: visibleFields.isEmpty ? nil : (showFilters ? "收起筛选" : "展开筛选"),
                extraButtonIcon: "line.3.horizontal.decrease.circle",
                onExtraButton: visibleFields.isEmpty ? nil : { showFilters.toggle() },
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await loadInitial(forceAuto: true) } }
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
                    onRetry: { Task { await loadInitial(forceAuto: true) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                if showFilters && !visibleFields.isEmpty {
                    filterPanel.padding(.horizontal, 20)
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
                    Text(e).font(AppFont.f(11.5)).foregroundStyle(.orange).padding(.horizontal, 20)
                }

                if querying {
                    Spacer()
                    ProgressView("正在查询成绩数据…").frame(maxWidth: .infinity)
                    Spacer()
                } else if !hasQueried && table.rows.isEmpty {
                    Spacer()
                    gradeEmptyState(
                        icon: config.icon,
                        text: missingRequiredLabel != nil
                            ? "请先选择「\(missingRequiredLabel!)」后再点击查询"
                            : "点击「查询」加载\(config.title)结果"
                    )
                    Spacer()
                } else {
                    resultArea
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: config.key) { await loadInitial(forceAuto: true) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var filterPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 320), spacing: 10)], alignment: .leading, spacing: 8) {
                ForEach(visibleFields) { f in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 3) {
                            Text(f.label.isEmpty ? f.name : f.label)
                                .font(AppFont.f(10.5, .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                            if config.requiredFields[f.name] != nil {
                                Text("*").font(AppFont.f(10.5, .bold)).foregroundStyle(.red)
                            }
                        }
                        if f.type == "select" {
                            Picker("", selection: selectBinding(for: f)) {
                                ForEach(f.options) { opt in
                                    Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            TextField("输入\(f.label.isEmpty ? f.name : f.label)", text: textBinding(for: f))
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
                .tint(.pink)
                .disabled(querying)

                Button("重置") {
                    Task { await loadInitial(forceAuto: false) }
                }
                .buttonStyle(.bordered)
                .disabled(querying)
                Spacer()
            }
        }
        .padding(12)
        .background(PlatformColor.cardBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }

    private var resultArea: some View {
        VStack(alignment: .leading, spacing: 10) {
            GradeKPIStrip(items: config.kpiBuilder(table, scoreStats))
                .padding(.horizontal, 20)

            if let stats = scoreStats {
                ScoreDistributionCard(stats: stats)
                    .padding(.horizontal, 20)
            }

            GradeFilterToolbar(
                keyword: $keyword,
                cardMode: $cardMode,
                pills: config.pills,
                selectedPill: $selectedPill
            )
            .padding(.horizontal, 20)

            if cardMode {
                ScrollView {
                    if filteredIndices.isEmpty {
                        gradeEmptyState(icon: config.icon, text: table.rows.isEmpty ? "未查询到符合条件的成绩记录" : "没有匹配当前关键字或分类的记录")
                    } else {
                        LazyVStack(spacing: 10) {
                            ForEach(filteredIndices, id: \.self) { idx in
                                GradeCardView(
                                    headers: table.headers,
                                    row: table.rows[idx],
                                    actions: table.allRowLinks(at: idx),
                                    onOpenLink: { href, linkTitle in
                                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                                    }
                                )
                            }
                        }
                        .padding(.horizontal, 20)
                        .padding(.bottom, 18)
                    }
                }
            } else {
                NativeTableView(
                    title: config.title,
                    table: table,
                    showHeader: false,
                    onRefresh: { Task { await runQuery() } },
                    onOpenLink: { href, linkTitle in
                        drilldown = DrilldownTarget(title: linkTitle, path: href)
                    }
                )
                .padding(.horizontal, 20)
            }
        }
    }

    private func selectBinding(for f: FormField) -> Binding<String> {
        Binding(
            get: { values[f.name] ?? f.value },
            set: { newVal in
                let changed = (values[f.name] ?? f.value) != newVal
                values[f.name] = newVal
                if changed && config.cascadeFields.contains(f.name) {
                    Task { await reloadCascade() }
                }
            }
        )
    }

    private func textBinding(for f: FormField) -> Binding<String> {
        Binding(
            get: { values[f.name] ?? f.value },
            set: { values[f.name] = $0 }
        )
    }

    private func buildPayload() -> [String: String] {
        var out: [String: String] = [:]
        for f in fields where !f.name.isEmpty {
            out[f.name] = values[f.name] ?? f.value
        }
        return out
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
    }

    private func loadInitial(forceAuto: Bool) async {
        loadingInit = true
        error = nil
        validationHint = nil
        sessionExpired = false
        defer { loadingInit = false }
        do {
            let html = try await Net.get(config.entryPath)
            applyParsedForm(html, preservingValues: false)
            loadingInit = false
            if forceAuto && config.autoQueryOnLoad && missingRequiredLabel == nil {
                await runQuery()
            } else {
                hasQueried = false
                table = HTMLTable()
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
            validationHint = "请先选择「\(missing)」后再查询"
            return
        }
        validationHint = nil
        querying = true
        error = nil
        sessionExpired = false
        defer { querying = false }
        do {
            let html = try await Net.post(config.queryPath, form: buildPayload(), relativeTo: config.entryPath)
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
            hasQueried = true
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 5) 过程成绩管理

private struct ProcessGradeView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    var onOpenWeb: (String) -> Void

    @State private var semesters: [FormOption] = []
    @State private var selectedSemester = ""
    @State private var table = HTMLTable()
    @State private var keyword = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    private var kpiItems: [GradeKPIItem] {
        let passed = gradeCountMatching(table, keys: ["通过", "已提交", "已完成", "已审核"])
        let pending = gradeCountMatching(table, keys: ["待审", "审核中", "未提交", "待提交"])
        let rejected = gradeCountMatching(table, keys: ["退回", "驳回", "未通过", "不通过"])
        return [
            GradeKPIItem(title: "授课课程数", value: "\(table.rows.count)", icon: "slider.horizontal.below.rectangle", tint: .pink),
            GradeKPIItem(title: "已提交/通过", value: "\(passed)", icon: "checkmark.circle", tint: .green),
            GradeKPIItem(title: "待提交/审核中", value: "\(pending)", icon: "clock", tint: .orange),
            GradeKPIItem(title: "退回/未通过", value: "\(rejected)", icon: "xmark.circle", tint: .red),
        ]
    }

    private var filteredIndices: [Int] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return table.rows.indices.filter { idx in
            let row = table.rows[idx]
            let joined = row.joined(separator: " ")
            switch selectedPill {
            case "已提交/通过":
                guard ["通过", "已提交", "已完成", "已审核"].contains(where: joined.contains) else { return false }
            case "待处理":
                guard ["待审", "审核中", "未提交", "待提交"].contains(where: joined.contains) else { return false }
            case "退回/异常":
                guard ["退回", "驳回", "未通过", "不通过"].contains(where: joined.contains) else { return false }
            default:
                break
            }
            guard !q.isEmpty else { return true }
            return row.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "过程成绩管理",
                subtitle: "按学期查看各授课班级过程考核成绩提交与审核状态",
                icon: "slider.horizontal.below.rectangle",
                tint: .pink,
                busy: loading,
                webPath: "/cjgl/pscjlr_list.do",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await fetch(semester: selectedSemester) } }
            )

            ReadOnlySafetyBanner(
                message: "安全保护：撤回或修改过程成绩操作在未解锁时锁定为只读，仅展示课程审核状态与只读明细。",
                unlockedMessage: "已临时解锁写权限：点击行内操作链接打开详情表单后，核对参数可确认提交变更。"
            ) {
                onOpenWeb("/cjgl/pscjlr_list.do")
            }
            .padding(.horizontal, 20)

            HStack(spacing: 10) {
                if !semesters.isEmpty {
                    Picker("学期", selection: $selectedSemester) {
                        ForEach(semesters) { opt in
                            Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 160)
                    .onChange(of: selectedSemester) { _, v in Task { await fetch(semester: v) } }
                }
                Spacer()
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载过程成绩课程…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/cjgl/pscjlr_list.do",
                    onRetry: { Task { await fetch(semester: selectedSemester) } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                GradeKPIStrip(items: kpiItems)
                    .padding(.horizontal, 20)

                GradeFilterToolbar(
                    keyword: $keyword,
                    cardMode: $cardMode,
                    pills: ["全部", "已提交/通过", "待处理", "退回/异常"],
                    selectedPill: $selectedPill
                )
                .padding(.horizontal, 20)

                if cardMode {
                    ScrollView {
                        if filteredIndices.isEmpty {
                            gradeEmptyState(icon: "slider.horizontal.below.rectangle", text: table.rows.isEmpty ? "当前学期暂无过程成绩课程" : "没有符合筛选条件的课程")
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredIndices, id: \.self) { idx in
                                    GradeCardView(
                                        headers: table.headers,
                                        row: table.rows[idx],
                                        actions: table.allRowLinks(at: idx),
                                        onOpenLink: openLink
                                    )
                                }
                            }
                            .padding(.horizontal, 20)
                            .padding(.bottom, 18)
                        }
                    }
                } else {
                    NativeTableView(
                        title: "过程成绩管理",
                        table: table,
                        showHeader: false,
                        onRefresh: { Task { await fetch(semester: selectedSemester) } },
                        onOpenLink: openLink
                    )
                    .padding(.horizontal, 20)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await fetch(semester: nil) }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private func openLink(_ href: String, _ linkTitle: String) {
        drilldown = DrilldownTarget(
            title: linkTitle,
            path: href,
            readOnlyReason: safetyUnlock.isUnlocked ? nil : "当前以只读预览打开过程成绩详情；解锁隐藏口令后可提交操作。"
        )
    }

    private func fetch(semester: String?) async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let query = (semester?.isEmpty == false) ? ["xnxqid": semester!] : nil
            let html = try await Net.get("/cjgl/pscjlr_list.do", query: query)
            if let f = HTMLFormParser.parseForms(html).first,
               let sem = f.fields.first(where: { $0.name == "xnxqid" }), !sem.options.isEmpty {
                semesters = sem.options
                if selectedSemester.isEmpty { selectedSemester = sem.value }
            }
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

private func gradeEmptyState(icon: String, text: String) -> some View {
    VStack(spacing: 8) {
        Image(systemName: icon).font(AppFont.f(28)).foregroundStyle(.secondary)
        Text(text).font(AppFont.f(13)).foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, minHeight: 190)
}
