import SwiftUI

/// 考试事务完整原生套件（覆盖全部 5 项考试功能）：
/// 1) 随堂考试申请 (/jskw/stkssqxx)
/// 2) 考务安排查询 (/jskw/jskwap_query -> /jsxsd/jskw/jskwap_list)
/// 3) 课程考试安排查询 (/jskw/jskckwap_query -> /jsxsd/jskw/jskckwap_list)
/// 4) 考试信息查询 (/jskw/jsxxap_query -> /jsxsd/jskw/jsxxap_list)
/// 5) 随堂考试查询 (/jskw/stk_query -> /jsxsd/jskw/stk_list)

enum ExamMode: Hashable {
    case classroomExamApply
    case invigilationPlan
    case courseExamPlan
    case examInfoQuery
    case classroomExamQuery
}

struct ExamSuiteView: View {
    let mode: ExamMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .classroomExamApply:
            ClassroomExamApplyView(onOpenWeb: onOpenWeb)
        case .invigilationPlan:
            ExamQuerySuiteView(config: .invigilationPlan, onOpenWeb: onOpenWeb)
        case .courseExamPlan:
            ExamQuerySuiteView(config: .courseExamPlan, onOpenWeb: onOpenWeb)
        case .examInfoQuery:
            ExamQuerySuiteView(config: .examInfoQuery, onOpenWeb: onOpenWeb)
        case .classroomExamQuery:
            ExamQuerySuiteView(config: .classroomExamQuery, onOpenWeb: onOpenWeb)
        }
    }
}

// MARK: - 局内共用 KPI / 卡片 / 工具条

private struct ExamKPIItem: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let icon: String
    let tint: Color
}

private struct ExamKPIStrip: View {
    let items: [ExamKPIItem]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 135, maximum: 225), spacing: 10)], spacing: 10) {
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

private struct ExamCardView: View {
    let headers: [String]
    let row: [String]
    let actions: [HTMLTableLink]
    var defaultBadge: (String, Color)? = nil
    var onOpenLink: (String, String) -> Void

    private func value(matching keys: [String]) -> String {
        guard let idx = headers.firstIndex(where: { h in !h.isEmpty && keys.contains { h.contains($0) } }) else {
            return ""
        }
        return (row[safe: idx] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var courseTitle: String {
        let v = value(matching: ["课程名称", "课程", "科目", "考试名称", "名称"])
        if !v.isEmpty { return v }
        return row.first(where: { !$0.isEmpty && Int($0) == nil }) ?? "考试安排"
    }

    private var examTime: String {
        value(matching: ["考试时间", "时间", "日期", "场次"])
    }

    private var examRoom: String {
        value(matching: ["考场", "教室", "地点"])
    }

    private var periodOrSeat: String {
        let seat = value(matching: ["座次", "座位", "人数", "考生"])
        let period = value(matching: ["节次", "周次", "时长"])
        if !seat.isEmpty && !period.isEmpty { return "\(period) · \(seat)" }
        return !seat.isEmpty ? seat : period
    }

    private var roleOrStatus: (text: String, color: Color)? {
        let rawStatus = value(matching: ["状态", "审核", "结果"])
        if !rawStatus.isEmpty { return (rawStatus, examBadgeColor(rawStatus)) }
        let rawRole = value(matching: ["角色", "职责", "监考", "主考", "类型"])
        if !rawRole.isEmpty, rawRole.count <= 10 { return (rawRole, .indigo) }
        return defaultBadge
    }

    private var klassText: String {
        value(matching: ["班级", "行政班", "教学班"])
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(courseTitle)
                        .font(AppFont.f(13.5, .semibold))
                        .lineLimit(2)
                    if !klassText.isEmpty {
                        Text(klassText)
                            .font(AppFont.f(11))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 6)
                if let badge = roleOrStatus {
                    Text(badge.text)
                        .font(AppFont.f(10.5, .semibold))
                        .foregroundStyle(badge.color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(badge.color.opacity(0.14), in: Capsule())
                }
            }

            HStack(spacing: 14) {
                if !examTime.isEmpty {
                    Label(examTime, systemImage: "calendar.badge.clock")
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                }
                if !examRoom.isEmpty {
                    Label(examRoom, systemImage: "mappin.and.ellipse")
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.orange)
                        .lineLimit(1)
                }
                if !periodOrSeat.isEmpty {
                    Label(periodOrSeat, systemImage: "person.2")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            // 展示少量补充元数据
            let secondaryPairs = remainingPairs()
            if !secondaryPairs.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 260), spacing: 8)], alignment: .leading, spacing: 4) {
                    ForEach(Array(secondaryPairs.enumerated()), id: \.offset) { _, p in
                        HStack(spacing: 4) {
                            Text("\(p.0)：").font(AppFont.f(10.5)).foregroundStyle(.tertiary)
                            Text(p.1).font(AppFont.f(10.5)).foregroundStyle(.secondary).lineLimit(1)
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
                            .tint(.orange)
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.16)))
    }

    private func remainingPairs() -> [(String, String)] {
        let skip = ["课程名称", "课程", "科目", "考试名称", "名称", "考试时间", "时间", "日期", "场次", "考场", "教室", "地点", "班级", "行政班", "教学班", "操作", "状态", "审核", "结果"]
        var out: [(String, String)] = []
        for (idx, h) in headers.enumerated() {
            guard out.count < 4 else { break }
            if skip.contains(where: { h.contains($0) }) { continue }
            let val = (row[safe: idx] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !val.isEmpty, val != courseTitle else { continue }
            out.append((h.isEmpty ? "字段\(idx + 1)" : h, val))
        }
        return out
    }
}

private struct ExamFilterToolbar: View {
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
                viewPicker
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    searchBox
                    Spacer()
                    viewPicker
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
            TextField("筛选课程、考场、时间或教师", text: $keyword)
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
                    .background(active ? Color.orange : Color.primary.opacity(0.07), in: Capsule())
                    .buttonStyle(.plain)
            }
        }
    }

    private var viewPicker: some View {
        Picker("", selection: $cardMode) {
            Image(systemName: "rectangle.grid.1x2").tag(true)
            Image(systemName: "tablecells").tag(false)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(width: 78)
        .desktopHelp("切换考试卡片 / 表格视图")
    }
}

