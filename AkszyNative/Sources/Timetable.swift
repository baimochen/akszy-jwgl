import SwiftUI
import Foundation

enum LookupKind: String, CaseIterable {
    case teacher = "教师"
    case klass = "班级"
    case classroom = "教室"
    case course = "课程"
}

struct KBCourse: Identifiable {
    let id = UUID()
    let day: Int          // 1...7
    let period: Int       // 0...4
    let name: String
    let weeks: String
    let room: String
    var classes: String = ""
    var extra: String = ""
    var weekSet: Set<Int> { TimetableParse.weeks(weeks) }

    /// 去掉末尾 `:人数`（如 `网络26301班:42` -> `网络26301班`），适合紧凑展示与日历标题
    var shortClasses: String {
        guard !classes.isEmpty else { return "" }
        return classes
            .components(separatedBy: CharacterSet(charactersIn: ",，、"))
            .map {
                $0.trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: "[:：]\\s*\\d+\\s*$", with: "", options: .regularExpression)
            }
            .filter { !$0.isEmpty }
            .joined(separator: "、")
    }

    var calendarTitle: String {
        shortClasses.isEmpty ? name : "\(name)（\(shortClasses)）"
    }

    func calendarNotes(weekNum: Int? = nil) -> String {
        var lines: [String] = []
        if !classes.isEmpty { lines.append("班级：\(classes)") }
        if !weeks.isEmpty {
            let wk = weekNum.map { "\(weeks)（第 \($0) 周）" } ?? weeks
            lines.append("周次：\(wk)")
        }
        if !extra.isEmpty { lines.append("备注：\(extra)") }
        return lines.joined(separator: "\n")
    }
}

struct KBTable {
    var days: [String] = []
    var periods: [(String, String)] = []      // (节次名, 时间)
    var courses: [KBCourse] = []
}

enum TimetableParse {
    static let defaultPeriods: [(String, String)] = [
        ("一二节", "10:00-11:40"),
        ("三四节", "12:00-13:40"),
        ("五六节", "16:00-17:40"),
        ("七八节", "17:50-19:30"),
        ("九十节", "20:30-22:30"),
    ]

