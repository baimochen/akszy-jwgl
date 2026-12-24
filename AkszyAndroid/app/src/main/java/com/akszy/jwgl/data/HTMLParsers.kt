package com.akszy.jwgl.data

data class ParsedLink(
    val label: String,
    val url: String
)

data class ParsedHTMLTable(
    val headers: List<String>,
    val rows: List<List<String>>,
    val cellLinks: List<List<String?>>,
    val cellActionLinks: List<List<List<ParsedLink>>> = emptyList()
) {
    fun linksAt(row: Int, col: Int): List<ParsedLink> {
        val multi = cellActionLinks.getOrNull(row)?.getOrNull(col)
        if (!multi.isNullOrEmpty()) return multi
        val single = cellLinks.getOrNull(row)?.getOrNull(col)
        if (!single.isNullOrEmpty()) {
            val lbl = rows.getOrNull(row)?.getOrNull(col)?.ifEmpty { "查看" } ?: "查看"
            return listOf(ParsedLink(lbl, single))
        }
        return emptyList()
    }

    fun allRowLinks(row: Int): List<ParsedLink> {
        val cells = rows.getOrNull(row) ?: return emptyList()
        val out = mutableListOf<ParsedLink>()
        val seen = mutableSetOf<String>()
        for (c in cells.indices) {
            for (l in linksAt(row, c)) {
                if (seen.add(l.url)) out.add(l)
            }
        }
        return out
    }
}

data class ParsedField(
    val label: String,
    val name: String,
    val value: String,
    val options: List<Pair<String, String>> = emptyList(),
    val readonly: Boolean = true,
    val type: String = "text"
)

data class ParsedPageData(
    val title: String,
    val tables: List<ParsedHTMLTable>,
    val fields: List<ParsedField>,
    val formAction: String? = null
) {
    val hasNativeContent: Boolean get() = tables.isNotEmpty() || fields.isNotEmpty()
}

object HTMLHelper {
    fun decodeEntities(s: String): String {
        return s.replace("&nbsp;", " ")
            .replace("&amp;", "&")
            .replace("&lt;", "<")
            .replace("&gt;", ">")
            .replace("&quot;", "\"")
            .replace("&#39;", "'")
            .replace("&#x27;", "'")
    }

    fun strip(s: String): String {
        return decodeEntities(
            s.replace(Regex("<script[\\s\\S]*?</script>", RegexOption.IGNORE_CASE), " ")
                .replace(Regex("<style[\\s\\S]*?</style>", RegexOption.IGNORE_CASE), " ")
                .replace(Regex("<br\\s*/?>", RegexOption.IGNORE_CASE), " ")
                .replace(Regex("<[^>]+>"), " ")
        ).replace(Regex("\\s+"), " ").trim()
    }

    private fun extractLinks(cellInner: String): List<ParsedLink> {
        val out = mutableListOf<ParsedLink>()
        val seen = mutableSetOf<String>()
        val aRe = Regex("<a\\b([^>]*)>([\\s\\S]*?)</a>", RegexOption.IGNORE_CASE)
        val hrefRe = Regex("href\\s*=\\s*[\"']([^\"']+)[\"']", RegexOption.IGNORE_CASE)
        val jsOpenRe = Regex("(?:openWindow|jsOpen|window\\.open|location\\.href\\s*=)\\s*\\(?[\"'](/jsxsd/[^\"']+)[\"']", RegexOption.IGNORE_CASE)

        for (m in aRe.findAll(cellInner)) {
            val attrs = m.groupValues[1]
            val lbl = strip(m.groupValues[2]).ifEmpty { "详情" }
            val href = hrefRe.find(attrs)?.groupValues?.getOrNull(1)?.let { decodeEntities(it).trim() }
            if (!href.isNullOrEmpty() && !href.startsWith("javascript:", true) && !href.startsWith("#") && !href.startsWith("mailto:", true)) {
                if (seen.add(href)) out.add(ParsedLink(lbl, href))
                continue
            }
            val oc = jsOpenRe.find(attrs)?.groupValues?.getOrNull(1)?.let { decodeEntities(it) }
            if (!oc.isNullOrEmpty() && seen.add(oc)) {
                out.add(ParsedLink(lbl, oc))
            }
        }
        val btnRe = Regex("<button\\b([^>]*)>([\\s\\S]*?)</button>", RegexOption.IGNORE_CASE)
        for (m in btnRe.findAll(cellInner)) {
            val attrs = m.groupValues[1]
            val lbl = strip(m.groupValues[2]).ifEmpty { "操作" }
            val oc = jsOpenRe.find(attrs)?.groupValues?.getOrNull(1)?.let { decodeEntities(it) }
            if (!oc.isNullOrEmpty() && seen.add(oc)) {
                out.add(ParsedLink(lbl, oc))
            }
        }
        return out
    }

