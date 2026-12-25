import SwiftUI

struct AttendanceRecord: Identifiable {
    let id = UUID()
    let course: String
    let week: String
    let weekday: String
    let period: String
    let klass: String
    let studentID: String
    let studentName: String
    let result: String
    let hours: String
    let fullAttendance: String
    let time: String
}

/// 考勤管理（走 /jsxsd/kqgl/cxKqjl.do JSON 接口）
struct AttendanceView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: (String) -> Void = { _ in }

    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""
    @State private var week = 1
    @State private var weekday = ""            // "" = 全部, "1"..."7"
    @State private var courseKeyword = ""
    @State private var studentKeyword = ""
    @State private var records: [AttendanceRecord] = []
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false

    private let weekdays: [(String, String)] = [
        ("", "全部"), ("1", "周一"), ("2", "周二"), ("3", "周三"),
        ("4", "周四"), ("5", "周五"), ("6", "周六"), ("7", "周日")
    ]

    private var stats: (total: Int, normal: Int, late: Int, early: Int, absent: Int, leave: Int) {
        var normal = 0, late = 0, early = 0, absent = 0, leave = 0
        for r in records {
            let v = r.result
            if v.contains("旷") || v.contains("缺") {
                absent += 1
            } else if v.contains("迟到") {
                late += 1
            } else if v.contains("早退") {
                early += 1
            } else if v.contains("请假") || v.contains("假") {
                leave += 1
            } else if v.contains("正常") || v.contains("出勤") || v == "√" || v == "到" {
                normal += 1
            }
        }
        return (records.count, normal, late, early, absent, leave)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text("考勤管理").font(AppFont.f(20, .bold))
                    filterPickers
                    Spacer()
                    actionBtns
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("考勤管理").font(AppFont.f(20, .bold))
                        Spacer()
                        actionBtns
                    }
                    HStack {
                        filterPickers
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            // 课程与学号/姓名查询条
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    keywordInputs
                    Spacer()
                }
                VStack(alignment: .leading, spacing: 6) {
                    keywordInputs
                }
            }
            .padding(.horizontal, 20)

            // 汇总统计芯片
            if !loading && error == nil && !records.isEmpty {
                let s = stats
                let rate = s.total > 0 ? Double(s.normal + s.late + s.early) / Double(s.total) * 100.0 : 0
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        statChip("总记录", "\(s.total)", tint: .secondary)
                        statChip("正常", "\(s.normal)", tint: .green)
                        statChip("迟到", "\(s.late)", tint: .orange)
                        statChip("早退", "\(s.early)", tint: .orange)
                        statChip("请假", "\(s.leave)", tint: .blue)
                        statChip("旷课/缺勤", "\(s.absent)", tint: .red)
                        statChip("到课率", String(format: "%.1f%%", rate), tint: rate >= 90 ? .green : (rate >= 75 ? .orange : .red))
                    }
                    .padding(.horizontal, 20)
                }
            }

            if loading {
                Spacer(); ProgressView("正在查询考勤…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").font(AppFont.f(28)).foregroundStyle(.orange)
                    Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await fetch() } }
                            .buttonStyle(.bordered)
                        if sessionExpired {
                            Button("重新登录") { auth.logout() }
                                .buttonStyle(.borderedProminent)
                        } else {
                            Button("网页模式") { onOpenWeb("/kqgl/kqglfind.do") }
                                .buttonStyle(.bordered)
                        }
                    }
                }.frame(maxWidth: .infinity)
                Spacer()
            } else if records.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "checkmark.circle").font(AppFont.f(30)).foregroundStyle(.secondary)
                    Text("这一周没有考勤记录（或学校还没开放考勤时间）")
                        .font(AppFont.f(13)).foregroundStyle(.secondary)
                }.frame(maxWidth: .infinity)
                Spacer()
            } else {
                let table = HTMLTable(
                    headers: ["课程", "周次", "星期", "节次", "班级", "学号", "姓名", "考勤结果", "学时", "全勤", "考勤时间"],
                    rows: records.map {
                        [$0.course, $0.week, $0.weekday, $0.period, $0.klass,
                         $0.studentID, $0.studentName, $0.result, $0.hours, $0.fullAttendance, $0.time]
                    }
                )
                NativeTableView(title: "考勤管理", table: table, showHeader: false, onRefresh: { Task { await fetch() } })
                    .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await bootstrap() }
    }

    private var keywordInputs: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                TextField("课程名称关键字", text: $courseKeyword)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 130, maxWidth: 200)
                    .onSubmit { Task { await fetch() } }
                TextField("学号或姓名", text: $studentKeyword)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 110, maxWidth: 170)
                    .onSubmit { Task { await fetch() } }
                keywordButtons
            }
            VStack(alignment: .leading, spacing: 6) {
                TextField("课程名称关键字", text: $courseKeyword)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { Task { await fetch() } }
                HStack(spacing: 8) {
                    TextField("学号或姓名", text: $studentKeyword)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { Task { await fetch() } }
                    keywordButtons
                }
            }
        }
    }

    private var keywordButtons: some View {
        HStack(spacing: 6) {
            Button("查询") { Task { await fetch() } }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(loading)
            if !courseKeyword.isEmpty || !studentKeyword.isEmpty {
                Button("清空") {
                    courseKeyword = ""
                    studentKeyword = ""
                    Task { await fetch() }
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
    }

    private func statChip(_ title: String, _ value: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Text(title).font(AppFont.f(10.5)).foregroundStyle(.secondary)
            Text(value).font(AppFont.f(11.5, .bold)).foregroundStyle(tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tint.opacity(0.10), in: Capsule())
    }

    private var filterPickers: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if !semesters.isEmpty {
                    Picker("学期", selection: $selectedSemester) {
                        ForEach(semesters, id: \.0) { s in Text(s.1).tag(s.0) }
                    }
                    .labelsHidden()
                    .frame(minWidth: 112)
                    .onChange(of: selectedSemester) { _, _ in Task { await fetch() } }
                }

                Picker("周次", selection: $week) {
                    ForEach(1...25, id: \.self) { Text("第 \($0) 周").tag($0) }
                }
                .labelsHidden()
                .frame(minWidth: 82)
                .onChange(of: week) { _, _ in Task { await fetch() } }

                Picker("星期", selection: $weekday) {
                    ForEach(weekdays, id: \.0) { Text($0.1).tag($0.0) }
                }
                .labelsHidden()
                .frame(minWidth: 68)
                .onChange(of: weekday) { _, _ in Task { await fetch() } }

                if !loading && error == nil {
                    Text("共 \(records.count) 条")
                        .font(AppFont.f(11)).foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var actionBtns: some View {
        HStack(spacing: 8) {
            Button { onOpenWeb("/kqgl/kqglfind.do") } label: {
                Label("网页模式", systemImage: "globe")
            }
            .buttonStyle(.bordered)
            Button { Task { await fetch() } } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(loading)
        }
    }

    private func bootstrap() async {
        loading = true
        if semesters.isEmpty, let html = try? await Net.get("/jsxsd/kbcx/kbxx_teacher") {
            semesters = TimetableParse.semesters(html, selectName: "xnxqh")
            if selectedSemester.isEmpty { selectedSemester = semesters.first?.0 ?? "" }
        }
        if let whtml = try? await Net.get("/jsxsd/jxzl/jxzl_query"),
           let w1 = TimetableParse.week1(whtml) {
            let days = Calendar.current.dateComponents([.day], from: w1, to: Date()).day ?? 0
            week = min(25, max(1, days / 7 + 1))
        }
        await fetch()
    }

    private func fetch() async {
        loading = true
        error = nil
        sessionExpired = false
        defer { loading = false }
        do {
            let raw = try await Net.post("/jsxsd/kqgl/cxKqjl.do", form: [
                "xnxq": selectedSemester,
                "zc": "\(week)",
                "xq": weekday,
                "kcmc": courseKeyword.trimmingCharacters(in: .whitespacesAndNewlines),
                "xmxh": studentKeyword.trimmingCharacters(in: .whitespacesAndNewlines),
            ])
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else {
                records = []
                return
            }
            guard let data = trimmed.data(using: .utf8) else {
                records = []
                error = "考勤接口返回了无法解码的数据"
                return
            }
            let obj = try JSONSerialization.jsonObject(with: data)
            guard let arr = obj as? [[String: Any]] else {
                records = []
                if trimmed.lowercased().contains("login") || trimmed.contains("统一身份认证") {
                    sessionExpired = true
                    error = NetError.sessionExpired.localizedDescription
                } else {
                    error = "考勤接口返回格式异常：\(String(trimmed.prefix(120)))"
                }
                return
            }
            records = arr.map { d in
                func str(_ k: String) -> String {
                    if let v = d[k] { return "\(v)" == "<null>" ? "" : "\(v)" }
                    return ""
                }
                return AttendanceRecord(
                    course: str("kcmc"),
                    week: str("zc"),
                    weekday: str("xq"),
                    period: str("jc"),
                    klass: str("bj"),
                    studentID: str("xh"),
                    studentName: str("xm"),
                    result: str("kqjg"),
                    hours: str("xss"),
                    fullAttendance: str("sfqq"),
                    time: str("kqsj")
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
