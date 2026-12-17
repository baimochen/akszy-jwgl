package com.akszy.jwgl.data

import java.time.LocalDate
import java.time.format.DateTimeFormatter

data class KBCourse(
    val day: Int,
    val period: Int,
    val name: String,
    val weeks: String,
    val room: String,
    val classes: String = "",
    val extra: String = ""
) {
    val weekSet: Set<Int> by lazy { TimetableParser.weeks(weeks) }

    val shortClasses: String
        get() {
            if (classes.isEmpty()) return ""
            return classes.split(',', '，', '、')
                .map { it.trim().replace(Regex("[:：]\\s*\\d+\\s*$"), "") }
                .filter { it.isNotEmpty() }
                .joinToString("、")
        }

    val calendarTitle: String
        get() = if (shortClasses.isEmpty()) name else "$name（$shortClasses）"

    fun calendarNotes(weekNum: Int? = null): String {
        val lines = mutableListOf<String>()
        if (classes.isNotEmpty()) lines.add("班级：$classes")
        if (weeks.isNotEmpty()) {
            val wk = if (weekNum != null) "$weeks（第 $weekNum 周）" else weeks
            lines.add("周次：$wk")
        }
        if (extra.isNotEmpty()) lines.add("备注：$extra")
        return lines.joinToString("\n")
    }
}

data class KBTable(
    val days: List<String> = emptyList(),
    val periods: List<Pair<String, String>> = emptyList(),
    val courses: List<KBCourse> = emptyList()
)

data class WeekRow(
    val weekNumber: Int,
    val dates: List<LocalDate?>,
    val note: String
)

object TimetableParser {
    val defaultPeriods = listOf(
        "一二节" to "10:00-11:40",
        "三四节" to "12:00-13:40",
        "五六节" to "16:00-17:40",
        "七八节" to "17:50-19:30",
        "九十节" to "20:30-22:30"
    )

    fun weeks(s: String): Set<Int> {
        val out = HashSet<Int>()
        val onlyOdd = s.contains("单")
        val onlyEven = s.contains("双")
        val re = Regex("(\\d+)\\s*(?:-\\s*(\\d+))?")
        for (m in re.findAll(s)) {
            val lo = m.groupValues[1].toIntOrNull() ?: 0
            val hi = m.groupValues[2].toIntOrNull() ?: lo
            for (w in lo..maxOf(lo, hi)) {
                if (w <= 0) continue
                if (onlyOdd && w % 2 == 0) continue
                if (onlyEven && w % 2 == 1) continue
                out.add(w)
            }
        }
        return out
    }

    fun parse(html: String): KBTable {
        val idx = html.indexOf("id=\"kbtable\"")
        if (idx < 0) return KBTable()
        val end = html.indexOf("</table>", idx)
        if (end < 0) return KBTable()
        val seg = html.substring(idx, end)

        val rows = Regex("<tr[^>]*>([\\s\\S]*?)</tr>").findAll(seg).map { it.groupValues[1] }.toList()
        if (rows.size <= 1) return KBTable()

        var days = Regex("<th[^>]*>([\\s\\S]*?)</th>").findAll(rows[0])
            .map { HTMLHelper.strip(it.groupValues[1]) }
            .filter { it.contains("星期") }
            .toList()
        if (days.isEmpty()) days = listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")

        val periods = mutableListOf<Pair<String, String>>()
        val courses = mutableListOf<KBCourse>()
        for (row in rows.drop(1)) {
            val h = Regex("<th[^>]*>([\\s\\S]*?)</th>").find(row)?.groupValues?.getOrNull(1) ?: continue
            val label = HTMLHelper.strip(h)
            if (!label.contains("节")) continue
            val parts = label.split(" ", limit = 2)
            val name = parts.firstOrNull() ?: ""
            val time = parts.getOrNull(1) ?: ""
            val pIndex = periods.size
            periods.add(name to time)

            val cells = Regex("<td[^>]*>([\\s\\S]*?)</td>").findAll(row).map { it.groupValues[1] }.take(7).toList()
            cells.forEachIndexed { d, cell ->
                courses.addAll(parseCell(cell, day = d + 1, period = pIndex))
            }
        }
        return KBTable(days, periods, courses)
    }

