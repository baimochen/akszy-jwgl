import Foundation
#if os(macOS)
import AppKit
#endif

/// 导出成 JSON / CSV（都包含每一周的完整信息）
enum Export {
    static func json(_ table: KBTable) -> String {
        var arr: [[String: Any]] = []
        for c in table.courses {
            arr.append([
                "day": c.day,
                "dayName": table.days[safe: c.day - 1] ?? "星期\(c.day)",
                "period": table.periods[safe: c.period]?.0 ?? "",
                "time": table.periods[safe: c.period]?.1 ?? "",
                "course": c.name,
                "classes": c.classes,
                "weeks": c.weeks,
                "weeksArray": c.weekSet.sorted(),
                "room": c.room,
                "extra": c.extra,
            ])
        }
        let data = try? JSONSerialization.data(withJSONObject: arr,
                                               options: [.prettyPrinted, .withoutEscapingSlashes])
        return data.flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
    }

    static func csv(_ table: KBTable) -> String {
        var lines = ["星期,节次,时间,课程,班级,周次,教室,备注"]
        for c in table.courses {
            let name = c.name.replacingOccurrences(of: "\"", with: "\"\"")
            let classes = c.classes.replacingOccurrences(of: "\"", with: "\"\"")
            let room = c.room.replacingOccurrences(of: "\"", with: "\"\"")
            let extra = c.extra.replacingOccurrences(of: "\"", with: "\"\"")
            lines.append([
                table.days[safe: c.day - 1] ?? "星期\(c.day)",
                table.periods[safe: c.period]?.0 ?? "",
                table.periods[safe: c.period]?.1 ?? "",
                "\"\(name)\"",
                "\"\(classes)\"",
                c.weeks,
                "\"\(room)\"",
                "\"\(extra)\"",
            ].joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\r\n")   // 带 BOM，Excel 打开不乱码
    }

    static func save(_ text: String, suggested: String) -> URL? {
        #if os(macOS)
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggested
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return nil }
        try? text.write(to: url, atomically: true, encoding: .utf8)
        return url
        #else
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(suggested)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            Task { @MainActor in
                PlatformActions.presentShareSheet(url)
            }
        } catch { }
        return nil
        #endif
    }
}

