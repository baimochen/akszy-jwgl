import Foundation

struct HTMLTable {
    var headers: [String] = []
    var rows: [[String]] = []
    /// 每个单元格内可点击的站内链接（用于下钻，如成绩登分册/详情页），与 rows 对齐
    var cellLinks: [[String?]] = []
    /// 服务端明确返回"未查询到数据"或"无数据"
    var isEmptyResult: Bool = false

    /// 解析页面中所有有效正文数据表（自动跳过表单排版外壳），按出现顺序返回
    static func parseAll(_ html: String) -> [HTMLTable] {
        var result: [HTMLTable] = []
        for tableHTML in wholeMatches("<table[\\s\\S]*?</table>", html) {
            // 跳过内部只用于排版的表单控件外框表（含 <select>/<textarea> 且非正文数据表）
            let lower = tableHTML.lowercased()
            let isDataList = lower.contains("nsb_r_list") || lower.contains("datalist") || lower.contains("kbtable")
            if !isDataList && (lower.contains("<select") || lower.contains("<textarea")) {
                continue
            }
            var tb = HTMLTable()
            tb.headers = groupMatches("<th[^>]*>([\\s\\S]*?)</th>", tableHTML)
                .map { strip($0.count > 1 ? $0[1] : "") }

            var body = tableHTML
            if let r = body.range(of: "</thead>") { body = String(body[r.upperBound...]) }

            for row in groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", body) {
                let rowHTML = row.count > 1 ? row[1] : ""
                let tdMatches = groupMatches("<td[^>]*>([\\s\\S]*?)</td>", rowHTML)
                var cells: [String] = []
                var links: [String?] = []
                for c in tdMatches {
                    let fullTD = c[0]
                    let inner = c.count > 1 ? c[1] : ""
                    if let d = dateInTag(fullTD) {
                        cells.append(d)
                    } else {
                        cells.append(strip(inner))
                    }
                    links.append(extractLink(inner))
                }
                guard !cells.isEmpty else { continue }
                if cells.count == 1 && (cells[0].contains("未查询到数据") || cells[0].contains("无数据")) {
                    tb.isEmptyResult = true
                    continue
                }
                tb.rows.append(cells)
                tb.cellLinks.append(links)
            }

            if tb.headers.isEmpty, let first = tb.rows.first {
                tb.headers = first
                tb.rows.removeFirst()
                if !tb.cellLinks.isEmpty { tb.cellLinks.removeFirst() }
            }
            if tb.headers.count >= 2 && tb.headers.contains(where: { !$0.isEmpty }) {
                result.append(tb)
            }
        }
        return result
    }

    /// 挑「列数最多的那张表」，顺手把日期单元格转成 MM-dd
    static func parse(_ html: String) -> HTMLTable? {
        parseAll(html).max(by: { $0.headers.count < $1.headers.count })
    }

    // MARK: 工具
    static func wholeMatches(_ pattern: String, _ text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern,
                                                options: [.dotMatchesLineSeparators]) else { return [] }
        let ns = text as NSString
        return re.matches(in: text, range: NSRange(location: 0, length: ns.length))
            .map { ns.substring(with: $0.range) }
    }

    static func groupMatches(_ pattern: String, _ text: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: pattern,
                                                options: [.dotMatchesLineSeparators]) else { return [] }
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

    private static func extractLink(_ inner: String) -> String? {
        if let m = groupMatches("<a\\b[^>]*href\\s*=\\s*[\"']([^\"']+)[\"']", inner).first,
           m.count > 1 {
            let href = decodeEntities(m[1]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !href.isEmpty,
               !href.hasPrefix("javascript:"),
               !href.hasPrefix("#"),
               !href.hasPrefix("mailto:") {
                return href
            }
        }
        // 正方常把详情页写在 onclick="openWindow('/jsxsd/...')" / jsOpen('/jsxsd/...') / window.open('...') 里
        if let m = groupMatches("(?:openWindow|jsOpen|window\\.open|location\\.href\\s*=)\\s*\\(?[\"'](/jsxsd/[^\"']+)[\"']", inner).first,
           m.count > 1 {
            return decodeEntities(m[1])
        }
        return nil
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
