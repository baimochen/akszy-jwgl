import Foundation

/// 把课表导成 .ics（每次课一个事件，直接双击导入日历）
enum ICS {
    static func make(table: KBTable, week1: Date) -> String {
        var out = [
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//akszy-native//CN",
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH",
            "X-WR-CALNAME:教师课表",
            "X-WR-TIMEZONE:Asia/Shanghai",
        ]
        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: "-", with: "")
            .replacingOccurrences(of: ":", with: "")
        let cal = Calendar.current
        let fmt = DateFormatter()
        fmt.dateFormat = "yyyyMMdd'T'HHmmss"
        fmt.timeZone = cal.timeZone

        for c in table.courses {
            guard let (sh, sm, eh, em) = times(table.periods[safe: c.period]?.1 ?? "") else { continue }
            for w in c.weekSet.sorted() {
                guard let day = cal.date(byAdding: .day,
                                         value: (w - 1) * 7 + (c.day - 1), to: week1) else { continue }
                var comps = cal.dateComponents([.year, .month, .day], from: day)
                comps.hour = sh; comps.minute = sm
                guard let start = cal.date(from: comps) else { continue }
                comps.hour = eh; comps.minute = em
                guard let end = cal.date(from: comps) else { continue }

                let stableKey = "\(c.name)|\(c.classes)|\(c.room)|\(w)|\(c.day)|\(c.period)"
                let uid = "\(stableHash(stableKey))-\(Int(start.timeIntervalSince1970))@akszy"
                out += [
                    "BEGIN:VEVENT",
                    "UID:\(uid)",
                    "DTSTAMP:\(stamp)",
                    "DTSTART;TZID=Asia/Shanghai:\(fmt.string(from: start))",
                    "DTEND;TZID=Asia/Shanghai:\(fmt.string(from: end))",
                    "SUMMARY:\(esc(c.calendarTitle))",
                    "LOCATION:\(esc(c.room))",
                    "DESCRIPTION:\(esc(c.calendarNotes(weekNum: w)))",
                    "END:VEVENT",
                ]
            }
        }
        out.append("END:VCALENDAR")
        return out.joined(separator: "\r\n") + "\r\n"
    }

    private static func stableHash(_ s: String) -> String {
        var hash: UInt64 = 14695981039346656037
        for b in s.utf8 {
            hash ^= UInt64(b)
            hash &*= 1099511628211
        }
        return String(hash, radix: 16)
    }

    private static func esc(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    /// "10:00-11:40" -> (10,0,11,40)
    static func times(_ s: String) -> (Int, Int, Int, Int)? {
        let nums = s.components(separatedBy: CharacterSet.decimalDigits.inverted)
            .compactMap { Int($0) }.filter { $0 >= 0 }
        guard nums.count >= 4 else { return nil }
        return (nums[0], nums[1], nums[2], nums[3])
    }
}

extension Array {
    subscript(safe i: Int) -> Element? { i >= 0 && i < count ? self[i] : nil }
}
