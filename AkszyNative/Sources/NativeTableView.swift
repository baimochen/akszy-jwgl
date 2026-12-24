import SwiftUI

struct NativeTableRowSelection: Identifiable {
    let id: Int
    let title: String
    let pairs: [(header: String, value: String)]
    let actions: [HTMLTableLink]
}

struct NativeTableView: View {
    let title: String
    let table: HTMLTable
    var showHeader: Bool = true
    var searchable: Bool = true
    var exportable: Bool = true
    var onRefresh: () -> Void = {}
    var onOpenLink: ((String, String) -> Void)? = nil

    @State private var filterText = ""
    @State private var sortColumn: Int? = nil
    @State private var sortAscending = true
    @State private var exportMsg = ""
    @State private var showExportMsg = false
    @State private var selectedRow: NativeTableRowSelection? = nil
    #if os(iOS)
    @State private var cardMode = true
    #else
    @State private var cardMode = false
    #endif

    private var indexedRows: [(index: Int, row: [String])] {
        let q = filterText.trimmingCharacters(in: .whitespaces).lowercased()
        var list = table.rows.enumerated().map { (index: $0.offset, row: $0.element) }
        if !q.isEmpty {
            list = list.filter { pair in
                pair.row.contains { $0.lowercased().contains(q) }
            }
        }
        if let col = sortColumn {
            list.sort { a, b in
                let sa = a.row[safe: col] ?? ""
                let sb = b.row[safe: col] ?? ""
                if let na = Double(sa), let nb = Double(sb) {
                    return sortAscending ? na < nb : na > nb
                }
                let cmp = sa.localizedStandardCompare(sb)
                return sortAscending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
            }
        }
        return list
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
                        if sortColumn != nil {
                            Button("清除排序") {
                                sortColumn = nil
                            }
                            .buttonStyle(.borderless)
                            .font(AppFont.f(11))
                        }
                        Spacer()
                        compactToolbarControls
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("\(table.headers.count) 列 · \(indexedRows.count) 条")
                                .font(AppFont.f(11)).foregroundStyle(.secondary)
                            if sortColumn != nil {
                                Button("清除排序") {
                                    sortColumn = nil
                                }
                                .buttonStyle(.borderless)
                                .font(AppFont.f(11))
                            }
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
            } else if indexedRows.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(AppFont.f(26)).foregroundStyle(.secondary)
                    Text("没有匹配「\(filterText)」的记录")
                        .font(AppFont.f(13)).foregroundStyle(.secondary)
                    Button("清除筛选") { filterText = "" }
                        .buttonStyle(.bordered)
                }
                .frame(maxWidth: .infinity, minHeight: 160)
            } else if cardMode {
                cardsView
            } else {
                gridView
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .alert(exportMsg, isPresented: $showExportMsg) { Button("好") {} }
        .sheet(item: $selectedRow) { sel in
            TableRowDetailSheet(selection: sel) { href, linkTitle in
                selectedRow = nil
                onOpenLink?(href, linkTitle)
            }
        }
    }

    private var gridView: some View {
        ScrollView([.vertical, .horizontal]) {
            Grid(alignment: .leading, horizontalSpacing: 0, verticalSpacing: 0) {
                GridRow {
                    Text("")
                        .frame(width: 28)
                    ForEach(Array(table.headers.enumerated()), id: \.offset) { cIdx, h in
                        Button {
                            if sortColumn == cIdx {
                                sortAscending.toggle()
                            } else {
                                sortColumn = cIdx
                                sortAscending = true
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Text(h)
                                    .font(AppFont.f(11, .semibold))
                                if sortColumn == cIdx {
                                    Image(systemName: sortAscending ? "chevron.up" : "chevron.down")
                                        .font(AppFont.f(8.5, .bold))
                                        .foregroundStyle(Color.accentColor)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .frame(minWidth: 72, alignment: .leading)
                    }
                }
                .background(Color.primary.opacity(0.055))

                ForEach(Array(indexedRows.enumerated()), id: \.element.index) { dispIdx, item in
                    GridRow {
                        Button {
                            openRowDetail(item.index, row: item.row)
                        } label: {
                            Image(systemName: "doc.text.magnifyingglass")
                                .font(AppFont.f(11))
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .frame(width: 28)
                        .padding(.vertical, 6)
                        .desktopHelp("查看整行详情")

                        ForEach(Array(item.row.enumerated()), id: \.offset) { cIdx, cell in
                            let links = table.links(at: item.index, col: cIdx)
                            if !links.isEmpty, let onOpenLink {
                                HStack(spacing: 4) {
                                    ForEach(links) { link in
                                        Button {
                                            onOpenLink(link.url, link.label)
                                        } label: {
                                            HStack(spacing: 3) {
                                                Text(link.label)
                                                Image(systemName: "arrow.up.right.square")
                                                    .font(AppFont.f(8.5))
                                            }
                                            .font(AppFont.f(10.5, .medium))
                                            .foregroundStyle(Color.accentColor)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.accentColor.opacity(0.10), in: Capsule())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .frame(minWidth: 72, alignment: .leading)
                            } else if let tint = statusBadgeColor(for: cell, header: table.headers[safe: cIdx] ?? "") {
                                Text(cell)
                                    .font(AppFont.f(10.5, .semibold))
                                    .foregroundStyle(tint)
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(tint.opacity(0.13), in: Capsule())
                                    .padding(.horizontal, 8).padding(.vertical, 5)
                                    .frame(minWidth: 72, alignment: .leading)
                            } else {
                                Text(cell)
                                    .font(AppFont.f(11))
                                    .textSelection(.enabled)
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .frame(minWidth: 72, alignment: .leading)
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

    private var cardsView: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(indexedRows, id: \.index) { item in
                    let actions = table.allRowLinks(at: item.index)
                    let primaryIdx = preferredTitleColumn(in: item.row)
                    let primaryTitle = item.row[safe: primaryIdx]?.isEmpty == false ? item.row[primaryIdx] : "第 \(item.index + 1) 条"
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 8) {
                            Text(primaryTitle)
                                .font(AppFont.f(13.5, .semibold))
                                .lineLimit(2)
                            Spacer(minLength: 4)
                            if let statusIdx = item.row.indices.first(where: { statusBadgeColor(for: item.row[$0], header: table.headers[safe: $0] ?? "") != nil }),
                               statusIdx != primaryIdx,
                               let tint = statusBadgeColor(for: item.row[statusIdx], header: table.headers[safe: statusIdx] ?? "") {
                                Text(item.row[statusIdx])
                                    .font(AppFont.f(10, .semibold))
                                    .foregroundStyle(tint)
                                    .padding(.horizontal, 7).padding(.vertical, 2)
                                    .background(tint.opacity(0.14), in: Capsule())
                            }
                        }

                        ForEach(Array(item.row.enumerated()), id: \.offset) { cIdx, val in
                            if cIdx != primaryIdx, !val.isEmpty, cIdx < 6 {
                                let hdr = table.headers[safe: cIdx] ?? "字段 \(cIdx + 1)"
                                HStack(alignment: .top, spacing: 6) {
                                    Text(hdr)
                                        .font(AppFont.f(11))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 72, alignment: .leading)
                                        .lineLimit(1)
                                    Text(val)
                                        .font(AppFont.f(11.5))
                                        .foregroundStyle(.primary)
                                        .lineLimit(2)
                                }
                            }
                        }

                        if !actions.isEmpty, let onOpenLink {
                            Divider().opacity(0.45)
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 6) {
                                    ForEach(actions) { link in
                                        Button {
                                            onOpenLink(link.url, link.label)
                                        } label: {
                                            Label(link.label, systemImage: "arrow.up.right.square")
                                                .font(AppFont.f(11, .medium))
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.small)
                                    }
                                }
                            }
                        }
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlatformColor.cardBg.opacity(0.75), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.primary.opacity(0.08)))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        openRowDetail(item.index, row: item.row)
                    }
                }
            }
            .padding(.horizontal, showHeader ? 20 : 0)
            .padding(.bottom, showHeader ? 18 : 10)
        }
    }

    private func preferredTitleColumn(in row: [String]) -> Int {
        if let idx = table.headers.firstIndex(where: { h in
            h.contains("名称") || h.contains("课程") || h.contains("标题") || h.contains("题目") || h.contains("姓名") || h.contains("项目")
        }), row[safe: idx]?.isEmpty == false {
            return idx
        }
        return row.firstIndex(where: { !$0.isEmpty && Int($0) == nil }) ?? 0
    }

    private func openRowDetail(_ rowIndex: Int, row: [String]) {
        let pairs = row.enumerated().map { cIdx, val in
            (header: table.headers[safe: cIdx]?.isEmpty == false ? table.headers[cIdx] : "列 \(cIdx + 1)", value: val)
        }
        let pIdx = preferredTitleColumn(in: row)
        let rowTitle = row[safe: pIdx]?.isEmpty == false ? row[pIdx] : "\(title) · 详情"
        selectedRow = NativeTableRowSelection(
            id: rowIndex,
            title: rowTitle,
            pairs: pairs,
            actions: table.allRowLinks(at: rowIndex)
        )
    }

    private func statusBadgeColor(for value: String, header: String) -> Color? {
        let v = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !v.isEmpty, v.count <= 10 else { return nil }
        let looksLikeStatus = header.contains("状态") || header.contains("结果") || header.contains("审核") || header.contains("结论") || header.contains("考勤") || header.contains("全勤")
        let greenKeys = ["已通过", "审核通过", "通过", "正常", "已确认", "已完成", "同意", "合格", "已提交", "已发布", "出勤", "是"]
        let orangeKeys = ["待审核", "审核中", "未提交", "迟到", "早退", "请假", "草稿", "处理中", "待确认", "待审批", "未审核"]
        let redKeys = ["驳回", "不通过", "未通过", "失败", "旷课", "缺勤", "异常", "退回", "已驳回", "不合格", "拒绝"]
        if looksLikeStatus {
            if greenKeys.contains(where: { v == $0 || v.contains($0) }) { return .green }
            if redKeys.contains(where: { v == $0 || v.contains($0) }) { return .red }
            if orangeKeys.contains(where: { v == $0 || v.contains($0) }) { return .orange }
        } else {
            if ["已通过", "审核通过", "待审核", "已驳回", "未通过", "不通过", "已确认"].contains(v) {
                if v.contains("通过") || v == "已确认" { return .green }
                if v.contains("待") { return .orange }
                return .red
            }
        }
        return nil
    }

    @ViewBuilder
    private var tableToolbarControls: some View {
        layoutToggleButton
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
        layoutToggleButton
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

    private var layoutToggleButton: some View {
        Button {
            cardMode.toggle()
        } label: {
            Image(systemName: cardMode ? "tablecells" : "rectangle.grid.1x2")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .desktopHelp(cardMode ? "切换表格视图" : "切换卡片视图")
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
            PlatformActions.revealOrShareFile(url)
        }
    }
}

private struct TableRowDetailSheet: View {
    let selection: NativeTableRowSelection
    var onOpenLink: ((String, String) -> Void)?
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        NavigationStack {
            List {
                Section("字段详情") {
                    ForEach(Array(selection.pairs.enumerated()), id: \.offset) { _, pair in
                        HStack(alignment: .top, spacing: 12) {
                            Text(pair.header)
                                .font(AppFont.f(12, .medium))
                                .foregroundStyle(.secondary)
                                .frame(width: 100, alignment: .leading)
                            Text(pair.value.isEmpty ? "—" : pair.value)
                                .font(AppFont.f(12.5))
                                .textSelection(.enabled)
                            Spacer(minLength: 0)
                        }
                    }
                }

                if !selection.actions.isEmpty, let onOpenLink {
                    Section("可用操作") {
                        ForEach(selection.actions) { link in
                            Button {
                                onOpenLink(link.url, link.label)
                            } label: {
                                Label(link.label, systemImage: "arrow.up.right.square")
                            }
                        }
                    }
                }
            }
            .navigationTitle(selection.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(copied ? "已复制" : "复制全部") {
                        let text = selection.pairs.map { "\($0.header)：\($0.value)" }.joined(separator: "\n")
                        PlatformPasteboard.copy(text)
                        copied = true
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .desktopSheetMinFrame(width: 520, height: 420)
    }
}