    private fun extractTopLevelTables(html: String): List<String> {
        val tagRe = Regex("</?table\\b[^>]*>", RegexOption.IGNORE_CASE)
        val result = mutableListOf<String>()
        var depth = 0
        var start = -1
        for (m in tagRe.findAll(html)) {
            val tag = m.value.lowercase()
            if (tag.startsWith("</")) {
                if (depth > 0) {
                    depth--
                    if (depth == 0 && start >= 0) {
                        result.add(html.substring(start, m.range.last + 1))
                        start = -1
                    }
                }
            } else {
                if (depth == 0) start = m.range.first
                depth++
            }
        }
        return result
    }

    fun parseFirstTable(html: String): ParsedHTMLTable? = parseAllTables(html).maxByOrNull { it.headers.size }

    fun parseAllTables(html: String): List<ParsedHTMLTable> {
        val tables = mutableListOf<ParsedHTMLTable>()
        for (tbl in extractTopLevelTables(html)) {
            appendParsedTables(tbl, tables)
        }
        return tables
    }

    private fun appendParsedTables(tableHtml: String, out: MutableList<ParsedHTMLTable>) {
        val lower = tableHtml.lowercase()
        val isDataList = lower.contains("nsb_r_list") || lower.contains("datalist") || lower.contains("kbtable")
        if (!isDataList && (lower.contains("<select") || lower.contains("<textarea"))) {
            val openEnd = tableHtml.indexOf('>')
            val closeStart = tableHtml.lastIndexOf("</table>", ignoreCase = true)
            if (openEnd in 0 until closeStart) {
                val inner = tableHtml.substring(openEnd + 1, closeStart)
                if (inner.contains("<table", ignoreCase = true)) {
                    for (sub in extractTopLevelTables(inner)) {
                        appendParsedTables(sub, out)
                    }
                }
            }
            return
        }

        val trRe = Regex("<tr[^>]*>([\\s\\S]*?)</tr>", RegexOption.IGNORE_CASE)
        val cellRe = Regex("<t([hd])[^>]*>([\\s\\S]*?)</t[hd]>", RegexOption.IGNORE_CASE)
        var headers = emptyList<String>()
        val rows = mutableListOf<List<String>>()
        val links = mutableListOf<List<String?>>()
        val actionLinks = mutableListOf<List<List<ParsedLink>>>()

        for (rm in trRe.findAll(tableHtml)) {
            val rSeg = rm.groupValues[1]
            val cells = cellRe.findAll(rSeg).toList()
            if (cells.isEmpty()) continue
            val texts = cells.map { strip(it.groupValues[2]) }
            val rowActions = cells.map { c -> extractLinks(c.groupValues[2]) }
            val rowLinks = rowActions.map { it.firstOrNull()?.url }
            val isHeaderRow = cells.all { it.groupValues[1].equals("h", true) }
            if (isHeaderRow && headers.isEmpty()) {
                headers = texts
            } else if (texts.any { it.isNotEmpty() }) {
                if (texts.size == 1 && (texts[0].contains("未查询到数据") || texts[0].contains("无数据"))) {
                    continue
                }
                rows.add(texts)
                links.add(rowLinks)
                actionLinks.add(rowActions)
            }
        }
        if (headers.isEmpty() && rows.isNotEmpty()) {
            headers = rows.removeAt(0)
            if (links.isNotEmpty()) links.removeAt(0)
            if (actionLinks.isNotEmpty()) actionLinks.removeAt(0)
        }
        if (headers.size >= 2 && rows.isNotEmpty()) {
            out.add(ParsedHTMLTable(headers, rows, links, actionLinks))
        }
    }

