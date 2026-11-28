import Foundation

struct FormOption: Hashable, Identifiable {
    let value: String
    let label: String
    var id: String { "\(value)|\(label)" }
}

struct FormField: Identifiable {
    let id = UUID()
    let name: String
    let type: String      // hidden, text, password, select, textarea, checkbox, file
    let label: String
    var value: String
    var checked: Bool = false
    var options: [FormOption] = []
    var isHidden: Bool { type == "hidden" }
}

struct HTMLForm: Identifiable {
    let id = UUID()
    let action: String
    let jsTarget: String
    let method: String
    let enctype: String
    var fields: [FormField]
    let submitLabel: String
    let hasJS: Bool

    var visibleFields: [FormField] { fields.filter { !$0.isHidden } }
    var isUsable: Bool { !visibleFields.isEmpty || !submitLabel.isEmpty }
    var isMultipart: Bool { enctype.lowercased().contains("multipart/form-data") }

    /// 判断是否为只读查询表单；非查询类的写入/修改/申请表单默认走安全预览，禁止直接真实提交
    var isReadOnlyQuery: Bool {
        if method == "get" { return true }
        let target = (jsTarget.isEmpty ? action : jsTarget).lowercased()
        let lbl = submitLabel.replacingOccurrences(of: " ", with: "")
        let writeHints = ["保存", "送审", "提交", "修改", "删除", "退课", "申请", "确认", "审核", "save", "submit", "add", "del", "update", "send", "xgmm", "sq"]
        if writeHints.contains(where: { lbl.lowercased().contains($0) || target.contains($0) }) {
            // 特例：标题/按钮为"查询"或路径明确为查询列表时仍允许
            let queryHints = ["查询", "搜索", "筛选", "query", "list", "cx", "find", "dfcxx"]
            if queryHints.contains(where: { lbl.lowercased().contains($0) || target.contains($0) }) {
                return true
            }
            return false
        }
        let queryHints = ["查询", "搜索", "筛选", "打印", "query", "list", "cx", "find"]
        return queryHints.contains(where: { lbl.lowercased().contains($0) || target.contains($0) })
    }
}

struct PageLink: Identifiable, Hashable {
    let id = UUID()
    let title: String
    let path: String
}

struct ParsedPage {
    let path: String
    let html: String
    let forms: [HTMLForm]
    let table: HTMLTable?
    let links: [PageLink]

    var usableForms: [HTMLForm] { forms.filter { $0.isUsable } }

    var hasNativeContent: Bool {
        if let t = table, t.headers.count >= 2, t.headers.contains(where: { !$0.isEmpty }) {
            return true
        }
        return !usableForms.isEmpty
    }

    var isIllegalAccessPage: Bool {
        html.contains("提示：非法访问") || (html.count < 1500 && html.contains("错误提示页面"))
    }
}

enum HTMLFormParser {
    static func parsePage(_ html: String, path: String) -> ParsedPage {
        ParsedPage(
            path: path,
            html: html,
            forms: parseForms(html),
            table: HTMLTable.parse(html),
            links: parseLinks(html)
        )
    }

