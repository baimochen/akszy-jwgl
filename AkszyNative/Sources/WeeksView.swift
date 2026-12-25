import SwiftUI

/// 教学周历：月份分组 + 学期进度 KPI + 本周/今天视觉强调 + 响应式宽度无空洞
struct WeeksView: View {
    var onOpenWeb: ((String) -> Void)? = nil

    @State private var weeks: [(Int, [Date?], String)] = []
    @State private var semesters: [(String, String)] = []
    @State private var selectedSemester = ""
    @State private var loading = true
    @State private var error: String?
    @State private var term = ""

    private static let dayNumFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "d"
        return f
    }()

    private static let rangeFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "M/d"
        return f
    }()

    private static let todayHeroFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f
    }()

    private var today: Date { Date() }

    private var currentWeek: Int? {
        let cal = Calendar.current
        return weeks.first { _, dates, _ in
            dates.contains { d in
                guard let d else { return false }
                return cal.isDate(d, inSameDayAs: today)
            }
        }?.0
    }

    private var hasAnyNote: Bool {
        weeks.contains { !$0.2.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    private var semesterStartDate: Date? {
        weeks.first?.1.compactMap { $0 }.first
    }

    private var semesterEndDate: Date? {
        weeks.last?.1.compactMap { $0 }.last
    }

    private var remainingDays: Int? {
        guard let end = semesterEndDate else { return nil }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: today), to: cal.startOfDay(for: end)).day ?? 0
        return max(0, days)
    }

    private var progressRatio: Double {
        guard let cw = currentWeek, !weeks.isEmpty else { return 0 }
        return min(1.0, max(0.0, Double(cw) / Double(weeks.count)))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerBar

            if loading {
                Spacer()
                ProgressView("正在加载教学周历…").frame(maxWidth: .infinity)
                Spacer()
            } else if let e = error {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "calendar.badge.exclamationmark")
                        .font(AppFont.f(30))
                        .foregroundStyle(.orange)
                    Text(e).font(AppFont.f(12.5)).foregroundStyle(.secondary)
                    Button("重试") { Task { await load(semester: selectedSemester) } }
                        .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollViewReader { proxy in
                    VStack(alignment: .leading, spacing: 12) {
                        summaryKPIStrip(proxy: proxy)
                            .padding(.horizontal, 20)

                        #if os(iOS)
                        mobileWeeksList
                            .padding(.horizontal, 14)
                            .padding(.bottom, 22)
                        #else
                        ScrollView {
                            calendarCard
                                .padding(.horizontal, 20)
                                .padding(.bottom, 22)
                        }
                        #endif
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .task { if weeks.isEmpty { await load() } }
    }

    private var headerBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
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
    }

    private var titleCluster: some View {
        HStack(spacing: 10) {
            Image(systemName: "calendar.badge.clock")
                .font(AppFont.f(15, .semibold))
                .foregroundStyle(Color.accentColor)
                .frame(width: 32, height: 32)
                .background(Color.accentColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text("教学周历").font(AppFont.f(19, .bold))
                Text(term.isEmpty ? "学年学期日历总览" : term)
                    .font(AppFont.f(11))
                    .foregroundStyle(.secondary)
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
                .onChange(of: selectedSemester) { _, v in
                    Task { await load(semester: v) }
                }
            }
            if let onOpenWeb {
                Button { onOpenWeb("/jxzl/jxzl_query") } label: {
                    Label("网页模式", systemImage: "globe")
                }
                .buttonStyle(.bordered)
            }
            Button { Task { await load(semester: selectedSemester) } } label: {
                Label("刷新", systemImage: "arrow.clockwise")
            }
            .buttonStyle(.bordered)
            .disabled(loading)
        }
    }

    private func summaryKPIStrip(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            #if os(iOS)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                kpiTile(
                    icon: "sparkles",
                    title: "当前周次",
                    value: currentWeek.map { "第 \($0) 周" } ?? "不在学期内",
                    tint: .accentColor
                )
                kpiTile(
                    icon: "calendar",
                    title: "今天",
                    value: Self.todayHeroFmt.string(from: today),
                    tint: .teal
                )
                kpiTile(
                    icon: "list.number",
                    title: "学期总周数",
                    value: "\(weeks.count) 周",
                    tint: .indigo
                )
                if let rem = remainingDays, currentWeek != nil {
                    kpiTile(
                        icon: "hourglass.bottomhalf.filled",
                        title: "距本学期结束",
                        value: rem == 0 ? "最后一天" : "\(rem) 天",
                        tint: rem <= 14 ? .orange : .green
                    )
                }
            }
            if let cw = currentWeek {
                Button {
                    withAnimation(.easeInOut(duration: 0.25)) {
                        proxy.scrollTo(cw, anchor: .center)
                    }
                } label: {
                    Label("回到本周（第 \(cw) 周）", systemImage: "scope")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            #else
            HStack(spacing: 12) {
                kpiTile(
                    icon: "sparkles",
                    title: "当前周次",
                    value: currentWeek.map { "第 \($0) 周" } ?? "不在学期内",
                    tint: .accentColor
                )
                kpiTile(
                    icon: "calendar",
                    title: "今天",
                    value: Self.todayHeroFmt.string(from: today),
                    tint: .teal
                )
                kpiTile(
                    icon: "list.number",
                    title: "学期总周数",
                    value: "\(weeks.count) 周",
                    tint: .indigo
                )
                if let rem = remainingDays, currentWeek != nil {
                    kpiTile(
                        icon: "hourglass.bottomhalf.filled",
                        title: "距本学期结束",
                        value: rem == 0 ? "最后一天" : "\(rem) 天",
                        tint: rem <= 14 ? .orange : .green
                    )
                }
                if let cw = currentWeek {
                    Button {
                        withAnimation(.easeInOut(duration: 0.25)) {
                            proxy.scrollTo(cw, anchor: .center)
                        }
                    } label: {
                        Label("回到本周", systemImage: "scope")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            #endif

            if currentWeek != nil, let start = semesterStartDate, let end = semesterEndDate {
                VStack(alignment: .leading, spacing: 5) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(Color.primary.opacity(0.08))
                                .frame(height: 6)
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [Color.accentColor.opacity(0.8), Color.teal],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(12, geo.size.width * progressRatio), height: 6)
                        }
                    }
                    .frame(height: 6)

                    HStack {
                        Text("\(Self.rangeFmt.string(from: start)) 开学")
                            .font(AppFont.f(10.5)).foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "学期进度 %.0f%%", progressRatio * 100))
                            .font(AppFont.f(10.5, .semibold)).foregroundStyle(Color.accentColor)
                        Spacer()
                        Text("\(Self.rangeFmt.string(from: end)) 结课")
                            .font(AppFont.f(10.5)).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .padding(14)
        .background(PlatformColor.cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
    }

    private func kpiTile(icon: String, title: String, value: String, tint: Color) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(AppFont.f(13, .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(AppFont.f(10.5)).foregroundStyle(.secondary)
                Text(value).font(AppFont.f(13, .semibold)).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    #if os(iOS)
    private var mobileWeeksList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(Array(weeks.enumerated()), id: \.element.0) { idx, w in
                    let isCurrent = (w.0 == currentWeek)
                    let prevMonth = idx > 0 ? primaryMonth(of: weeks[idx - 1].1) : nil
                    let thisMonth = primaryMonth(of: w.1)
                    let showMonthHeader = (thisMonth != nil && thisMonth != prevMonth)
                    let validDates = w.1.compactMap { $0 }
                    let rangeText: String = {
                        guard let first = validDates.first, let last = validDates.last else { return "" }
                        return "\(Self.rangeFmt.string(from: first)) – \(Self.rangeFmt.string(from: last))"
                    }()

                    if showMonthHeader, let m = thisMonth {
                        HStack {
                            Text("\(m) 月")
                                .font(AppFont.f(12, .bold))
                                .foregroundStyle(monthColor(m))
                                .padding(.horizontal, 9)
                                .padding(.vertical, 3)
                                .background(monthColor(m).opacity(0.14), in: Capsule())
                            Spacer()
                        }
                        .padding(.top, idx == 0 ? 0 : 4)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text("第 \(w.0) 周")
                                .font(AppFont.f(13, isCurrent ? .bold : .semibold))
                                .foregroundStyle(isCurrent ? Color.accentColor : .primary)
                            if isCurrent {
                                Text("本周")
                                    .font(AppFont.f(9.5, .bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Color.accentColor, in: Capsule())
                            }
                            Spacer()
                            Text(rangeText)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(isCurrent ? Color.accentColor : .secondary)
                        }

                        HStack(spacing: 4) {
                            ForEach(Array(w.1.enumerated()), id: \.offset) { dayIdx, date in
                                VStack(spacing: 3) {
                                    Text(["一", "二", "三", "四", "五", "六", "日"][dayIdx])
                                        .font(AppFont.f(9.5, .medium))
                                        .foregroundStyle(dayIdx >= 5 ? Color.orange.opacity(0.85) : .secondary)
                                    dayCell(date, isWeekend: dayIdx >= 5, inCurrentWeek: isCurrent)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }

                        if !w.2.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            Text(w.2)
                                .font(AppFont.f(11))
                                .foregroundStyle(.orange)
                        }
                    }
                    .padding(12)
                    .background(
                        isCurrent ? Color.accentColor.opacity(0.10) : PlatformColor.cardBg.opacity(0.75),
                        in: RoundedRectangle(cornerRadius: 12)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isCurrent ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08), lineWidth: isCurrent ? 1.2 : 0.7)
                    )
                    .id(w.0)
                }
            }
        }
    }
    #endif

    private var calendarCard: some View {
        VStack(spacing: 0) {
            // 星期表头
            HStack(spacing: 6) {
                Text("月份")
                    .frame(width: 48, alignment: .center)
                Text("周次")
                    .frame(width: 68, alignment: .leading)
                ForEach(Array(["一", "二", "三", "四", "五", "六", "日"].enumerated()), id: \.offset) { idx, d in
                    Text("周\(d)")
                        .foregroundStyle(idx >= 5 ? Color.orange.opacity(0.85) : Color.secondary)
                        .frame(maxWidth: .infinity)
                }
                Text("日期区间")
                    .frame(width: 92, alignment: .trailing)
                if hasAnyNote {
                    Text("备注")
                        .frame(width: 110, alignment: .leading)
                }
            }
            .font(AppFont.f(11, .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Color.primary.opacity(0.04))

            Divider().opacity(0.6)

            ForEach(Array(weeks.enumerated()), id: \.element.0) { idx, w in
                let isCurrent = (w.0 == currentWeek)
                let prevMonth = idx > 0 ? primaryMonth(of: weeks[idx - 1].1) : nil
                let thisMonth = primaryMonth(of: w.1)
                let showMonthBadge = (thisMonth != nil && thisMonth != prevMonth)

                weekRow(w, isCurrent: isCurrent, month: showMonthBadge ? thisMonth : nil)
                    .id(w.0)

                if idx < weeks.count - 1 {
                    Divider().opacity(0.28).padding(.horizontal, 12)
                }
            }
        }
        .background(PlatformColor.cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private func weekRow(_ w: (Int, [Date?], String), isCurrent: Bool, month: Int?) -> some View {
        let validDates = w.1.compactMap { $0 }
        let rangeText: String = {
            guard let first = validDates.first, let last = validDates.last else { return "" }
            return "\(Self.rangeFmt.string(from: first)) – \(Self.rangeFmt.string(from: last))"
        }()

        return HStack(spacing: 6) {
            // 月份标签列
            Group {
                if let month {
                    Text("\(month)月")
                        .font(AppFont.f(10.5, .bold))
                        .foregroundStyle(monthColor(month))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(monthColor(month).opacity(0.14), in: Capsule())
                } else {
                    Text("")
                }
            }
            .frame(width: 48, alignment: .center)

            // 周次标签列
            HStack(spacing: 4) {
                Text("第 \(w.0) 周")
                    .font(AppFont.f(12, isCurrent ? .bold : .medium))
                    .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                if isCurrent {
                    Text("本周")
                        .font(AppFont.f(9, .bold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.accentColor, in: Capsule())
                }
            }
            .frame(width: 68, alignment: .leading)

            // 七天格
            ForEach(Array(w.1.enumerated()), id: \.offset) { dayIdx, date in
                dayCell(date, isWeekend: dayIdx >= 5, inCurrentWeek: isCurrent)
                    .frame(maxWidth: .infinity)
            }

            // 日期区间
            Text(rangeText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(isCurrent ? Color.accentColor : Color.secondary)
                .frame(width: 92, alignment: .trailing)

            if hasAnyNote {
                Text(w.2)
                    .font(AppFont.f(10.5))
                    .foregroundStyle(.orange)
                    .lineLimit(1)
                    .frame(width: 110, alignment: .leading)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, isCurrent ? 8 : 6)
        .background(isCurrent ? Color.accentColor.opacity(0.10) : Color.clear)
        .overlay(alignment: .leading) {
            if isCurrent {
                Rectangle()
                    .fill(Color.accentColor)
                    .frame(width: 3)
            }
        }
    }

    private func dayCell(_ date: Date?, isWeekend: Bool, inCurrentWeek: Bool) -> some View {
        let cal = Calendar.current
        guard let date else {
            return AnyView(Text("–").font(AppFont.f(11)).foregroundStyle(.tertiary).padding(.vertical, 6))
        }
        let isToday = cal.isDate(date, inSameDayAs: today)
        let isPast = cal.startOfDay(for: date) < cal.startOfDay(for: today)
        let dayNum = cal.component(.day, from: date)
        let monthNum = cal.component(.month, from: date)
        let isFirstOfMonth = (dayNum == 1)

        return AnyView(
            VStack(spacing: 1) {
                if isFirstOfMonth && !isToday {
                    Text("\(monthNum)月")
                        .font(AppFont.f(8.5, .bold))
                        .foregroundStyle(monthColor(monthNum))
                }
                Text(Self.dayNumFmt.string(from: date))
                    .font(AppFont.f(isFirstOfMonth && !isToday ? 11 : 12.5, (isToday || inCurrentWeek || isFirstOfMonth) ? .semibold : .regular))
                    .foregroundStyle(
                        isToday ? .white :
                            (inCurrentWeek ? .primary :
                                (isWeekend ? Color.orange.opacity(isPast ? 0.45 : 0.8) :
                                    (isPast ? Color.secondary.opacity(0.75) : .primary)))
                    )
            }
            .frame(maxWidth: .infinity, minHeight: 30)
            .background {
                if isToday {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.accentColor)
                        .shadow(color: Color.accentColor.opacity(0.35), radius: 4, y: 1)
                } else if isFirstOfMonth {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(monthColor(monthNum).opacity(0.10))
                } else if isWeekend {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.orange.opacity(inCurrentWeek ? 0.08 : 0.04))
                } else {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.clear)
                }
            }
        )
    }

    private func primaryMonth(of dates: [Date?]) -> Int? {
        guard let d = dates.compactMap({ $0 }).first else { return nil }
        return Calendar.current.component(.month, from: d)
    }

    private func monthColor(_ m: Int) -> Color {
        let palette: [Color] = [.indigo, .blue, .teal, .green, .orange, .pink, .purple, .cyan]
        return palette[abs(m) % palette.count]
    }

    func load(semester: String? = nil) async {
        loading = true
        error = nil
        do {
            let query = (semester?.isEmpty == false) ? ["xnxqh": semester!] : nil
            let html = try await Net.get("/jsxsd/jxzl/jxzl_query", query: query)
            if semesters.isEmpty {
                let sems = TimetableParse.semesters(html, selectName: "xnxqh")
                if !sems.isEmpty {
                    semesters = sems
                    if selectedSemester.isEmpty { selectedSemester = sems.first?.0 ?? "" }
                }
            }
            weeks = TimetableParse.parseWeeks(html)
            if let m = try? NSRegularExpression(pattern: "(\\d{4}-\\d{4})\\s*学年\\s*第\\s*(\\d)\\s*学期") {
                let flat = html.replacingOccurrences(of: "&nbsp;", with: " ")
                let ns = flat as NSString
                if let r = m.firstMatch(in: flat, range: NSRange(location: 0, length: ns.length)) {
                    term = "\(ns.substring(with: r.range(at: 1))) 学年 第 \(ns.substring(with: r.range(at: 2))) 学期"
                }
            }
            diag("周历：\(weeks.count) 周")
        } catch {
            self.error = "加载失败：\(error.localizedDescription)"
        }
        loading = false
    }
}
