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
}

struct RescheduleFormContext: Identifiable {
    let id = UUID()
    let applyPath: String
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

// MARK: - 主页面：个人调课申请

struct RescheduleView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void = { _ in }

    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""
    @State private var timeModes: [(String, String)] = []
    @State private var selectedTimeMode = ""

    @State private var teachCourses: [TeachCourseRow] = []
    @State private var records: [RescheduleRecordRow] = []
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false

    @State private var activeApply: RescheduleFormContext?
    @State private var activeDetailPath: String?
    @State private var activeWorkflowPath: String?
    @State private var loadingSheet = false
    @State private var toast = ""
    @State private var showToast = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text("个人调课申请").font(AppFont.f(20, .bold))
                    rescheduleFilters
                    Spacer()
                    webModeBtn
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("个人调课申请").font(AppFont.f(20, .bold))
                        Spacer()
                        webModeBtn
                    }
                    HStack {
                        rescheduleFilters
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            HStack(spacing: 8) {
                Image(systemName: "shield.lefthalf.filled")
                    .foregroundStyle(.blue)
                Text("安全只读模式：原生调课界面支持查课、查空余教室/时间、试填报与参数预览，不会触发任何真实保存或送审。")
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
            .padding(.horizontal, 20)

            if loading {
                Spacer(); ProgressView("正在加载调课信息…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await fetchList() } }
                        if sessionExpired {
                            Button("重新登录") { auth.logout() }.buttonStyle(.borderedProminent)
                        }
                    }
                }.frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        sectionHeader("授课信息（可发起调课）", count: teachCourses.count)
                        if teachCourses.isEmpty {
                            emptyBox("当前学期暂无可调课程")
                        } else {
                            VStack(spacing: 8) {
                                ForEach(teachCourses) { c in
                                    teachCourseCard(c)
                                }
                            }
                        }

                        sectionHeader("调课信息列表（申请记录）", count: records.count)
                        if records.isEmpty {
                            emptyBox("当前学期暂无调课记录")
                        } else {
                            VStack(spacing: 8) {
                                ForEach(records) { r in
                                    recordCard(r)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay {
            if loadingSheet {
                ProgressView("正在读取表单…")
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
        .task { await bootstrap() }
        .sheet(item: $activeApply) { ctx in
            RescheduleApplySheet(ctx: ctx) {
                onOpenWeb(ctx.applyPath)
            }
        }
        .sheet(isPresented: Binding(
            get: { activeDetailPath != nil },
            set: { if !$0 { activeDetailPath = nil } }
        )) {
            if let p = activeDetailPath {
                RescheduleDetailSheet(path: p)
            }
        }
        .sheet(isPresented: Binding(
            get: { activeWorkflowPath != nil },
            set: { if !$0 { activeWorkflowPath = nil } }
        )) {
            if let p = activeWorkflowPath {
                ApprovalHistorySheet(path: p)
            }
        }
        .alert(toast, isPresented: $showToast) { Button("好") {} }
    }

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 8) {
            Text(title).font(AppFont.f(14, .bold))
            Text("\(count) 条").font(AppFont.f(11)).foregroundStyle(.secondary)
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
        HStack(spacing: 12) {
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
            Spacer()
            Button("调课申请") {
                Task { await openApplyForm(path: c.applyPath) }
            }
            .buttonStyle(.borderedProminent)
            .disabled(c.applyPath.isEmpty || loadingSheet)
        }
        .padding(12)
        .background(PlatformColor.cardBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08)))
    }

    private func recordCard(_ r: RescheduleRecordRow) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(r.name).font(AppFont.f(13, .semibold))
                Text(r.kind).font(AppFont.f(10))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                Text(r.status)
                    .font(AppFont.f(10, .semibold))
                    .foregroundStyle(r.status.contains("通过") ? .green : (r.status.contains("退回") || r.status.contains("不") ? .red : .orange))
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background((r.status.contains("通过") ? Color.green : Color.orange).opacity(0.12), in: Capsule())
                Spacer()
                Text(r.appliedAt).font(AppFont.f(10)).foregroundStyle(.tertiary)
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("调前：第 \(r.oldWeeks) 周 · \(r.oldTime) · \(r.oldRoom)")
                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                    Text("调后：第 \(r.newWeeks) 周 · \(r.newTime) · \(r.newRoom)")
                        .font(AppFont.f(11, .medium))
                }
                Spacer()
                Text(r.klass).font(AppFont.f(11)).foregroundStyle(.secondary)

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
            }
        }
        .padding(12)
        .background(PlatformColor.cardBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.primary.opacity(0.08)))
    }

    // MARK: 数据拉取（全只读）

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
                // 优先取页面带 selected 的学期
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
                    let detail = HTMLTable.groupMatches("href=[\"']([^\"']*getTksqxx_sd[^\"']*)[\"']", opHTML).first?[safe: 1]
                    let wf = HTMLTable.groupMatches("openWindow\\(['\"]([^'\"]*lookShlc[^'\"]*)['\"]", opHTML).first?[safe: 1]
                    parsedRecords.append(RescheduleRecordRow(
                        code: vals[0], name: vals[1], appliedAt: vals[2],
                        oldWeeks: vals[3], oldTime: vals[4], oldRoom: vals[5],
                        oddEven: vals[6], newWeeks: vals[7], newTime: vals[8],
                        newRoom: vals[9], kind: vals[10], klass: vals[11],
                        status: vals[12],
                        detailPath: detail.map { HTMLTable.decodeEntities($0) },
                        workflowPath: wf.map { HTMLTable.decodeEntities($0) }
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
            var hidden: [String: String] = [:]
            for f in forms.first?.fields ?? [] where f.isHidden {
                hidden[f.name] = f.value
            }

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

// MARK: - 调课申请填写弹窗（安全预览，绝不真实提交）

private struct RescheduleApplySheet: View {
    let ctx: RescheduleFormContext
    var onOpenWeb: () -> Void
    @Environment(\.dismiss) private var dismiss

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

    private let tkfsOptions = [("0", "个人调课"), ("1", "集体调课")]
    private let tklxOptions = [("0", "整体调课"), ("1", "部分调课"), ("2", "停课"), ("5", "变更教师")]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("个人调课申请（安全预览模式）").font(AppFont.f(17, .bold))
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

            HStack(spacing: 8) {
                Image(systemName: "lock.fill").foregroundStyle(.blue)
                Text("安全锁已开启：本窗口可查询真实可用教室与可用时间、试校验字段并预览请求参数，但不会调用任何保存/送审提交接口。")
                    .font(AppFont.f(11)).foregroundStyle(.secondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.blue.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    // 原教学方案对比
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

                    // 调课方案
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
                                    .labelsHidden().frame(width: 240)
                                }
                            }

                            formRow("待调整周次") {
                                TextField("如 14 或 14-16", text: $zc)
                                    .textFieldStyle(.roundedBorder)
                                    .frame(width: 180)
                                    .disabled(tklx == "0")
                            }

                            if tklx == "1" || tklx == "5" {
                                formRow("调整至新周次") {
                                    TextField("如 15", text: $xzc)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 180)
                                }
                            }

                            formRow("新上课地点") {
                                HStack(spacing: 8) {
                                    TextField("点击右侧选可用教室", text: $dd)
                                        .textFieldStyle(.roundedBorder)
                                        .frame(width: 220)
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
                                        .frame(width: 220)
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
                                HStack(spacing: 12) {
                                    Toggle("课表冲突", isOn: $checkSchedule).adaptiveCheckboxToggle()
                                    Toggle("随堂考冲突", isOn: $checkExam).adaptiveCheckboxToggle()
                                    Toggle("排考冲突", isOn: $checkArrange).adaptiveCheckboxToggle()
                                    Toggle("学生冲突", isOn: $checkStudent).adaptiveCheckboxToggle()
                                }
                                .font(AppFont.f(11))
                            }

                            formRow("附件") {
                                HStack(spacing: 8) {
                                    Button("选择附件…") { pickFile() }.buttonStyle(.bordered)
                                    Text(fileURL?.lastPathComponent ?? "未选择（支持 xls/doc/xlsx/docx/jpg/pdf）")
                                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .padding(6)
                    }

                    if !validationMsg.isEmpty {
                        Text(validationMsg)
                            .font(AppFont.f(12))
                            .foregroundStyle(.red)
                    }

                    if let payload = previewPayload {
                        GroupBox("模拟提交参数预览（未发送，仅本地预览）") {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(payload, id: \.0) { pair in
                                    HStack(alignment: .top) {
                                        Text(pair.0).font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.secondary).frame(width: 130, alignment: .trailing)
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
            }

            HStack(spacing: 10) {
                Button("试校验并预览提交参数（不提交）") {
                    validateAndPreview()
                }
                .buttonStyle(.borderedProminent)

                Button("保存（安全模式已禁用真实提交）") {}
                    .buttonStyle(.bordered)
                    .disabled(true)

                Spacer()
            }
        }
        .padding(20)
        .desktopSheetFrame(width: 720, height: 640)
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

    private func validateAndPreview() {
        validationMsg = ""
        if zc.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "待调整周次不能为空"; return
        }
        if (tklx == "1" || tklx == "5") && xzc.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "新上课周次不能为空"; return
        }
        if tklx != "2" && sj.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "请选择新上课时间"; return
        }
        if tklx != "2" && dd.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "请选择可用教室"; return
        }
        if tkyy.trimmingCharacters(in: .whitespaces).isEmpty {
            validationMsg = "请填写调课原因"; return
        }

        previewPayload = [
            ("目标接口(未发送)", "/jsxsd/kbxx/sendTk_sd"),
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
        ]
    }
}