    fun parseCell(cell: String, day: Int, period: Int): List<KBCourse> {
        val fullBlocks = Regex("<div[^>]*class=\"kbcontent\"[^>]*>([\\s\\S]*?)</div>").findAll(cell).toList()
        val candidates = if (fullBlocks.isNotEmpty()) fullBlocks else {
            Regex("<div[^>]*class=\"kbcontent1\"[^>]*>([\\s\\S]*?)</div>").findAll(cell).toList()
        }
        val winning = candidates.maxByOrNull { HTMLHelper.strip(it.groupValues[1]).length }
            ?.groupValues?.getOrNull(1)
            ?.takeIf { HTMLHelper.strip(it).isNotEmpty() } ?: return emptyList()

        val out = mutableListOf<KBCourse>()
        val seen = HashSet<String>()
        val normalized = winning.replace(Regex("-{6,}"), "\u0001")
        val isClassLine: (String) -> Boolean = { ln ->
            ln.contains("班") && !ln.startsWith("上课人数") && !ln.startsWith("总学时")
        }
        val isMetaLine: (String) -> Boolean = { ln ->
            ln == "考试" || ln == "考查" || ln == "考试/考查" ||
                ln.startsWith("上课人数") || ln.startsWith("总学时") || ln.startsWith("学时")
        }

        for (chunk in normalized.split("\u0001")) {
            val raw = chunk.replace(Regex("<br\\s*/?>", RegexOption.IGNORE_CASE), "\n")
                .replace(Regex("<[^>]+>"), "")
            val lines = HTMLHelper.decodeEntities(raw).split("\n")
                .map { it.trim() }
                .filter { it.isNotEmpty() }
            val name = lines.firstOrNull() ?: continue
            var weeks = ""
            var room = ""
            val classParts = mutableListOf<String>()
            val extraParts = mutableListOf<String>()

            val wi = lines.indexOfFirst { it.contains("周") }
            if (wi >= 0) {
                weeks = lines[wi]
                var roomIdx: Int? = null
                if (wi + 1 < lines.size) {
                    val cand = lines[wi + 1]
                    if (!isClassLine(cand) && !isMetaLine(cand)) {
                        room = cand
                        roomIdx = wi + 1
                    }
                }
                lines.forEachIndexed { idx, ln ->
                    if (idx != 0 && idx != wi && idx != roomIdx) {
                        if (isClassLine(ln)) classParts.add(ln) else extraParts.add(ln)
                    }
                }
            } else {
                lines.drop(1).forEach { ln ->
                    if (isClassLine(ln)) classParts.add(ln) else extraParts.add(ln)
                }
            }

            val classes = classParts.joinToString("、")
            val key = "$day|$period|$name|$weeks|$classes"
            if (seen.add(key)) {
                out.add(KBCourse(day, period, name, weeks, room, classes, extraParts.joinToString(" · ")))
            }
        }
        return out
    }

    fun parseTeacherIfr(html: String): KBTable {
        val idx = html.indexOf("id=\"kbtable\"")
        if (idx < 0) return KBTable()
        val end = html.indexOf("</table>", idx)
        if (end < 0) return KBTable()
        val seg = html.substring(idx, end)

        val days = listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")
        val courses = mutableListOf<KBCourse>()
        val rows = Regex("<tr[^>]*>([\\s\\S]*?)</tr>").findAll(seg).map { it.groupValues[1] }.toList()
        for (row in rows) {
            val cells = Regex("<td[^>]*>([\\s\\S]*?)</td>").findAll(row).map { it.groupValues[1] }.toList()
            if (cells.size < 36) continue
            for (i in 0 until 35) {
                val day = i / 5 + 1
                val period = i % 5
                courses.addAll(parseCell(cells[i + 1], day, period))
            }
        }
        return KBTable(days, defaultPeriods, courses)
    }

    fun semesters(html: String, selectName: String = "xnxqh"): List<Pair<String, String>> {
        val block = Regex("<select[^>]*name=[\"']$selectName[\"'][^>]*>([\\s\\S]*?)</select>")
            .find(html)?.groupValues?.getOrNull(1) ?: return emptyList()
        return Regex("<option[^>]*value=[\"']([^\"']*)[\"'][^>]*>([^<]*)")
            .findAll(block)
            .mapNotNull { m ->
                val v = m.groupValues[1].trim()
                val l = HTMLHelper.strip(m.groupValues[2])
                if (v.isNotEmpty() && l.isNotEmpty() && !l.contains("请选择")) v to l else null
            }
            .toList()
    }

