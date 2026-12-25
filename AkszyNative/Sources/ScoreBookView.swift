import SwiftUI

/// 成绩登分册与学生名单原生页（支持下钻查看教学班/行政班学生名单 + 导出 CSV，仅只读）
struct ScoreBookView: View {
    struct CourseItem: Identifiable {
        let id = UUID()
        let index: String
        let code: String
        let name: String
        let groupName: String
        let classID: String       // jx0404id
        let attr: String
        let nature: String
        let examType: String
        let hours: String
        let klass: String
        let studentCount: String
    }

    struct RosterSelection: Identifiable {
        let id = UUID()
        let course: CourseItem
        let semester: String
    }

    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void = { _ in }

    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""
    @State private var keyword = ""
    @State private var courses: [CourseItem] = []
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var activeRoster: RosterSelection?
    @State private var copiedID: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text("成绩登分册").font(AppFont.f(20, .bold))
                    filterBar
                    Spacer()
                    actionButtons
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("成绩登分册").font(AppFont.f(20, .bold))
                        Spacer()
                        actionButtons
                    }
                    HStack {
                        filterBar
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            if loading {
                Spacer(); ProgressView("正在加载登分册…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await fetchCourses() } }
                        if sessionExpired {
                            Button("重新登录") { auth.logout() }.buttonStyle(.borderedProminent)
                        }
                    }
                }.frame(maxWidth: .infinity)
                Spacer()
            } else if courses.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "list.bullet.clipboard").font(AppFont.f(30)).foregroundStyle(.secondary)
                    Text("该学期暂无开课登分册").font(AppFont.f(13)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    VStack(spacing: 10) {
                        ForEach(courses) { c in
                            courseRow(c)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await bootstrap() }
        .sheet(item: $activeRoster) { sel in
            StudentRosterSheet(course: sel.course, semester: sel.semester)
        }
    }

    private func courseRow(_ c: CourseItem) -> some View {
        let isCopied = copiedID == c.classID
        let copyColor: Color = isCopied ? .green : .secondary
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                courseInfoBlock(c, isCopied: isCopied, copyColor: copyColor)
                Spacer()
                rosterButton(c)
            }
            VStack(alignment: .leading, spacing: 10) {
                courseInfoBlock(c, isCopied: isCopied, copyColor: copyColor)
                rosterButton(c)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(14)
        .background(PlatformColor.cardBg.opacity(0.65), in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
    }

    private func courseInfoBlock(_ c: CourseItem, isCopied: Bool, copyColor: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    Text(c.name).font(AppFont.f(14, .semibold))
                    if !c.code.isEmpty {
                        badgePill(c.code, fg: .secondary, bg: Color.primary.opacity(0.06))
                    }
                    if !c.examType.isEmpty {
                        badgePill(c.examType, fg: .blue, bg: Color.blue.opacity(0.10))
                    }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.name).font(AppFont.f(14, .semibold))
                    HStack(spacing: 6) {
                        if !c.code.isEmpty {
                            badgePill(c.code, fg: .secondary, bg: Color.primary.opacity(0.06))
                        }
                        if !c.examType.isEmpty {
                            badgePill(c.examType, fg: .blue, bg: Color.blue.opacity(0.10))
                        }
                    }
                }
            }
            Text("\(c.klass) · 人数 \(c.studentCount) · \(c.attr)/\(c.nature) · \(c.hours) 学时")
                .font(AppFont.f(11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if !c.classID.isEmpty {
                Button {
                    PlatformPasteboard.copy(c.classID)
                    copiedID = c.classID
                } label: {
                    Label(
                        isCopied ? "已复制开课号 \(c.classID)" : "开课号 \(c.classID)",
                        systemImage: isCopied ? "checkmark" : "doc.on.doc"
                    )
                    .font(AppFont.f(10))
                    .foregroundStyle(copyColor)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func rosterButton(_ c: CourseItem) -> some View {
        Button("查看学生名单") {
            activeRoster = RosterSelection(course: c, semester: selectedSemester)
        }
        .buttonStyle(.borderedProminent)
        .disabled(c.classID.isEmpty)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(AppFont.f(10))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(bg, in: Capsule())
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            if !semesters.isEmpty {
                Picker("学期", selection: $selectedSemester) {
                    ForEach(semesters, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden()
                .frame(width: 145)
                .onChange(of: selectedSemester) { _, _ in Task { await fetchCourses() } }
            }

            TextField("课程/班级关键字", text: $keyword)
                .textFieldStyle(.roundedBorder)
                .frame(minWidth: 120, maxWidth: 180)
                .onSubmit { Task { await fetchCourses() } }

            Button("查询") { Task { await fetchCourses() } }
                .buttonStyle(.bordered)
                .controlSize(.small)

            if !loading && error == nil {
                Text("共 \(courses.count) 门开课")
                    .font(AppFont.f(11)).foregroundStyle(.secondary)
            }
        }
    }

    private var actionButtons: some View {
        HStack(spacing: 8) {
            Button { onOpenWeb("/kbxx/cjdfccx") } label: {
                Label("网页模式", systemImage: "globe")
            }
            .buttonStyle(.bordered)

            Button { Task { await fetchCourses() } } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(loading)
        }
    }

    private func bootstrap() async {
        loading = true
        error = nil
        sessionExpired = false
        do {
            let html = try await Net.get("/jsxsd/kbxx/cjdfccx")
            let list = TimetableParse.semesters(html, selectName: "xnxqid")
            semesters = list
            if selectedSemester.isEmpty {
                if let sel = HTMLTable.groupMatches("<option[^>]*selected[^>]*value=[\"']([^\"']+)[\"']", html).first?[safe: 1]
                    ?? HTMLTable.groupMatches("<option[^>]*value=[\"']([^\"']+)[\"'][^>]*selected", html).first?[safe: 1],
                   !sel.isEmpty {
                    selectedSemester = sel
                } else {
                    selectedSemester = list.first?.0 ?? ""
                }
            }
            await fetchCourses()
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
            loading = false
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
            loading = false
        }
    }

    private func fetchCourses() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/kbxx/cjdfcxx", form: [
                "xnxqid": selectedSemester,
                "key": keyword.trimmingCharacters(in: .whitespacesAndNewlines),
            ])
            guard let t = HTMLTable.parse(html) else {
                courses = []
                return
            }
            // 按表头名动态匹配列索引，避免服务端增删列导致错位
            func colIdx(_ keys: [String], fallback: Int) -> Int {
                if let hit = t.headers.firstIndex(where: { h in keys.contains(where: { h.contains($0) }) }) {
                    return hit
                }
                return fallback
            }
            let iIdx = colIdx(["序号"], fallback: 0)
            let iCode = colIdx(["课程编号", "课程代码"], fallback: 1)
            let iName = colIdx(["课程名称"], fallback: 2)
            let iGroup = colIdx(["教学班", "分组"], fallback: 3)
            let iClassID = colIdx(["开课编号", "通知单号", "jx0404"], fallback: 4)
            let iAttr = colIdx(["课程属性"], fallback: 5)
            let iNature = colIdx(["课程性质"], fallback: 6)
            let iExam = colIdx(["考核方式", "考试"], fallback: 7)
            let iHours = colIdx(["学时"], fallback: 8)
            let iKlass = colIdx(["上课班级", "班级"], fallback: 9)
            let iCount = colIdx(["人数"], fallback: 10)

            courses = t.rows.compactMap { r in
                guard r.count >= 5 else { return nil }
                return CourseItem(
                    index: r[safe: iIdx] ?? "",
                    code: r[safe: iCode] ?? "",
                    name: r[safe: iName] ?? "",
                    groupName: r[safe: iGroup] ?? "",
                    classID: r[safe: iClassID] ?? "",
                    attr: r[safe: iAttr] ?? "",
                    nature: r[safe: iNature] ?? "",
                    examType: r[safe: iExam] ?? "",
                    hours: r[safe: iHours] ?? "",
                    klass: r[safe: iKlass] ?? "",
                    studentCount: r[safe: iCount] ?? ""
                )
            }
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "查询失败：\(error.localizedDescription)"
        }
    }
}