    static func parseForms(_ html: String) -> [HTMLForm] {
        let jsTargets = extractJSTargets(html)
        var forms: [HTMLForm] = []

        for fm in HTMLTable.groupMatches("<form\\b([^>]*)>([\\s\\S]*?)</form>", html) {
            guard fm.count >= 3 else { continue }
            let attrs = fm[1]
            let body = fm[2]

            var fields: [FormField] = []
            var submitLabel = ""
            var hasJS = !HTMLTable.groupMatches("onsubmit\\s*=", attrs).isEmpty

            guard let ctrlRe = try? NSRegularExpression(
                pattern: "<(input|select|textarea|button)\\b([^>]*)>",
                options: [.caseInsensitive]
            ) else { continue }

            let nsBody = body as NSString
            let matches = ctrlRe.matches(in: body, range: NSRange(location: 0, length: nsBody.length))

            for m in matches {
                let tag = nsBody.substring(with: m.range(at: 1)).lowercased()
                let at = nsBody.substring(with: m.range(at: 2))
                let name = attr(at, "name")
                let typ = attr(at, "type").lowercased()

                if tag == "button" || typ == "submit" || typ == "button" {
                    let v = attr(at, "value")
                    if !v.isEmpty { submitLabel = v }
                    if at.lowercased().contains("onclick") { hasJS = true }
                    continue
                }
                if typ == "reset" || typ == "image" { continue }

                if tag == "select" {
                    let afterPos = m.range.location + m.range.length
                    let rest = nsBody.substring(from: afterPos)
                    let seg: String
                    if let endRange = rest.range(of: "</select>", options: .caseInsensitive) {
                        seg = String(rest[..<endRange.lowerBound])
                    } else {
                        seg = rest
                    }
                    var opts: [FormOption] = []
                    var selectedVal = attr(at, "value")
                    for om in HTMLTable.groupMatches("<option([^>]*)>([^<]*)", seg) {
                        guard om.count >= 3 else { continue }
                        let oAttrs = om[1]
                        let oLabel = HTMLTable.strip(om[2])
                        let hasExplicitVal = oAttrs.range(of: "\\bvalue\\s*=", options: [.regularExpression, .caseInsensitive]) != nil
                        let oVal = attr(oAttrs, "value")
                        let finalVal = (hasExplicitVal || !oVal.isEmpty) ? oVal : oLabel
                        opts.append(FormOption(value: finalVal, label: oLabel))
                        if oAttrs.lowercased().contains("selected") {
                            selectedVal = finalVal
                        }
                    }
                    if selectedVal.isEmpty, let first = opts.first {
                        selectedVal = first.value
                    }
                    let lbl = labelBefore(body, utf16Pos: m.range.location)
                    fields.append(FormField(
                        name: name,
                        type: "select",
                        label: lbl.isEmpty ? name : lbl,
                        value: selectedVal,
                        options: opts
                    ))
                    continue
                }

                if tag == "textarea" {
                    let afterPos = m.range.location + m.range.length
                    let rest = nsBody.substring(from: afterPos)
                    let inner: String
                    if let endRange = rest.range(of: "</textarea>", options: .caseInsensitive) {
                        inner = String(rest[..<endRange.lowerBound])
                    } else {
                        inner = ""
                    }
                    let lbl = labelBefore(body, utf16Pos: m.range.location)
                    fields.append(FormField(
                        name: name,
                        type: "textarea",
                        label: lbl.isEmpty ? name : lbl,
                        value: HTMLTable.strip(inner)
                    ))
                    continue
                }

                guard !name.isEmpty else { continue }
                let val = attr(at, "value")
                if typ == "hidden" {
                    fields.append(FormField(name: name, type: "hidden", label: "", value: val))
                    continue
                }
                let lbl = labelBefore(body, utf16Pos: m.range.location)
                fields.append(FormField(
                    name: name,
                    type: typ.isEmpty ? "text" : typ,
                    label: lbl.isEmpty ? name : lbl,
                    value: val,
                    checked: at.lowercased().contains("checked")
                ))
            }

            guard !fields.isEmpty else { continue }
            let action = attr(attrs, "action")
            let jsTarget = (action.isEmpty && !jsTargets.isEmpty) ? jsTargets[0] : ""
            let method = attr(attrs, "method").lowercased()
            let enctype = attr(attrs, "enctype")
            forms.append(HTMLForm(
                action: action,
                jsTarget: jsTarget,
                method: method.isEmpty ? "post" : method,
                enctype: enctype,
                fields: fields,
                submitLabel: submitLabel.isEmpty ? "提交" : submitLabel,
                hasJS: hasJS
            ))
        }
        return forms
    }

    static func parseLinks(_ html: String, limit: Int = 24) -> [PageLink] {
        var out: [PageLink] = []
        var seen = Set<String>()
        for m in HTMLTable.groupMatches("<a\\b([^>]*)>([\\s\\S]*?)</a>", html) {
            guard m.count >= 3 else { continue }
            var href = HTMLTable.decodeEntities(attr(m[1], "href"))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let text = HTMLTable.strip(m[2])
            if href.isEmpty || text.isEmpty { continue }
            if href.hasPrefix("javascript:") || href.hasPrefix("#") || href.hasPrefix("mailto:") { continue }
            if href.hasPrefix("/") && !href.hasPrefix("/jsxsd") {
                href = "/jsxsd" + href
            }
            if !href.hasPrefix("/jsxsd") { continue }
            if seen.contains(href) { continue }
            seen.insert(href)
            out.append(PageLink(title: String(text.prefix(24)), path: href))
            if out.count >= limit { break }
        }
        return out
    }

    // MARK: 辅助
    private static func attr(_ attrs: String, _ name: String) -> String {
        let patterns = [
            "\\b\(name)\\s*=\\s*\"([^\"]*)\"",
            "\\b\(name)\\s*=\\s*'([^']*)'",
            "\\b\(name)\\s*=\\s*([^\\s>]+)",
        ]
        for pat in patterns {
            if let m = HTMLTable.groupMatches(pat, attrs).first, m.count > 1 {
                return HTMLTable.decodeEntities(m[1])
            }
        }
        return ""
    }

    private static func labelBefore(_ body: String, utf16Pos: Int) -> String {
        let ns = body as NSString
        let start = max(0, utf16Pos - 160)
        var seg = ns.substring(with: NSRange(location: start, length: utf16Pos - start))
        if let idx = seg.lastIndex(of: ">") {
            seg = String(seg[seg.index(after: idx)...])
        }
        var t = HTMLTable.strip(seg)
        while let first = t.first, " :：*".contains(first) { t.removeFirst() }
        while let last = t.last, " :：*".contains(last) { t.removeLast() }
        return String(t.suffix(14))
    }

    private static func extractJSTargets(_ html: String) -> [String] {
        var out: [String] = []
        for m in HTMLTable.groupMatches("(?:url|action)\\s*[:=]\\s*[\"'](/jsxsd/[^\"']+)[\"']", html) {
            guard m.count > 1 else { continue }
            if !out.contains(m[1]) { out.append(m[1]) }
        }
        return out
    }
}
