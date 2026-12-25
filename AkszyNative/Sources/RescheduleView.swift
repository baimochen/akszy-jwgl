import SwiftUI

// MARK: - 数据模型

struct TeachCourseRow: Identifiable {
    let id = UUID()
    let code: String
    let name: String
    let weeks: String
    let oddEven: String
    let time: String
    let room: String
    let klass: String
    let applyPath: String
}

struct RescheduleRecordRow: Identifiable {
    let id = UUID()
    let code: String
    let name: String
    let appliedAt: String
    let oldWeeks: String
    let oldTime: String
    let oldRoom: String
    let oddEven: String
    let newWeeks: String
    let newTime: String
    let newRoom: String
    let kind: String
    let klass: String
    let status: String
    let detailPath: String?
    let workflowPath: String?
    let actionLinks: [HTMLTableLink]
}

struct RescheduleFormContext: Identifiable {
    let id = UUID()
    let applyPath: String
    let submitPath: String
    let hidden: [String: String]
    let teacher: String
    let department: String
    let courseName: String
    let klass: String
    let currentWeek: String
    let origWeeks: String
    let origTime: String
    let origRoom: String
    let origOddEven: String
    let timeModes: [(String, String)]
    let defaultTimeMode: String
    let campuses: [(String, String)]
}

struct AvailableRoom: Identifiable {
    let id: String
    let code: String
    let name: String
    let capacity: String
    let zone: String
    let roomType: String
}

struct TimeSlotCell: Identifiable {
    let id: String       // e.g. "40102"
    let day: Int         // 1...7
    let period: Int      // 0...4
    let isFree: Bool
    let conflictText: String
}

// MARK: - 局内通用小组件

private struct RescheduleKPIChip: View {
    let title: String
    let value: String
    let icon: String
    let tint: Color

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(AppFont.f(13, .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(value)
                    .font(AppFont.f(15, .bold))
                    .foregroundStyle(.primary)
                Text(title)
                    .font(AppFont.f(10.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlatformColor.cardBg.opacity(0.72), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(tint.opacity(0.20)))
    }
}

private enum RecordStatusFilter: String, CaseIterable {
    case all = "全部"
    case pending = "待审核"
    case approved = "已通过"
    case rejected = "退回/未过"
}

private func rescheduleStatusColor(_ status: String) -> Color {
    if status.contains("通过") || status.contains("同意") { return .green }
    if status.contains("退回") || status.contains("不") || status.contains("驳回") || status.contains("取消") || status.contains("撤回") {
        return .red
    }
    return .orange
}

// MARK: - 主页面：个人调课申请

struct RescheduleView: View {
    @EnvironmentObject var auth: Auth
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    var onOpenWeb: (String) -> Void = { _ in }

    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""
    @State private var timeModes: [(String, String)] = []
    @State private var selectedTimeMode = ""
    @State private var searchText = ""
    @State private var statusFilter: RecordStatusFilter = .all

    @State private var teachCourses: [TeachCourseRow] = []
    @State private var records: [RescheduleRecordRow] = []
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false

    @State private var activeApply: RescheduleFormContext?
    @State private var activeDetailPath: String?
    @State private var activeWorkflowPath: String?
    @State private var drilldown: DrilldownTarget?
    @State private var loadingSheet = false
    @State private var toast = ""
    @State private var showToast = false

    private var pendingCount: Int {
        records.filter { r in
            r.status.contains("待") || r.status.contains("中") || r.status.contains("审核中")
        }.count
    }

    private var approvedCount: Int {
        records.filter { $0.status.contains("通过") || $0.status.contains("同意") }.count
    }

    private var rejectedCount: Int {
        records.filter { r in
            r.status.contains("退回") || r.status.contains("不") || r.status.contains("驳回")
        }.count
    }

    private var filteredTeachCourses: [TeachCourseRow] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return teachCourses }
        return teachCourses.filter { c in
            c.name.lowercased().contains(q)
            || c.code.lowercased().contains(q)
            || c.klass.lowercased().contains(q)
            || c.room.lowercased().contains(q)
        }
    }

    private var filteredRecords: [RescheduleRecordRow] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return records.filter { r in
            let matchesStatus: Bool
            switch statusFilter {
            case .all:
                matchesStatus = true
            case .pending:
                matchesStatus = r.status.contains("待") || r.status.contains("中")
            case .approved:
                matchesStatus = r.status.contains("通过") || r.status.contains("同意")
            case .rejected:
                matchesStatus = r.status.contains("退回") || r.status.contains("不") || r.status.contains("驳回")
            }
            guard matchesStatus else { return false }
            guard !q.isEmpty else { return true }
            return r.name.lowercased().contains(q)
                || r.code.lowercased().contains(q)
                || r.klass.lowercased().contains(q)
                || r.status.lowercased().contains(q)
                || r.oldRoom.lowercased().contains(q)
                || r.newRoom.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            headerBar
            safetyBanner

            if loading {
                loadingState
            } else if let e = error {
                errorState(e)
            } else {
                contentArea
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay { loadingOverlay }
        .task { await bootstrap() }
        .sheet(item: $activeApply) { ctx in
            RescheduleApplySheet(
                ctx: ctx,
                onSubmitted: { Task { await fetchList() } },
                onOpenWeb: { onOpenWeb(ctx.applyPath) }
            )
        }
        .sheet(isPresented: detailSheetBinding) {
            if let p = activeDetailPath {
                RescheduleDetailSheet(path: p) {
                    activeDetailPath = nil
                    drilldown = DrilldownTarget(
                        title: "调课申请单操作",
                        path: p,
                        readOnlyReason: "当前为调课申请详情表单预览；解锁隐藏口令后可执行撤回等表单操作。"
                    )
                }
            }
        }
        .sheet(isPresented: workflowSheetBinding) {
            if let p = activeWorkflowPath {
                ApprovalHistorySheet(path: p)
            }
        }
        .sheet(item: $drilldown) { target in
            RemoteDrilldownSheet(target: target, onOpenWeb: onOpenWeb)
        }
        .alert(toast, isPresented: $showToast) { Button("好") {} }
    }

    private var detailSheetBinding: Binding<Bool> {
        Binding(
            get: { activeDetailPath != nil },
            set: { if !$0 { activeDetailPath = nil } }
        )
    }

    private var workflowSheetBinding: Binding<Bool> {
        Binding(
            get: { activeWorkflowPath != nil },
            set: { if !$0 { activeWorkflowPath = nil } }
        )
    }

    private var headerBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                titleBadge
                rescheduleFilters
                Spacer()
                webModeBtn
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    titleBadge
                    Spacer()
                    webModeBtn
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    rescheduleFilters
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var titleBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.left.arrow.right.square")
                .font(AppFont.f(15, .semibold))
                .foregroundStyle(.orange)
                .frame(width: 30, height: 30)
                .background(Color.orange.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            Text("个人调课申请").font(AppFont.f(20, .bold))
        }
    }

    private var safetyBanner: some View {
        ReadOnlySafetyBanner(
            message: "安全只读模式：原生调课界面支持查课、查空余教室/时间、服务端时段冲突检测与参数预览，不会触发任何真实保存或送审。",
            unlockedMessage: "已临时解锁写权限：打开「调课申请」核对参数并通过确认弹窗后，可向教务系统发送真实调课申请或撤回操作。"
        ) {
            onOpenWeb("/kbxx/jstksqcx_sd")
        }
        .padding(.horizontal, 20)
    }

    private var loadingState: some View {
        VStack {
            Spacer()
            ProgressView("正在加载调课信息…").frame(maxWidth: .infinity)
            Spacer()
        }
    }

