import SwiftUI
import AppKit

struct NativeTableView: View {
    let title: String
    let table: HTMLTable
    var showHeader: Bool = true
    var searchable: Bool = true
    var exportable: Bool = true
    var onRefresh: () -> Void = {}
    var onOpenLink: ((String, String) -> Void)? = nil

    @State private var filterText = ""
    @State private var exportMsg = ""
    @State private var showExportMsg = false

    private var indexedRows: [(index: Int, row: [String])] {
        let q = filterText.trimmingCharacters(in: .whitespaces).lowercased()
        let enumerated = table.rows.enumerated().map { (index: $0.offset, row: $0.element) }
        guard !q.isEmpty else { return enumerated }
        return enumerated.filter { pair in
            pair.row.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if showHeader {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        Text(title).font(AppFont.f(20, .bold))
                        Text("\(table.headers.count) 列 · \(indexedRows.count) 条")
                            .font(AppFont.f(11)).foregroundStyle(.secondary)
                        Spacer()
                        tableToolbarControls
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(title).font(AppFont.f(20, .bold))
                            Text("\(table.headers.count) 列 · \(indexedRows.count) 条")
                                .font(AppFont.f(11)).foregroundStyle(.secondary)
                            Spacer()
                        }
                        HStack(spacing: 8) {
                            tableToolbarControls
                            Spacer()
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
            } else if (searchable || exportable) && !table.rows.isEmpty {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        Text("\(table.headers.count) 列 · \(indexedRows.count) 条")
                            .font(AppFont.f(11)).foregroundStyle(.secondary)
                        Spacer()
                        compactToolbarControls
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(table.headers.count) 列 · \(indexedRows.count) 条")
                                .font(AppFont.f(11)).foregroundStyle(.secondary)
                            Spacer()
                        }
                        HStack(spacing: 8) {
                            compactToolbarControls
                            Spacer()
                        }
                    }
                }
            }

            if table.rows.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "tray").font(AppFont.f(30)).foregroundStyle(.secondary)
                    Text(table.isEmptyResult ? "未查询到数据" : "这个学期没有数据")
                        .font(AppFont.f(13)).foregroundStyle(.secondary)
                    Text("（学校还没开放，或者要换个学期/筛选条件）")
                        .font(AppFont.f(11)).foregroundStyle(.tertiary)
                }
                .frame(maxWidth: .infinity, minHeight: 200)
            } else {
                ScrollView([.vertical, .horizontal]) {
                    Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                        GridRow {
                            ForEach(Array(table.headers.enumerated()), id: \.offset) { _, h in
                                Text(h)
                                    .font(AppFont.f(11, .semibold))
                                    .padding(.horizontal, 10).padding(.vertical, 7)
                                    .frame(minWidth: 70, alignment: .leading)
                            }
                        }
                        .background(Color.primary.opacity(0.05))

                        ForEach(Array(indexedRows.enumerated()), id: \.element.index) { dispIdx, item in
                            GridRow {
                                ForEach(Array(item.row.enumerated()), id: \.offset) { cIdx, cell in
                                    let link = table.cellLinks[safe: item.index]?[safe: cIdx] ?? nil
                                    if let link, let onOpenLink {
                                        Button {
                                            onOpenLink(link, cell.isEmpty ? "详情" : cell)
                                        } label: {
                                            HStack(spacing: 3) {
                                                Text(cell.isEmpty ? "查看" : cell)
                                                Image(systemName: "arrow.up.right.square")
                                                    .font(AppFont.f(9))
                                            }
                                            .font(AppFont.f(11, .medium))
                                            .foregroundStyle(Color.accentColor)
                                        }
                                        .buttonStyle(.plain)
                                        .padding(.horizontal, 10).padding(.vertical, 6)
                                        .frame(minWidth: 70, alignment: .leading)
                                    } else {
                                        Text(cell)
                                            .font(AppFont.f(11))
                                            .textSelection(.enabled)
                                            .padding(.horizontal, 10).padding(.vertical, 6)
                                            .frame(minWidth: 70, alignment: .leading)
                                    }
                                }
                            }
                            .background(dispIdx % 2 == 1 ? Color.primary.opacity(0.03) : Color.clear)
                        }
                    }
                    .padding(.horizontal, showHeader ? 20 : 0)
                    .padding(.bottom, showHeader ? 18 : 6)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .alert(exportMsg, isPresented: $showExportMsg) { Button("好") {} }
    }

    @ViewBuilder
    private var tableToolbarControls: some View {
        if searchable && !table.rows.isEmpty {
            TextField("过滤关键字", text: $filterText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 150)
        }
        if exportable && !table.rows.isEmpty {
            Button { exportCSV() } label: {
                Label("导出 CSV", systemImage: "tablecells")
            }
            .buttonStyle(.bordered)
        }
        Button { onRefresh() } label: { Label("刷新", systemImage: "arrow.clockwise") }
            .buttonStyle(.bordered)
    }

    @ViewBuilder
    private var compactToolbarControls: some View {
        if searchable {
            TextField("过滤关键字", text: $filterText)
                .textFieldStyle(.roundedBorder)
                .frame(width: 150)
        }
        if exportable {
            Button { exportCSV() } label: {
                Label("导出 CSV", systemImage: "tablecells")
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
    }

    private func exportCSV() {
        var lines: [String] = []
        let esc: (String) -> String = { s in
            "\"\(s.replacingOccurrences(of: "\"", with: "\"\""))\""
        }
        lines.append(table.headers.map(esc).joined(separator: ","))
        for item in indexedRows {
            lines.append(item.row.map(esc).joined(separator: ","))
        }
        let csv = "\u{FEFF}" + lines.joined(separator: "\r\n")
        if let url = Export.save(csv, suggested: "\(title.isEmpty ? "数据表" : title).csv") {
            exportMsg = "已导出 \(url.lastPathComponent)"
            showExportMsg = true
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }
}