private struct StudentRosterSheet: View {
    let course: ScoreBookView.CourseItem
    let semester: String

    @Environment(\.dismiss) private var dismiss
    @State private var mode = "1"        // 1=教学班, 2=行政班
    @State private var table = HTMLTable()
    @State private var loading = true
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(course.name) · 学生名单").font(AppFont.f(17, .bold))
                        Text("\(semester) · \(course.klass) · 共 \(table.rows.count) 名学生")
                            .font(AppFont.f(11)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Picker("", selection: $mode) {
                        Text("按教学班").tag("1")
                        Text("按行政班").tag("2")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(width: 170)
                    .onChange(of: mode) { _, _ in Task { await load() } }

                    Button("关闭") { dismiss() }
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("\(course.name) · 学生名单").font(AppFont.f(16, .bold)).lineLimit(2)
                        Spacer()
                        Button("关闭") { dismiss() }
                    }
                    Text("\(semester) · \(course.klass) · 共 \(table.rows.count) 名学生")
                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                    Picker("", selection: $mode) {
                        Text("按教学班").tag("1")
                        Text("按行政班").tag("2")
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .onChange(of: mode) { _, _ in Task { await load() } }
                }
            }

            if loading {
                Spacer(); ProgressView("正在拉取学生名单…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer(); Text(e).font(AppFont.f(12)).foregroundStyle(.secondary).frame(maxWidth: .infinity); Spacer()
            } else {
                NativeTableView(
                    title: "\(course.name)-学生名单",
                    table: table,
                    showHeader: false,
                    searchable: true,
                    exportable: true
                )
            }
        }
        .padding(18)
        .desktopSheetFrame(width: 720, height: 560)
        .task { await load() }
    }

    private func load() async {
        loading = true
        error = nil
        defer { loading = false }
        do {
            let html = try await Net.post("/jsxsd/kbxx/printQdb", form: [
                "xnxqid": semester,
                "jx0404id": course.classID,
                "dyfs": mode,
            ])
            var headers: [String] = []
            var rows: [[String]] = []
            for tr in HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", html) {
                guard tr.count > 1 else { continue }
                let ths = HTMLTable.groupMatches("<th[^>]*>([\\s\\S]*?)</th>", tr[1])
                    .map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                if headers.isEmpty && ths.count >= 3 && ths.contains(where: { $0.contains("学号") || $0.contains("姓名") }) {
                    headers = ths
                }
                let tds = HTMLTable.groupMatches("<td[^>]*>([\\s\\S]*?)</td>", tr[1])
                    .map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                guard tds.count >= 3,
                      let seq = Int(tds[0]), seq > 0,
                      tds[1].count >= 6,
                      !tds[2].isEmpty else { continue }
                rows.append(tds)
            }
            if headers.isEmpty {
                let maxCols = rows.map(\.count).max() ?? 3
                let defaults = ["序号", "学号", "姓名", "班级", "性别", "专业", "备注"]
                headers = (0..<maxCols).map { $0 < defaults.count ? defaults[$0] : "列 \($0 + 1)" }
            }
            table = HTMLTable(headers: headers, rows: rows, isEmptyResult: rows.isEmpty)
        } catch {
            self.error = "读取名单失败：\(error.localizedDescription)"
        }
    }
}