    private func errorState(_ e: String) -> some View {
        ErrorStateCard(
            error: e,
            sessionExpired: sessionExpired,
            webPath: "/kbxx/jstksqcx_sd",
            onRetry: { Task { await fetchList() } },
            onOpenWeb: onOpenWeb
        )
    }

    @ViewBuilder
    private var loadingOverlay: some View {
        if loadingSheet {
            ProgressView("正在读取表单…")
                .padding(18)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
    }

    private var contentArea: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                kpiStrip
                filterToolbar
                teachCoursesSection
                recordsSection
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 22)
        }
    }

    private var kpiStrip: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 138, maximum: 220), spacing: 10)], spacing: 10) {
            RescheduleKPIChip(title: "可调课程", value: "\(teachCourses.count)", icon: "book.closed", tint: .blue)
            RescheduleKPIChip(title: "调课记录", value: "\(records.count)", icon: "doc.text", tint: .indigo)
            RescheduleKPIChip(title: "待审核/中", value: "\(pendingCount)", icon: "clock.badge.exclamationmark", tint: .orange)
            RescheduleKPIChip(title: "审核通过", value: "\(approvedCount)", icon: "checkmark.circle", tint: .green)
            RescheduleKPIChip(title: "退回/未过", value: "\(rejectedCount)", icon: "xmark.circle", tint: .red)
        }
    }

    private var filterToolbar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                searchField
                statusFilterPills
                Spacer()
            }
            VStack(alignment: .leading, spacing: 8) {
                searchField
                ScrollView(.horizontal, showsIndicators: false) {
                    statusFilterPills
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).font(AppFont.f(12))
            TextField("筛选课程、编号、班级或教室", text: $searchText)
                .textFieldStyle(.plain)
                .font(AppFont.f(12))
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(minWidth: 200, maxWidth: 280)
        .background(PlatformColor.fieldBg.opacity(0.9), in: RoundedRectangle(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.primary.opacity(0.10)))
    }

    private var statusFilterPills: some View {
        HStack(spacing: 6) {
            ForEach(RecordStatusFilter.allCases, id: \.self) { f in
                let selected = statusFilter == f
                Button(f.rawValue) {
                    statusFilter = f
                }
                .font(AppFont.f(11, selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.white : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(selected ? Color.orange : Color.primary.opacity(0.07), in: Capsule())
                .buttonStyle(.plain)
            }
        }
    }

    private var teachCoursesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("授课信息（可发起调课）", count: filteredTeachCourses.count, total: teachCourses.count)
            if filteredTeachCourses.isEmpty {
                emptyBox(teachCourses.isEmpty ? "当前学期暂无可调课程" : "没有匹配当前关键字的可调课程")
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(filteredTeachCourses) { c in
                        teachCourseCard(c)
                    }
                }
            }
        }
    }

    private var recordsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("调课信息列表（申请记录）", count: filteredRecords.count, total: records.count)
            if filteredRecords.isEmpty {
                emptyBox(records.isEmpty ? "当前学期暂无调课记录" : "没有符合筛选条件的调课记录")
            } else {
                LazyVStack(spacing: 8) {
                    ForEach(filteredRecords) { r in
                        recordCard(r)
                    }
                }
            }
        }
    }

    private func sectionHeader(_ title: String, count: Int, total: Int) -> some View {
        HStack(spacing: 8) {
            Text(title).font(AppFont.f(14, .bold))
            Text(count == total ? "\(total) 条" : "\(count) / \(total) 条")
                .font(AppFont.f(11))
                .foregroundStyle(.secondary)
            Spacer()
        }
    }

    private func emptyBox(_ text: String) -> some View {
        Text(text)
            .font(AppFont.f(12))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
            .padding(.vertical, 20)
            .background(PlatformColor.cardBg.opacity(0.5), in: RoundedRectangle(cornerRadius: 10))
    }

    private var rescheduleFilters: some View {
        HStack(spacing: 8) {
            if !semesters.isEmpty {
                Picker("学期", selection: $selectedSemester) {
                    ForEach(semesters, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden()
                .frame(width: 122)
            }

            if !timeModes.isEmpty {
                Picker("时间模式", selection: $selectedTimeMode) {
                    ForEach(timeModes, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden()
                .frame(width: 155)
            }

            Button("查询") { Task { await fetchList() } }
                .buttonStyle(.borderedProminent)
                .disabled(loading)
        }
    }

    private var webModeBtn: some View {
        Button {
            onOpenWeb("/kbxx/jstksqcx_sd")
        } label: {
            Label("网页模式", systemImage: "globe")
        }
        .buttonStyle(.bordered)
    }

    private func teachCourseCard(_ c: TeachCourseRow) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                teachCourseInfo(c)
                Spacer()
                teachCourseButton(c)
            }
            VStack(alignment: .leading, spacing: 8) {
                teachCourseInfo(c)
                teachCourseButton(c)
            }
        }
        .padding(12)
        .background(PlatformColor.cardBg.opacity(0.70), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08)))
    }

    private func teachCourseInfo(_ c: TeachCourseRow) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(c.name).font(AppFont.f(13, .semibold))
                Text(c.code).font(AppFont.f(10)).foregroundStyle(.secondary)
                    .padding(.horizontal, 6).padding(.vertical, 1)
                    .background(Color.primary.opacity(0.06), in: Capsule())
            }
            Text("\(c.weeks)周（\(c.oddEven)） · \(c.time) · \(c.room) · \(c.klass)")
                .font(AppFont.f(11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func teachCourseButton(_ c: TeachCourseRow) -> some View {
        Button {
            Task { await openApplyForm(path: c.applyPath) }
        } label: {
            Label(safetyUnlock.isUnlocked ? "发起调课" : "调课预览", systemImage: safetyUnlock.isUnlocked ? "paperplane.fill" : "eye")
        }
        .buttonStyle(.borderedProminent)
        .tint(safetyUnlock.isUnlocked ? .orange : .accentColor)
        .disabled(c.applyPath.isEmpty || loadingSheet)
    }

    private func recordCard(_ r: RescheduleRecordRow) -> some View {
        let sColor = rescheduleStatusColor(r.status)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(r.name).font(AppFont.f(13, .semibold))
                Text(r.kind).font(AppFont.f(10))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                Text(r.status)
                    .font(AppFont.f(10, .semibold))
                    .foregroundStyle(sColor)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(sColor.opacity(0.13), in: Capsule())
                Spacer()
                Text(r.appliedAt).font(AppFont.f(10)).foregroundStyle(.tertiary)
            }

            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    recordComparison(r)
                    Spacer()
                    Text(r.klass).font(AppFont.f(11)).foregroundStyle(.secondary)
                    recordActionButtons(r)
                }
                VStack(alignment: .leading, spacing: 6) {
                    recordComparison(r)
                    Text(r.klass).font(AppFont.f(11)).foregroundStyle(.secondary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        recordActionButtons(r)
                    }
                }
            }
        }
        .padding(12)
        .background(PlatformColor.cardBg.opacity(0.70), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08)))
    }

    private func recordComparison(_ r: RescheduleRecordRow) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("调前：第 \(r.oldWeeks) 周 · \(r.oldTime) · \(r.oldRoom)")
                .font(AppFont.f(11)).foregroundStyle(.secondary)
            Text("调后：第 \(r.newWeeks) 周 · \(r.newTime) · \(r.newRoom)")
                .font(AppFont.f(11, .medium))
        }
    }

    private func recordActionButtons(_ r: RescheduleRecordRow) -> some View {
        HStack(spacing: 6) {
            if let d = r.detailPath {
                Button("查看") { activeDetailPath = d }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            if let w = r.workflowPath {
                Button("审核记录") { activeWorkflowPath = w }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            ForEach(r.actionLinks) { link in
                let isDanger = link.label.contains("撤回") || link.label.contains("删除") || link.label.contains("取消")
                Button(link.label) {
                    drilldown = DrilldownTarget(
                        title: "\(r.name) · \(link.label)",
                        path: link.url,
                        readOnlyReason: isDanger
                            ? "安全保护：撤回/取消调课属于写操作；未解锁隐藏口令时仅只读预览，解锁后可确认提交。"
                            : "当前打开调课相关操作页面；提交动作受全局安全锁保护。"
                    )
                }
                .buttonStyle(.bordered)
                .tint(isDanger && safetyUnlock.isUnlocked ? .orange : nil)
                .controlSize(.small)
            }
        }
    }

    // MARK: 数据拉取

    private func bootstrap() async {
        loading = true
        error = nil
        sessionExpired = false
        do {
            let html = try await Net.get("/jsxsd/kbxx/jstksqcx_sd")
            let sems = TimetableParse.semesters(html, selectName: "xnxqid")
            let modes = TimetableParse.semesters(html, selectName: "kbjcmsid")
            semesters = sems
            timeModes = modes
            if selectedSemester.isEmpty {
                if let sel = HTMLTable.groupMatches("<option[^>]*value=\"([^\"]+)\"[^>]*selected", html).first, sel.count > 1 {
                    selectedSemester = sel[1]
                } else {
                    selectedSemester = sems.first?.0 ?? ""
                }
            }
            if selectedTimeMode.isEmpty {
                selectedTimeMode = modes.first?.0 ?? ""
            }
            await fetchList()
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
            loading = false
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
            loading = false
        }
    }

    private func fetchList() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/kbxx/jstksqxx_sd", form: [
                "xnxqid": selectedSemester,
                "kbjcmsid": selectedTimeMode,
            ])
            parseRescheduleList(html)
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }

    private func parseRescheduleList(_ html: String) {
        let tables = HTMLTable.wholeMatches("<table[\\s\\S]*?</table>", html)
        var parsedTeach: [TeachCourseRow] = []
        var parsedRecords: [RescheduleRecordRow] = []

        for tb in tables {
            let isRecords = tb.contains("id=\"lstkxx\"") || tb.contains("调前周次")
            for row in HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", tb) {
                guard row.count > 1 else { continue }
                let tds = HTMLTable.groupMatches("<td[^>]*>([\\s\\S]*?)</td>", row[1])
                if !isRecords && tds.count >= 8 {
                    let vals = tds.map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                    let link = HTMLTable.groupMatches("href=[\"']([^\"']*jstksqadd_sd[^\"']*)[\"']", tds[7][1]).first?[safe: 1] ?? ""
                    parsedTeach.append(TeachCourseRow(
                        code: vals[0], name: vals[1], weeks: vals[2],
                        oddEven: vals[3], time: vals[4], room: vals[5],
                        klass: vals[6], applyPath: HTMLTable.decodeEntities(link)
                    ))
                } else if isRecords && tds.count >= 14 {
                    let vals = tds.map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                    let opHTML = tds[13][1]
                    let detailRaw = HTMLTable.groupMatches("href=[\"']([^\"']*getTksqxx_sd[^\"']*)[\"']", opHTML).first?[safe: 1]
                    let wfRaw = HTMLTable.groupMatches("openWindow\\(['\"]([^'\"]*lookShlc[^'\"]*)['\"]", opHTML).first?[safe: 1]
                    let detailPath = detailRaw.map { HTMLTable.decodeEntities($0) }
                    let workflowPath = wfRaw.map { HTMLTable.decodeEntities($0) }
                    let allLinks = HTMLTable.extractLinks(opHTML)
                        .filter { item in
                            item.url != detailPath && item.url != workflowPath
                        }
                        .map { HTMLTableLink(label: $0.label, url: $0.url) }
                    parsedRecords.append(RescheduleRecordRow(
                        code: vals[0], name: vals[1], appliedAt: vals[2],
                        oldWeeks: vals[3], oldTime: vals[4], oldRoom: vals[5],
                        oddEven: vals[6], newWeeks: vals[7], newTime: vals[8],
                        newRoom: vals[9], kind: vals[10], klass: vals[11],
                        status: vals[12],
                        detailPath: detailPath,
                        workflowPath: workflowPath,
                        actionLinks: allLinks
                    ))
                }
            }
        }
        teachCourses = parsedTeach
        records = parsedRecords
    }

    private func openApplyForm(path: String) async {
        loadingSheet = true
        defer { loadingSheet = false }
        do {
            let html = try await Net.get(path)
            let forms = HTMLFormParser.parseForms(html)
            let primaryForm = forms.first
            var hidden: [String: String] = [:]
            for f in primaryForm?.fields ?? [] where f.isHidden && !f.name.isEmpty {
                hidden[f.name] = f.value
            }

            let candidateSubmit: String = {
                if let f = primaryForm {
                    let t = !f.jsTarget.isEmpty ? f.jsTarget : f.action
                    if !t.isEmpty && (t.lowercased().contains("sendtk") || t.lowercased().contains("tk")) {
                        return t
                    }
                }
                return "/jsxsd/kbxx/sendTk_sd"
            }()

            func inputVal(_ name: String) -> String {
                HTMLTable.groupMatches("<input[^>]*name=[\"']\(name)[\"'][^>]*value=[\"']([^\"']*)[\"']", html).first?[safe: 1]
                ?? HTMLTable.groupMatches("<input[^>]*value=[\"']([^\"']*)[\"'][^>]*name=[\"']\(name)[\"']", html).first?[safe: 1]
                ?? ""
            }

            func cellAfter(_ label: String) -> String {
                guard let m = HTMLTable.groupMatches("\(label)：\\s*</td>\\s*<td[^>]*>([\\s\\S]*?)</td>", html).first,
                      m.count > 1 else { return "" }
                return HTMLTable.strip(m[1])
            }

            let modes = TimetableParse.semesters(html, selectName: "kbjcmsid")
            let defMode = hidden["backKbjcmsid"] ?? selectedTimeMode

            activeApply = RescheduleFormContext(
                applyPath: path,
                submitPath: candidateSubmit,
                hidden: hidden,
                teacher: cellAfter("教师"),
                department: cellAfter("上课教师所在院系"),
                courseName: cellAfter("课程名称"),
                klass: cellAfter("班级"),
                currentWeek: cellAfter("当前周次"),
                origWeeks: inputVal("zcvalue"),
                origTime: inputVal("ysj"),
                origRoom: inputVal("ydd"),
                origOddEven: inputVal("sjbsMc"),
                timeModes: modes.isEmpty ? timeModes : modes,
                defaultTimeMode: defMode,
                campuses: []
            )
        } catch NetError.sessionExpired {
            sessionExpired = true
            toast = NetError.sessionExpired.localizedDescription
            showToast = true
        } catch {
            toast = "打开申请表失败：\(error.localizedDescription)"
            showToast = true
        }
    }
}

