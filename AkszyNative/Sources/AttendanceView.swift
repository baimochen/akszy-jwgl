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
    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""
    @State private var week = 1
    @State private var weekday = ""            // "" = 全部, "1"..."7"
    @State private var records: [AttendanceRecord] = []
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false

    private let weekdays: [(String, String)] = [
        ("", "全部"), ("1", "周一"), ("2", "周二"), ("3", "周三"),
        ("4", "周四"), ("5", "周五"), ("6", "周六"), ("7", "周日")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    Text("考勤管理").font(AppFont.f(20, .bold))
                    filterPickers
                    Spacer()
                    refreshBtn
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("考勤管理").font(AppFont.f(20, .bold))
                        Spacer()
                        refreshBtn
                    }
                    HStack {
                        filterPickers
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            if loading {
                Spacer(); ProgressView("正在查询考勤…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await fetch() } }
                        if sessionExpired {
                            Button("重新登录") { auth.logout() }
                                .buttonStyle(.borderedProminent)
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
                NativeTableView(title: "考勤管理", table: table, showHeader: false)
                    .padding(.horizontal, 20)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { await bootstrap() }
    }

    private var filterPickers: some View {
        HStack(spacing: 8) {
            if !semesters.isEmpty {
                Picker("学期", selection: $selectedSemester) {
                    ForEach(semesters, id: \.0) { s in Text(s.1).tag(s.0) }
                }
                .labelsHidden()
                .frame(width: 126)
                .onChange(of: selectedSemester) { _, _ in Task { await fetch() } }
            }

            Picker("周次", selection: $week) {
                ForEach(1...25, id: \.self) { Text("第 \($0) 周").tag($0) }
            }
            .labelsHidden()
            .frame(width: 92)
            .onChange(of: week) { _, _ in Task { await fetch() } }

            Picker("星期", selection: $weekday) {
                ForEach(weekdays, id: \.0) { Text($0.1).tag($0.0) }
            }
            .labelsHidden()
            .frame(width: 78)
            .onChange(of: weekday) { _, _ in Task { await fetch() } }

            if !loading && error == nil {
                Text("共 \(records.count) 条")
                    .font(AppFont.f(11)).foregroundStyle(.secondary)
            }
        }
    }

    private var refreshBtn: some View {
        Button { Task { await fetch() } } label: {
            Label("刷新", systemImage: "arrow.clockwise")
        }
        .buttonStyle(.bordered)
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
                "kcmc": "",
                "xmxh": "",
            ])
            guard let data = raw.data(using: .utf8),
                  let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
                records = []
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
