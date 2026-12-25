import SwiftUI

/// 授课与课务拓展专属原生视图（覆盖全部 8 项路由）：
/// 1) 选课学生增加 (/kbxx/xkxszj_list)
/// 2) 学生退课审核 (/kbxx/xstksh_list)
/// 3) 教学进度管理 (/kbxx/skjhcx -> /jsxsd/kbxx/skjhxx)
/// 4) 教学安排查询 (/kbxx/jxapcx -> /jsxsd/kbxx/jxapxx)
/// 5) 个人教学任务 (/kbxx/grjxrw)
/// 6) 理论实验课表 (/kbxx/llsykb -> /jsxsd/kbxx/llsykb)
/// 7) 院系会议 (/meeting/isYxMeeting)
/// 8) 创建会议 (/meeting/creatMeeting)

enum TeachingOpsMode: Hashable {
    case courseSelectionAdd
    case dropAudit
    case teachingProgress
    case teachingArrangement
    case personalTasks
    case labTheorySchedule
    case deptMeetingCheck
    case createMeeting
}

struct TeachingOpsView: View {
    let mode: TeachingOpsMode
    var onOpenWeb: (String) -> Void

    var body: some View {
        switch mode {
        case .courseSelectionAdd:
            CourseSelectionAddView(onOpenWeb: onOpenWeb)
        case .dropAudit:
            StudentDropAuditView(onOpenWeb: onOpenWeb)
        case .teachingProgress:
            TeachingOpsQueryView(config: .teachingProgress, onOpenWeb: onOpenWeb)
        case .teachingArrangement:
            TeachingOpsQueryView(config: .teachingArrangement, onOpenWeb: onOpenWeb)
        case .personalTasks:
            TeachingOpsPagedView(config: .personalTasks, onOpenWeb: onOpenWeb)
        case .labTheorySchedule:
            TeachingOpsQueryView(config: .labTheorySchedule, onOpenWeb: onOpenWeb)
        case .deptMeetingCheck:
            TeachingOpsPagedView(config: .deptMeetingCheck, onOpenWeb: onOpenWeb)
        case .createMeeting:
            TeachingOpsPagedView(config: .createMeeting, onOpenWeb: onOpenWeb)
        }
    }
}

// MARK: - 局部共用 UI 模型与组件

private struct OpsKPIItem: Identifiable {
    let id = UUID()
    let title: String
    let value: String
    let icon: String
    let tint: Color
}

private struct OpsKPIStrip: View {
    let items: [OpsKPIItem]

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 138, maximum: 230), spacing: 10)], spacing: 10) {
            ForEach(items) { item in
                HStack(spacing: 8) {
                    Image(systemName: item.icon)
                        .font(AppFont.f(13, .semibold))
                        .foregroundStyle(item.tint)
                        .frame(width: 28, height: 28)
                        .background(item.tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.value)
                            .font(AppFont.f(15, .bold))
                            .lineLimit(1)
                        Text(item.title)
                            .font(AppFont.f(10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlatformColor.cardBg.opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(item.tint.opacity(0.20)))
            }
        }
    }
}