    fun parsePage(html: String, path: String): ParsedPageData {
        val title = Regex("<title>([\\s\\S]*?)</title>", RegexOption.IGNORE_CASE)
            .find(html)?.groupValues?.getOrNull(1)?.let { strip(it) } ?: path
        val tables = parseAllTables(html)

        val fields = mutableListOf<ParsedField>()
        val seenNames = mutableSetOf<String>()
        val nameRe = Regex("name\\s*=\\s*[\"']([^\"']+)[\"']", RegexOption.IGNORE_CASE)
        val valRe = Regex("value\\s*=\\s*[\"']([^\"']*)[\"']", RegexOption.IGNORE_CASE)
        val typeRe = Regex("type\\s*=\\s*[\"']([^\"']+)[\"']", RegexOption.IGNORE_CASE)

        val fieldLabels = mapOf(
            "xnxqid" to "学年学期", "xnxq01id" to "学年学期", "xnxqh" to "学年学期", "xnxq" to "学年学期",
            "sqxq" to "申请学期", "kkxq" to "开课学期", "xq" to "学期", "xqlb" to "考期类别",
            "kkyx" to "开课院系", "xsyx" to "所属学院", "yxid" to "院系", "yxdm" to "院系", "yxmc" to "院系名称",
            "xsnj" to "年级", "nj" to "年级", "xszy" to "专业", "zyid" to "专业", "zyh" to "专业号", "zymc" to "专业名称",
            "xzbh" to "行政班", "xzb" to "行政班", "bj" to "班级", "bjmc" to "班级名称",
            "kcmc" to "课程名称", "kcxx" to "课程信息", "kcbh" to "课程编号", "kcdm" to "课程代码",
            "kcxz" to "课程性质", "kcsx" to "课程属性", "kclb" to "课程类别",
            "cjbs" to "成绩标识", "ksxz" to "考试性质", "khfs" to "考核方式",
            "xh" to "学号", "xm" to "姓名", "xmxh" to "姓名/学号", "jsmc" to "教室名称", "zdjs" to "指导教师",
            "jsfwdm" to "计算范围", "jb" to "届别", "nd" to "年度", "ktmc" to "课题名称",
            "tmly" to "题目来源", "tmlb" to "题目类别", "jdlb" to "基地类别", "jdmc" to "基地名称",
            "jddw" to "基地单位", "zc" to "周次", "jc" to "节次", "xqid" to "校区", "jslx" to "教室类型",
            "zt" to "状态", "shzt" to "审核状态", "key" to "关键字", "keyword" to "关键字"
        )
        fun friendlyLabel(name: String): String {
            val lower = name.trim().lowercase()
            return fieldLabels[lower]
                ?: fieldLabels[lower.replace(Regex("\\d+$"), "")]
                ?: name
        }

        val selectRe = Regex("<select([^>]*)>([\\s\\S]*?)</select>", RegexOption.IGNORE_CASE)
        val optRe = Regex("<option([^>]*)>([\\s\\S]*?)</option>", RegexOption.IGNORE_CASE)
        for (m in selectRe.findAll(html)) {
            val attrs = m.groupValues[1]
            val name = nameRe.find(attrs)?.groupValues?.getOrNull(1) ?: continue
            if (!seenNames.add(name)) continue
            val opts = mutableListOf<Pair<String, String>>()
            var selectedVal = ""
            for (om in optRe.findAll(m.groupValues[2])) {
                val oAttrs = om.groupValues[1]
                val oVal = valRe.find(oAttrs)?.groupValues?.getOrNull(1)?.let { decodeEntities(it) } ?: ""
                val oLbl = strip(om.groupValues[2]).ifEmpty { oVal }
                opts.add(oVal to oLbl)
                if (oAttrs.contains("selected", ignoreCase = true) && selectedVal.isEmpty()) {
                    selectedVal = oVal
                }
            }
            if (selectedVal.isEmpty()) selectedVal = opts.firstOrNull()?.first ?: ""
            fields.add(ParsedField(label = friendlyLabel(name), name = name, value = selectedVal, options = opts, readonly = true, type = "select"))
        }

        val inputRe = Regex("<input([^>]+)>", RegexOption.IGNORE_CASE)
        for (m in inputRe.findAll(html)) {
            val attrs = m.groupValues[1]
            val type = typeRe.find(attrs)?.groupValues?.getOrNull(1)?.lowercase() ?: "text"
            if (type in setOf("hidden", "submit", "button", "reset", "image")) continue
            val name = nameRe.find(attrs)?.groupValues?.getOrNull(1) ?: continue
            if (!seenNames.add(name)) continue
            val value = valRe.find(attrs)?.groupValues?.getOrNull(1)?.let { decodeEntities(it) } ?: ""
            fields.add(ParsedField(label = friendlyLabel(name), name = name, value = value, readonly = true, type = type))
        }
        val action = Regex("<form[^>]*action\\s*=\\s*[\"']([^\"']*)[\"']", RegexOption.IGNORE_CASE)
            .find(html)?.groupValues?.getOrNull(1)
        return ParsedPageData(title, tables, fields, action)
    }
}