    fun parseWeeks(html: String): List<WeekRow> {
        val rows = Regex("<tr[^>]*>([\\s\\S]*?)</tr>").findAll(html).map { it.groupValues[1] }.toList()
        val out = mutableListOf<WeekRow>()
        val dateRe = Regex("title='(\\d{4})年(\\d{1,2})月(\\d{1,2})'")
        for (row in rows) {
            val dates = dateRe.findAll(row).mapNotNull { m ->
                runCatching {
                    LocalDate.of(m.groupValues[1].toInt(), m.groupValues[2].toInt(), m.groupValues[3].toInt())
                }.getOrNull()
            }.toList()
            if (dates.size < 7) continue
            val num = Regex("<td[^>]*>\\s*(\\d{1,2})\\s*</td>").find(row)?.groupValues?.getOrNull(1)?.toIntOrNull()
                ?: continue
            val note = Regex("<textarea[^>]*>([\\s\\S]*?)</textarea>").find(row)?.groupValues?.getOrNull(1)
                ?.let { HTMLHelper.strip(it) } ?: ""
            out.add(WeekRow(num, dates.take(7), note))
        }
        return out.sortedBy { it.weekNumber }
    }

    fun week1(html: String): LocalDate? {
        Regex("<td>\\s*1\\s*</td>\\s*<td[^>]*title='(\\d{4})年(\\d{1,2})月(\\d{1,2})'").find(html)?.let { m ->
            return runCatching {
                LocalDate.of(m.groupValues[1].toInt(), m.groupValues[2].toInt(), m.groupValues[3].toInt())
            }.getOrNull()
        }
        val m = Regex("title='(\\d{4})年(\\d{1,2})月(\\d{1,2})'").find(html) ?: return null
        return runCatching {
            LocalDate.of(m.groupValues[1].toInt(), m.groupValues[2].toInt(), m.groupValues[3].toInt())
        }.getOrNull()
    }
}

object ICSExporter {
    fun buildICS(table: KBTable, week1: LocalDate): String {
        val out = mutableListOf(
            "BEGIN:VCALENDAR",
            "VERSION:2.0",
            "PRODID:-//akszy-android//CN",
            "CALSCALE:GREGORIAN",
            "METHOD:PUBLISH",
            "X-WR-CALNAME:教师课表",
            "X-WR-TIMEZONE:Asia/Shanghai"
        )
        val dtFmt = DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss")
        val stamp = java.time.ZonedDateTime.now(java.time.ZoneOffset.UTC)
            .format(DateTimeFormatter.ofPattern("yyyyMMdd'T'HHmmss'Z'"))

        for (c in table.courses) {
            val timeStr = table.periods.getOrNull(c.period)?.second ?: continue
            val times = parseTimes(timeStr) ?: continue
            for (w in c.weekSet.sorted()) {
                val date = week1.plusDays(((w - 1) * 7 + (c.day - 1)).toLong())
                val start = date.atTime(times[0], times[1])
                val end = date.atTime(times[2], times[3])
                val uid = "${c.name.hashCode()}-${c.classes.hashCode()}-${date}-${times[0]}@akszy"
                out.addAll(
                    listOf(
                        "BEGIN:VEVENT",
                        "UID:$uid",
                        "DTSTAMP:$stamp",
                        "DTSTART;TZID=Asia/Shanghai:${start.format(dtFmt)}",
                        "DTEND;TZID=Asia/Shanghai:${end.format(dtFmt)}",
                        "SUMMARY:${esc(c.calendarTitle)}",
                        "LOCATION:${esc(c.room)}",
                        "DESCRIPTION:${esc(c.calendarNotes(w))}",
                        "END:VEVENT"
                    )
                )
            }
        }
        out.add("END:VCALENDAR")
        return out.joinToString("\r\n") + "\r\n"
    }

    fun parseTimes(s: String): List<Int>? {
        val nums = Regex("\\d+").findAll(s).mapNotNull { it.value.toIntOrNull() }.toList()
        return if (nums.size >= 4) nums.take(4) else null
    }

    private fun esc(s: String): String =
        s.replace("\\", "\\\\").replace(";", "\\;").replace(",", "\\,").replace("\n", "\\n")
}
