import SwiftUI

/// 教学周历：一周一行，今天那格高亮，当前周整行强调
struct WeeksView: View {
    @State private var weeks: [(Int, [Date?], String)] = []
    @State private var loading = true
    @State private var error: String?
    @State private var term = ""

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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("教学周历").font(AppFont.f(20, .bold))
                if !term.isEmpty {
                    Text(term).font(AppFont.f(11)).foregroundStyle(.secondary)
                }
                Spacer()
                Button { Task { await load() } } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                }.buttonStyle(.bordered)
            }
            .padding(.horizontal, 20)
            .padding(.top, 16)

            if loading {
                Spacer(); ProgressView("正在加载…").frame(maxWidth: .infinity); Spacer()
            } else if let e = error {
                Spacer()
                Text(e).font(AppFont.f(12)).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                GeometryReader { geo in
                    ScrollView([.vertical, .horizontal]) {
                        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                            GridRow {
                                Text("周次").font(AppFont.f(11, .semibold))
                                    .foregroundStyle(.secondary).frame(width: 62)
                                ForEach(["周一", "周二", "周三", "周四", "周五", "周六", "周日"], id: \.self) { d in
                                    Text(d).font(AppFont.f(11, .semibold))
                                        .foregroundStyle(.secondary).frame(minWidth: 52, maxWidth: .infinity)
                                }
                                Text("备注").font(AppFont.f(11, .semibold))
                                    .foregroundStyle(.secondary).frame(width: 120, alignment: .leading)
                            }
                            ForEach(weeks, id: \.0) { w in
                                GridRow {
                                    Text("第 \(w.0) 周")
                                        .font(AppFont.f(11, w.0 == currentWeek ? .bold : .regular))
                                        .frame(width: 62)
                                    ForEach(Array(w.1.enumerated()), id: \.offset) { _, date in
                                        dayCell(date, inCurrentWeek: w.0 == currentWeek)
                                            .frame(minWidth: 52)
                                    }
                                    Text(w.2)
                                        .font(AppFont.f(10))
                                        .foregroundStyle(.tertiary)
                                        .frame(width: 120, alignment: .leading)
                                        .lineLimit(1)
                                }
                                .background(w.0 == currentWeek ? Color.accentColor.opacity(0.10) : Color.clear)
                            }
                        }
                        .frame(minWidth: max(geo.size.width - 40, 620), alignment: .topLeading)
                        .padding(.horizontal, 20)
                        .padding(.bottom, 18)
                    }
                }
            }
        }
        .task { if weeks.isEmpty { await load() } }
    }

    private func dayCell(_ date: Date?, inCurrentWeek: Bool) -> some View {
        let cal = Calendar.current
        let isToday = date.map { cal.isDate($0, inSameDayAs: today) } ?? false
        let fmt = DateFormatter()
        fmt.dateFormat = "MM-dd"
        return Text(date.map { fmt.string(from: $0) } ?? "-")
            .font(AppFont.f(11, isToday ? .bold : .regular))
            .foregroundStyle(isToday ? Color.white : (inCurrentWeek ? Palette.text : .secondary))
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(isToday ? Color.accentColor : Color(nsColor: .controlBackgroundColor).opacity(0.6),
                        in: RoundedRectangle(cornerRadius: 6))
    }

    func load() async {
        loading = true
        error = nil
        do {
            let html = try await Net.get("/jsxsd/jxzl/jxzl_query")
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
