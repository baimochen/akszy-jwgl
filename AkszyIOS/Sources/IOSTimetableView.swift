import SwiftUI

enum IOSScheduleDisplayMode: String, CaseIterable {
    case day = "日课表"
    case week = "周课表"
}

/// 共用的 iOS 单手日课表时间轴视图（我的课表 & 查课表共用）
struct IOSDayScheduleList: View {
    let table: KBTable
    let week: Int                 // 0 = 全部
    let currentWeek: Int?
    let week1: Date?
    @Binding var selectedDay: Int // 1...7

    @Namespace private var glassNS
    @State private var inspectedCourse: KBCourse?

    private var colorIndex: [String: Int] {
        let names = Array(Set(table.courses.map { $0.name })).sorted()
        var map: [String: Int] = [:]
        for (i, n) in names.enumerated() { map[n] = i }
        return map
    }

    private var dayCourses: [KBCourse] {
        table.courses
            .filter { $0.day == selectedDay && (week == 0 || $0.weekSet.contains(week)) }
            .sorted { $0.period < $1.period }
    }

    private func dateString(for day: Int) -> String? {
        guard week > 0, let w1 = week1,
              let d = Calendar.current.date(byAdding: .day, value: (week - 1) * 7 + (day - 1), to: w1)
        else { return nil }
        let f = DateFormatter()
        f.dateFormat = "M/d"
        return f.string(from: d)
    }