private struct OpsSearchAndLayoutBar: View {
    @Binding var keyword: String
    @Binding var cardMode: Bool
    var placeholder: String = "搜索课程、班级、状态或人员"
    var quickPills: [String] = []
    @Binding var selectedPill: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                searchBox
                if !quickPills.isEmpty { pillStrip }
                Spacer()
                modeSwitch
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    searchBox
                    Spacer()
                    modeSwitch
                }
                if !quickPills.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) { pillStrip }
                }
            }
        }
    }

    private var searchBox: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(AppFont.f(12)).foregroundStyle(.secondary)
            TextField(placeholder, text: $keyword)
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

    private var pillStrip: some View {
        HStack(spacing: 6) {
            ForEach(quickPills, id: \.self) { pill in
                let active = selectedPill == pill
                Button(pill) {
                    selectedPill = pill
                }
                .font(AppFont.f(11, active ? .semibold : .regular))
                .foregroundStyle(active ? Color.white : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(active ? Color.accentColor : Color.primary.opacity(0.07), in: Capsule())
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

private struct OpsPaginationBar: View {
    let pageIndex: Int
    let totalPages: Int?
    let busy: Bool
    var onGo: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button {
                onGo(max(1, pageIndex - 1))
            } label: {
                Image(systemName: "chevron.left")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(busy || pageIndex <= 1)

            Text(totalPages.map { "第 \(pageIndex) / \($0) 页" } ?? "第 \(pageIndex) 页")
                .font(AppFont.f(11.5, .medium))
                .foregroundStyle(.secondary)

            Button {
                onGo(pageIndex + 1)
            } label: {
                Image(systemName: "chevron.right")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
            .disabled(busy || (totalPages != nil && pageIndex >= totalPages!))
        }
    }
}

private struct OpsCardRowView: View {
    let headers: [String]
    let row: [String]
    let actions: [HTMLTableLink]
    let tint: Color
    var onOpenLink: (String, String) -> Void

    private var titleIdx: Int {
        if let idx = headers.firstIndex(where: { h in
            h.contains("课程") || h.contains("名称") || h.contains("标题") || h.contains("会议") || h.contains("主题") || h.contains("姓名") || h.contains("任务")
        }), row[safe: idx]?.isEmpty == false {
            return idx
        }
        return row.firstIndex(where: { !$0.isEmpty && Int($0) == nil }) ?? 0
    }

    private var statusIdx: Int? {
        headers.indices.first { idx in
            guard idx != titleIdx, let h = headers[safe: idx], let v = row[safe: idx], !v.isEmpty else { return false }
            let isStatusHeader = h.contains("状态") || h.contains("审核") || h.contains("结果") || h.contains("资格") || h.contains("类型")
            return isStatusHeader && opsSemanticColor(v) != nil
        }
    }

    private var codeText: String {
        if let idx = headers.firstIndex(where: { $0.contains("编号") || $0.contains("代码") || $0.contains("学号") }),
           idx != titleIdx, let v = row[safe: idx], !v.isEmpty {
            return v
        }
        return ""
    }

    var body: some View {
        let primary = row[safe: titleIdx]?.isEmpty == false ? row[titleIdx] : "记录明细"
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(primary)
                        .font(AppFont.f(13.5, .semibold))
                        .lineLimit(2)
                    if !codeText.isEmpty {
                        Text(codeText)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 6)
                if let sIdx = statusIdx, let val = row[safe: sIdx], let color = opsSemanticColor(val) {
                    Text(val)
                        .font(AppFont.f(10.5, .semibold))
                        .foregroundStyle(color)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(color.opacity(0.14), in: Capsule())
                }
            }

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 160, maximum: 280), spacing: 10)], alignment: .leading, spacing: 6) {
                ForEach(Array(row.enumerated()), id: \.offset) { cIdx, val in
                    if cIdx != titleIdx, cIdx != statusIdx, !val.isEmpty, cIdx < 10 {
                        let label = headers[safe: cIdx] ?? "字段 \(cIdx + 1)"
                        if !label.contains("操作") && !(label.contains("编号") && val == codeText) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(label)
                                    .font(AppFont.f(10))
                                    .foregroundStyle(.tertiary)
                                Text(val)
                                    .font(AppFont.f(11.5))
                                    .foregroundStyle(.primary)
                                    .lineLimit(2)
                            }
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
                            .tint(tint)
                            .controlSize(.small)
                        }
                    }
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }
}

private func opsSemanticColor(_ raw: String) -> Color? {
    let v = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !v.isEmpty, v.count <= 14 else { return nil }
    if v.contains("驳回") || v.contains("不通过") || v.contains("未通过") || v.contains("退回") || v.contains("拒绝") || v.contains("取消") || v.contains("异常") || v.contains("无资格") {
        return .red
    }
    if v.contains("待") || v.contains("审核中") || v.contains("进行中") || v.contains("未提交") || v.contains("草稿") || v.contains("未开始") {
        return .orange
    }
    if v.contains("通过") || v.contains("已完成") || v.contains("已结束") || v.contains("正常") || v.contains("已发布") || v.contains("同意") || v.contains("已提交") || v.contains("有资格") {
        return .green
    }
    if v.contains("线上") || v.contains("实验") || v.contains("理论") || v.contains("必修") || v.contains("选修") {
        return .blue
    }
    return nil
}

private func opsColumnIndex(_ headers: [String], keywords: [String]) -> Int? {
    headers.firstIndex { h in keywords.contains { h.contains($0) } }
}

