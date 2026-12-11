import SwiftUI

/// 周视图网格（我的课表和查课表共用）。自适应缩放：宽屏铺满，窄屏自动横向滚动不挤压。
struct ScheduleGrid: View {
    let days: [String]
    let periods: [(name: String, time: String)]
    let courses: [KBCourse]
    let week: Int          // 0 = 全部
    var currentWeek: Int? = nil
    var week1: Date? = nil

    @Environment(\.colorScheme) private var scheme
    @State private var inspectedCourse: KBCourse?

    private var colorIndex: [String: Int] {
        let names = Array(Set(courses.map { $0.name })).sorted()
        var map: [String: Int] = [:]
        for (i, n) in names.enumerated() { map[n] = i }
        return map
    }

    private var todayWeekday: Int {
        let w = Calendar.current.component(.weekday, from: Date())
        return w == 1 ? 7 : w - 1
    }

    private var highlightTodayColumn: Bool {
        guard week > 0 else { return true }
        if let cw = currentWeek { return week == cw }
        return false
    }

    private func dateLabel(for day: Int) -> String? {
        guard week > 0, let w1 = week1,
              let d = Calendar.current.date(byAdding: .day, value: (week - 1) * 7 + (day - 1), to: w1)
        else { return nil }
        let fmt = DateFormatter()
        fmt.dateFormat = "MM/dd"
        return fmt.string(from: d)
    }

    static let rowHeight: CGFloat = 104
    static let minCellWidth: CGFloat = 96

    var body: some View {
        GeometryReader { geo in
            let minGridWidth = 64 + Self.minCellWidth * 7 + 6 * 7
            ScrollView([.horizontal, .vertical]) {
                Grid(horizontalSpacing: 6, verticalSpacing: 6) {
                    GridRow {
                        Color.clear.frame(width: 62, height: 1)
                        ForEach(Array(days.enumerated()), id: \.offset) { idx, d in
                            let dayNum = idx + 1
                            let isToday = highlightTodayColumn && dayNum == todayWeekday
                            let short = d.replacingOccurrences(of: "星期", with: "周")
                            VStack(spacing: 1) {
                                HStack(spacing: 3) {
                                    Text(short)
                                        .font(AppFont.f(12, isToday ? .bold : .semibold))
                                    if let ds = dateLabel(for: dayNum) {
                                        Text(ds)
                                            .font(AppFont.f(10, isToday ? .semibold : .regular))
                                    }
                                }
                            }
                            .foregroundStyle(isToday ? Color.accentColor : .secondary)
                            .padding(.vertical, 3)
                            .frame(maxWidth: .infinity)
                            .background(
                                isToday ? Color.accentColor.opacity(scheme == .dark ? 0.18 : 0.10) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                        }
                    }
                    ForEach(Array(periods.enumerated()), id: \.offset) { pIdx, p in
                        let maxInRow = (1...7).map { d in
                            courses.filter {
                                $0.day == d && $0.period == pIdx && (week == 0 || $0.weekSet.contains(week))
                            }.count
                        }.max() ?? 1
                        let rowH = maxInRow > 1 ? CGFloat(maxInRow) * 86 : Self.rowHeight
                        GridRow {
                            VStack(alignment: .trailing, spacing: 1) {
                                Text(p.name).font(AppFont.f(12, .semibold))
                                Text(p.time).font(AppFont.f(9)).foregroundStyle(.secondary)
                            }
                            .frame(width: 62, alignment: .trailing)

                            ForEach(1...7, id: \.self) { d in
                                cell(day: d, period: pIdx)
                            }
                        }
                        .frame(height: rowH)
                    }
                }
                .frame(minWidth: max(geo.size.width, minGridWidth), alignment: .topLeading)
                .padding(.bottom, 6)
            }
        }
    }

    private func cell(day: Int, period: Int) -> some View {
        let isToday = highlightTodayColumn && day == todayWeekday
        let items = courses.filter {
            $0.day == day && $0.period == period && (week == 0 || $0.weekSet.contains(week))
        }
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(items) { c in
                Button {
                    inspectedCourse = c
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.name)
                            .font(AppFont.f(11, .semibold))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                        if !c.shortClasses.isEmpty {
                            Text(c.shortClasses)
                                .font(AppFont.f(10, .medium))
                                .foregroundStyle(.primary.opacity(0.85))
                                .lineLimit(1)
                        }
                        if !c.weeks.isEmpty {
                            Text(c.weeks).font(AppFont.f(9)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if !c.room.isEmpty {
                            Text(c.room.replacingOccurrences(of: "\\[[^\\]]*\\]节?$",
                                                             with: "", options: .regularExpression))
                                .font(AppFont.f(9)).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .background(Palette.bg(index: colorIndex[c.name] ?? 0, dark: scheme == .dark),
                                in: RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
                .popover(isPresented: Binding(
                    get: { inspectedCourse?.id == c.id },
                    set: { if !$0 { inspectedCourse = nil } }
                ), arrowEdge: .trailing) {
                    courseDetail(c)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .clipped()
        .background(
            (isToday
             ? Color.accentColor.opacity(scheme == .dark ? 0.09 : 0.05)
             : Color(nsColor: .controlBackgroundColor).opacity(0.55)),
            in: RoundedRectangle(cornerRadius: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isToday ? Color.accentColor.opacity(0.32) : Color.primary.opacity(0.08),
                        lineWidth: isToday ? 1 : 0.8)
        )
        .frame(minWidth: Self.minCellWidth)
    }

    private func courseDetail(_ c: KBCourse) -> some View {
        let dayName = days[safe: c.day - 1] ?? "星期\(c.day)"
        let p = periods[safe: c.period]
        let periodLabel = [p?.name, p?.time].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
        return VStack(alignment: .leading, spacing: 6) {
            Text(c.name)
                .font(AppFont.f(14, .bold))
            Text("\(dayName) · \(periodLabel)")
                .font(AppFont.f(11))
                .foregroundStyle(.secondary)
            Divider()
            if !c.classes.isEmpty {
                Label(c.classes, systemImage: "person.3")
                    .font(AppFont.f(12, .medium))
            }
            if !c.weeks.isEmpty {
                Label(c.weeks, systemImage: "calendar")
                    .font(AppFont.f(12))
            }
            if !c.room.isEmpty {
                Label(c.room, systemImage: "mappin.and.ellipse")
                    .font(AppFont.f(12))
            }
            if !c.extra.isEmpty {
                Label(c.extra, systemImage: "info.circle")
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(width: 260, alignment: .leading)
    }
}