private func examBadgeColor(_ raw: String) -> Color {
    if raw.contains("驳回") || raw.contains("退回") || raw.contains("不通过") || raw.contains("未通过") || raw.contains("取消") {
        return .red
    }
    if raw.contains("通过") || raw.contains("同意") || raw.contains("已排") || raw.contains("已安排") || raw.contains("正常") {
        return .green
    }
    return .orange
}

private func examUniqueCount(_ table: HTMLTable, keys: [String]) -> Int {
    guard let idx = table.headers.firstIndex(where: { h in keys.contains { h.contains($0) } }) else { return 0 }
    return Set(table.rows.compactMap { row -> String? in
        let v = (row[safe: idx] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return v.isEmpty ? nil : v
    }).count
}

private func examCountMatching(_ table: HTMLTable, keys: [String]) -> Int {
    table.rows.filter { row in
        row.contains { cell in keys.contains { cell.contains($0) } }
    }.count
}

// MARK: - 1) 随堂考试申请

private struct ClassroomExamApplyView: View {
    enum Tab: String, CaseIterable {
        case eligible = "可申请随堂考"
        case submitted = "已申请记录"
    }

    @EnvironmentObject var auth: Auth
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    var onOpenWeb: (String) -> Void

    @State private var tab: Tab = .eligible
    @State private var eligibleTable = HTMLTable()
    @State private var appliedTable = HTMLTable()
    @State private var keyword = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    private var kpiItems: [ExamKPIItem] {
        let pending = examCountMatching(appliedTable, keys: ["待审", "审核中", "未审"])
        let rooms = examUniqueCount(appliedTable, keys: ["考场", "教室", "地点"])
        return [
            ExamKPIItem(title: "待申请课程", value: "\(eligibleTable.rows.count)", icon: "square.and.pencil", tint: .orange),
            ExamKPIItem(title: "已申请记录", value: "\(appliedTable.rows.count)", icon: "checkmark.seal", tint: .green),
            ExamKPIItem(title: "审核中/待审", value: "\(pending)", icon: "clock.badge.exclamationmark", tint: .blue),
            ExamKPIItem(title: "涉及考场", value: "\(rooms)", icon: "building.2", tint: .indigo),
        ]
    }

    private var activeTable: HTMLTable {
        tab == .eligible ? eligibleTable : appliedTable
    }

    private var filteredIndices: [Int] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return activeTable.rows.indices.filter { idx in
            let row = activeTable.rows[idx]
            let joined = row.joined(separator: " ")
            if tab == .submitted && selectedPill != "全部" {
                switch selectedPill {
                case "待审核":
                    guard ["待审", "审核中", "未审"].contains(where: joined.contains) else { return false }
                case "已通过":
                    guard joined.contains("通过") || joined.contains("同意") else { return false }
                case "已驳回":
                    guard ["驳回", "退回", "不通过", "未通过"].contains(where: joined.contains) else { return false }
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
                title: "随堂考试申请",
                subtitle: "同屏切换可申请课程与已申请记录",
                icon: "square.and.pencil",
                tint: .orange,
                busy: loading,
                webPath: "/jskw/stkssqxx",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await load() } }
            )

            ReadOnlySafetyBanner(
                message: "安全保护：点击课程行尾「申请」以 GET 预览考试申请字段，不会向教务提交真实随堂考试申请。",
                unlockedMessage: "已临时解锁写权限：打开「申请」弹窗核对考试时间与地点后，可直接确认提交随堂考申请。"
            ) {
                onOpenWeb("/jskw/stkssqxx")
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载随堂考试课程…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/jskw/stkssqxx",
                    onRetry: { Task { await load() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                ExamKPIStrip(items: kpiItems)
                    .padding(.horizontal, 20)

                Picker("", selection: $tab) {
                    ForEach(Tab.allCases, id: \.self) { t in
                        let count = (t == .eligible ? eligibleTable.rows.count : appliedTable.rows.count)
                        Text("\(t.rawValue) (\(count))").tag(t)
                    }
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 420)
                .padding(.horizontal, 20)
                .onChange(of: tab) { _, _ in selectedPill = "全部" }

                ExamFilterToolbar(
                    keyword: $keyword,
                    cardMode: $cardMode,
                    pills: tab == .submitted ? ["全部", "待审核", "已通过", "已驳回"] : [],
                    selectedPill: $selectedPill
                )
                .padding(.horizontal, 20)

                if cardMode {
                    ScrollView {
                        if filteredIndices.isEmpty {
                            VStack(spacing: 8) {
                                Image(systemName: "doc.text.magnifyingglass").font(AppFont.f(28)).foregroundStyle(.secondary)
                                Text(activeTable.rows.isEmpty ? "当前暂无\(tab.rawValue)" : "没有匹配的考试记录")
                                    .font(AppFont.f(13)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 180)
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredIndices, id: \.self) { idx in
                                    ExamCardView(
                                        headers: activeTable.headers,
                                        row: activeTable.rows[idx],
                                        actions: activeTable.allRowLinks(at: idx),
                                        defaultBadge: tab == .eligible ? ("待申请", .orange) : nil,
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
                        title: tab.rawValue,
                        table: activeTable,
                        showHeader: false,
                        onRefresh: { Task { await load() } },
                        onOpenLink: openLink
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

    private func openLink(_ href: String, _ linkTitle: String) {
        drilldown = DrilldownTarget(
            title: "随堂考试\(linkTitle)\(safetyUnlock.isUnlocked ? "" : "（只读预览）")",
            path: href,
            readOnlyReason: "安全保护：已载入当前课程的随堂考试申请表结构供查看和参数预览，提交受全局安全锁保护。"
        )
    }

    private func load() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/jskw/stkssqxx")
            let all = HTMLTable.parseAll(html)
            eligibleTable = all.first ?? HTMLTable(isEmptyResult: true)
            appliedTable = all.count > 1 ? all[1] : HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 2~5) 考试查询套件

private struct ExamQueryConfig {
    let key: String
    let title: String
    let subtitle: String
    let icon: String
    let entryPath: String
    let queryPath: String
    let hasFineReportNote: Bool
    let pills: [String]
    let kpiBuilder: (HTMLTable) -> [ExamKPIItem]

    static let invigilationPlan = ExamQueryConfig(
        key: "invigilationPlan",
        title: "考务安排查询",
        subtitle: "查看个人监考/领卷与考场分配安排",
        icon: "eye",
        entryPath: "/jskw/jskwap_query",
        queryPath: "/jsxsd/jskw/jskwap_list",
        hasFineReportNote: false,
        pills: ["全部", "主监", "副监", "巡考"],
        kpiBuilder: { tb in
            [
                ExamKPIItem(title: "监考场次", value: "\(tb.rows.count)", icon: "eye.fill", tint: .orange),
                ExamKPIItem(title: "涉及考场", value: "\(examUniqueCount(tb, keys: ["考场", "教室", "地点"]))", icon: "building.2", tint: .indigo),
                ExamKPIItem(title: "涉及科目", value: "\(examUniqueCount(tb, keys: ["课程", "科目"]))", icon: "book.closed", tint: .blue),
                ExamKPIItem(title: "主监/巡考", value: "\(examCountMatching(tb, keys: ["主监", "主考", "巡考"]))", icon: "person.badge.shield.checkmark", tint: .green),
            ]
        }
    )

    static let courseExamPlan = ExamQueryConfig(
        key: "courseExamPlan",
        title: "课程考试安排查询",
        subtitle: "按学期和考期类别查询所授课程考试与监考人员",
        icon: "doc.plaintext",
        entryPath: "/jskw/jskckwap_query",
        queryPath: "/jsxsd/jskw/jskckwap_list",
        hasFineReportNote: false,
        pills: ["全部", "笔试", "机考", "口试/实操"],
        kpiBuilder: { tb in
            [
                ExamKPIItem(title: "课程考试数", value: "\(tb.rows.count)", icon: "doc.text.fill", tint: .orange),
                ExamKPIItem(title: "涉及考场", value: "\(examUniqueCount(tb, keys: ["考场", "教室", "地点"]))", icon: "mappin.and.ellipse", tint: .indigo),
                ExamKPIItem(title: "涉及班级", value: "\(examUniqueCount(tb, keys: ["班级"]))", icon: "person.3", tint: .teal),
                ExamKPIItem(title: "监考人员数", value: "\(examUniqueCount(tb, keys: ["监考", "教师"]))", icon: "person.badge.clock", tint: .blue),
            ]
        }
    )

    static let examInfoQuery = ExamQueryConfig(
        key: "examInfoQuery",
        title: "考试信息查询",
        subtitle: "课程考试时间、地点、场次与主考教师查询",
        icon: "info.circle",
        entryPath: "/jskw/jsxxap_query",
        queryPath: "/jsxsd/jskw/jsxxap_list",
        hasFineReportNote: false,
        pills: ["全部", "期末", "补考", "期中"],
        kpiBuilder: { tb in
            [
                ExamKPIItem(title: "考试场次", value: "\(tb.rows.count)", icon: "calendar.badge.clock", tint: .orange),
                ExamKPIItem(title: "涉及课程", value: "\(examUniqueCount(tb, keys: ["课程", "科目"]))", icon: "book.closed", tint: .blue),
                ExamKPIItem(title: "涉及考场", value: "\(examUniqueCount(tb, keys: ["考场", "教室", "地点"]))", icon: "building.2", tint: .indigo),
                ExamKPIItem(title: "涉及时间段", value: "\(examUniqueCount(tb, keys: ["考试时间", "时间", "日期"]))", icon: "clock", tint: .purple),
            ]
        }
    )

    static let classroomExamQuery = ExamQueryConfig(
        key: "classroomExamQuery",
        title: "随堂考试查询",
        subtitle: "查询已提交并审批的随堂考试日程安排",
        icon: "magnifyingglass",
        entryPath: "/jskw/stk_query",
        queryPath: "/jsxsd/jskw/stk_list",
        hasFineReportNote: true,
        pills: ["全部", "已通过", "待审核", "已驳回"],
        kpiBuilder: { tb in
            [
                ExamKPIItem(title: "随堂考场次", value: "\(tb.rows.count)", icon: "rectangle.and.pencil.and.ellipsis", tint: .orange),
                ExamKPIItem(title: "涉及考场", value: "\(examUniqueCount(tb, keys: ["考场", "教室", "地点"]))", icon: "mappin.and.ellipse", tint: .indigo),
                ExamKPIItem(title: "已通过", value: "\(examCountMatching(tb, keys: ["通过", "同意"]))", icon: "checkmark.circle", tint: .green),
                ExamKPIItem(title: "待审核", value: "\(examCountMatching(tb, keys: ["待审", "审核中", "未审"]))", icon: "clock.badge.exclamationmark", tint: .blue),
            ]
        }
    )
}

private struct ExamQuerySuiteView: View {
    @EnvironmentObject var auth: Auth
    let config: ExamQueryConfig
    var onOpenWeb: (String) -> Void

    @State private var fields: [FormField] = []
    @State private var values: [String: String] = [:]
    @State private var table = HTMLTable()
    @State private var loadingInit = true
    @State private var querying = false
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var keyword = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
    @State private var showFilters = true
    @State private var drilldown: DrilldownTarget?

    private var visibleFields: [FormField] { fields.filter { !$0.isHidden } }

    private var filteredIndices: [Int] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return table.rows.indices.filter { idx in
            let row = table.rows[idx]
            let joined = row.joined(separator: " ")
            if selectedPill != "全部" {
                let keys = selectedPill.split(separator: "/").map(String.init)
                if !keys.contains(where: { joined.contains($0) }) { return false }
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
                tint: .orange,
                busy: loadingInit || querying,
                webPath: config.entryPath,
                extraButtonTitle: visibleFields.isEmpty ? nil : (showFilters ? "收起筛选" : "展开筛选"),
                extraButtonIcon: "line.3.horizontal.decrease.circle",
                onExtraButton: visibleFields.isEmpty ? nil : { showFilters.toggle() },
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await loadInitial() } }
            )

            if loadingInit {
                Spacer()
                ProgressView("正在加载考试筛选条件…").frame(maxWidth: .infinity)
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
                if showFilters && !visibleFields.isEmpty {
                    filterPanel.padding(.horizontal, 20)
                }

                if let e = error {
                    Text(e).font(AppFont.f(11.5)).foregroundStyle(.orange).padding(.horizontal, 20)
                }

                if querying {
                    Spacer()
                    ProgressView("正在查询考试数据…").frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    ExamKPIStrip(items: config.kpiBuilder(table))
                        .padding(.horizontal, 20)

                    ExamFilterToolbar(
                        keyword: $keyword,
                        cardMode: $cardMode,
                        pills: config.pills,
                        selectedPill: $selectedPill
                    )
                    .padding(.horizontal, 20)

                    if cardMode {
                        cardList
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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: config.key) { await loadInitial() }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
    }

    private var filterPanel: some View {
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 320), spacing: 10)], alignment: .leading, spacing: 8) {
                ForEach(visibleFields) { f in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(f.label.isEmpty ? f.name : f.label)
                            .font(AppFont.f(10.5, .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        if f.type == "select" {
                            Picker("", selection: binding(for: f)) {
                                ForEach(f.options) { opt in
                                    Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            TextField("输入\(f.label.isEmpty ? f.name : f.label)", text: binding(for: f))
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
                .tint(.orange)
                .disabled(querying)

                Button("重置") {
                    Task { await loadInitial() }
                }
                .buttonStyle(.bordered)
                .disabled(querying)

                Spacer()
                if config.hasFineReportNote {
                    Label("帆软打印可在网页模式触发", systemImage: "printer")
                        .font(AppFont.f(10.5))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(12)
        .background(PlatformColor.cardBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }

    private var cardList: some View {
        ScrollView {
            if filteredIndices.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: config.icon).font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text(table.rows.isEmpty ? "当前筛选条件下暂无考试安排" : "没有匹配当前关键字或分类的记录")
                        .font(AppFont.f(13)).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: 190)
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredIndices, id: \.self) { idx in
                        ExamCardView(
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
    }

    private func binding(for f: FormField) -> Binding<String> {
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
        let selectedVal = out["xqlb"] ?? ""
        if let field = fields.first(where: { $0.name == "xqlb" }),
           let opt = field.options.first(where: { $0.value == selectedVal }),
           !selectedVal.isEmpty {
            out["xqlbmc"] = opt.label
        } else {
            out["xqlbmc"] = ""
        }
        return out
    }

    private func loadInitial() async {
        loadingInit = true
        error = nil
        sessionExpired = false
        defer { loadingInit = false }
        do {
            let html = try await Net.get(config.entryPath)
            let forms = HTMLFormParser.parseForms(html)
            let primary = forms.first(where: { !$0.visibleFields.isEmpty }) ?? forms.first
            fields = primary?.fields ?? []
            var next: [String: String] = [:]
            for f in fields where !f.name.isEmpty {
                next[f.name] = f.value
            }
            values = next
            loadingInit = false
            await runQuery()
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }

    private func runQuery() async {
        querying = true
        error = nil
        sessionExpired = false
        defer { querying = false }
        do {
            let html = try await Net.post(config.queryPath, form: buildPayload(), relativeTo: config.entryPath)
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}