    static func nsregex(_ pattern: String, _ text: String,
                        options: NSRegularExpression.Options = [.dotMatchesLineSeparators])
    -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: options) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i))
            }
        }
    }

    static func strip(_ s: String) -> String {
        HTMLTable.strip(s)
    }

    private static let weekRangeRegex = try? NSRegularExpression(pattern: "(\\d+)\\s*(?:-\\s*(\\d+))?")

    static func weeks(_ s: String) -> Set<Int> {
        var out = Set<Int>()
        guard let re = weekRangeRegex else { return out }
        let onlyOdd = s.contains("单")
        let onlyEven = s.contains("双")
        let ns = s as NSString
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let lo = Int(ns.substring(with: m.range(at: 1))) ?? 0
            let rawHi = m.range(at: 2).location == NSNotFound
                ? lo : (Int(ns.substring(with: m.range(at: 2))) ?? lo)
            guard lo > 0, lo <= 60 else { continue }
            let hi = min(max(lo, rawHi), 60)
            for w in lo...hi {
                if onlyOdd && w % 2 == 0 { continue }
                if onlyEven && w % 2 == 1 { continue }
                out.insert(w)
            }
        }
        return out
    }

    /// 解析 /jsxsd/jskb/jskb_list.do 里的 <table id="kbtable">
    static func parse(_ html: String) -> KBTable {
        var t = KBTable()
        guard let start = html.range(of: "id=\"kbtable\"") else { return t }
        let rest = String(html[start.upperBound...])
        guard let end = rest.range(of: "</table>") else { return t }
        let seg = String(rest[..<end.lowerBound])

        let rows = nsregex("<tr[^>]*>([\\s\\S]*?)</tr>", seg).map { $0[1] }
        guard rows.count > 1 else { return t }

        t.days = nsregex("<th[^>]*>([\\s\\S]*?)</th>", rows[0]).map { strip($0[1]) }
            .filter { $0.contains("星期") }
        if t.days.isEmpty { t.days = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"] }

        for row in rows.dropFirst() {
            guard let h = nsregex("<th[^>]*>([\\s\\S]*?)</th>", row).first else { continue }
            let label = strip(h[1])
            guard label.contains("节") else { continue }
            let parts = label.split(separator: " ", maxSplits: 1)
            let name = String(parts.first ?? "")
            let time = parts.count > 1 ? String(parts.dropFirst().joined(separator: " ")) : ""
            let pIndex = t.periods.count
            t.periods.append((name, time))

            let cells = nsregex("<td[^>]*>([\\s\\S]*?)</td>", row).map { $0[1] }
            for (d, cell) in cells.prefix(7).enumerated() {
                for course in parseCell(cell, day: d + 1, period: pIndex) {
                    t.courses.append(course)
                }
            }
        }
        return t
    }

    static func parseCell(_ cell: String, day: Int, period: Int) -> [KBCourse] {
        // 单元格内含可见的 kbcontent1 与 2~3 个隐藏的 kbcontent（其中 -4 最全，带班级/考核/人数/学时）
        let fullBlocks = nsregex("<div[^>]*class=\"kbcontent\"[^>]*>([\\s\\S]*?)</div>", cell)
        let candidates = fullBlocks.isEmpty
            ? nsregex("<div[^>]*class=\"kbcontent1\"[^>]*>([\\s\\S]*?)</div>", cell)
            : fullBlocks
        // 优先取信息最完整的一个 block（字符最多、含班级/总学时等）
        let sortedBlocks = candidates.sorted { strip($0[1]).count > strip($1[1]).count }
        guard let winningBlock = sortedBlocks.first(where: { !strip($0[1]).isEmpty }) else {
            return []
        }

        var out: [KBCourse] = []
        var seen = Set<String>()
        let normalized = winningBlock[1].replacingOccurrences(of: "-{6,}", with: "\u{1}", options: .regularExpression)

        for chunk in normalized.components(separatedBy: "\u{1}") {
            let raw = chunk
                .replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            let text = HTMLTable.decodeEntities(raw)
            let lines = text.components(separatedBy: "\n")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
            guard let name = lines.first, !name.isEmpty else { continue }

            var weeks = "", room = ""
            var classParts: [String] = []
            var extraParts: [String] = []

            let isClassLine: (String) -> Bool = { ln in
                ln.contains("班") && !ln.hasPrefix("上课人数") && !ln.hasPrefix("总学时")
            }
            let isMetaLine: (String) -> Bool = { ln in
                ln == "考试" || ln == "考查" || ln == "考试/考查"
                    || ln.hasPrefix("上课人数") || ln.hasPrefix("总学时") || ln.hasPrefix("学时")
            }

            if let wi = lines.firstIndex(where: { $0.contains("周") }) {
                weeks = lines[wi]
                var roomIdx: Int? = nil
                if wi + 1 < lines.count {
                    let cand = lines[wi + 1]
                    if !isClassLine(cand) && !isMetaLine(cand) {
                        room = cand
                        roomIdx = wi + 1
                    }
                }
                for (idx, ln) in lines.enumerated() where idx != 0 && idx != wi && idx != roomIdx {
                    if isClassLine(ln) {
                        classParts.append(ln)
                    } else {
                        extraParts.append(ln)
                    }
                }
            } else {
                for ln in lines.dropFirst() {
                    if isClassLine(ln) {
                        classParts.append(ln)
                    } else {
                        extraParts.append(ln)
                    }
                }
            }

            let classes = classParts.joined(separator: "、")
            let key = "\(day)|\(period)|\(name)|\(weeks)|\(classes)"
            if seen.contains(key) { continue }
            seen.insert(key)
            out.append(KBCourse(day: day, period: period, name: name,
                                weeks: weeks, room: room,
                                classes: classes,
                                extra: extraParts.joined(separator: " · ")))
        }
        return out
    }

    /// 查课表那种「全校总表」：一行 = 一个人/班级，后面 35 个格子（按天优先）
    static func parseTeacherIfr(_ html: String) -> KBTable {
        var t = KBTable()
        guard let start = html.range(of: "id=\"kbtable\"") else { return t }
        let rest = String(html[start.upperBound...])
        guard let end = rest.range(of: "</table>") else { return t }
        let seg = String(rest[..<end.lowerBound])

        t.days = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
        t.periods = defaultPeriods

        let rows = nsregex("<tr[^>]*>([\\s\\S]*?)</tr>", seg).map { $0[1] }
        for row in rows {
            let cells = nsregex("<td[^>]*>([\\s\\S]*?)</td>", row).map { $0[1] }
            guard cells.count >= 36 else { continue }
            for idx in 0..<35 {
                let day = idx / 5 + 1
                let period = idx % 5
                for c in parseCell(cells[idx + 1], day: day, period: period) {
                    t.courses.append(c)
                }
            }
        }
        return t
    }

    /// 解析页面里的学年学期下拉（xnxqh / xnxqid）
    static func semesters(_ html: String, selectName: String = "xnxqh") -> [(String, String)] {
        guard let block = nsregex("<select[^>]*name=[\"']\(selectName)[\"'][^>]*>([\\s\\S]*?)</select>", html).first,
              block.count > 1 else { return [] }
        var out: [(String, String)] = []
        for opt in nsregex("<option[^>]*value=[\"']([^\"']*)[\"'][^>]*>([^<]*)", block[1]) {
            let val = opt[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let label = strip(opt[2])
            if !val.isEmpty, !label.isEmpty, !label.contains("请选择") {
                out.append((val, label))
            }
        }
        return out
    }

    /// 教学周历：[(周次, 7 个日期, 备注)]
    static func parseWeeks(_ html: String) -> [(Int, [Date?], String)] {
        var out: [(Int, [Date?], String)] = []
        let rows = nsregex("<tr[^>]*>([\\s\\S]*?)</tr>", html).map { $0[1] }
        let cal = Calendar.current
        for row in rows {
            let dates = nsregex("title='(\\d{4})年(\\d{1,2})月(\\d{1,2})'", row).compactMap { f -> Date? in
                guard f.count >= 4, let y = Int(f[1]), let m = Int(f[2]), let d = Int(f[3]) else { return nil }
                return cal.date(from: DateComponents(year: y, month: m, day: d))
            }
            guard dates.count >= 7 else { continue }
            guard let numMatch = nsregex("<td[^>]*>\\s*(\\d{1,2})\\s*</td>", row).first,
                  let num = Int(numMatch[1].trimmingCharacters(in: .whitespaces)) else { continue }
            let note = nsregex("<textarea[^>]*>([\\s\\S]*?)</textarea>", row).first?[1]
                .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            out.append((num, Array(dates.prefix(7)), strip(note)))
        }
        return out.sorted { $0.0 < $1.0 }
    }

    /// 教学周历：第 1 周周一
    static func week1(_ html: String) -> Date? {
        if let m = nsregex("<td>\\s*1\\s*</td>\\s*<td[^>]*title='(\\d{4})年(\\d{1,2})月(\\d{1,2})'", html).first,
           m.count >= 4,
           let y = Int(m[1]), let mo = Int(m[2]), let d = Int(m[3]) {
            return Calendar.current.date(from: DateComponents(year: y, month: mo, day: d))
        }
        let hits = nsregex("title='(\\d{4})年(\\d{1,2})月(\\d{1,2})'", html)
        guard let f = hits.first, f.count >= 4 else { return nil }
        var c = DateComponents()
        c.year = Int(f[1]); c.month = Int(f[2]); c.day = Int(f[3])
        return Calendar.current.date(from: c)
    }
}
