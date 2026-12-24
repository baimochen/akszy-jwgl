package com.akszy.jwgl.ui.lookup

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import com.akszy.jwgl.data.*
import com.akszy.jwgl.network.AcademicNet
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun LookupScreen(
    initialKind: LookupKind = LookupKind.TEACHER,
    initialName: String = "",
    autoQuery: Boolean = false,
    onBack: (() -> Unit)? = null
) {
    val scope = rememberCoroutineScope()
    var kind by remember { mutableStateOf(initialKind) }
    var keyword by remember { mutableStateOf("") }
    var selectedId by remember { mutableStateOf("") }
    var suggestions by remember { mutableStateOf<List<LookupSuggestion>>(emptyList()) }
    var semesters by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var selectedSem by remember { mutableStateOf("") }
    var table by remember { mutableStateOf(KBTable()) }
    var week1 by remember { mutableStateOf<LocalDate?>(null) }
    var week by remember { mutableIntStateOf(1) }
    var loading by remember { mutableStateOf(false) }
    var error by remember { mutableStateOf<String?>(null) }
    var suggestJob by remember { mutableStateOf<Job?>(null) }
    var showSemMenu by remember { mutableStateOf(false) }

    LaunchedEffect(initialKind, initialName) {
        kind = initialKind
        val prefill = initialName.trim()
        if (prefill.isNotEmpty() && keyword.isEmpty()) {
            keyword = prefill
        }
    }

    LaunchedEffect(Unit) {
        runCatching {
            val html = AcademicNet.get("/jsxsd/kbcx/kbxx_teacher")
            val sems = TimetableParser.semesters(html, "xnxqh")
            val w1 = runCatching { AcademicNet.get("/jsxsd/jxzl/jxzl_query") }.getOrNull()?.let { TimetableParser.week1(it) }
            sems to w1
        }.onSuccess { (sems, w1) ->
            if (sems.isNotEmpty()) {
                semesters = sems
                if (selectedSem.isEmpty()) selectedSem = sems.first().first
            }
            if (w1 != null) {
                week1 = w1
                week = maxOf(1, (ChronoUnit.DAYS.between(w1, LocalDate.now()).toInt() / 7) + 1).coerceIn(1, 20)
            }
        }
        val prefill = initialName.trim()
        if (autoQuery && prefill.isNotEmpty()) {
            val (path, param) = when (kind) {
                LookupKind.TEACHER -> "/jsxsd/kbcx/queryJs" to "skjs"
                LookupKind.CLASS -> "/jsxsd/kbcx/querySkbj" to "skbj"
                LookupKind.CLASSROOM -> "/jsxsd/kbcx/queryJs2" to "skjs"
                LookupKind.COURSE -> "/jsxsd/kbcx/queryKc" to "kcmc"
            }
            var resolvedId = ""
            var resolvedLabel = prefill
            runCatching {
                val raw = AcademicNet.post(path, mapOf(param to prefill, "maxRow" to "10"))
                val arr = JSONObject(raw).optJSONArray("list") ?: return@runCatching
                val matched = (0 until arr.length()).mapNotNull { i ->
                    val o = arr.optJSONObject(i) ?: return@mapNotNull null
                    val (id, label) = when (kind) {
                        LookupKind.TEACHER -> o.optString("jg0101id") to o.optString("jsxm")
                        LookupKind.CLASS -> o.optString("xx04id") to o.optString("bj")
                        LookupKind.CLASSROOM -> o.optString("jsid") to o.optString("jsmc")
                        LookupKind.COURSE -> o.optString("jx02id") to o.optString("kcmc")
                    }
                    if (id.isNotEmpty() && label.isNotEmpty()) id to label else null
                }
                val exact = matched.firstOrNull { it.second == prefill } ?: matched.firstOrNull()
                if (exact != null) {
                    resolvedId = exact.first
                    resolvedLabel = exact.second
                }
            }
            keyword = resolvedLabel
            selectedId = resolvedId
            // Inline query call after meta loads
            loading = true
            error = null
            suggestions = emptyList()
            val (qPath, qForm) = when (kind) {
                LookupKind.TEACHER -> "/jsxsd/kbcx/kbxx_teacher_ifr" to buildMap {
                    put("skjs", resolvedLabel)
                    if (resolvedId.isNotEmpty()) put("skjsid", resolvedId)
                    if (selectedSem.isNotEmpty()) put("xnxqid", selectedSem)
                }
                LookupKind.CLASS -> "/jsxsd/kbcx/kbxx_xzb_ifr" to buildMap {
                    put("skbj", resolvedLabel)
                    if (resolvedId.isNotEmpty()) put("skbjid", resolvedId)
                    if (selectedSem.isNotEmpty()) put("xnxqh", selectedSem)
                }
                LookupKind.CLASSROOM -> "/jsxsd/kbcx/kbxx_classroom_ifr" to buildMap {
                    put("skjs", resolvedLabel)
                    if (resolvedId.isNotEmpty()) put("skjsid", resolvedId)
                    if (selectedSem.isNotEmpty()) put("xnxqh", selectedSem)
                }
                LookupKind.COURSE -> "/jsxsd/kbcx/kbxx_kc_ifr" to buildMap {
                    put("kcmc", resolvedLabel.replace(Regex("^\\([^)]+\\)"), ""))
                    if (resolvedId.isNotEmpty()) put("kcid", resolvedId)
                    if (selectedSem.isNotEmpty()) put("xnxqh", selectedSem)
                }
            }
            runCatching {
                val html = AcademicNet.post(qPath, qForm)
                TimetableParser.parseTeacherIfr(html)
            }.onSuccess { t ->
                table = t
                if (t.courses.isEmpty()) error = "未查到「$resolvedLabel」的排课记录"
            }.onFailure { e ->
                error = "查询失败：${e.message}"
            }
            loading = false
        }
    }

    fun executeQuery(targetKey: String = keyword, targetId: String = selectedId) {
        val k = targetKey.trim()
        if (k.isEmpty()) return
        scope.launch {
            loading = true
            error = null
            suggestions = emptyList()
            val (path, form) = when (kind) {
                LookupKind.TEACHER -> "/jsxsd/kbcx/kbxx_teacher_ifr" to buildMap {
                    put("skjs", k)
                    if (targetId.isNotEmpty()) put("skjsid", targetId)
                    if (selectedSem.isNotEmpty()) put("xnxqid", selectedSem)
                }
                LookupKind.CLASS -> "/jsxsd/kbcx/kbxx_xzb_ifr" to buildMap {
                    put("skbj", k)
                    if (targetId.isNotEmpty()) put("skbjid", targetId)
                    if (selectedSem.isNotEmpty()) put("xnxqh", selectedSem)
                }
                LookupKind.CLASSROOM -> "/jsxsd/kbcx/kbxx_classroom_ifr" to buildMap {
                    put("skjs", k)
                    if (targetId.isNotEmpty()) put("skjsid", targetId)
                    if (selectedSem.isNotEmpty()) put("xnxqh", selectedSem)
                }
                LookupKind.COURSE -> "/jsxsd/kbcx/kbxx_kc_ifr" to buildMap {
                    put("kcmc", k.replace(Regex("^\\([^)]+\\)"), ""))
                    if (targetId.isNotEmpty()) put("kcid", targetId)
                    if (selectedSem.isNotEmpty()) put("xnxqh", selectedSem)
                }
            }
            runCatching {
                val html = AcademicNet.post(path, form)
                TimetableParser.parseTeacherIfr(html)
            }.onSuccess { t ->
                table = t
                if (t.courses.isEmpty()) error = "未查到「$k」的排课记录"
            }.onFailure { e ->
                error = "查询失败：${e.message}"
            }
            loading = false
        }
    }

    fun triggerAutocomplete(q: String) {
        suggestJob?.cancel()
        val trimmed = q.trim()
        if (trimmed.isEmpty()) {
            suggestions = emptyList()
            return
        }
        val activeKind = kind
        suggestJob = scope.launch {
            delay(240)
            val (path, param) = when (activeKind) {
                LookupKind.TEACHER -> "/jsxsd/kbcx/queryJs" to "skjs"
                LookupKind.CLASS -> "/jsxsd/kbcx/querySkbj" to "skbj"
                LookupKind.CLASSROOM -> "/jsxsd/kbcx/queryJs2" to "skjs"
                LookupKind.COURSE -> "/jsxsd/kbcx/queryKc" to "kcmc"
            }
            val list = runCatching {
                val raw = AcademicNet.post(path, mapOf(param to trimmed, "maxRow" to "10"))
                val arr = JSONObject(raw).optJSONArray("list") ?: return@runCatching emptyList()
                (0 until arr.length()).mapNotNull { i ->
                    val o = arr.optJSONObject(i) ?: return@mapNotNull null
                    val (id, label) = when (activeKind) {
                        LookupKind.TEACHER -> o.optString("jg0101id") to o.optString("jsxm")
                        LookupKind.CLASS -> o.optString("xx04id") to o.optString("bj")
                        LookupKind.CLASSROOM -> o.optString("jsid") to o.optString("jsmc")
                        LookupKind.COURSE -> o.optString("jx02id") to o.optString("kcmc")
                    }
                    if (id.isNotEmpty() && label.isNotEmpty()) LookupSuggestion(id, label) else null
                }
            }.getOrDefault(emptyList())
            if (activeKind == kind) suggestions = list
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("查课表", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    if (onBack != null) {
                        IconButton(onClick = onBack) {
                            Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                        }
                    }
                }
            )
        }
    ) { padding ->
        Column(
            modifier = Modifier.fillMaxSize().padding(padding).padding(horizontal = 16.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Row(modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                LookupKind.entries.forEach { item ->
                    FilterChip(
                        selected = kind == item,
                        onClick = {
                            kind = item
                            selectedId = ""
                            suggestions = emptyList()
                        },
                        label = { Text(item.title) }
                    )
                }
            }

            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                OutlinedTextField(
                    value = keyword,
                    onValueChange = {
                        keyword = it
                        selectedId = ""
                        triggerAutocomplete(it)
                    },
                    placeholder = { Text(kind.hint, maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis) },
                    singleLine = true,
                    leadingIcon = { Icon(Icons.Rounded.Search, null) },
                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Search),
                    keyboardActions = KeyboardActions(onSearch = { executeQuery() }),
                    modifier = Modifier.weight(1f),
                    shape = RoundedCornerShape(14.dp)
                )
                Button(onClick = { executeQuery() }, enabled = !loading && keyword.isNotBlank()) {
                    Text("查询")
                }
            }

            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                if (semesters.isNotEmpty()) {
                    Box {
                        val cur = semesters.firstOrNull { it.first == selectedSem }?.second ?: selectedSem
                        OutlinedButton(onClick = { showSemMenu = true }) {
                            Text(cur)
                            Icon(Icons.Rounded.ArrowDropDown, null)
                        }
                        DropdownMenu(expanded = showSemMenu, onDismissRequest = { showSemMenu = false }) {
                            semesters.forEach { (v, l) ->
                                DropdownMenuItem(text = { Text(l) }, onClick = {
                                    selectedSem = v
                                    showSemMenu = false
                                    if (keyword.isNotBlank() && table.courses.isNotEmpty()) {
                                        executeQuery()
                                    }
                                })
                            }
                        }
                    }
                }
                Spacer(Modifier.weight(1f))
                if (table.courses.isNotEmpty()) {
                    IconButton(onClick = { if (week > 1) week-- }) { Icon(Icons.Rounded.ChevronLeft, null) }
                    Text("第 $week 周", fontWeight = FontWeight.Medium)
                    IconButton(onClick = { if (week < 25) week++ }) { Icon(Icons.Rounded.ChevronRight, null) }
                }
            }

            if (suggestions.isNotEmpty()) {
                OutlinedCard(shape = RoundedCornerShape(14.dp)) {
                    Column {
                        suggestions.take(6).forEachIndexed { i, sug ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable {
                                        keyword = sug.label
                                        selectedId = sug.id
                                        executeQuery(sug.label, sug.id)
                                    }
                                    .padding(horizontal = 14.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(sug.label, style = MaterialTheme.typography.bodyMedium)
                            }
                            if (i < minOf(suggestions.size, 6) - 1) HorizontalDivider()
                        }
                    }
                }
            }

            when {
                loading -> Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator()
                }
                error != null -> Text(error ?: "", color = MaterialTheme.colorScheme.error)
                table.courses.isEmpty() -> Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Text("支持按教师、班级、教室或课程名联想查课表", color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                else -> {
                    val weekNames = listOf("", "周一", "周二", "周三", "周四", "周五", "周六", "周日")
                    val visible = table.courses
                        .filter { it.weekSet.isEmpty() || it.weekSet.contains(week) }
                        .sortedWith(compareBy({ it.day }, { it.period }))
                    Column(
                        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        visible.forEach { c ->
                            val p = table.periods.getOrNull(c.period)
                            OutlinedCard(shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(
                                        "${weekNames.getOrElse(c.day) { "" }} · ${p?.first ?: "第${c.period + 1}节"} ${p?.second ?: ""}",
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.primary
                                    )
                                    Text(c.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
                                    val meta = listOf(c.shortClasses, c.room, c.weeks).filter { it.isNotEmpty() }.joinToString(" · ")
                                    if (meta.isNotEmpty()) {
                                        Text(meta, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                }
                            }
                        }
                        Spacer(Modifier.height(12.dp))
                    }
                }
            }
        }
    }
}
