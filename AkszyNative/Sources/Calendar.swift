import Foundation
import EventKit

/// 直接把每次课写进系统日历（不落文件）
enum CalendarWriter {
    static func add(table: KBTable, week1: Date) async -> (Int, String) {
        let store = EKEventStore()
        let granted: Bool
        if #available(macOS 14.0, iOS 17.0, *) {
            granted = (try? await store.requestWriteOnlyAccessToEvents()) ?? false
        } else {
            granted = await withCheckedContinuation { c in
                store.requestAccess(to: .event) { ok, _ in c.resume(returning: ok) }
            }
        }
        guard granted else { return (0, "没有日历权限，去 系统设置 › 隐私与安全性 › 日历 里打开") }

        guard let cal = store.defaultCalendarForNewEvents else {
            return (0, "系统里没有可写的日历")
        }

        let dayFmt = DateFormatter()
        dayFmt.dateFormat = "yyyyMMdd'T'HHmmss"
        let calen = Calendar.current
        var count = 0

        for c in table.courses {
            guard let t = table.periods[safe: c.period]?.1,
                  let (sh, sm, eh, em) = ICS.times(t) else { continue }
            for w in c.weekSet.sorted() {
                guard let day = calen.date(byAdding: .day,
                                           value: (w - 1) * 7 + (c.day - 1), to: week1) else { continue }
                var comps = calen.dateComponents([.year, .month, .day], from: day)
                comps.hour = sh; comps.minute = sm
                guard let start = calen.date(from: comps) else { continue }
                comps.hour = eh; comps.minute = em
                guard let end = calen.date(from: comps) else { continue }

                let e = EKEvent(eventStore: store)
                e.calendar = cal
                e.title = c.calendarTitle
                e.location = c.room
                e.notes = c.calendarNotes(weekNum: w)
                e.startDate = start
                e.endDate = end
                do {
                    try store.save(e, span: .thisEvent, commit: false)
                    count += 1
                } catch { /* 单条失败不影响其它 */ }
            }
        }
        do {
            try store.commit()
        } catch {
            return (count, "写入失败：\(error.localizedDescription)")
        }
        return (count, "已写入 \(count) 个日程到「\(cal.title)」")
    }
}
