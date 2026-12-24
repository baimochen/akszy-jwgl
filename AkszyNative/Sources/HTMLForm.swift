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

    var displayLabel: String {
        FormField.friendlyLabel(for: name, rawLabel: label)
    }

    static let chineseFieldMap: [String: String] = [
        "xnxqid": "学年学期", "xnxq01id": "学年学期", "xnxqh": "学年学期", "xnxq": "学年学期",
        "sqxq": "申请学期", "kkxq": "开课学期", "xq": "学期", "xqlb": "考期类别", "xqlbmc": "考期类别",
        "kkyx": "开课院系", "xsyx": "所属学院", "yxid": "院系", "yxdm": "院系", "yxmc": "院系名称", "skyx": "上课院系", "dwmc": "单位名称",
        "xsnj": "年级", "nj": "年级", "njmc": "年级",
        "xszy": "专业", "zyid": "专业", "zydm": "专业代码", "zyh": "专业号", "zymc": "专业名称",
        "xzbh": "行政班", "xzb": "行政班", "bj": "班级", "bjmc": "班级名称", "bjbh": "班级编号", "jxb": "教学班",
        "kcmc": "课程名称", "kcxx": "课程信息", "kcbh": "课程编号", "kcdm": "课程代码",
        "kcxz": "课程性质", "kcsx": "课程属性", "kclb": "课程类别", "kcfl": "课程分类",
        "cjbs": "成绩标识", "ksxz": "考试性质", "khfs": "考核方式", "ksfs": "考试方式", "kslx": "考试类型",
        "xh": "学号", "xm": "姓名", "xmxh": "姓名/学号", "xsxm": "学生姓名", "xsxh": "学号",
        "js": "教师", "jsxm": "教师姓名", "jsgh": "教师工号", "jsmc": "教室名称", "jsh": "教室号", "zdjs": "指导教师",
        "jsfwdm": "计算范围", "jsfw": "计算范围", "fw": "范围",
        "jb": "届别", "nd": "年度", "nf": "年份",
        "ktmc": "课题名称", "tmly": "题目来源", "tmlb": "题目类别", "ktly": "课题来源", "ktlb": "课题类别",
        "jdlb": "基地类别", "jdmc": "基地名称", "jddw": "基地单位", "dw": "所属单位",
        "zc": "周次", "jc": "节次", "xqid": "校区", "jslx": "教室类型", "jxl": "教学楼",
        "zt": "状态", "shzt": "审核状态", "spzt": "审批状态", "tjzt": "提交状态",
        "key": "关键字", "keyword": "关键字", "search": "关键字", "gjz": "关键字",
        "kssj": "开始时间", "jssj": "结束时间", "begindate": "开始日期", "enddate": "结束日期",
        "sf": "是否", "lx": "类型", "lb": "类别", "bz": "备注", "sm": "说明", "yy": "原因",
        "isbn": "ISBN", "smmc": "书名", "cbs": "出版社", "zz": "作者", "jcmc": "教材名称",
        "xmmc": "项目名称", "xmlb": "项目类别", "jllb": "奖励类别", "bt": "标题", "nr": "内容",
        "pageindex": "页码", "pagesize": "每页条数", "sfxk": "是否选课", "sfky": "是否可用",
    ]

    static func friendlyLabel(for name: String, rawLabel: String) -> String {
        let cleanedRaw = rawLabel
            .trimmingCharacters(in: CharacterSet(charactersIn: " :：*\t\n\r"))
        // 若提取到了真正的中文标签，优先使用
        if !cleanedRaw.isEmpty, cleanedRaw.unicodeScalars.contains(where: { $0.value > 0x7F }) {
            return cleanedRaw
        }
        let lower = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let mapped = chineseFieldMap[lower] {
            return mapped
        }
        // 去掉数字后缀再匹配一次
        let stripped = lower.replacingOccurrences(of: "\\d+$", with: "", options: .regularExpression)
        if let mapped = chineseFieldMap[stripped] {
            return mapped
        }
        if !cleanedRaw.isEmpty {
            return cleanedRaw
        }
        return name
    }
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

    /// 判断是否为只读查询表单；写操作关键字优先级高于查询关键字，默认拦截为只读预览
    var isReadOnlyQuery: Bool {
        let target = (jsTarget.isEmpty ? action : jsTarget).lowercased()
        let lbl = submitLabel.replacingOccurrences(of: " ", with: "").lowercased()
        let writeHints = ["保存", "送审", "提交", "修改", "删除", "退课", "申请", "确认", "审核", "save", "submit", "add", "del", "update", "send", "xgmm", "sq"]
        let isExplicitWrite = writeHints.contains(where: { lbl.contains($0) || target.contains($0) })
        if isExplicitWrite {
            return false
        }
        if method.lowercased() == "get" { return true }
        let queryHints = ["查询", "搜索", "筛选", "打印", "query", "list", "cx", "find", "dfcxx"]
        return queryHints.contains(where: { lbl.contains($0) || target.contains($0) })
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
                    let rawLbl = extractControlLabel(body: body, attrs: at, utf16Pos: m.range.location)
                    fields.append(FormField(
                        name: name,
                        type: "select",
                        label: FormField.friendlyLabel(for: name, rawLabel: rawLbl),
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
                    let rawLbl = extractControlLabel(body: body, attrs: at, utf16Pos: m.range.location)
                    fields.append(FormField(
                        name: name,
                        type: "textarea",
                        label: FormField.friendlyLabel(for: name, rawLabel: rawLbl),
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
                let rawLbl = extractControlLabel(body: body, attrs: at, utf16Pos: m.range.location)
                fields.append(FormField(
                    name: name,
                    type: typ.isEmpty ? "text" : typ,
                    label: FormField.friendlyLabel(for: name, rawLabel: rawLbl),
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

    private static func extractControlLabel(body: String, attrs: String, utf16Pos: Int) -> String {
        // 1) 控件自身语义属性（placeholder / aria-label / title）
        for a in ["aria-label", "title", "placeholder"] {
            let v = cleanLabel(attr(attrs, a))
            if !v.isEmpty, v.unicodeScalars.contains(where: { $0.value > 0x7F }) {
                return v.replacingOccurrences(of: "^请输入|^输入", with: "", options: .regularExpression)
            }
        }
        // 2) <label for="id">
        let ctrlID = attr(attrs, "id")
        if !ctrlID.isEmpty {
            let escaped = NSRegularExpression.escapedPattern(for: ctrlID)
            if let m = HTMLTable.groupMatches("<label[^>]*for\\s*=\\s*[\"']\(escaped)[\"'][^>]*>([\\s\\S]*?)</label>", body).first, m.count > 1 {
                let v = cleanLabel(HTMLTable.strip(m[1]))
                if !v.isEmpty { return v }
            }
        }
        // 3) 向前查找同一行内的直属文本或前一个 <td>/<th> 单元格文本
        let ns = body as NSString
        let start = max(0, utf16Pos - 260)
        let window = ns.substring(with: NSRange(location: start, length: utf16Pos - start))

        if let gt = window.lastIndex(of: ">") {
            let tail = cleanLabel(HTMLTable.strip(String(window[window.index(after: gt)...])))
            if !tail.isEmpty, !tail.contains("="), tail.count <= 16 {
                return tail
            }
        }

        // 查找上一个 <td>...</td> 或 <th>...</th>（忽略含 <select>/<input> 的单元格）
        let prevCells = HTMLTable.groupMatches("<t[dh][^>]*>([\\s\\S]*?)</t[dh]>", window)
        for cell in prevCells.reversed() where cell.count > 1 {
            let inner = cell[1]
            let lower = inner.lowercased()
            if lower.contains("<select") || lower.contains("<input") || lower.contains("<textarea") || lower.contains("<button") {
                continue
            }
            let text = cleanLabel(HTMLTable.strip(inner))
            if !text.isEmpty, text.count <= 16, !text.contains("查询"), !text.contains("重置") {
                return text
            }
        }
        return ""
    }

    private static func cleanLabel(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while let first = t.first, " :：*\t\n\r".contains(first) { t.removeFirst() }
        while let last = t.last, " :：*\t\n\r".contains(last) { t.removeLast() }
        return String(t.prefix(16))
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