// MARK: - 调课申请填写弹窗（锁定=只读预览，解锁=真实提交）

private struct RescheduleApplySheet: View {
    let ctx: RescheduleFormContext
    var onSubmitted: () -> Void = {}
    var onOpenWeb: () -> Void

    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared

    @State private var tkfs = "0"         // 0=个人调课, 1=集体调课
    @State private var tklx = "1"         // 0=整体, 1=部分, 2=停课, 5=变更教师
    @State private var kbjcmsid = ""
    @State private var zc = ""            // 待调整周次
    @State private var xzc = ""           // 新上课周次
    @State private var sj = ""            // 新时间编码 e.g. 40102
    @State private var dd = ""            // 新教室名
    @State private var kkddbh = ""        // 新教室 ID
    @State private var tkyy = ""          // 调课原因
    @State private var checkSchedule = true
    @State private var checkExam = true
    @State private var checkArrange = true
    @State private var checkStudent = true
    @State private var fileURL: URL?

    @State private var showRoomPicker = false
    @State private var showTimePicker = false
    @State private var validationMsg = ""
    @State private var previewPayload: [(String, String)]?
    @State private var copiedPayload = false

    @State private var checkingServer = false
    @State private var serverCheckResult: (ok: Bool, text: String)? = nil

    @State private var showSubmitConfirm = false
    @State private var submitting = false
    @State private var submitResult: (ok: Bool, text: String)? = nil

