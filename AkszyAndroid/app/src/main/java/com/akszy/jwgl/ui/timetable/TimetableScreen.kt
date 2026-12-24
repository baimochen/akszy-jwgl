package com.akszy.jwgl.ui.timetable

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.provider.CalendarContract
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.core.content.FileProvider
import com.akszy.jwgl.data.ICSExporter
import com.akszy.jwgl.data.KBCourse
import com.akszy.jwgl.data.KBTable
import com.akszy.jwgl.data.TimetableParser
import com.akszy.jwgl.network.AcademicNet
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TimetableScreen() {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var table by remember { mutableStateOf(KBTable()) }
    var week1 by remember { mutableStateOf<LocalDate?>(null) }
    var semesters by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var selectedSem by remember { mutableStateOf("") }
    var selectedWeek by remember { mutableIntStateOf(1) }
    var selectedDay by remember { mutableIntStateOf(LocalDate.now().dayOfWeek.value) }
    var showGrid by remember { mutableStateOf(false) }
    var loading by remember { mutableStateOf(true) }
    var error by remember { mutableStateOf<String?>(null) }
    var showSemMenu by remember { mutableStateOf(false) }
    var showExportMenu by remember { mutableStateOf(false) }
    var selectedCourse by remember { mutableStateOf<KBCourse?>(null) }

    fun load(sem: String? = null) {
        scope.launch {
            loading = true
            error = null
            runCatching {
                val html = if (sem.isNullOrEmpty()) {
                    AcademicNet.get("/jsxsd/jskb/jskb_list.do")
                } else {
                    AcademicNet.post("/jsxsd/jskb/jskb_list.do", mapOf("xnxq01id" to sem))
                }
                val parsed = TimetableParser.parse(html)
                val sems = TimetableParser.semesters(html, "xnxq01id")
                val w1 = runCatching { AcademicNet.get("/jsxsd/jxzl/jxzl_query") }.getOrNull()
                    ?.let { TimetableParser.week1(it) }
                Triple(parsed, sems, w1)
            }.onSuccess { (parsed, sems, w1) ->
                table = parsed
                if (sems.isNotEmpty()) {
                    semesters = sems
                    if (selectedSem.isEmpty()) selectedSem = sems.first().first
                }
                if (w1 != null) {
                    week1 = w1
                    val cw = maxOf(1, (ChronoUnit.DAYS.between(w1, LocalDate.now()).toInt() / 7) + 1)
                    selectedWeek = cw.coerceIn(1, 20)
                }
            }.onFailure { e ->
                error = e.message
            }
            loading = false
        }
    }

    LaunchedEffect(Unit) { load() }

    Scaffold(
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        topBar = {
            TopAppBar(
                expandedHeight = 50.dp,
                title = { Text("我的课表", fontWeight = FontWeight.Bold) },
                actions = {
                    IconButton(onClick = { showGrid = !showGrid }) {
                        Icon(
                            if (showGrid) Icons.Rounded.ViewDay else Icons.Rounded.GridView,
                            contentDescription = "切换视图"
                        )
                    }
                    Box {
                        IconButton(onClick = { showExportMenu = true }, enabled = table.courses.isNotEmpty()) {
                            Icon(Icons.Rounded.IosShare, contentDescription = "导出日历")
                        }
                        DropdownMenu(expanded = showExportMenu, onDismissRequest = { showExportMenu = false }) {
                            DropdownMenuItem(
                                text = { Text("导出 .ics 日历文件") },
                                leadingIcon = { Icon(Icons.Rounded.Event, null) },
                                onClick = {
                                    showExportMenu = false
                                    shareICS(context, table, week1 ?: LocalDate.now())
                                }
                            )
                            DropdownMenuItem(
                                text = { Text("写入当前周课程到系统日历") },
                                leadingIcon = { Icon(Icons.Rounded.CalendarToday, null) },
                                onClick = {
                                    showExportMenu = false
                                    val weekCourses = table.courses.filter { it.weekSet.contains(selectedWeek) }
                                        .ifEmpty { table.courses }
                                    val baseDate = week1 ?: LocalDate.now()
                                    if (weekCourses.isNotEmpty()) {
                                        // 逐门写入当前周全部课程（优先批量通过 .ics 分享）
                                        if (weekCourses.size == 1) {
                                            insertCourseToSystemCalendar(context, weekCourses.first(), table, baseDate, selectedWeek)
                                        } else {
                                            shareICS(context, table.copy(courses = weekCourses), baseDate)
                                        }
                                    }
                                }
                            )
                            HorizontalDivider()
                            DropdownMenuItem(
                                text = { Text("导出 CSV 表格文件") },
                                leadingIcon = { Icon(Icons.Rounded.TableChart, null) },
                                onClick = {
                                    showExportMenu = false
                                    shareCSV(context, table, selectedSem)
                                }
                            )
                            DropdownMenuItem(
                                text = { Text("导出 JSON 数据文件") },
                                leadingIcon = { Icon(Icons.Rounded.DataObject, null) },
                                onClick = {
                                    showExportMenu = false
                                    shareJSON(context, table, selectedSem, week1)
                                }
                            )
                        }
                    }
                    IconButton(onClick = { load(selectedSem.takeIf { it.isNotEmpty() }) }) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "刷新")
                    }
                }
            )
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .padding(horizontal = 14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            // 学期 + 周次栏
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (semesters.size > 1) {
                    Box {
                        val curLabel = semesters.firstOrNull { it.first == selectedSem }?.second ?: selectedSem
                        OutlinedButton(onClick = { showSemMenu = true }, contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)) {
                            Text(curLabel, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Icon(Icons.Rounded.ArrowDropDown, null)
                        }
                        DropdownMenu(expanded = showSemMenu, onDismissRequest = { showSemMenu = false }) {
                            semesters.forEach { (v, l) ->
                                DropdownMenuItem(
                                    text = { Text(l) },
                                    onClick = {
                                        selectedSem = v
                                        showSemMenu = false
                                        load(v)
                                    }
                                )
                            }
                        }
                    }
                } else if (semesters.size == 1) {
                    Surface(
                        color = MaterialTheme.colorScheme.secondaryContainer,
                        shape = RoundedCornerShape(999.dp)
                    ) {
                        Text(
                            semesters.first().second,
                            style = MaterialTheme.typography.labelMedium,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 6.dp)
                        )
                    }
                }
                Spacer(Modifier.weight(1f))
                IconButton(onClick = { if (selectedWeek > 1) selectedWeek-- }) {
                    Icon(Icons.Rounded.ChevronLeft, null)
                }
                Text("第 $selectedWeek 周", fontWeight = FontWeight.SemiBold)
                IconButton(onClick = { if (selectedWeek < 25) selectedWeek++ }) {
                    Icon(Icons.Rounded.ChevronRight, null)
                }
            }

            if (loading) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator()
                }
            } else if (error != null) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(error ?: "", color = MaterialTheme.colorScheme.error)
                        Button(onClick = { load(selectedSem.takeIf { it.isNotEmpty() }) }) { Text("重试") }
                    }
                }
            } else if (!showGrid) {
                val weekdays = listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日")
                Row(
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    weekdays.forEachIndexed { index, label ->
                        val day = index + 1
                        FilterChip(
                            selected = selectedDay == day,
                            onClick = { selectedDay = day },
                            label = { Text(label) }
                        )
                    }
                }

                val dayCourses = table.courses
                    .filter { it.day == selectedDay && (it.weekSet.isEmpty() || it.weekSet.contains(selectedWeek)) }
                    .sortedBy { it.period }

                Column(
                    modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    if (dayCourses.isEmpty()) {
                        OutlinedCard(modifier = Modifier.fillMaxWidth(), shape = RoundedCornerShape(16.dp)) {
                            Row(
                                modifier = Modifier.padding(20.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(10.dp)
                            ) {
                                Icon(Icons.Rounded.FreeBreakfast, null, tint = MaterialTheme.colorScheme.primary)
                                Text("第 $selectedWeek 周 ${weekdays[selectedDay - 1]} 暂无排课")
                            }
                        }
                    } else {
                        dayCourses.forEach { c ->
                            DayCourseCard(
                                course = c,
                                table = table,
                                onClick = { selectedCourse = c },
                                onAddCalendar = {
                                    insertCourseToSystemCalendar(context, c, table, week1 ?: LocalDate.now(), selectedWeek)
                                }
                            )
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                }
            } else {
                // 紧凑周网格视图
                val daysShort = listOf("一", "二", "三", "四", "五", "六", "日")
                Column(modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
                    val periods = table.periods.ifEmpty { TimetableParser.defaultPeriods }
                    periods.forEachIndexed { pIdx, pPair ->
                        Text(
                            "${pPair.first} ${pPair.second}",
                            style = MaterialTheme.typography.labelMedium,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(vertical = 6.dp)
                        )
                        Row(
                            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            (1..7).forEach { day ->
                                val hits = table.courses.filter {
                                    it.day == day && it.period == pIdx && (it.weekSet.isEmpty() || it.weekSet.contains(selectedWeek))
                                }
                                Surface(
                                    shape = RoundedCornerShape(12.dp),
                                    tonalElevation = if (hits.isEmpty()) 0.dp else 2.dp,
                                    color = if (hits.isEmpty()) MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.3f)
                                    else MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.55f),
                                    modifier = Modifier
                                        .width(120.dp)
                                        .heightIn(min = 72.dp)
                                        .clip(RoundedCornerShape(12.dp))
                                        .clickable(enabled = hits.isNotEmpty()) {
                                            selectedCourse = hits.first()
                                        }
                                ) {
                                    Column(modifier = Modifier.padding(8.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                        Text("周${daysShort[day - 1]}", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                        hits.forEach { c ->
                                            Text(c.name, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold, maxLines = 2)
                                            if (c.room.isNotEmpty()) {
                                                Text(c.room, style = MaterialTheme.typography.labelSmall, maxLines = 1)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    Spacer(Modifier.height(16.dp))
                }
            }
        }
    }

    selectedCourse?.let { course ->
        CourseDetailBottomSheet(
            course = course,
            table = table,
            selectedWeek = selectedWeek,
            onDismiss = { selectedCourse = null },
            onCopy = { text ->
                val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                cm.setPrimaryClip(ClipData.newPlainText("course", text))
                Toast.makeText(context, "已复制课程信息", Toast.LENGTH_SHORT).show()
            },
            onAddCalendar = {
                selectedCourse = null
                insertCourseToSystemCalendar(context, course, table, week1 ?: LocalDate.now(), selectedWeek)
            }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun CourseDetailBottomSheet(
    course: KBCourse,
    table: KBTable,
    selectedWeek: Int,
    onDismiss: () -> Unit,
    onCopy: (String) -> Unit,
    onAddCalendar: () -> Unit
) {
    val weekdays = listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")
    val p = table.periods.getOrNull(course.period) ?: TimetableParser.defaultPeriods.getOrNull(course.period)
    val periodText = listOfNotNull(p?.first, p?.second?.takeIf { it.isNotEmpty() }).joinToString(" · ")
        .ifEmpty { "第${course.period + 1}节" }
    val dayText = weekdays.getOrNull(course.day - 1) ?: "第${course.day}天"
    val inCurrentWeek = course.weekSet.isEmpty() || course.weekSet.contains(selectedWeek)
    val copySummary = buildString {
        appendLine("课程：${course.name}")
        appendLine("时间：$dayText $periodText")
        if (course.room.isNotEmpty()) appendLine("地点：${course.room}")
        if (course.weeks.isNotEmpty()) appendLine("周次：${course.weeks}")
        if (course.classes.isNotEmpty()) appendLine("班级：${course.classes}")
        if (course.extra.isNotEmpty()) appendLine("备注：${course.extra}")
    }.trim()

    ModalBottomSheet(onDismissRequest = onDismiss) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 20.dp)
                .padding(bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    course.name,
                    style = MaterialTheme.typography.titleLarge,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier.weight(1f)
                )
                Surface(
                    color = if (inCurrentWeek) MaterialTheme.colorScheme.primaryContainer else MaterialTheme.colorScheme.surfaceVariant,
                    shape = RoundedCornerShape(999.dp)
                ) {
                    Text(
                        if (inCurrentWeek) "第 $selectedWeek 周上课" else "非本周",
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.padding(horizontal = 10.dp, vertical = 4.dp)
                    )
                }
            }
            HorizontalDivider(thickness = 0.5.dp)
            CourseDetailRow(Icons.Rounded.Schedule, "节次时间", "$dayText · $periodText")
            if (course.room.isNotEmpty()) {
                CourseDetailRow(Icons.Rounded.Room, "上课教室", course.room)
            }
            if (course.weeks.isNotEmpty()) {
                CourseDetailRow(Icons.Rounded.DateRange, "授课周次", course.weeks)
            }
            if (course.classes.isNotEmpty()) {
                CourseDetailRow(Icons.Rounded.Groups, "授课班级", course.classes)
            }
            if (course.extra.isNotEmpty()) {
                CourseDetailRow(Icons.Rounded.Info, "备注信息", course.extra)
            }
            Spacer(Modifier.height(4.dp))
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                OutlinedButton(
                    onClick = { onCopy(copySummary) },
                    modifier = Modifier.weight(1f)
                ) {
                    Icon(Icons.Rounded.ContentCopy, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("复制信息")
                }
                Button(
                    onClick = onAddCalendar,
                    modifier = Modifier.weight(1f)
                ) {
                    Icon(Icons.Rounded.EventAvailable, null, modifier = Modifier.size(16.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("写入日历")
                }
            }
        }
    }
}

@Composable
private fun CourseDetailRow(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.Top,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Icon(icon, null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(18.dp).padding(top = 2.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Text(value, style = MaterialTheme.typography.bodyMedium)
        }
    }
}

@Composable
private fun DayCourseCard(
    course: KBCourse,
    table: KBTable,
    onClick: () -> Unit,
    onAddCalendar: () -> Unit
) {
    val p = table.periods.getOrNull(course.period)
    OutlinedCard(
        onClick = onClick,
        shape = RoundedCornerShape(16.dp),
        modifier = Modifier.fillMaxWidth()
    ) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Surface(
                    color = MaterialTheme.colorScheme.primaryContainer,
                    shape = RoundedCornerShape(8.dp)
                ) {
                    Text(
                        "${p?.first ?: "第${course.period + 1}节"} ${p?.second ?: ""}".trim(),
                        style = MaterialTheme.typography.labelSmall,
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 4.dp),
                        fontWeight = FontWeight.SemiBold
                    )
                }
                Spacer(Modifier.weight(1f))
                IconButton(onClick = onAddCalendar, modifier = Modifier.size(28.dp)) {
                    Icon(Icons.Rounded.EventAvailable, contentDescription = "写入日历", modifier = Modifier.size(18.dp))
                }
            }
            Text(course.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            if (course.shortClasses.isNotEmpty()) {
                Text("班级：${course.shortClasses}", style = MaterialTheme.typography.bodySmall)
            }
            val meta = listOf(course.room, course.weeks, course.extra).filter { it.isNotEmpty() }.joinToString(" · ")
            if (meta.isNotEmpty()) {
                Text(meta, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

private fun shareICS(context: Context, table: KBTable, week1: LocalDate) {
    runCatching {
        val dir = File(context.cacheDir, "exports").apply { mkdirs() }
        val file = File(dir, "akszy_timetable.ics")
        file.writeText(ICSExporter.buildICS(table, week1), Charsets.UTF_8)
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "text/calendar"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(intent, "导出课表 (.ics)"))
    }.onFailure {
        Toast.makeText(context, "导出失败：${it.message}", Toast.LENGTH_SHORT).show()
    }
}

private fun csvEscape(value: String): String {
    val escaped = value.replace("\"", "\"\"")
    return if (escaped.contains(',') || escaped.contains('"') || escaped.contains('\n')) "\"$escaped\"" else escaped
}

private fun shareCSV(context: Context, table: KBTable, semester: String) {
    runCatching {
        val weekdays = listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日")
        val sb = StringBuilder("\uFEFF")
        sb.appendLine("学期,星期,节次,时间,课程名称,周次,教室,班级,备注")
        table.courses.sortedWith(compareBy({ it.day }, { it.period })).forEach { c ->
            val p = table.periods.getOrNull(c.period) ?: TimetableParser.defaultPeriods.getOrNull(c.period)
            val dayLabel = weekdays.getOrNull(c.day - 1) ?: "第${c.day}天"
            val row = listOf(
                semester,
                dayLabel,
                p?.first ?: "第${c.period + 1}节",
                p?.second.orEmpty(),
                c.name,
                c.weeks,
                c.room,
                c.classes,
                c.extra
            ).joinToString(",") { csvEscape(it) }
            sb.appendLine(row)
        }
        val dir = File(context.cacheDir, "exports").apply { mkdirs() }
        val file = File(dir, "akszy_timetable.csv")
        file.writeText(sb.toString(), Charsets.UTF_8)
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "text/csv"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(intent, "导出课表 (.csv)"))
    }.onFailure {
        Toast.makeText(context, "导出 CSV 失败：${it.message}", Toast.LENGTH_SHORT).show()
    }
}

private fun shareJSON(context: Context, table: KBTable, semester: String, week1: LocalDate?) {
    runCatching {
        val root = JSONObject().apply {
            put("semester", semester)
            if (week1 != null) put("week1", week1.toString())
            val arr = JSONArray()
            table.courses.sortedWith(compareBy({ it.day }, { it.period })).forEach { c ->
                val p = table.periods.getOrNull(c.period) ?: TimetableParser.defaultPeriods.getOrNull(c.period)
                arr.put(
                    JSONObject().apply {
                        put("day", c.day)
                        put("period", c.period)
                        put("periodLabel", p?.first ?: "第${c.period + 1}节")
                        put("time", p?.second.orEmpty())
                        put("name", c.name)
                        put("weeks", c.weeks)
                        put("room", c.room)
                        put("classes", c.classes)
                        put("extra", c.extra)
                    }
                )
            }
            put("courses", arr)
        }
        val dir = File(context.cacheDir, "exports").apply { mkdirs() }
        val file = File(dir, "akszy_timetable.json")
        file.writeText(root.toString(2), Charsets.UTF_8)
        val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "application/json"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(intent, "导出课表 (.json)"))
    }.onFailure {
        Toast.makeText(context, "导出 JSON 失败：${it.message}", Toast.LENGTH_SHORT).show()
    }
}

private fun insertCourseToSystemCalendar(context: Context, c: KBCourse, table: KBTable, week1: LocalDate, weekNum: Int) {
    val timeStr = table.periods.getOrNull(c.period)?.second ?: "10:00-11:40"
    val nums = ICSExporter.parseTimes(timeStr) ?: listOf(10, 0, 11, 40)
    val date = week1.plusDays(((weekNum - 1) * 7 + (c.day - 1)).toLong())
    val zone = ZoneId.of("Asia/Shanghai")
    val startMs = date.atTime(nums[0], nums[1]).atZone(zone).toInstant().toEpochMilli()
    val endMs = date.atTime(nums[2], nums[3]).atZone(zone).toInstant().toEpochMilli()

    val intent = Intent(Intent.ACTION_INSERT).apply {
        data = CalendarContract.Events.CONTENT_URI
        putExtra(CalendarContract.Events.TITLE, c.calendarTitle)
        putExtra(CalendarContract.Events.EVENT_LOCATION, c.room)
        putExtra(CalendarContract.Events.DESCRIPTION, c.calendarNotes(weekNum))
        putExtra(CalendarContract.EXTRA_EVENT_BEGIN_TIME, startMs)
        putExtra(CalendarContract.EXTRA_EVENT_END_TIME, endMs)
    }
    runCatching { context.startActivity(intent) }.onFailure {
        Toast.makeText(context, "未能打开系统日历", Toast.LENGTH_SHORT).show()
    }
}
