import SwiftUI
import AppKit

/// 导出菜单：导入系统日历 / .ics / JSON / CSV（我的课表和查课表共用）
struct ExportMenu: View {
    let table: KBTable
    let week1: Date?
    var onToast: (String) -> Void = { _ in }

    @State private var busy = false

    var body: some View {
        Menu {
            Button {
                Task { await addToCalendar() }
            } label: { Label("导入到日历", systemImage: "calendar.badge.plus") }

            Divider()

            Button { exportICS() } label: { Label("导出 .ics 文件", systemImage: "doc.badge.arrow.up") }
            Button { exportJSON() } label: { Label("导出 JSON", systemImage: "curlybraces") }
            Button { exportCSV() } label: { Label("导出表格 (CSV)", systemImage: "tablecells") }
        } label: {
            if busy {
                ProgressView().controlSize(.small)
            } else {
                Label("导出", systemImage: "square.and.arrow.up")
            }
        }
        .menuStyle(.button)
        .disabled(table.courses.isEmpty || week1 == nil || busy)
    }

    private func addToCalendar() async {
        guard let w1 = week1 else { return }
        busy = true
        let (_, msg) = await CalendarWriter.add(table: table, week1: w1)
        busy = false
        diag("写日历: \(msg)")
        onToast(msg)
    }

    private func exportICS() {
        guard let w1 = week1 else { return }
        if let url = Export.save(ICS.make(table: table, week1: w1), suggested: "课表.ics") {
            onToast("已导出 \(url.lastPathComponent)")
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    private func exportJSON() {
        if let url = Export.save(Export.json(table), suggested: "课表.json") {
            onToast("已导出 \(url.lastPathComponent)")
        }
    }

    private func exportCSV() {
        if let url = Export.save(Export.csv(table), suggested: "课表.csv") {
            onToast("已导出 \(url.lastPathComponent)（Excel 可直接打开）")
        }
    }
}
