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
    @State private var courses: [CourseItem] = []
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var activeRoster: RosterSelection?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Text("成绩登分册").font(AppFont.f(20, .bold))

                if !semesters.isEmpty {
                    Picker("学期", selection: $selectedSemester) {
                        ForEach(semesters, id: \.0) { Text($0.1).tag($0.0) }
                    }
                    .labelsHidden()
                    .frame(width: 145)
                    .onChange(of: selectedSemester) { _, _ in Task { await fetchCourses() } }
                }

                if !loading && error == nil {
                    Text("共 \(courses.count) 门开课")
                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                }

                Spacer()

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
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 8) {
                                        Text(c.name).font(AppFont.f(14, .semibold))
                                        Text(c.code).font(AppFont.f(10))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6).padding(.vertical, 1)
                                            .background(Color.primary.opacity(0.06), in: Capsule())
                                        if !c.examType.isEmpty {
                                            Text(c.examType).font(AppFont.f(10))
                                                .foregroundStyle(.blue)
                                                .padding(.horizontal, 6).padding(.vertical, 1)
                                                .background(Color.blue.opacity(0.10), in: Capsule())
                                        }
                                    }
                                    Text("\(c.klass) · 人数 \(c.studentCount) · \(c.attr)/\(c.nature) · \(c.hours) 学时 · 开课号 \(c.classID)")
                                        .font(AppFont.f(11))
                                        .foregroundStyle(.secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer()
                                Button("查看学生名单") {
                                    activeRoster = RosterSelection(course: c, semester: selectedSemester)
                                }
                                .buttonStyle(.borderedProminent)
                                .disabled(c.classID.isEmpty)
                            }
                            .padding(14)
                            .background(Color(nsColor: .controlBackgroundColor).opacity(0.65),
                                        in: RoundedRectangle(cornerRadius: 12))
                            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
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
                "key": "",
            ])
            guard let t = HTMLTable.parse(html) else {
                courses = []
                return
            }
            courses = t.rows.compactMap { r in
                guard r.count >= 11 else { return nil }
                return CourseItem(
                    index: r[0], code: r[1], name: r[2], groupName: r[3],
                    classID: r[4], attr: r[5], nature: r[6], examType: r[7],
                    hours: r[8], klass: r[9], studentCount: r[10]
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
        .frame(width: 680, height: 540)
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
            var rows: [[String]] = []
            for tr in HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", html) {
                guard tr.count > 1 else { continue }
                let tds = HTMLTable.groupMatches("<td[^>]*>([\\s\\S]*?)</td>", tr[1])
                    .map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                guard tds.count >= 3,
                      let seq = Int(tds[0]), seq > 0,
                      tds[1].count >= 6,
                      !tds[2].isEmpty else { continue }
                rows.append([tds[0], tds[1], tds[2]])
            }
            table = HTMLTable(headers: ["序号", "学号", "姓名"], rows: rows, isEmptyResult: rows.isEmpty)
        } catch {
            self.error = "读取名单失败：\(error.localizedDescription)"
        }
    }
}