    var body: some View {
        VStack(spacing: 12) {
            weekdayStrip

            if dayCourses.isEmpty {
                ContentUnavailableView(
                    "当天无课",
                    systemImage: "calendar.badge.checkmark",
                    description: Text(week == 0 ? "切换上方星期查看其他排课" : "第 \(week) 周该日暂无课程")
                )
                .frame(maxWidth: .infinity, minHeight: 240)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(dayCourses) { c in
                            let slot = table.periods.indices.contains(c.period)
                                ? table.periods[c.period]
                                : TimetableParse.defaultPeriods.indices.contains(c.period)
                                    ? TimetableParse.defaultPeriods[c.period]
                                    : ("第\(c.period + 1)段", "")
                            let tintIdx = colorIndex[c.name] ?? Int(Palette.fnv(c.name) % 8)

                            Button {
                                inspectedCourse = c
                            } label: {
                                HStack(alignment: .top, spacing: 12) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(slot.0)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(Color.accentColor)
                                        if !slot.1.isEmpty {
                                            Text(slot.1)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .frame(width: 76, alignment: .leading)

                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(c.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                            .multilineTextAlignment(.leading)

                                        if !c.shortClasses.isEmpty {
                                            Label(c.shortClasses, systemImage: "person.2.fill")
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                                .multilineTextAlignment(.leading)
                                        }

                                        HStack(spacing: 12) {
                                            if !c.room.isEmpty {
                                                Label(c.room, systemImage: "mappin.and.ellipse")
                                            }
                                            if !c.weeks.isEmpty {
                                                Label(c.weeks, systemImage: "calendar")
                                            }
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.secondary)

                                        if !c.extra.isEmpty {
                                            Text(c.extra)
                                                .font(.caption2)
                                                .foregroundStyle(.secondary)
                                                .lineLimit(2)
                                        }
                                    }

                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Palette.bg(index: tintIdx, dark: false).opacity(0.45), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                                .background(PlatformColor.cardBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 20)
                }
            }
        }
        .sheet(item: $inspectedCourse) { course in
            courseDetailSheet(course)
        }
    }

    private var weekdayStrip: some View {
        let shortDays = ["一", "二", "三", "四", "五", "六", "日"]
        return LiquidGlassContainer(spacing: 6) {
            HStack(spacing: 6) {
                ForEach(1...7, id: \.self) { day in
                    let isSelected = selectedDay == day
                    let count = table.courses.filter {
                        $0.day == day && (week == 0 || $0.weekSet.contains(week))
                    }.count
                    Button {
                        withAnimation(.snappy) { selectedDay = day }
                    } label: {
                        VStack(spacing: 2) {
                            Text("周\(shortDays[day - 1])")
                                .font(.caption.weight(isSelected ? .bold : .medium))
                            if let ds = dateString(for: day) {
                                Text(ds)
                                    .font(.caption2)
                                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                            } else {
                                Text(count > 0 ? "\(count)节" : "·")
                                    .font(.caption2)
                                    .foregroundStyle(isSelected ? Color.accentColor : .secondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(isSelected ? Color.accentColor : .primary)
                    .liquidGlassCard(
                        cornerRadius: 12,
                        tint: isSelected ? .accentColor.opacity(0.24) : nil,
                        interactive: true
                    )
                    .liquidGlassID("day-\(day)", in: glassNS)
                }
            }
            .padding(.horizontal, 14)
        }
    }

    private func courseDetailSheet(_ c: KBCourse) -> some View {
        let slot = table.periods.indices.contains(c.period)
            ? table.periods[c.period]
            : TimetableParse.defaultPeriods.indices.contains(c.period)
                ? TimetableParse.defaultPeriods[c.period]
                : ("第\(c.period + 1)段", "")

        return NavigationStack {
            List {
                Section("课程信息") {
                    LabeledContent("课程名称", value: c.name)
                    LabeledContent("上课时间", value: "\(slot.0) \(slot.1)")
                    if !c.room.isEmpty { LabeledContent("上课地点", value: c.room) }
                    if !c.weeks.isEmpty { LabeledContent("上课周次", value: c.weeks) }
                }
                if !c.classes.isEmpty {
                    Section("授课班级") {
                        Text(c.classes).textSelection(.enabled)
                    }
                }
                if !c.extra.isEmpty {
                    Section("备注") {
                        Text(c.extra).textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("课程详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { inspectedCourse = nil }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// iOS 我的课表（默认单手日课表，可一键切换传统周视图网格，支持原生液态玻璃周次浮层与系统日历导出）
struct IOSTimetableView: View {
    @EnvironmentObject var auth: Auth
    var embedded: Bool = false

    @State private var table = KBTable()
    @State private var week = 0
    @State private var didInitWeek = false
    @State private var currentWeek: Int?
    @State private var week1: Date?
    @State private var displayMode: IOSScheduleDisplayMode = .day
    @State private var selectedDay: Int = {
        let w = Calendar.current.component(.weekday, from: Date())
        return w == 1 ? 7 : w - 1
    }()
    @State private var loading = false
    @State private var error: String?
    @State private var toast: String?

    var body: some View {
        if embedded {
            content
        } else {
            NavigationStack {
                content
            }
        }
    }

    private var content: some View {
        VStack(spacing: 10) {
            controlHeader

            if loading && table.courses.isEmpty {
                ProgressView("正在拉取课表…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let err = error, table.courses.isEmpty {
                ContentUnavailableView {
                    Label("加载失败", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(err)
                } actions: {
                    Button("重试") { Task { await load() } }
                        .liquidGlassProminentButton()
                }
            } else if table.courses.isEmpty {
                ContentUnavailableView("暂无课表数据", systemImage: "calendar")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if displayMode == .day {
                IOSDayScheduleList(
                    table: table,
                    week: week,
                    currentWeek: currentWeek,
                    week1: week1,
                    selectedDay: $selectedDay
                )
            } else {
                ScheduleGrid(
                    days: table.days,
                    periods: table.periods,
                    courses: table.courses,
                    week: week,
                    currentWeek: currentWeek,
                    week1: week1
                )
            }
        }
        .background(Color(uiColor: .systemGroupedBackground).ignoresSafeArea())
        .navigationTitle("我的课表")
        .navigationBarTitleDisplayMode(embedded ? .inline : .large)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ExportMenu(table: table, week1: week1) { msg in
                    showToast(msg)
                }
                Button {
                    Task { await load() }
                } label: {
                    if loading {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(loading)
            }
        }
        .refreshable {
            await load()
        }
        .overlay(alignment: .bottom) {
            if let t = toast {
                Text(t)
                    .font(.footnote.weight(.medium))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .liquidGlassPill(interactive: false)
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .task(id: auth.sessionEpoch) {
            await load()
        }
    }

    private var controlHeader: some View {
        HStack(spacing: 10) {
            Picker("视图", selection: $displayMode) {
                ForEach(IOSScheduleDisplayMode.allCases, id: \.self) { m in
                    Text(m.rawValue).tag(m)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 168)

            Spacer()

            Menu {
                Button {
                    week = 0
                } label: {
                    Label("全学期课程", systemImage: week == 0 ? "checkmark" : "")
                }
                if let cw = currentWeek {
                    Button {
                        week = cw
                    } label: {
                        Label("本周（第 \(cw) 周）", systemImage: week == cw ? "checkmark" : "sparkles")
                    }
                }
                Divider()
                let maxWeek = max(20, table.courses.flatMap(\.weekSet).max() ?? 20)
                ForEach(1...maxWeek, id: \.self) { w in
                    Button {
                        week = w
                    } label: {
                        Label(
                            w == currentWeek ? "第 \(w) 周（本周）" : "第 \(w) 周",
                            systemImage: week == w ? "checkmark" : ""
                        )
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "calendar")
                    Text(week == 0 ? "全学期" : "第 \(week) 周")
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption2)
                }
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
            }
            .liquidGlassPill(tint: week > 0 && week == currentWeek ? .accentColor.opacity(0.16) : nil, interactive: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 4)
    }

    private func load() async {
        loading = true
        error = nil
        do {
            async let kbReq = Net.get("/jsxsd/jskb/jskb_list.do")
            async let zlReq = Net.get("/jsxsd/jxzl/jxzl_query")
            let html = try await kbReq
            table = TimetableParse.parse(html)
            if let zl = try? await zlReq, let w1 = TimetableParse.week1(zl) {
                week1 = w1
                let cal = Calendar.current
                let days = cal.dateComponents([.day], from: cal.startOfDay(for: w1), to: cal.startOfDay(for: Date())).day ?? 0
                let cw = max(1, days / 7 + 1)
                currentWeek = cw
                let maxWeek = max(20, table.courses.flatMap(\.weekSet).max() ?? 20)
                if !didInitWeek {
                    didInitWeek = true
                    week = min(maxWeek, cw)
                }
            }
        } catch {
            self.error = error.localizedDescription
        }
        loading = false
    }

    private func showToast(_ msg: String) {
        withAnimation { toast = msg }
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) {
            withAnimation { if toast == msg { toast = nil } }
        }
    }
}