// MARK: - 可用教室选择（只读查询 queryKyjs，支持校区/功能区/教学楼/教室类型/座位数/空闲筛选）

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
            HStack(spacing: 10) {
                Text("可用教室查询").font(AppFont.f(16, .bold))
                Text("共 \(filteredRooms.count) 间").font(AppFont.f(11)).foregroundStyle(.secondary)
                Spacer()
                Button("取消") { dismiss() }
            }

            // 第一行筛选：校区 / 功能区 / 教学楼 / 教室类型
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

            // 第二行筛选：座位数 / 空闲范围 / 关键字过滤 / 查询按钮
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

            if loading {
                Spacer(); ProgressView("正在查询可用教室…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer(); Text(e).font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity); Spacer()
            } else if filteredRooms.isEmpty {
                Spacer(); Text("当前条件下没有可用教室，可放宽校区/类型或取消「考虑座位数」重试").font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity); Spacer()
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
        .padding(18)
        .desktopSheetFrame(width: 740, height: 540)
        .task { await loadInitial() }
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

// MARK: - 可用时间选择（只读查询 queryKysj_sd，修复嵌套 tr 解析问题）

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
            HStack {
                Text("可用时间（绿色为无冲突，点击即可选择）").font(AppFont.f(16, .bold))
                Spacer()
                Button("取消") { dismiss() }
            }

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

            if loading {
                Spacer(); ProgressView("正在检测可用时间…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer(); Text(e).font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity); Spacer()
            } else if slots.isEmpty {
                Spacer(); Text("未解析到可用时间表，请检查待调整周次与新周次是否有效").font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity); Spacer()
            } else {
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
                                let cell = slots.first { $0.day == d && $0.period == pIdx }
                                if let cell {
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
                        }
                    }
                }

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
        .padding(18)
        .desktopSheetFrame(width: 720, height: 490)
        .task { await load() }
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
            // 直接按 headers="(\d{5})" 提取 35 个时段格，避免首列嵌套 <table><tr></tr></table> 截断匹配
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

// MARK: - 调课申请单查看 / 审核记录查看（纯只读）

private struct RescheduleDetailSheet: View {
    let path: String
    @Environment(\.dismiss) private var dismiss
    @State private var table: HTMLTable?
    @State private var loading = true

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("调课申请详情").font(AppFont.f(17, .bold))
                Spacer()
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