    private let tkfsOptions = [("0", "个人调课"), ("1", "集体调课")]
    private let tklxOptions = [("0", "整体调课"), ("1", "部分调课"), ("2", "停课"), ("5", "变更教师")]

    private var activeConflictLabels: [String] {
        var out: [String] = []
        if checkSchedule { out.append("课表冲突") }
        if checkExam { out.append("随堂考冲突") }
        if checkArrange { out.append("排考冲突") }
        if checkStudent { out.append("学生冲突") }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            sheetHeader
            sheetSafetyBanner

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    originalPlanBox
                    newPlanBox
                    conflictChipStrip
                    statusBanners
                    payloadPreviewBox
                }
            }

            footerActions
        }
        .padding(20)
        .desktopSheetFrame(width: 740, height: 670)
        .onAppear {
            kbjcmsid = ctx.defaultTimeMode
            zc = ctx.origWeeks
            xzc = ctx.origWeeks
        }
        .sheet(isPresented: $showRoomPicker) {
            AvailableRoomSheet(
                ctx: ctx,
                timeMode: kbjcmsid,
                targetWeeks: (tklx == "1" || tklx == "5") ? xzc : zc,
                origWeeks: zc,
                tklx: tklx,
                selectedTime: sj
            ) { roomID, roomName in
                kkddbh = roomID
                dd = roomName
            }
        }
        .sheet(isPresented: $showTimePicker) {
            AvailableTimeSheet(
                ctx: ctx,
                timeMode: kbjcmsid,
                targetWeeks: (tklx == "1" || tklx == "5") ? xzc : zc,
                origWeeks: zc,
                tklx: tklx,
                roomID: kkddbh
            ) { timeCode in
                sj = timeCode
            }
        }
        .alert("确认向教务系统提交调课申请？", isPresented: $showSubmitConfirm) {
            Button("确认提交", role: .destructive) {
                Task { await submitRealRequest() }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("即将 POST 至 \(ctx.submitPath)：课程「\(ctx.courseName)」，新周次 \(xzc.isEmpty ? zc : xzc)，新时间 \(sj.isEmpty ? "停课" : sj)，新地点 \(dd.isEmpty ? "停课" : dd)。")
        }
    }

    private var sheetHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(safetyUnlock.isUnlocked ? "个人调课申请（已解锁可提交）" : "个人调课申请（安全预览模式）")
                    .font(AppFont.f(17, .bold))
                Text("\(ctx.courseName) · \(ctx.klass) · \(ctx.teacher)（\(ctx.department)）")
                    .font(AppFont.f(11)).foregroundStyle(.secondary)
            }
            Spacer()
            Button("在网页中打开") {
                dismiss()
                onOpenWeb()
            }
            .buttonStyle(.bordered)
            Button("关闭") { dismiss() }
        }
    }

    private var sheetSafetyBanner: some View {
        let unlocked = safetyUnlock.isUnlocked
        let tint: Color = unlocked ? .orange : .blue
        return HStack(spacing: 8) {
            Image(systemName: unlocked ? "lock.open.fill" : "lock.fill").foregroundStyle(tint)
            Text(unlocked
                 ? "写权限已解锁：可先执行「检测时段冲突」与「本地参数预览」，核对无误后点击橙色按钮真实提交调课申请。"
                 : "安全锁已开启：可查询真实可用教室/时间、检测时段冲突并做本地参数预览，不会调用任何保存/送审提交接口。")
                .font(AppFont.f(11)).foregroundStyle(.secondary)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
    }

    private var originalPlanBox: some View {
        GroupBox("现教学方案（只读）") {
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                GridRow {
                    infoCell("当前周次", ctx.currentWeek)
                    infoCell("原周次", ctx.origWeeks)
                    infoCell("原时间编码", ctx.origTime)
                }
                GridRow {
                    infoCell("原地点", ctx.origRoom)
                    infoCell("单双周", ctx.origOddEven)
                    Color.clear
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var newPlanBox: some View {
        GroupBox("调课方案") {
            VStack(alignment: .leading, spacing: 10) {
                formRow("调课方式 *") {
                    Picker("", selection: $tkfs) {
                        ForEach(tkfsOptions, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden().frame(width: 180)
                }

                formRow("调课类型") {
                    Picker("", selection: $tklx) {
                        ForEach(tklxOptions, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden().frame(width: 180)
                    .onChange(of: tklx) { _, newType in
                        if newType == "2" {
                            zc = ctx.origWeeks
                            sj = ctx.origTime
                            dd = ctx.origRoom
                            kkddbh = ctx.hidden["yjsid"] ?? ""
                        } else if newType == "0" {
                            zc = ctx.origWeeks
                            sj = ""; dd = ""; kkddbh = ""
                        }
                    }
                }

                if !ctx.timeModes.isEmpty {
                    formRow("时间模式") {
                        Picker("", selection: $kbjcmsid) {
                            ForEach(ctx.timeModes, id: \.0) { Text($0.1).tag($0.0) }
                        }
                        .labelsHidden()
                        .frame(maxWidth: 240, alignment: .leading)
                    }
                }

                formRow("待调整周次") {
                    TextField("如 14 或 14-16", text: $zc)
                        .textFieldStyle(.roundedBorder)
                        .frame(maxWidth: 220)
                        .disabled(tklx == "0")
                }

                if tklx == "1" || tklx == "5" {
                    formRow("调整至新周次") {
                        TextField("如 15", text: $xzc)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 220)
                    }
                }

                formRow("新上课地点") {
                    HStack(spacing: 8) {
                        TextField("点击右侧选可用教室", text: $dd)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 220)
                            .disabled(true)
                        Button("可用教室…") { showRoomPicker = true }
                            .buttonStyle(.bordered)
                            .disabled(tklx == "2")
                    }
                }

                formRow("新上课时间") {
                    HStack(spacing: 8) {
                        TextField("点击右侧选可用时间", text: $sj)
                            .textFieldStyle(.roundedBorder)
                            .frame(maxWidth: 220)
                            .disabled(tklx == "2")
                        Button("可用时间…") { showTimePicker = true }
                            .buttonStyle(.bordered)
                            .disabled(tklx == "2")
                    }
                }

                formRow("调课原因 *") {
                    TextEditor(text: $tkyy)
                        .font(AppFont.f(12))
                        .frame(maxWidth: 380, minHeight: 66, maxHeight: 80)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.primary.opacity(0.14)))
                }

                formRow("冲突检查") {
                    conflictToggleRow
                }

                formRow("附件") {
                    HStack(spacing: 8) {
                        Button("选择附件…") { pickFile() }.buttonStyle(.bordered)
                        if fileURL != nil {
                            Button("清除") { fileURL = nil }.buttonStyle(.borderless).controlSize(.small)
                        }
                        Text(fileURL?.lastPathComponent ?? "未选择（支持 xls/doc/xlsx/docx/jpg/pdf）")
                            .font(AppFont.f(11)).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(6)
        }
    }

    private var conflictToggleRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                Toggle("课表冲突", isOn: $checkSchedule).adaptiveCheckboxToggle()
                Toggle("随堂考冲突", isOn: $checkExam).adaptiveCheckboxToggle()
                Toggle("排考冲突", isOn: $checkArrange).adaptiveCheckboxToggle()
                Toggle("学生冲突", isOn: $checkStudent).adaptiveCheckboxToggle()
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 12) {
                    Toggle("课表冲突", isOn: $checkSchedule).adaptiveCheckboxToggle()
                    Toggle("随堂考冲突", isOn: $checkExam).adaptiveCheckboxToggle()
                }
                HStack(spacing: 12) {
                    Toggle("排考冲突", isOn: $checkArrange).adaptiveCheckboxToggle()
                    Toggle("学生冲突", isOn: $checkStudent).adaptiveCheckboxToggle()
                }
            }
        }
        .font(AppFont.f(11))
    }

    private var conflictChipStrip: some View {
        HStack(spacing: 6) {
            Text("已启用校验：")
                .font(AppFont.f(11))
                .foregroundStyle(.secondary)
            if activeConflictLabels.isEmpty {
                Text("未勾选任何冲突校验")
                    .font(AppFont.f(10.5))
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.orange.opacity(0.12), in: Capsule())
            } else {
                ForEach(activeConflictLabels, id: \.self) { label in
                    Label(label, systemImage: "checkmark.shield")
                        .font(AppFont.f(10.5, .medium))
                        .foregroundStyle(.blue)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(Color.blue.opacity(0.11), in: Capsule())
                }
            }
            Spacer()
        }
    }

    @ViewBuilder
    private var statusBanners: some View {
        if !validationMsg.isEmpty {
            Text(validationMsg)
                .font(AppFont.f(12))
                .foregroundStyle(.red)
        }
        if let check = serverCheckResult {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: check.ok ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(check.ok ? .green : .orange)
                Text(check.text)
                    .font(AppFont.f(11.5))
                    .textSelection(.enabled)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((check.ok ? Color.green : Color.orange).opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        }
        if let res = submitResult {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: res.ok ? "checkmark.seal.fill" : "xmark.octagon.fill")
                    .foregroundStyle(res.ok ? .green : .red)
                Text(res.text)
                    .font(AppFont.f(11.5))
                    .textSelection(.enabled)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((res.ok ? Color.green : Color.red).opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
        }
    }

    @ViewBuilder
    private var payloadPreviewBox: some View {
        if let payload = previewPayload {
            GroupBox("模拟提交参数预览（本地预览，未发送）") {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("共 \(payload.count) 项参数")
                            .font(AppFont.f(10.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button(copiedPayload ? "已复制参数" : "复制参数") {
                            let text = payload.map { "\($0.0) = \($0.1)" }.joined(separator: "\n")
                            PlatformPasteboard.copy(text)
                            copiedPayload = true
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    ForEach(Array(payload.enumerated()), id: \.offset) { _, pair in
                        HStack(alignment: .top) {
                            Text(pair.0).font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary).frame(width: 145, alignment: .trailing)
                            Text(pair.1).font(.system(size: 11, design: .monospaced))
                                .textSelection(.enabled)
                        }
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var footerActions: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) {
                previewAndCheckButtons
                Spacer()
                realSubmitOrLockedNote
            }
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) { previewAndCheckButtons }
                realSubmitOrLockedNote
            }
        }
    }

    private var previewAndCheckButtons: some View {
        HStack(spacing: 8) {
            Button("本地参数预览") {
                copiedPayload = false
                _ = validateAndPreview()
            }
            .buttonStyle(.bordered)

            Button {
                Task { await runServerConflictCheck() }
            } label: {
                Label(checkingServer ? "检测中…" : "检测时段冲突", systemImage: "shield.checkered")
            }
            .buttonStyle(.bordered)
            .disabled(checkingServer || tklx == "2")
        }
    }

    @ViewBuilder
    private var realSubmitOrLockedNote: some View {
        if safetyUnlock.isUnlocked {
            Button {
                if validateAndPreview() {
                    showSubmitConfirm = true
                }
            } label: {
                Label(submitting ? "正在提交…" : "提交调课申请", systemImage: "paperplane.fill")
            }
            .buttonStyle(.borderedProminent)
            .tint(.orange)
            .disabled(submitting)
        } else {
            Text("安全只读模式：解锁隐藏口令或切网页端可提交。")
                .font(AppFont.f(11))
                .foregroundStyle(.secondary)
        }
    }

    private func infoCell(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text("\(label)：").font(AppFont.f(11)).foregroundStyle(.secondary)
            Text(value.isEmpty ? "-" : value).font(AppFont.f(11, .medium))
        }
    }

    @ViewBuilder
    private func formRow<Content: View>(_ label: String, @ViewBuilder content: () -> Content) -> some View {
        #if os(macOS)
        HStack(alignment: .center, spacing: 10) {
            Text(label)
                .font(AppFont.f(12))
                .foregroundStyle(.secondary)
                .frame(width: 110, alignment: .trailing)
            content()
            Spacer()
        }
        #else
        VStack(alignment: .leading, spacing: 5) {
            Text(label)
                .font(AppFont.f(12, .medium))
                .foregroundStyle(.secondary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        #endif
    }

    private func pickFile() {
        #if os(macOS)
        let p = NSOpenPanel()
        p.allowsMultipleSelection = false
        if p.runModal() == .OK { fileURL = p.url }
        #endif
    }

    private func buildSubmitFields() -> [String: String] {
        var form = ctx.hidden
        form["xnxq"] = ctx.hidden["xnxq"] ?? ""
        form["jx0404"] = ctx.hidden["jx0404"] ?? ""
        form["yjx0408id"] = ctx.hidden["yjx0408id"] ?? ""
        form["tkfs"] = tkfs
        form["tklx"] = tklx
        form["kbjcmsid"] = kbjcmsid
        form["zc"] = zc
        form["xzc"] = xzc
        form["sj"] = sj
        form["dd"] = dd
        form["kkddbh"] = kkddbh
        form["tkyy"] = tkyy
        if checkSchedule {
            form["CheckBj"] = "ON"
            form["CheckJs"] = "ON"
            form["CheckJiaos"] = "ON"
        }
        if checkExam {
            form["CheckBjTsSj"] = "ON"
            form["CheckJsTsSj"] = "ON"
        }
        if checkArrange {
            form["CheckJiaosTsSj"] = "ON"
        }
        if checkStudent {
            form["CheckXsSj1"] = "ON"
        }
        return form
    }

    @discardableResult
    private func validateAndPreview() -> Bool {
        validationMsg = ""
        if zc.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "待调整周次不能为空"; return false
        }
        if (tklx == "1" || tklx == "5") && xzc.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "新上课周次不能为空"; return false
        }
        if tklx != "2" && sj.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "请选择新上课时间"; return false
        }
        if tklx != "2" && dd.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "请选择可用教室"; return false
        }
        if tkyy.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "请填写调课原因"; return false
        }

        previewPayload = [
            ("目标接口", ctx.submitPath),
            ("xnxq", ctx.hidden["xnxq"] ?? ""),
            ("jx0404", ctx.hidden["jx0404"] ?? ""),
            ("yjx0408id", ctx.hidden["yjx0408id"] ?? ""),
            ("tkfs", tkfs),
            ("tklx", tklx),
            ("kbjcmsid", kbjcmsid),
            ("zc", zc),
            ("xzc", xzc),
            ("sj", sj),
            ("dd", dd),
            ("kkddbh", kkddbh),
            ("tkyy", tkyy),
            ("tk_fj", fileURL?.lastPathComponent ?? "(未选附件)"),
            ("冲突检查:课表", checkSchedule ? "是" : "否"),
            ("冲突检查:随堂考", checkExam ? "是" : "否"),
            ("冲突检查:排考", checkArrange ? "是" : "否"),
            ("冲突检查:学生", checkStudent ? "是" : "否"),
        ]
        return true
    }

    private func runServerConflictCheck() async {
        validationMsg = ""
        let targetWeeks = (tklx == "1" || tklx == "5") ? xzc : zc
        let cleanSj = sj.trimmingCharacters(in: .whitespaces)
        guard !targetWeeks.trimmingCharacters(in: .whitespaces).isEmpty else {
            validationMsg = "请先填写目标周次后再检测冲突"
            return
        }
        guard !cleanSj.isEmpty else {
            validationMsg = "请先选择新上课时间编码后再检测冲突"
            return
        }
        checkingServer = true
        serverCheckResult = nil
        defer { checkingServer = false }

        let jsbh = kkddbh.isEmpty ? (ctx.hidden["yjsid"] ?? "") : kkddbh
        let query = "/jsxsd/kbxx/queryKysj_sd?jsbh=\(jsbh)&kbjcmsid=\(kbjcmsid)&kkzc=\(targetWeeks)&teacherid=\(ctx.hidden["jgbh"] ?? "")&sjbz=\(ctx.hidden["sjbs"] ?? "0")&jx0405id=\(ctx.hidden["jx0405id"] ?? "")&xnxq01id=\(ctx.hidden["xnxq"] ?? "")&jx0408id=&tzzc=\(zc)&tklx=\(tklx)&wcsjtype="
        var form: [String: String] = [
            "jsbh": jsbh,
            "kkzc": targetWeeks,
            "kbjcmsid": kbjcmsid,
            "yjx0408id": ctx.hidden["yjx0408id"] ?? "",
            "tkid": "",
        ]
        if checkSchedule {
            form["CheckBj"] = "ON"
            form["CheckJs"] = "ON"
            form["CheckJiaos"] = "ON"
        }
        if checkExam {
            form["CheckBjTsSj"] = "ON"
            form["CheckJsTsSj"] = "ON"
        }
        if checkArrange {
            form["CheckJiaosTsSj"] = "ON"
        }
        if checkStudent {
            form["CheckXsSj1"] = "ON"
        }

        do {
            let html = try await Net.post(query, form: form)
            let tds = HTMLTable.groupMatches("<td\\b[^>]*headers=[\"'](\\d{5})[\"'][^>]*>", html)
            if let hit = tds.first(where: { $0.count >= 2 && $0[1] == cleanSj }) {
                let idAttr = HTMLTable.groupMatches("\\bid=[\"']([^\"']*)[\"']", hit[0]).first?[safe: 1] ?? cleanSj
                let free = !idAttr.hasPrefix("&")
                if free {
                    serverCheckResult = (true, "服务端冲突检测通过（queryKysj_sd）：第 \(targetWeeks) 周 · 时段 \(cleanSj) 当前无冲突。")
                } else {
                    let detail = HTMLTable.strip(
                        idAttr.replacingOccurrences(of: "&", with: "")
                            .replacingOccurrences(of: "*", with: "；")
                    )
                    serverCheckResult = (false, "服务端检测到冲突（queryKysj_sd）：\(detail.isEmpty ? "时段 \(cleanSj) 已被占用" : detail)")
                }
            } else {
                serverCheckResult = (false, "未能从 queryKysj_sd 结果中匹配到时段编码 \(cleanSj)，可打开「可用时间…」手动选择。")
            }
        } catch {
            serverCheckResult = (false, "服务端冲突检测失败：\(error.localizedDescription)")
        }
    }

    private func submitRealRequest() async {
        submitting = true
        submitResult = nil
        defer { submitting = false }

        let fields = buildSubmitFields()
        do {
            let resp: String
            if let url = fileURL {
                resp = try await Net.postMultipart(
                    ctx.submitPath,
                    fields: fields,
                    files: [(fieldName: "tk_fj", fileURL: url)],
                    relativeTo: ctx.applyPath
                )
            } else {
                resp = try await Net.post(ctx.submitPath, form: fields, relativeTo: ctx.applyPath)
            }
            let flat = HTMLTable.strip(resp).trimmingCharacters(in: .whitespacesAndNewlines)
            let snippet = flat.isEmpty ? "服务端已响应（HTTP 200）" : String(flat.prefix(220))
            let looksFailed = snippet.contains("失败") || snippet.contains("错误") || snippet.contains("非法访问") || snippet.contains("冲突")
            submitResult = (!looksFailed, looksFailed ? "服务端提示异常：\(snippet)" : "提交已发送：\(snippet)")
            if !looksFailed {
                onSubmitted()
            }
        } catch {
            submitResult = (false, "提交失败：\(error.localizedDescription)")
        }
    }
}

