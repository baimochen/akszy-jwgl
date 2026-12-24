import Foundation

struct HTMLTableLink: Identifiable, Hashable {
    let id = UUID()
    let label: String
    let url: String
}

struct HTMLTable {
    var headers: [String] = []
    var rows: [[String]] = []
    /// 每个单元格内首个可点击的站内链接（兼容旧调用方），与 rows 对齐
    var cellLinks: [[String?]] = []
    /// 每个单元格内全部可点击的站内链接（支持操作列多按钮），与 rows 对齐
    var cellActionLinks: [[[HTMLTableLink]]] = []
    /// 服务端明确返回"未查询到数据"或"无数据"
    var isEmptyResult: Bool = false

    /// 平衡 `<table` / `</table>` 层级提取顶层表格块，避免嵌套表格提前截断
    static func extractTopLevelTables(_ html: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: "</?table\\b[^>]*>", options: [.caseInsensitive]) else {
            return wholeMatches("<table[\\s\\S]*?</table>", html)
        }
        let ns = html as NSString
        let matches = re.matches(in: html, range: NSRange(location: 0, length: ns.length))
        var result: [String] = []
        var depth = 0
        var startLocation: Int? = nil

        for m in matches {
            let tag = ns.substring(with: m.range).lowercased()
            if tag.hasPrefix("</") {
                if depth > 0 {
                    depth -= 1
                    if depth == 0, let start = startLocation {
                        let end = m.range.location + m.range.length
                        result.append(ns.substring(with: NSRange(location: start, length: end - start)))
                        startLocation = nil
                    }
                }
            } else {
                if depth == 0 {
                    startLocation = m.range.location
                }
                depth += 1
            }
        }
        // 未闭合兜底
        if result.isEmpty {
            return wholeMatches("<table[\\s\\S]*?</table>", html)
        }
        return result
    }

    /// 解析页面中所有有效正文数据表（自动跳过表单排版外壳，支持嵌套表拆解），按出现顺序返回
    static func parseAll(_ html: String) -> [HTMLTable] {
        var result: [HTMLTable] = []
        for tableHTML in extractTopLevelTables(html) {
            appendParsedTables(from: tableHTML, into: &result)
        }
        return result
    }

    private static func appendParsedTables(from tableHTML: String, into result: inout [HTMLTable]) {
        let lower = tableHTML.lowercased()
        let isDataList = lower.contains("nsb_r_list") || lower.contains("datalist") || lower.contains("kbtable")
        if !isDataList && (lower.contains("<select") || lower.contains("<textarea")) {
            // 外层若为排版壳且包裹了数据子表，则下探一层提取内部数据表
            if let openEnd = tableHTML.range(of: ">"),
               let closeStart = tableHTML.range(of: "</table>", options: [.backwards, .caseInsensitive]),
               openEnd.upperBound < closeStart.lowerBound {
                let inner = String(tableHTML[openEnd.upperBound..<closeStart.lowerBound])
                if inner.lowercased().contains("<table") {
                    for sub in extractTopLevelTables(inner) {
                        appendParsedTables(from: sub, into: &result)
                    }
                }
            }
            return
        }

        var tb = HTMLTable()
        tb.headers = groupMatches("<th[^>]*>([\\s\\S]*?)</th>", tableHTML)
            .map { strip($0.count > 1 ? $0[1] : "") }

        var body = tableHTML
        if let r = body.range(of: "</thead>", options: .caseInsensitive) { body = String(body[r.upperBound...]) }

        for row in groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", body) {
            let rowHTML = row.count > 1 ? row[1] : ""
            let tdMatches = groupMatches("<td[^>]*>([\\s\\S]*?)</td>", rowHTML)
            var cells: [String] = []
            var links: [String?] = []
            var actionLinks: [[HTMLTableLink]] = []
            for c in tdMatches {
                let fullTD = c[0]
                let inner = c.count > 1 ? c[1] : ""
                if let d = dateInTag(fullTD) {
                    cells.append(d)
                } else {
                    cells.append(strip(inner))
                }
                let allLinks = extractLinks(inner).map { HTMLTableLink(label: $0.label, url: $0.url) }
                actionLinks.append(allLinks)
                links.append(allLinks.first?.url)
            }
            guard !cells.isEmpty else { continue }
            if cells.count == 1 && (cells[0].contains("未查询到数据") || cells[0].contains("无数据")) {
                tb.isEmptyResult = true
                continue
            }
            tb.rows.append(cells)
            tb.cellLinks.append(links)
            tb.cellActionLinks.append(actionLinks)
        }

        if tb.headers.isEmpty, let first = tb.rows.first {
            tb.headers = first
            tb.rows.removeFirst()
            if !tb.cellLinks.isEmpty { tb.cellLinks.removeFirst() }
            if !tb.cellActionLinks.isEmpty { tb.cellActionLinks.removeFirst() }
        }
        if tb.headers.count >= 2 && tb.headers.contains(where: { !$0.isEmpty }) {
            result.append(tb)
        }
    }

    /// 挑「列数最多的那张表」，顺手把日期单元格转成 MM-dd
    static func parse(_ html: String) -> HTMLTable? {
        parseAll(html).max(by: { $0.headers.count < $1.headers.count })
    }

    // MARK: 工具
    static func wholeMatches(_ pattern: String, _ text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern,
                                                options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range) }
    }

    static func groupMatches(_ pattern: String, _ text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern,
                                                options: [.dotMatchesLineSeparators, .caseInsensitive]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { i in
                m.range(at: i).location == NSNotFound ? "" : ns.substring(with: m.range(at: i))
            }
        }
    }

    static func decodeEntities(_ s: String) -> String {
        // 先解 &amp;，再解 &nbsp;（页面存在 &amp;nbsp; 二次转义和无分号 &nbsp）
        s.replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&nbsp", with: " ")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
    }

    static func strip(_ s: String) -> String {
        let stripped = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return decodeEntities(stripped)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// 解析单个单元格内全部可点击站内链接（含 <a>、<button onclick>、openWindow/jsOpen）
    static func extractLinks(_ inner: String) -> [(label: String, url: String)] {
        var found: [(String, String)] = []
        var seen = Set<String>()
        for m in groupMatches("<a\\b([^>]*)>([\\s\\S]*?)</a>", inner) where m.count > 2 {
            let attrs = m[1]
            let rawLabel = strip(m[2])
            if let h = groupMatches("href\\s*=\\s*[\"']([^\"']+)[\"']", attrs).first, h.count > 1 {
                let href = decodeEntities(h[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !href.isEmpty, !href.hasPrefix("javascript:"), !href.hasPrefix("#"), !href.hasPrefix("mailto:"), seen.insert(href).inserted {
                    found.append((rawLabel.isEmpty ? "详情" : rawLabel, href))
                    continue
                }
            }
            if let oc = groupMatches("(?:openWindow|jsOpen|window\\.open|location\\.href\\s*=)\\s*\\(?[\"'](/jsxsd/[^\"']+)[\"']", attrs).first, oc.count > 1 {
                let href = decodeEntities(oc[1])
                if seen.insert(href).inserted {
                    found.append((rawLabel.isEmpty ? "详情" : rawLabel, href))
                }
            }
        }
        // 支持 <button/input onclick="...'/jsxsd/...'">
        for m in groupMatches("<(?:button|input)\\b([^>]*)>([\\s\\S]*?)</button>|<input\\b([^>]*onclick=[^>]*)>", inner) {
            let attrs = !m[1].isEmpty ? m[1] : (m.count > 3 ? m[3] : "")
            let bodyText = m.count > 2 ? strip(m[2]) : ""
            if let oc = groupMatches("(?:openWindow|jsOpen|window\\.open|location\\.href\\s*=)\\s*\\(?[\"'](/jsxsd/[^\"']+)[\"']", attrs).first, oc.count > 1 {
                let href = decodeEntities(oc[1])
                if seen.insert(href).inserted {
                    let valLabel = groupMatches("value\\s*=\\s*[\"']([^\"']+)[\"']", attrs).first?[safe: 1] ?? ""
                    let lbl = !bodyText.isEmpty ? bodyText : (!valLabel.isEmpty ? decodeEntities(valLabel) : "操作")
                    found.append((lbl, href))
                }
            }
        }
        return found
    }

    func links(at row: Int, col: Int) -> [HTMLTableLink] {
        if let list = cellActionLinks[safe: row]?[safe: col], !list.isEmpty {
            return list
        }
        if let single = cellLinks[safe: row]?[safe: col] ?? nil, !single.isEmpty {
            let raw = rows[safe: row]?[safe: col] ?? ""
            return [HTMLTableLink(label: raw.isEmpty ? "查看" : raw, url: single)]
        }
        return []
    }

    func allRowLinks(at row: Int) -> [HTMLTableLink] {
        guard let cells = rows[safe: row] else { return [] }
        var out: [HTMLTableLink] = []
        var seen = Set<String>()
        for col in 0..<cells.count {
            for link in links(at: row, col: col) where seen.insert(link.url).inserted {
                out.append(link)
            }
        }
        return out
    }

    private static func dateInTag(_ td: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: "title='(\\d{4})年(\\d{1,2})月(\\d{1,2})'"),
              let m = re.firstMatch(in: td, range: NSRange(location: 0, length: (td as NSString).length))
        else { return nil }
        let ns = td as NSString
        return String(format: "%02d-%02d",
                      Int(ns.substring(with: m.range(at: 2))) ?? 0,
                      Int(ns.substring(with: m.range(at: 3))) ?? 0)
    }
}