private func opsUniqueCount(_ table: HTMLTable, keywords: [String]) -> Int {
    guard let idx = opsColumnIndex(table.headers, keywords: keywords) else { return 0 }
    let vals = table.rows.compactMap { row -> String? in
        let s = (row[safe: idx] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? nil : s
    }
    return Set(vals).count
}

private func opsNumericSum(_ table: HTMLTable, keywords: [String]) -> Double? {
    guard let idx = opsColumnIndex(table.headers, keywords: keywords) else { return nil }
    let nums = table.rows.compactMap { row -> Double? in
        let s = (row[safe: idx] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(s)
    }
    guard !nums.isEmpty else { return nil }
    return nums.reduce(0, +)
}

private func opsCountMatching(_ table: HTMLTable, keywords: [String]) -> Int {
    table.rows.filter { row in
        row.contains { cell in keywords.contains { cell.contains($0) } }
    }.count
}

private func opsFormatNumber(_ val: Double) -> String {
    if val.rounded() == val {
        return String(Int(val))
    }
    return String(format: "%.1f", val)
}

// MARK: - 1) 选课学生增加

private struct CourseSelectionAddView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    var onOpenWeb: (String) -> Void

    @State private var semesters: [FormOption] = []
    @State private var selectedSemester = ""
    @State private var keyword = ""
    @State private var localFilter = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var drilldown: DrilldownTarget?

    private var kpiItems: [OpsKPIItem] {
        let courses = opsUniqueCount(table, keywords: ["课程名称", "课程"])
        let classes = opsUniqueCount(table, keywords: ["班级", "教学班"])
        let totalStudents = opsNumericSum(table, keywords: ["选课人数", "人数", "学生数"])
        let actionRows = table.rows.indices.filter { !table.allRowLinks(at: $0).isEmpty }.count
        return [
            OpsKPIItem(title: "教学班数", value: "\(table.rows.count)", icon: "person.3.fill", tint: .blue),
            OpsKPIItem(title: "涉及课程", value: courses > 0 ? "\(courses)" : "\(table.rows.count)", icon: "book.closed", tint: .indigo),
            OpsKPIItem(title: totalStudents != nil ? "累计选课人数" : "涉及班级",
                       value: totalStudents != nil ? opsFormatNumber(totalStudents!) : "\(classes)",
                       icon: "person.badge.plus", tint: .teal),
            OpsKPIItem(title: "可查名单班", value: "\(actionRows)", icon: "list.bullet.rectangle", tint: .green),
        ]
    }

    private var filteredIndices: [Int] {
        let q = localFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return table.rows.indices.filter { idx in
            let row = table.rows[idx]
            if selectedPill == "含操作链接", table.allRowLinks(at: idx).isEmpty {
                return false
            }
            guard !q.isEmpty else { return true }
            return row.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DomainHeaderBar(
                title: "选课学生增加",
                subtitle: "查看本学期授课教学班与已选学生名单",
                icon: "person.badge.plus",
                tint: .blue,
                busy: loading,
                webPath: "/kbxx/xkxszj_list",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await query() } }
            )

            ReadOnlySafetyBanner(
                message: "可自由检索教学班与查看「选课人数」对应学生名单；增加/退选学生操作需解锁口令或切换网页模式执行。",
                unlockedMessage: "已临时解锁写权限：点击教学班名单或操作链接后，可在详情弹窗中核对并提交表单变更。"
            ) {
                onOpenWeb("/kbxx/xkxszj_list")
            }
            .padding(.horizontal, 20)

            serverFilterRow
                .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载授课班级…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/kbxx/xkxszj_list",
                    onRetry: { Task { await loadInitial() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                OpsKPIStrip(items: kpiItems)
                    .padding(.horizontal, 20)

                OpsSearchAndLayoutBar(
                    keyword: $localFilter,
                    cardMode: $cardMode,
                    placeholder: "本地过滤教学班/课程/教室",
                    quickPills: ["全部", "含操作链接"],
                    selectedPill: $selectedPill
                )
                .padding(.horizontal, 20)

                if cardMode {
                    cardListContent
                } else {
                    NativeTableView(
                        title: "选课学生增加",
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

    private var serverFilterRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { filterControls; Spacer() }
            VStack(alignment: .leading, spacing: 8) { filterControls }
        }
    }

    private var filterControls: some View {
        HStack(spacing: 10) {
            if !semesters.isEmpty {
                Picker("学期", selection: $selectedSemester) {
                    ForEach(semesters) { opt in
                        Text(opt.label.isEmpty ? opt.value : opt.label).tag(opt.value)
                    }
                }
                .labelsHidden()
                .frame(width: 150)
                .onChange(of: selectedSemester) { _, _ in Task { await query() } }
            }
            TextField("服务端筛选：课程编号或名称", text: $keyword)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 160, maxWidth: 240)
                .onSubmit { Task { await query() } }
            Button("查询") { Task { await query() } }
                .buttonStyle(.borderedProminent)
                .disabled(loading)
        }
    }

    private var cardListContent: some View {
        ScrollView {
            if filteredIndices.isEmpty {
                opsEmptyState(icon: "person.badge.plus", text: table.rows.isEmpty ? "当前学期暂无授课教学班" : "没有匹配筛选条件的教学班")
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredIndices, id: \.self) { idx in
                        OpsCardRowView(
                            headers: table.headers,
                            row: table.rows[idx],
                            actions: table.allRowLinks(at: idx),
                            tint: safetyUnlock.isUnlocked ? .orange : .blue,
                            onOpenLink: openLink
                        )
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 18)
            }
        }
    }

    private func openLink(_ href: String, _ linkTitle: String) {
        drilldown = DrilldownTarget(
            title: "教学班选课名单（\(linkTitle)）",
            path: href,
            readOnlyReason: "当前为教学班已选学生名单视图；增删操作受全局安全锁保护。"
        )
    }

    private func loadInitial() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/kbxx/xkxszj_list")
            apply(html)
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
            let html = try await Net.post("/jsxsd/kbxx/xkxszj_list", form: [
                "xnxq01id": selectedSemester,
                "kcxx": keyword,
                "backKbjcmsid": "",
            ])
            apply(html)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }

    private func apply(_ html: String) {
        if let f = HTMLFormParser.parseForms(html).first {
            if let sem = f.fields.first(where: { $0.name == "xnxq01id" }), !sem.options.isEmpty {
                semesters = sem.options
                if selectedSemester.isEmpty { selectedSemester = sem.value }
            }
        }
        table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
    }
}