// MARK: - 可用教室选择

private struct AvailableRoomSheet: View {
    let ctx: RescheduleFormContext
    let timeMode: String
    let targetWeeks: String
    let origWeeks: String
    let tklx: String
    let selectedTime: String
    var onPick: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var campuses: [(String, String)] = [("", "全部校区")]
    @State private var zones: [(String, String)] = [("", "全部功能区")]
    @State private var buildings: [(String, String)] = [("", "全部教学楼")]
    @State private var roomTypes: [(String, String)] = [("", "全部类型")]

    @State private var selectedCampus = ""
    @State private var selectedZone = ""
    @State private var selectedBuilding = ""
    @State private var selectedType = ""
    @State private var considerSeats = true
    @State private var onlyFree = true
    @State private var keyword = ""

    @State private var rooms: [AvailableRoom] = []
    @State private var loading = true
    @State private var error: String?

    private var filteredRooms: [AvailableRoom] {
        let q = keyword.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return rooms }
        return rooms.filter {
            $0.name.lowercased().contains(q)
            || $0.code.lowercased().contains(q)
            || $0.zone.lowercased().contains(q)
            || $0.roomType.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            roomHeader
            roomDropdownRow
            roomOptionsRow
            roomContent
        }
        .padding(18)
        .desktopSheetFrame(width: 740, height: 540)
        .task { await loadInitial() }
    }

    private var roomHeader: some View {
        HStack(spacing: 10) {
            Text("可用教室查询").font(AppFont.f(16, .bold))
            Text("共 \(filteredRooms.count) 间").font(AppFont.f(11)).foregroundStyle(.secondary)
            Spacer()
            Button("取消") { dismiss() }
        }
    }

    private var roomDropdownRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Picker("校区", selection: $selectedCampus) {
                    ForEach(campuses, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden().frame(width: 120)
                .onChange(of: selectedCampus) { _, newCampus in
                    Task { await cascadeCampus(newCampus) }
                }

                Picker("功能区", selection: $selectedZone) {
                    ForEach(zones, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden().frame(width: 150)

                Picker("教学楼", selection: $selectedBuilding) {
                    ForEach(buildings, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden().frame(width: 140)

                Picker("教室类型", selection: $selectedType) {
                    ForEach(roomTypes, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden().frame(width: 130)
            }
        }
    }

    private var roomOptionsRow: some View {
        HStack(spacing: 12) {
            Toggle("考虑座位数", isOn: $considerSeats)
                .adaptiveCheckboxToggle()
                .font(AppFont.f(11))

            Picker("", selection: $onlyFree) {
                Text("第 \(targetWeeks.isEmpty ? "-" : targetWeeks) 周空闲").tag(true)
                Text("全部教室").tag(false)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(width: 185)
            .disabled(selectedTime.isEmpty)

            TextField("本地过滤：教室名 / 编号 / 类型", text: $keyword)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: .infinity)

            Button("查询") { Task { await search() } }
                .buttonStyle(.borderedProminent)
                .disabled(loading)
        }
    }

    @ViewBuilder
    private var roomContent: some View {
        if loading {
            Spacer(); ProgressView("正在查询可用教室…").frame(maxWidth: .infinity); Spacer()
        } else if let e = error {
            Spacer(); Text(e).font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity); Spacer()
        } else if filteredRooms.isEmpty {
            Spacer()
            Text("当前条件下没有可用教室，可放宽校区/类型或取消「考虑座位数」重试")
                .font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            Spacer()
        } else {
            List(filteredRooms) { r in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(r.name)（\(r.code)）").font(AppFont.f(13, .semibold))
                        Text("\(r.zone) · \(r.roomType) · 容量 \(r.capacity)")
                            .font(AppFont.f(11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("选择") {
                        onPick(r.id, r.name)
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
                .padding(.vertical, 3)
            }
        }
    }

    private func loadInitial() async {
        onlyFree = !selectedTime.isEmpty
        let path = "/jsxsd/kbxx/loadKyjs?jx0404id=\(ctx.hidden["jx0404"] ?? "")&kbjcmsid=\(timeMode)&xnxqh=\(ctx.hidden["xnxq"] ?? "")&teacherid=\(ctx.hidden["jgbh"] ?? "")&kkzc=\(targetWeeks)&jsbh=\(ctx.hidden["yjsid"] ?? "")&sjbz=\(ctx.hidden["sjbs"] ?? "0")&kcjs=\(selectedTime)&jx0408id=\(ctx.hidden["yjx0408id"] ?? "")&tklx=\(tklx)&ttzc=\(origWeeks)"
        if let html = try? await Net.get(path) {
            let cList = TimetableParse.semesters(html, selectName: "xqbh")
            if !cList.isEmpty { campuses = [("", "全部校区")] + cList }
            let zList = TimetableParse.semesters(html, selectName: "jxqbh")
            if !zList.isEmpty { zones = [("", "全部功能区")] + zList }
            let bList = TimetableParse.semesters(html, selectName: "jxlbh")
            if !bList.isEmpty { buildings = [("", "全部教学楼")] + bList }
            let tList = TimetableParse.semesters(html, selectName: "jslx")
            if !tList.isEmpty { roomTypes = [("", "全部类型")] + tList }

            if let m = HTMLTable.groupMatches("var\\s+xqid\\s*=\\s*'([^']*)'", html).first, m.count > 1, !m[1].isEmpty {
                selectedCampus = m[1]
            }
            if let m = HTMLTable.groupMatches("var\\s+gnqid\\s*=\\s*'([^']*)'", html).first, m.count > 1, !m[1].isEmpty {
                selectedZone = m[1]
            }
        }
        await search()
    }

    private func cascadeCampus(_ xqid: String) async {
        selectedZone = ""
        selectedBuilding = ""
        async let gnqReq = Net.get("/jsxsd/kbcx/getgnqByAjax", query: ["xqid": xqid])
        async let jxlReq = Net.get("/jsxsd/kbcx/getjxlByAjax", query: ["xqid": xqid])

        if let gnqRaw = try? await gnqReq {
            zones = [("", "全部功能区")] + parseAjaxOptions(gnqRaw)
        }
        if let jxlRaw = try? await jxlReq {
            buildings = [("", "全部教学楼")] + parseAjaxOptions(jxlRaw)
        }
    }

    private func parseAjaxOptions(_ raw: String) -> [(String, String)] {
        guard let data = raw.data(using: .utf8),
              let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return arr.compactMap { item in
            guard let dm = item["dm"] as? String, let dmmc = item["dmmc"] as? String else { return nil }
            return (dm, dmmc)
        }
    }

    private func search() async {
        loading = true
        error = nil
        defer { loading = false }
        var form: [String: String] = [
            "from": "yxgl",
            "kcjs": selectedTime.isEmpty ? (ctx.hidden["kcsj"] ?? "") : selectedTime,
            "kksj": selectedTime,
            "kkzc": targetWeeks,
            "xnxqh": ctx.hidden["xnxq"] ?? "",
            "jx0404id": ctx.hidden["jx0404"] ?? "",
            "ttkid": "",
            "yjx0408id": ctx.hidden["yjx0408id"] ?? "",
            "sjbz": ctx.hidden["sjbs"] ?? "0",
            "selectAll": (selectedTime.isEmpty || !onlyFree) ? "1" : "0",
            "queryType": (selectedTime.isEmpty || !onlyFree) ? "1" : "0",
            "tklx": tklx,
            "ttzc": origWeeks,
            "kbjcmsid": timeMode,
            "xqbh": selectedCampus,
            "jxqbh": selectedZone,
            "jslx": selectedType,
            "jxlbh": selectedBuilding,
        ]
        if considerSeats {
            form["checkzws"] = "ON"
        }
        do {
            let html = try await Net.post("/jsxsd/kbxx/queryKyjs", form: form)
            var out: [AvailableRoom] = []
            for row in HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", html) {
                guard row.count > 1 else { continue }
                let tds = HTMLTable.groupMatches("<td[^>]*>([\\s\\S]*?)</td>", row[1])
                guard tds.count >= 9 else { continue }
                let vals = tds.map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                if let m = HTMLTable.groupMatches("selJs\\('([^']+)','([^']+)'\\)", tds[8][1]).first, m.count >= 3 {
                    out.append(AvailableRoom(id: m[1], code: vals[0], name: m[2], capacity: vals[2], zone: vals[3], roomType: vals[4]))
                }
            }
            rooms = out
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 可用时间选择

private struct AvailableTimeSheet: View {
    let ctx: RescheduleFormContext
    let timeMode: String
    let targetWeeks: String
    let origWeeks: String
    let tklx: String
    let roomID: String
    var onPick: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var slots: [TimeSlotCell] = []
    @State private var loading = true
    @State private var error: String?
    @State private var conflictHint = ""

    @State private var checkClass = true
    @State private var checkTeacher = true
    @State private var checkRoom = true
    @State private var checkStudent = false

    private let days = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
    private let periodMeta: [(code: String, label: String, time: String)] = [
        ("0102", "一二节", "10:00-11:40"),
        ("0304", "三四节", "12:00-13:40"),
        ("0506", "五六节", "16:00-17:40"),
        ("0708", "七八节", "17:50-19:30"),
        ("0910", "九十节", "20:30-22:30"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            timeHeader
            timeToggleBar
            timeGridContent
        }
        .padding(18)
        .desktopSheetFrame(width: 720, height: 490)
        .task { await load() }
    }

    private var timeHeader: some View {
        HStack {
            Text("可用时间（绿色为无冲突，点击即可选择）").font(AppFont.f(16, .bold))
            Spacer()
            Button("取消") { dismiss() }
        }
    }

    private var timeToggleBar: some View {
        HStack(spacing: 14) {
            Toggle("班级无冲突", isOn: $checkClass).adaptiveCheckboxToggle()
            Toggle("教师无冲突", isOn: $checkTeacher).adaptiveCheckboxToggle()
            Toggle("教室无冲突", isOn: $checkRoom).adaptiveCheckboxToggle()
            Toggle("学生无冲突", isOn: $checkStudent).adaptiveCheckboxToggle()
            Spacer()
            Button("重新检测") { Task { await load() } }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .disabled(loading)
        }
        .font(AppFont.f(11))
    }

    @ViewBuilder
    private var timeGridContent: some View {
        if loading {
            Spacer(); ProgressView("正在检测可用时间…").frame(maxWidth: .infinity); Spacer()
        } else if let e = error {
            Spacer(); Text(e).font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity); Spacer()
        } else if slots.isEmpty {
            Spacer()
            Text("未解析到可用时间表，请检查待调整周次与新周次是否有效")
                .font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            Spacer()
        } else {
            slotGrid
            if !conflictHint.isEmpty {
                ScrollView {
                    Text("冲突详情：\(conflictHint)")
                        .font(AppFont.f(11))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 68)
                .padding(8)
                .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 8))
            }
        }
    }

    private var slotGrid: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                Color.clear.frame(width: 72, height: 1)
                ForEach(days, id: \.self) { d in
                    Text(d).font(AppFont.f(12, .semibold)).frame(maxWidth: .infinity)
                }
            }
            ForEach(Array(periodMeta.enumerated()), id: \.offset) { pIdx, p in
                GridRow {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(p.label).font(AppFont.f(11, .semibold))
                        Text(p.time).font(AppFont.f(9)).foregroundStyle(.secondary)
                    }
                    .frame(width: 72, alignment: .trailing)

                    ForEach(1...7, id: \.self) { d in
                        slotButton(day: d, period: pIdx)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func slotButton(day: Int, period: Int) -> some View {
        if let cell = slots.first(where: { $0.day == day && $0.period == period }) {
            Button {
                if cell.isFree {
                    onPick(cell.id)
                    dismiss()
                } else {
                    conflictHint = cell.conflictText.isEmpty ? "该时段已被占用" : cell.conflictText
                }
            } label: {
                VStack(spacing: 2) {
                    Text(cell.isFree ? "可用" : "冲突")
                        .font(AppFont.f(11, .semibold))
                    Text(cell.id)
                        .font(AppFont.f(9))
                        .opacity(0.75)
                }
                .foregroundStyle(cell.isFree ? Color.green : Color.secondary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .background(
                    (cell.isFree ? Color.green.opacity(0.16) : Color.red.opacity(0.08)),
                    in: RoundedRectangle(cornerRadius: 8)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(cell.isFree ? Color.green.opacity(0.45) : Color.primary.opacity(0.08))
                )
            }
            .buttonStyle(.plain)
        } else {
            Color.clear.frame(height: 48)
        }
    }

    private func load() async {
        loading = true
        error = nil
        conflictHint = ""
        defer { loading = false }
        let jsbh = roomID.isEmpty ? (ctx.hidden["yjsid"] ?? "") : roomID
        let query = "/jsxsd/kbxx/queryKysj_sd?jsbh=\(jsbh)&kbjcmsid=\(timeMode)&kkzc=\(targetWeeks)&teacherid=\(ctx.hidden["jgbh"] ?? "")&sjbz=\(ctx.hidden["sjbs"] ?? "0")&jx0405id=\(ctx.hidden["jx0405id"] ?? "")&xnxq01id=\(ctx.hidden["xnxq"] ?? "")&jx0408id=&tzzc=\(origWeeks)&tklx=\(tklx)&wcsjtype="
        var form: [String: String] = [
            "jsbh": jsbh,
            "kkzc": targetWeeks,
            "kbjcmsid": timeMode,
            "yjx0408id": ctx.hidden["yjx0408id"] ?? "",
            "tkid": "",
        ]
        if checkClass {
            form["CheckBj"] = "ON"
            form["CheckBjTsSj"] = "ON"
        }
        if checkTeacher {
            form["CheckJs"] = "ON"
            form["CheckJsTsSj"] = "ON"
        }
        if checkRoom {
            form["CheckJiaos"] = "ON"
            form["CheckJiaosTsSj"] = "ON"
        }
        if checkStudent {
            form["CheckXsSj1"] = "ON"
        }

        do {
            let html = try await Net.post(query, form: form)
            var parsed: [TimeSlotCell] = []
            let tds = HTMLTable.groupMatches("<td\\b[^>]*headers=[\"'](\\d{5})[\"'][^>]*>", html)
            for td in tds where td.count >= 2 {
                let full = td[0]
                let code = td[1]
                guard let day = Int(code.prefix(1)), (1...7).contains(day) else { continue }
                let pCode = String(code.dropFirst())
                let pIdx = periodMeta.firstIndex(where: { $0.code == pCode }) ?? 0
                let idAttr = HTMLTable.groupMatches("\\bid=[\"']([^\"']*)[\"']", full).first?[safe: 1] ?? code
                let free = !idAttr.hasPrefix("&")
                let conflict = free ? "" : HTMLTable.strip(
                    idAttr.replacingOccurrences(of: "&", with: "")
                        .replacingOccurrences(of: "*", with: "；")
                )
                parsed.append(TimeSlotCell(id: code, day: day, period: pIdx, isFree: free, conflictText: conflict))
            }
            slots = parsed
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - 调课申请单查看 / 审核记录查看

private struct RescheduleDetailSheet: View {
    let path: String
    var onOpenActionSheet: () -> Void = {}
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var safetyUnlock = AppSafetyUnlock.shared
    @State private var table: HTMLTable?
    @State private var hasActionForm = false
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("调课申请详情").font(AppFont.f(17, .bold))
                Spacer()
                if hasActionForm {
                    Button(safetyUnlock.isUnlocked ? "打开操作/撤回" : "查看表单结构") {
                        onOpenActionSheet()
                    }
                    .buttonStyle(.bordered)
                    .tint(safetyUnlock.isUnlocked ? .orange : nil)
                }
                Button("关闭") { dismiss() }
            }
            if loading {
                Spacer(); ProgressView("加载中…").frame(maxWidth: .infinity); Spacer()
            } else if let table {
                NativeTableView(title: "调课详情", table: table, showHeader: false)
            } else {
                Spacer(); Text("未能解析详情页").font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity); Spacer()
            }
        }
        .padding(18)
        .desktopSheetFrame(width: 680, height: 480)
        .task {
            if let html = try? await Net.get(path) {
                table = HTMLTable.parse(html)
                hasActionForm = !HTMLFormParser.parseForms(html).filter { !$0.visibleFields.isEmpty }.isEmpty
            }
            loading = false
        }
    }
}

private struct ApprovalHistorySheet: View {
    let path: String
    @Environment(\.dismiss) private var dismiss
    @State private var steps = ""
    @State private var lines: [String] = []
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("审核流程记录").font(AppFont.f(17, .bold))
                Spacer()
                Button("关闭") { dismiss() }
            }
            if loading {
                Spacer(); ProgressView("加载中…").frame(maxWidth: .infinity); Spacer()
            } else if steps.isEmpty && lines.isEmpty {
                Spacer()
                Text("暂无审核流程节点记录").font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                Spacer()
            } else {
                if !steps.isEmpty {
                    Text(steps).font(AppFont.f(12, .semibold)).foregroundStyle(.blue)
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(lines.enumerated()), id: \.offset) { _, ln in
                            Text(ln).font(AppFont.f(12))
                                .padding(10)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(PlatformColor.cardBg.opacity(0.6), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .padding(18)
        .desktopSheetFrame(width: 580, height: 380)
        .task {
            if let html = try? await Net.get(path) {
                let rows = HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", html).map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                    .filter { !$0.isEmpty }
                steps = rows.first(where: { $0.contains("流程步骤") }) ?? ""
                lines = rows.filter { $0.contains("审核人") || $0.contains("审核意见") }
            }
            loading = false
        }
    }
}
