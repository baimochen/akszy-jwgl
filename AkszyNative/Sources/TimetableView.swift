import SwiftUI
import Foundation

struct TimetableView: View {
    @EnvironmentObject var auth: Auth
    var onOpenWeb: ((String) -> Void)? = nil

    @State private var table = KBTable()
    @State private var week1: Date?
    @State private var week = 0                 // 0 = 本学期
    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""
    @State private var loading = true
    @State private var error: String?
    @State private var sessionExpired = false
    @State private var toast = ""
    @State private var showToast = false

    private var maxWeek: Int {
        max(table.courses.compactMap { $0.weekSet.max() }.max() ?? 18, 18)
    }
    private var currentWeek: Int {
        guard let d = week1 else { return 1 }
        let days = Calendar.current.dateComponents([.day], from: d, to: Date()).day ?? 0
        return max(1, days / 7 + 1)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) {
                    titleCluster
                    Spacer()
                    controlsCluster
                }
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        titleCluster
                        Spacer()
                    }
                    HStack {
                        controlsCluster
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            if loading {
                Spacer(); ProgressView("正在加载课表…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle").font(AppFont.f(28)).foregroundStyle(.secondary)
                    Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                    HStack(spacing: 10) {
                        Button("重试") { Task { await load() } }
                        if sessionExpired {
                            Button("重新登录") { auth.logout() }
                                .buttonStyle(.borderedProminent)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                grid
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { if table.courses.isEmpty { await load() } }
        .alert(toast, isPresented: $showToast) { Button("好") {} }
    }

    private var titleCluster: some View {
        HStack(spacing: 10) {
            Text("我的课表").font(AppFont.f(20, .bold))
            if let d = week1 {
                Text("第 1 周起 \(d.formatted(date: .numeric, time: .omitted)) · 今天第 \(currentWeek) 周")
                    .font(AppFont.f(11)).foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private var controlsCluster: some View {
        HStack(spacing: 8) {
            if semesters.count > 1 {
                Picker("学期", selection: $selectedSemester) {
                    ForEach(semesters, id: \.0) { s in
                        Text(s.1).tag(s.0)
                    }
                }
                .labelsHidden()
                .frame(width: 132)
                .onChange(of: selectedSemester) { _, _ in
                    Task { await load(semester: selectedSemester) }
                }
            }

            HStack(spacing: 4) {
                Button {
                    week = week <= 1 ? 0 : week - 1
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.bordered)
                .disabled(week == 0)
                .desktopHelp("上一周")

                Picker("", selection: $week) {
                    Text("本学期").tag(0)
                    ForEach(1...maxWeek, id: \.self) { Text("第 \($0) 周").tag($0) }
                }
                .labelsHidden()
                .frame(width: 104)

                Button {
                    week = min(maxWeek, week + 1)
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.bordered)
                .disabled(week >= maxWeek)
                .desktopHelp("下一周")

                if week1 != nil {
                    Button("本周") {
                        week = min(maxWeek, currentWeek)
                    }
                    .buttonStyle(.bordered)
                    .disabled(week == min(maxWeek, currentWeek))
                }
            }

            if let onOpenWeb {
                Button { onOpenWeb("/jskb/jskb_list.do") } label: {
                    Label("网页模式", systemImage: "globe")
                }
                .buttonStyle(.bordered)
            }

            Button {
                Task { await load(semester: selectedSemester) }
            } label: { Label("刷新", systemImage: "arrow.clockwise") }
                .buttonStyle(.bordered)

            ExportMenu(table: table, week1: week1) { msg in
                toast = msg
                showToast = true
            }
        }
    }

    private var grid: some View {
        ScheduleGrid(days: table.days, periods: table.periods,
                     courses: table.courses, week: week,
                     currentWeek: week1 != nil ? currentWeek : nil,
                     week1: week1)
            .padding(.horizontal, 20)
            .padding(.bottom, 18)
    }

    func load(semester: String? = nil) async {
        loading = true
        error = nil
        sessionExpired = false
        do {
            let query = (semester?.isEmpty == false) ? ["xnxq01id": semester!] : nil
            let kbHTML = try await Net.get("/jsxsd/jskb/jskb_list.do", query: query)
            if semesters.isEmpty {
                let sems = TimetableParse.semesters(kbHTML, selectName: "xnxq01id")
                if !sems.isEmpty {
                    semesters = sems
                    if selectedSemester.isEmpty { selectedSemester = sems.first?.0 ?? "" }
                }
            }
            let parsed = TimetableParse.parse(kbHTML)
            if parsed.courses.isEmpty {
                error = "没解析到课程，可能是本学期无排课或登录态失效了"
                diag("原生课表：0 门（登录态可能失效）")
            } else {
                table = parsed
                diag("原生课表：\(parsed.days.count) 天 / \(parsed.periods.count) 节 / \(parsed.courses.count) 门")
            }
            let wQuery = (semester?.isEmpty == false) ? ["xnxqh": semester!] : nil
            if let whtml = try? await Net.get("/jsxsd/jxzl/jxzl_query", query: wQuery) {
                week1 = TimetableParse.week1(whtml)
            }
            week = week1 != nil ? min(maxWeek, currentWeek) : 0
        } catch NetError.sessionExpired {
            sessionExpired = true
            error = NetError.sessionExpired.localizedDescription
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
        loading = false
    }
}