// MARK: - 2) 学生退课审核

private struct StudentDropAuditView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    var onOpenWeb: (String) -> Void

    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var keyword = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
    @State private var drilldown: DrilldownTarget?

    private var kpiItems: [OpsKPIItem] {
        let pending = opsCountMatching(table, keywords: ["待审核", "待审", "审核中", "未审核"])
        let passed = opsCountMatching(table, keywords: ["通过", "同意"])
        let rejected = opsCountMatching(table, keywords: ["驳回", "退回", "拒绝", "不通过", "未通过"])
        return [
            OpsKPIItem(title: "退课申请总数", value: "\(table.rows.count)", icon: "tray.full", tint: .indigo),
            OpsKPIItem(title: "待审核", value: "\(pending)", icon: "clock.badge.exclamationmark", tint: .orange),
            OpsKPIItem(title: "已通过/同意", value: "\(passed)", icon: "checkmark.circle", tint: .green),
            OpsKPIItem(title: "已驳回/退回", value: "\(rejected)", icon: "xmark.circle", tint: .red),
        ]
    }

    private var filteredIndices: [Int] {
        let q = keyword.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return table.rows.indices.filter { idx in
            let row = table.rows[idx]
            let joined = row.joined(separator: " ")
            switch selectedPill {
            case "待审核":
                guard ["待审核", "待审", "审核中", "未审核"].contains(where: joined.contains) else { return false }
            case "已通过":
                guard ["通过", "同意"].contains(where: joined.contains) else { return false }
            case "已驳回":
                guard ["驳回", "退回", "拒绝", "不通过", "未通过"].contains(where: joined.contains) else { return false }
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
                title: "学生退课审核",
                subtitle: "查看与追踪学生退课申请审核状态",
                icon: "person.crop.circle.badge.minus",
                tint: .orange,
                busy: loading,
                webPath: "/kbxx/xstksh_list",
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await load() } }
            )

            ReadOnlySafetyBanner(
                message: "安全保护：同意/驳回退课审核涉及教学状态变更，未解锁口令时仅提供只读列表查阅。",
                unlockedMessage: "已临时解锁写权限：点击审核/处理链接打开弹窗后，核对参数无误可确认提交审核结果。"
            ) {
                onOpenWeb("/kbxx/xstksh_list")
            }
            .padding(.horizontal, 20)

            if loading {
                Spacer()
                ProgressView("正在加载退课审核列表…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                ErrorStateCard(
                    error: e,
                    sessionExpired: sessionExpired,
                    webPath: "/kbxx/xstksh_list",
                    onRetry: { Task { await load() } },
                    onOpenWeb: onOpenWeb
                )
            } else {
                OpsKPIStrip(items: kpiItems)
                    .padding(.horizontal, 20)

                OpsSearchAndLayoutBar(
                    keyword: $keyword,
                    cardMode: $cardMode,
                    placeholder: "搜索学生、学号、课程或退课原因",
                    quickPills: ["全部", "待审核", "已通过", "已驳回"],
                    selectedPill: $selectedPill
                )
                .padding(.horizontal, 20)

                if cardMode {
                    ScrollView {
                        if filteredIndices.isEmpty {
                            opsEmptyState(icon: "checkmark.seal", text: table.rows.isEmpty ? "当前暂无待处理退课申请" : "没有匹配当前状态的退课申请")
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredIndices, id: \.self) { idx in
                                    OpsCardRowView(
                                        headers: table.headers,
                                        row: table.rows[idx],
                                        actions: table.allRowLinks(at: idx),
                                        tint: safetyUnlock.isUnlocked ? .orange : .blue,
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
                        title: "学生退课审核",
                        table: table,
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
            title: "退课审核 · \(linkTitle)",
            path: href,
            readOnlyReason: "退课审批提交受全局安全锁保护；未解锁时仅预览审核表单结构。"
        )
    }

    private func load() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.get("/kbxx/xstksh_list")
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 3,4,6) 表单查询类专属视图（教学进度 / 教学安排 / 理论实验课表）

private struct OpsQueryConfig {
    let key: String
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let entryPath: String
    let queryPath: String
    let requiredFields: [String: String]
    let pills: [String]
    let kpiBuilder: (HTMLTable) -> [OpsKPIItem]

    static let teachingProgress = OpsQueryConfig(
        key: "teachingProgress",
        title: "教学进度管理",
        subtitle: "按学年学期、开课院系与课程检索授课计划与提交状态",
        icon: "chart.line.uptrend.xyaxis",
        tint: .blue,
        entryPath: "/kbxx/skjhcx",
        queryPath: "/jsxsd/kbxx/skjhxx",
        requiredFields: ["xnxqid": "学年学期"],
        pills: ["全部", "已通过", "待审核", "未提交"],
        kpiBuilder: { tb in
            let totalHours = opsNumericSum(tb, keywords: ["学时", "总学时", "周学时"])
            let passed = opsCountMatching(tb, keywords: ["通过", "已完成", "已发布", "已审核"])
            let pending = opsCountMatching(tb, keywords: ["待审核", "审核中", "待提交", "未提交"])
            return [
                OpsKPIItem(title: "授课计划数", value: "\(tb.rows.count)", icon: "doc.text.fill", tint: .blue),
                OpsKPIItem(title: "已通过/完成", value: "\(passed)", icon: "checkmark.circle", tint: .green),
                OpsKPIItem(title: "待审/未提交", value: "\(pending)", icon: "clock", tint: .orange),
                OpsKPIItem(title: totalHours != nil ? "累计学时" : "涉及课程",
                           value: totalHours != nil ? opsFormatNumber(totalHours!) : "\(opsUniqueCount(tb, keywords: ["课程"]))",
                           icon: "timer", tint: .indigo),
            ]
        }
    )

    static let teachingArrangement = OpsQueryConfig(
        key: "teachingArrangement",
        title: "教学安排查询",
        subtitle: "查看教学通知单、周学时分布与班级选课详情",
        icon: "calendar.day.timeline.left",
        tint: .indigo,
        entryPath: "/kbxx/jxapcx",
        queryPath: "/jsxsd/kbxx/jxapxx",
        requiredFields: ["xnxqid": "学年学期"],
        pills: ["全部", "必修", "选修", "实训/实践"],
        kpiBuilder: { tb in
            let courses = opsUniqueCount(tb, keywords: ["课程"])
            let classes = opsUniqueCount(tb, keywords: ["班级"])
            let hours = opsNumericSum(tb, keywords: ["总学时", "学时", "周学时"])
            return [
                OpsKPIItem(title: "安排条目", value: "\(tb.rows.count)", icon: "calendar.badge.clock", tint: .indigo),
                OpsKPIItem(title: "涉及课程", value: "\(courses)", icon: "book.closed", tint: .blue),
                OpsKPIItem(title: "涉及班级", value: "\(classes)", icon: "person.3", tint: .teal),
                OpsKPIItem(title: hours != nil ? "累计学时" : "可查详情",
                           value: hours != nil ? opsFormatNumber(hours!) : "\(tb.rows.indices.filter { !tb.allRowLinks(at: $0).isEmpty }.count)",
                           icon: "clock.fill", tint: .purple),
            ]
        }
    )

    static let labTheorySchedule = OpsQueryConfig(
        key: "labTheorySchedule",
        title: "理论实验课表",
        subtitle: "按学年学期检索理论与实验一体化教学课表安排",
        icon: "square.grid.2x2",
        tint: .teal,
        entryPath: "/kbxx/llsykb",
        queryPath: "/jsxsd/kbxx/llsykb",
        requiredFields: [:],
        pills: ["全部", "理论", "实验"],
        kpiBuilder: { tb in
            let theory = opsCountMatching(tb, keywords: ["理论"])
            let lab = opsCountMatching(tb, keywords: ["实验", "上机", "实训"])
            let rooms = opsUniqueCount(tb, keywords: ["教室", "地点", "实验室"])
            return [
                OpsKPIItem(title: "排课条目", value: "\(tb.rows.count)", icon: "square.grid.2x2.fill", tint: .teal),
                OpsKPIItem(title: "理论课", value: "\(theory)", icon: "text.book.closed", tint: .blue),
                OpsKPIItem(title: "实验/实训", value: "\(lab)", icon: "flask.fill", tint: .purple),
                OpsKPIItem(title: "涉及场地", value: "\(rooms)", icon: "building.2", tint: .indigo),
            ]
        }
    )
}

private struct TeachingOpsQueryView: View {
    @EnvironmentObject var auth: Auth
    let config: OpsQueryConfig
    var onOpenWeb: (String) -> Void

    @State private var fields: [FormField] = []
    @State private var values: [String: String] = [:]
    @State private var table = HTMLTable()
    @State private var loadingInit = true
    @State private var querying = false
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var showFilters = true
    @State private var keyword = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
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
                tint: config.tint,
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
                ProgressView("正在加载\(config.title)条件…").frame(maxWidth: .infinity)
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
                    filterPanel
                        .padding(.horizontal, 20)
                }

                if let e = error {
                    Text(e)
                        .font(AppFont.f(11.5))
                        .foregroundStyle(.orange)
                        .padding(.horizontal, 20)
                }

                if querying {
                    Spacer()
                    ProgressView("正在查询数据…").frame(maxWidth: .infinity)
                    Spacer()
                } else {
                    OpsKPIStrip(items: config.kpiBuilder(table))
                        .padding(.horizontal, 20)

                    OpsSearchAndLayoutBar(
                        keyword: $keyword,
                        cardMode: $cardMode,
                        placeholder: "快速筛选\(config.title)结果",
                        quickPills: config.pills,
                        selectedPill: $selectedPill
                    )
                    .padding(.horizontal, 20)

                    if cardMode {
                        cardResults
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
            if visibleFields.count <= 2 {
                #if os(macOS)
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach(visibleFields) { f in
                        filterFieldView(f)
                            .frame(minWidth: 160, maxWidth: 260)
                    }
                    filterActionButtons
                    Spacer()
                }
                #else
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(visibleFields) { f in
                        filterFieldView(f)
                    }
                    filterActionButtons
                }
                #endif
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 200, maximum: 300), spacing: 10)], alignment: .leading, spacing: 8) {
                    ForEach(visibleFields) { f in
                        filterFieldView(f)
                    }
                }
                filterActionButtons
            }
        }
        .padding(12)
        .background(PlatformColor.cardBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }

    private func filterFieldView(_ f: FormField) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(f.displayLabel)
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
                TextField("输入\(f.displayLabel)", text: binding(for: f))
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await runQuery() } }
            }
        }
    }

    private var filterActionButtons: some View {
        HStack(spacing: 8) {
            Button {
                Task { await runQuery() }
            } label: {
                Label("查询", systemImage: "magnifyingglass")
            }
            .buttonStyle(.borderedProminent)
            .tint(config.tint)
            .disabled(querying)

            Button("重置") {
                Task { await loadInitial() }
            }
            .buttonStyle(.bordered)
            .disabled(querying)
        }
    }

    private var cardResults: some View {
        ScrollView {
            if filteredIndices.isEmpty {
                opsEmptyState(icon: config.icon, text: table.rows.isEmpty ? "当前筛选条件下暂无数据" : "没有匹配关键字或分类的记录")
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredIndices, id: \.self) { idx in
                        OpsCardRowView(
                            headers: table.headers,
                            row: table.rows[idx],
                            actions: table.allRowLinks(at: idx),
                            tint: config.tint,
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
            if let existing = HTMLTable.parse(html), existing.headers.count >= 3, !existing.rows.isEmpty {
                table = existing
            }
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
        var payload: [String: String] = [:]
        for f in fields where !f.name.isEmpty {
            payload[f.name] = values[f.name] ?? f.value
        }
        do {
            let html = try await Net.post(config.queryPath, form: payload, relativeTo: config.entryPath)
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 5,7,8) 分页列表类专属视图（个人教学任务 / 院系会议 / 创建会议）

private struct OpsPagedConfig {
    let key: String
    let title: String
    let subtitle: String
    let icon: String
    let tint: Color
    let entryPath: String
    let lockedNotice: String?
    let unlockedNotice: String?
    let pills: [String]
    let kpiBuilder: (HTMLTable) -> [OpsKPIItem]

    static let personalTasks = OpsPagedConfig(
        key: "personalTasks",
        title: "个人教学任务",
        subtitle: "查看本人各学期教学任务书、学时分配与授课班级",
        icon: "list.number",
        tint: .blue,
        entryPath: "/kbxx/grjxrw",
        lockedNotice: nil,
        unlockedNotice: nil,
        pills: ["全部", "理论", "实验/实践"],
        kpiBuilder: { tb in
            let classes = opsUniqueCount(tb, keywords: ["班级"])
            let hours = opsNumericSum(tb, keywords: ["总学时", "学时"])
            let credits = opsNumericSum(tb, keywords: ["学分"])
            return [
                OpsKPIItem(title: "教学任务数", value: "\(tb.rows.count)", icon: "list.clipboard", tint: .blue),
                OpsKPIItem(title: "授课班级", value: "\(classes)", icon: "person.3", tint: .indigo),
                OpsKPIItem(title: "累计学时", value: hours != nil ? opsFormatNumber(hours!) : "—", icon: "clock", tint: .teal),
                OpsKPIItem(title: "累计学分", value: credits != nil ? opsFormatNumber(credits!) : "—", icon: "star.circle", tint: .orange),
            ]
        }
    )

    static let deptMeetingCheck = OpsPagedConfig(
        key: "deptMeetingCheck",
        title: "院系会议",
        subtitle: "查看院系会议通知、时间地点与参会资格状态",
        icon: "checkmark.shield",
        tint: .indigo,
        entryPath: "/meeting/isYxMeeting",
        lockedNotice: nil,
        unlockedNotice: nil,
        pills: ["全部", "未开始/待开", "进行中", "已结束"],
        kpiBuilder: { tb in
            let upcoming = opsCountMatching(tb, keywords: ["未开始", "待开始", "待召开", "待参加"])
            let ongoing = opsCountMatching(tb, keywords: ["进行中", "召开中"])
            let ended = opsCountMatching(tb, keywords: ["已结束", "完成"])
            return [
                OpsKPIItem(title: "会议总数", value: "\(tb.rows.count)", icon: "person.2.wave.2", tint: .indigo),
                OpsKPIItem(title: "待召开/未开始", value: "\(upcoming)", icon: "calendar.badge.clock", tint: .orange),
                OpsKPIItem(title: "进行中", value: "\(ongoing)", icon: "dot.radiowaves.left.and.right", tint: .green),
                OpsKPIItem(title: "已结束", value: "\(ended)", icon: "checkmark.circle", tint: .gray),
            ]
        }
    )

    static let createMeeting = OpsPagedConfig(
        key: "createMeeting",
        title: "创建会议",
        subtitle: "查看线上教学会议列表与发起表单",
        icon: "video",
        tint: .purple,
        entryPath: "/meeting/creatMeeting",
        lockedNotice: "安全保护：发起真实教学会议已在原生端锁定为只读预览；解锁隐藏口令或切网页模式可提交。",
        unlockedNotice: "已临时解锁写权限：点击「发起会议」或行内操作链接核对表单后，可提交创建线上会议。",
        pills: ["全部", "待召开", "进行中", "已结束"],
        kpiBuilder: { tb in
            let upcoming = opsCountMatching(tb, keywords: ["未开始", "待开始", "待召开"])
            let ongoing = opsCountMatching(tb, keywords: ["进行中", "召开中"])
            let actionable = tb.rows.indices.filter { !tb.allRowLinks(at: $0).isEmpty }.count
            return [
                OpsKPIItem(title: "会议总数", value: "\(tb.rows.count)", icon: "video.fill", tint: .purple),
                OpsKPIItem(title: "待召开", value: "\(upcoming)", icon: "clock", tint: .orange),
                OpsKPIItem(title: "进行中", value: "\(ongoing)", icon: "record.circle", tint: .green),
                OpsKPIItem(title: "可操作项", value: "\(actionable)", icon: "slider.horizontal.3", tint: .blue),
            ]
        }
    )
}

private struct TeachingOpsPagedView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    let config: OpsPagedConfig
    var onOpenWeb: (String) -> Void

    @State private var pageIndex = 1
    @State private var totalPages: Int? = nil
    @State private var table = HTMLTable()
    @State private var createActionLink: HTMLTableLink? = nil
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var keyword = ""
    @State private var selectedPill = "全部"
    @State private var cardMode = true
    @State private var drilldown: DrilldownTarget?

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
                tint: config.tint,
                busy: loading,
                webPath: config.entryPath,
                extraButtonTitle: createActionLink.map { safetyUnlock.isUnlocked ? $0.label : "\($0.label)（预览）" },
                extraButtonIcon: "plus.circle",
                onExtraButton: createActionLink.map { link in
                    {
                        drilldown = DrilldownTarget(
                            title: link.label,
                            path: link.url,
                            readOnlyReason: config.lockedNotice
                        )
                    }
                },
                onOpenWeb: onOpenWeb,
                onRefresh: { Task { await fetch(page: pageIndex) } }
            )

            if let locked = config.lockedNotice {
                ReadOnlySafetyBanner(message: locked, unlockedMessage: config.unlockedNotice) {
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
                OpsKPIStrip(items: config.kpiBuilder(table))
                    .padding(.horizontal, 20)

                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        OpsSearchAndLayoutBar(
                            keyword: $keyword,
                            cardMode: $cardMode,
                            placeholder: "筛选\(config.title)关键字",
                            quickPills: config.pills,
                            selectedPill: $selectedPill
                        )
                        OpsPaginationBar(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await fetch(page: next) }
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        OpsSearchAndLayoutBar(
                            keyword: $keyword,
                            cardMode: $cardMode,
                            placeholder: "筛选\(config.title)关键字",
                            quickPills: config.pills,
                            selectedPill: $selectedPill
                        )
                        OpsPaginationBar(pageIndex: pageIndex, totalPages: totalPages, busy: loading) { next in
                            Task { await fetch(page: next) }
                        }
                    }
                }
                .padding(.horizontal, 20)

                if cardMode {
                    ScrollView {
                        if filteredIndices.isEmpty {
                            opsEmptyState(icon: config.icon, text: table.rows.isEmpty ? "当前暂无\(config.title)记录" : "没有符合筛选条件的记录")
                        } else {
                            LazyVStack(spacing: 10) {
                                ForEach(filteredIndices, id: \.self) { idx in
                                    OpsCardRowView(
                                        headers: table.headers,
                                        row: table.rows[idx],
                                        actions: table.allRowLinks(at: idx),
                                        tint: config.tint,
                                        onOpenLink: { href, linkTitle in
                                            drilldown = DrilldownTarget(title: linkTitle, path: href, readOnlyReason: config.lockedNotice)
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
                        onRefresh: { Task { await fetch(page: pageIndex) } },
                        onOpenLink: { href, linkTitle in
                            drilldown = DrilldownTarget(title: linkTitle, path: href, readOnlyReason: config.lockedNotice)
                        }
                    )
                    .padding(.horizontal, 20)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task(id: config.key) { await fetch(page: 1) }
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
            if page <= 1 {
                html = try await Net.get(config.entryPath)
            } else {
                html = try await Net.post(config.entryPath, form: ["pageIndex": "\(page)"])
            }
            pageIndex = page
            if let m = HTMLTable.groupMatches("共\\s*(\\d+)\\s*页", html).first, m.count > 1, let total = Int(m[1]) {
                totalPages = total
            }
            table = HTMLTable.parse(html) ?? HTMLTable(isEmptyResult: true)
            if config.key == "createMeeting" {
                let pageLinks = HTMLTable.extractLinks(html)
                if let createLink = pageLinks.first(where: { $0.label.contains("创建") || $0.label.contains("新增") || $0.label.contains("发起") }) {
                    createActionLink = HTMLTableLink(label: createLink.label, url: createLink.url)
                }
            } else {
                createActionLink = nil
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
    }
}

private func opsEmptyState(icon: String, text: String) -> some View {
    VStack(spacing: 8) {
        Image(systemName: icon).font(AppFont.f(28)).foregroundStyle(.secondary)
        Text(text).font(AppFont.f(13)).foregroundStyle(.secondary)
    }
    .frame(maxWidth: .infinity, minHeight: 200)
}
