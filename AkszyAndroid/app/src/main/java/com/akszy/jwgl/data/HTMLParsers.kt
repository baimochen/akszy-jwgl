package com.akszy.jwgl.data

data class ParsedHTMLTable(
    val headers: List<String>,
    val rows: List<List<String>>,
    val cellLinks: List<List<String?>>
)

data class ParsedField(
    val label: String,
    val name: String,
    val value: String,
    val options: List<Pair<String, String>> = emptyList(),
    val readonly: Boolean = true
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

    fun parseFirstTable(html: String): ParsedHTMLTable? = parseAllTables(html).firstOrNull()

    fun parseAllTables(html: String): List<ParsedHTMLTable> {
        val tableRe = Regex("<table[^>]*>([\\s\\S]*?)</table>", RegexOption.IGNORE_CASE)
        val trRe = Regex("<tr[^>]*>([\\s\\S]*?)</tr>", RegexOption.IGNORE_CASE)
        val cellRe = Regex("<t([hd])[^>]*>([\\s\\S]*?)</t[hd]>", RegexOption.IGNORE_CASE)
        val hrefRe = Regex("href\\s*=\\s*[\"']([^\"']+)[\"']", RegexOption.IGNORE_CASE)

        val tables = mutableListOf<ParsedHTMLTable>()
        for (tm in tableRe.findAll(html)) {
            val seg = tm.groupValues[1]
            var headers = emptyList<String>()
            val rows = mutableListOf<List<String>>()
            val links = mutableListOf<List<String?>>()
            for (rm in trRe.findAll(seg)) {
                val rSeg = rm.groupValues[1]
                val cells = cellRe.findAll(rSeg).toList()
                if (cells.isEmpty()) continue
                val texts = cells.map { strip(it.groupValues[2]) }
                val rowLinks = cells.map { c ->
                    hrefRe.find(c.groupValues[2])?.groupValues?.getOrNull(1)?.let { decodeEntities(it) }
                }
                val isHeaderRow = cells.all { it.groupValues[1].equals("h", true) }
                if (isHeaderRow && headers.isEmpty()) {
                    headers = texts
                } else {
                    if (texts.any { it.isNotEmpty() }) {
                        rows.add(texts)
                        links.add(rowLinks)
                    }
                }
            }
            if (rows.isNotEmpty()) {
                tables.add(ParsedHTMLTable(headers, rows, links))
            }
        }
        return tables
    }

    fun parsePage(html: String, path: String): ParsedPageData {
        val title = Regex("<title>([\\s\\S]*?)</title>", RegexOption.IGNORE_CASE)
            .find(html)?.groupValues?.getOrNull(1)?.let { strip(it) } ?: path
        val tables = parseAllTables(html)

        val fields = mutableListOf<ParsedField>()
        val inputRe = Regex("<input([^>]+)>", RegexOption.IGNORE_CASE)
        val nameRe = Regex("name\\s*=\\s*[\"']([^\"']+)[\"']", RegexOption.IGNORE_CASE)
        val valRe = Regex("value\\s*=\\s*[\"']([^\"']*)[\"']", RegexOption.IGNORE_CASE)
        val typeRe = Regex("type\\s*=\\s*[\"']([^\"']+)[\"']", RegexOption.IGNORE_CASE)

        for (m in inputRe.findAll(html)) {
            val attrs = m.groupValues[1]
            val type = typeRe.find(attrs)?.groupValues?.getOrNull(1)?.lowercase() ?: "text"
            if (type in setOf("hidden", "submit", "button", "reset", "image")) continue
            val name = nameRe.find(attrs)?.groupValues?.getOrNull(1) ?: continue
            val value = valRe.find(attrs)?.groupValues?.getOrNull(1)?.let { decodeEntities(it) } ?: ""
            fields.add(ParsedField(label = name, name = name, value = value, readonly = true))
        }
        val action = Regex("<form[^>]*action\\s*=\\s*[\"']([^\"']*)[\"']", RegexOption.IGNORE_CASE)
            .find(html)?.groupValues?.getOrNull(1)
        return ParsedPageData(title, tables, fields, action)
    }
}
