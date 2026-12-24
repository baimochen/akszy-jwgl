package com.akszy.jwgl.ui.academic

import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.Logout
import androidx.compose.material.icons.automirrored.rounded.OpenInNew
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.akszy.jwgl.BuildConfig
import com.akszy.jwgl.core.AppReleaseCheckResult
import com.akszy.jwgl.core.AppUpdateChecker
import com.akszy.jwgl.core.SafetyLock
import com.akszy.jwgl.core.SessionStorage
import com.akszy.jwgl.data.*
import com.akszy.jwgl.network.AcademicNet
import com.akszy.jwgl.network.CASClient
import com.akszy.jwgl.network.OAEmpUserDetail
import com.akszy.jwgl.network.OAWorkCondPreset
import com.akszy.jwgl.ui.components.WebFallbackScreen
import com.akszy.jwgl.viewmodel.AuthUiState
import com.akszy.jwgl.viewmodel.MainViewModel
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.time.format.DateTimeFormatter

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GenericAcademicScreen(
    title: String,
    path: String,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val fullPath = if (path.startsWith("http") || path.startsWith("/jsxsd")) path else "/jsxsd$path"
    val fullUrl = if (fullPath.startsWith("http")) fullPath else "${CASClient.JWGL_BASE}$fullPath"
    val routeMeta = remember(fullPath, title) { resolveAcademicRouteMeta(fullPath, title) }
    val safetyUnlocked by SafetyLock.unlockedFlow.collectAsState()

    var loading by remember { mutableStateOf(true) }
    var refreshing by remember { mutableStateOf(false) }
    var pageData by remember { mutableStateOf<ParsedPageData?>(null) }
    var pagination by remember { mutableStateOf<AcademicPaginationInfo?>(null) }
    var weeksList by remember { mutableStateOf<List<WeekRow>>(emptyList()) }
    var error by remember { mutableStateOf<String?>(null) }
    var openWeb by remember { mutableStateOf(false) }
    var searchQuery by remember { mutableStateOf("") }
    var detailRow by remember { mutableStateOf<Triple<String, List<Pair<String, String>>, List<ParsedLink>>?>(null) }
    var drillTarget by remember { mutableStateOf<ParsedLink?>(null) }
    var safetyPreview by remember { mutableStateOf<SafetyLock.ReadOnlyPreview?>(null) }
    var editableValues by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var showSubmitConfirm by remember { mutableStateOf(false) }
    var submitting by remember { mutableStateOf(false) }
    var querySubmitting by remember { mutableStateOf(false) }
    var submitResult by remember { mutableStateOf<String?>(null) }

    suspend fun applyParsedHtml(html: String, preserveEdits: Boolean = false) {
        if (fullPath.contains("jxzl_query")) {
            weeksList = TimetableParser.parseWeeks(html)
        }
        val parsed = HTMLHelper.parsePage(html, fullPath)
        pageData = parsed
        pagination = parseAcademicPagination(html)
        if (!preserveEdits) {
            editableValues = parsed.fields.associate { f -> f.name to f.value }
        }
    }

    suspend fun loadPage(isRefresh: Boolean = false) {
        if (isRefresh) refreshing = true else loading = true
        error = null
        submitResult = null
        runCatching {
            val html = AcademicNet.get(fullPath)
            applyParsedHtml(html, preserveEdits = false)
        }.onFailure { error = it.message }
        loading = false
        refreshing = false
    }

    suspend fun executeSafeQuery(targetPath: String, params: Map<String, String>) {
        if (SafetyLock.isProtectedWriteAction(targetPath)) {
            safetyPreview = SafetyLock.ReadOnlyPreview(
                actionTitle = title,
                targetPath = targetPath,
                payloadPreview = params
            )
            return
        }
        querySubmitting = true
        error = null
        submitResult = null
        runCatching {
            val html = AcademicNet.post(targetPath, params)
            applyParsedHtml(html, preserveEdits = true)
        }.onSuccess {
            val pg = pagination
            if (pg != null && pg.totalPages > 1) {
                submitResult = "查询完成：第 ${pg.currentPage} / ${pg.totalPages} 页"
            }
        }.onFailure { err ->
            submitResult = "查询失败：${err.message ?: "未知错误"}"
        }
        querySubmitting = false
    }

    suspend fun loadPageNumber(page: Int) {
        val pg = pagination ?: return
        val safePage = page.coerceIn(1, maxOf(1, pg.totalPages))
        val rawTarget = sequenceOf(
            pageData?.formAction?.takeIf { it.isNotBlank() },
            routeMeta.queryPostPath,
            fullPath
        ).filterNotNull().first()
        val targetPath = resolveAcademicFormAction(rawTarget, fullPath)
        val params = LinkedHashMap<String, String>()
        params.putAll(editableValues)
        params[pg.paramName] = safePage.toString()
        if (pg.secondaryParamName != null) {
            params[pg.secondaryParamName] = safePage.toString()
        }
        executeSafeQuery(targetPath, params)
    }

    LaunchedEffect(fullPath) {
        loadPage(isRefresh = false)
    }

    if (drillTarget != null) {
        val dt = drillTarget!!
        GenericAcademicScreen(
            title = dt.label,
            path = dt.url,
            onBack = { drillTarget = null }
        )
        return
    }

    if (openWeb) {
        WebFallbackScreen(title, fullUrl) { openWeb = false }
        return
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(title, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(
                            "${routeMeta.category} · ${routeMeta.subtitleHint}",
                            style = MaterialTheme.typography.labelSmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, null) }
                },
                actions = {
                    IconButton(onClick = { scope.launch { loadPage(isRefresh = true) } }, enabled = !loading && !refreshing && !querySubmitting) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "刷新")
                    }
                    IconButton(onClick = { openWeb = true }) {
                        Icon(Icons.Rounded.Language, contentDescription = "网页版")
                    }
                    IconButton(onClick = {
                        runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(fullUrl))) }
                    }) {
                        Icon(Icons.Rounded.OpenInBrowser, contentDescription = "浏览器打开")
                    }
                }
            )
        }
    ) { padding ->
        when {
            loading -> Box(modifier = Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
            error != null -> Column(
                modifier = Modifier.fillMaxSize().padding(padding).padding(20.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center
            ) {
                Text(error ?: "", color = MaterialTheme.colorScheme.error)
                Spacer(Modifier.height(10.dp))
                Button(onClick = { openWeb = true }) { Text("打开网页视图") }
            }
            weeksList.isNotEmpty() -> {
                val fmt = DateTimeFormatter.ofPattern("M/d")
                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(padding),
                    contentPadding = PaddingValues(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    item { AcademicRouteMetaBanner(routeMeta) }
                    items(weeksList) { w ->
                        OutlinedCard(shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text("第 ${w.weekNumber} 周", fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                                val range = listOfNotNull(w.dates.firstOrNull()?.format(fmt), w.dates.lastOrNull()?.format(fmt)).joinToString(" ~ ")
                                if (range.isNotEmpty()) Text(range, style = MaterialTheme.typography.bodySmall)
                                if (w.note.isNotEmpty()) Text(w.note, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
            pageData != null && pageData!!.hasNativeContent -> {
                val pd = pageData!!
                val formTargetPath = resolveAcademicFormAction(
                    pd.formAction?.takeIf { it.isNotBlank() } ?: routeMeta.queryPostPath ?: fullPath,
                    fullPath
                )
                val isProtected = SafetyLock.isProtectedWriteAction(fullPath) ||
                    pd.formAction?.let { SafetyLock.isProtectedWriteAction(it) } == true
                val isQueryForm = !isProtected && pd.fields.isNotEmpty()
                PullToRefreshBox(
                    isRefreshing = refreshing,
                    onRefresh = { scope.launch { loadPage(isRefresh = true) } },
                    modifier = Modifier.fillMaxSize().padding(padding)
                ) {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(14.dp),
                        verticalArrangement = Arrangement.spacedBy(10.dp)
                    ) {
                        item { AcademicRouteMetaBanner(routeMeta) }
                        if (isProtected) {
                            item {
                                Surface(
                                    color = if (safetyUnlocked) Color(0xFFFFF3E0) else MaterialTheme.colorScheme.tertiaryContainer,
                                    shape = RoundedCornerShape(12.dp),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Row(
                                        modifier = Modifier.padding(12.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        Icon(
                                            if (safetyUnlocked) Icons.Rounded.LockOpen else Icons.Rounded.VerifiedUser,
                                            null,
                                            tint = if (safetyUnlocked) Color(0xFFE65100) else LocalContentColor.current
                                        )
                                        Text(
                                            if (safetyUnlocked) {
                                                "已通过隐藏口令临时解锁写操作：可修改下方字段并直接提交到教务，请核对后谨慎操作。"
                                            } else {
                                                "已开启写操作安全保护：仅支持只读浏览与参数预览，不会向服务器发送写入提交。"
                                            },
                                            style = MaterialTheme.typography.bodySmall,
                                            color = if (safetyUnlocked) Color(0xFF4E2600) else LocalContentColor.current
                                        )
                                    }
                                }
                            }
                        }
                        if (!submitResult.isNullOrEmpty()) {
                            item {
                                Surface(
                                    color = MaterialTheme.colorScheme.secondaryContainer,
                                    shape = RoundedCornerShape(12.dp),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Text(
                                        submitResult.orEmpty(),
                                        style = MaterialTheme.typography.bodySmall,
                                        modifier = Modifier.padding(12.dp)
                                    )
                                }
                            }
                        }
                        if (pd.fields.isNotEmpty()) {
                            item {
                                OutlinedCard(shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(
                                                when {
                                                    isProtected && safetyUnlocked -> "页面字段（已解锁可编辑）"
                                                    isQueryForm -> "筛选与查询条件"
                                                    else -> "页面字段（只读）"
                                                },
                                                fontWeight = FontWeight.Bold,
                                                modifier = Modifier.weight(1f)
                                            )
                                            if (querySubmitting) {
                                                CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                                            }
                                        }
                                        pd.fields.forEach { f ->
                                            val canEditField = (isProtected && safetyUnlocked) || isQueryForm
                                            val curValue = editableValues[f.name] ?: f.value
                                            if (canEditField && f.type == "select" && f.options.isNotEmpty()) {
                                                AcademicSelectDropdownField(
                                                    field = f,
                                                    selectedValue = curValue,
                                                    onSelected = { v -> editableValues = editableValues + (f.name to v) }
                                                )
                                            } else if (canEditField) {
                                                OutlinedTextField(
                                                    value = curValue,
                                                    onValueChange = { v -> editableValues = editableValues + (f.name to v) },
                                                    label = { Text(f.label.ifEmpty { f.name }) },
                                                    singleLine = true,
                                                    modifier = Modifier.fillMaxWidth()
                                                )
                                            } else {
                                                val displayVal = if (f.type == "select" && f.options.isNotEmpty()) {
                                                    f.options.firstOrNull { it.first == curValue }?.second ?: curValue
                                                } else curValue
                                                Row(modifier = Modifier.fillMaxWidth()) {
                                                    Text(f.label, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                                                    Text(displayVal.ifEmpty { "-" }, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.Medium)
                                                }
                                            }
                                        }
                                        if (isQueryForm) {
                                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                                                Button(
                                                    onClick = { scope.launch { executeSafeQuery(formTargetPath, editableValues) } },
                                                    enabled = !querySubmitting,
                                                    modifier = Modifier.weight(1f)
                                                ) {
                                                    Icon(Icons.Rounded.Search, null, modifier = Modifier.size(16.dp))
                                                    Spacer(Modifier.width(6.dp))
                                                    Text(if (querySubmitting) "查询中…" else "按筛选条件查询")
                                                }
                                                OutlinedButton(
                                                    onClick = {
                                                        editableValues = pd.fields.associate { it.name to it.value }
                                                    },
                                                    enabled = !querySubmitting
                                                ) { Text("重置") }
                                            }
                                        } else if (isProtected) {
                                            if (safetyUnlocked) {
                                                Row(horizontalArrangement = Arrangement.spacedBy(8.dp), modifier = Modifier.fillMaxWidth()) {
                                                    Button(
                                                        onClick = { showSubmitConfirm = true },
                                                        enabled = !submitting,
                                                        colors = ButtonDefaults.buttonColors(containerColor = Color(0xFFE65100)),
                                                        modifier = Modifier.weight(1f)
                                                    ) { Text(if (submitting) "提交中…" else "提交到教务") }
                                                    OutlinedButton(
                                                        onClick = {
                                                            safetyPreview = SafetyLock.ReadOnlyPreview(
                                                                actionTitle = title,
                                                                targetPath = pd.formAction ?: fullPath,
                                                                payloadPreview = editableValues
                                                            )
                                                        },
                                                        modifier = Modifier.weight(1f)
                                                    ) { Text("预览参数") }
                                                }
                                            } else {
                                                Button(
                                                    onClick = {
                                                        safetyPreview = SafetyLock.ReadOnlyPreview(
                                                            actionTitle = title,
                                                            targetPath = pd.formAction ?: fullPath,
                                                            payloadPreview = pd.fields.associate { it.name to it.value }
                                                        )
                                                    },
                                                    modifier = Modifier.fillMaxWidth()
                                                ) { Text("只读校验参数预览") }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        pd.tables.forEachIndexed { idx, tb ->
                            val q = searchQuery.trim().lowercase()
                            val filteredIndexed = tb.rows.mapIndexed { rIdx, row -> rIdx to row }
                                .filter { (_, row) -> q.isEmpty() || row.any { it.lowercase().contains(q) } }

                            if (idx == 0 && tb.rows.isNotEmpty()) {
                                val kpi = computeAcademicTableKpi(tb)
                                item {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .horizontalScroll(rememberScrollState()),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        AcademicKpiChip("共 ${kpi.totalRows} 行", MaterialTheme.colorScheme.primary)
                                        if (q.isNotEmpty()) {
                                            AcademicKpiChip("匹配 ${filteredIndexed.size} 行", Color(0xFF00897B))
                                        }
                                        if (kpi.passCount > 0) {
                                            AcademicKpiChip("通过 ${kpi.passCount}", Color(0xFF2E7D32))
                                        }
                                        if (kpi.pendingCount > 0) {
                                            AcademicKpiChip("待审 ${kpi.pendingCount}", Color(0xFFEF6C00))
                                        }
                                        if (kpi.rejectCount > 0) {
                                            AcademicKpiChip("驳回 ${kpi.rejectCount}", Color(0xFFC62828))
                                        }
                                    }
                                }
                                item {
                                    OutlinedTextField(
                                        value = searchQuery,
                                        onValueChange = { searchQuery = it },
                                        placeholder = { Text("过滤关键字（共 ${tb.rows.size} 行）") },
                                        leadingIcon = { Icon(Icons.Rounded.Search, null) },
                                        trailingIcon = {
                                            if (searchQuery.isNotEmpty()) {
                                                IconButton(onClick = { searchQuery = "" }) {
                                                    Icon(Icons.Rounded.Close, null)
                                                }
                                            }
                                        },
                                        singleLine = true,
                                        shape = RoundedCornerShape(12.dp),
                                        modifier = Modifier.fillMaxWidth()
                                    )
                                }
                            }

                            item {
                                if (pd.tables.size > 1) {
                                    Text("数据表 ${idx + 1} (${filteredIndexed.size}/${tb.rows.size} 行)", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                                }
                            }
                            items(filteredIndexed) { (origIdx, row) ->
                                val rowLinks = tb.allRowLinks(origIdx)
                                val primaryTitle = row.firstOrNull { it.isNotBlank() && it.toIntOrNull() == null } ?: "第 ${origIdx + 1} 条"
                                val pairs = row.mapIndexed { cIdx, v ->
                                    (tb.headers.getOrNull(cIdx)?.ifEmpty { "列 ${cIdx + 1}" } ?: "列 ${cIdx + 1}") to v
                                }
                                OutlinedCard(
                                    shape = RoundedCornerShape(12.dp),
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable { detailRow = Triple(primaryTitle, pairs, rowLinks) }
                                ) {
                                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                        row.forEachIndexed { cIdx, cell ->
                                            if (cell.isNotEmpty() && cIdx < 6) {
                                                val h = tb.headers.getOrNull(cIdx).orEmpty()
                                                val badgeColor = academicStatusBadgeColor(cell, h)
                                                if (badgeColor != null) {
                                                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                                        if (h.isNotEmpty()) {
                                                            Text("$h：", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                                        }
                                                        Surface(
                                                            color = badgeColor.copy(alpha = 0.14f),
                                                            shape = RoundedCornerShape(999.dp)
                                                        ) {
                                                            Text(
                                                                cell,
                                                                color = badgeColor,
                                                                style = MaterialTheme.typography.labelSmall,
                                                                fontWeight = FontWeight.SemiBold,
                                                                modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
                                                            )
                                                        }
                                                    }
                                                } else {
                                                    Text(
                                                        if (h.isNotEmpty()) "$h：$cell" else cell,
                                                        style = if (cIdx == 0) MaterialTheme.typography.bodyMedium else MaterialTheme.typography.bodySmall,
                                                        fontWeight = if (cIdx == 0) FontWeight.SemiBold else FontWeight.Normal,
                                                        maxLines = 2,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                }
                                            }
                                        }
                                        if (rowLinks.isNotEmpty()) {
                                            Row(
                                                modifier = Modifier
                                                    .fillMaxWidth()
                                                    .horizontalScroll(rememberScrollState()),
                                                horizontalArrangement = Arrangement.spacedBy(6.dp)
                                            ) {
                                                rowLinks.forEach { link ->
                                                    AssistChip(
                                                        onClick = { drillTarget = link },
                                                        label = { Text(link.label, style = MaterialTheme.typography.labelSmall) },
                                                        leadingIcon = { Icon(Icons.AutoMirrored.Rounded.OpenInNew, null, modifier = Modifier.size(14.dp)) }
                                                    )
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        val pg = pagination
                        if (pg != null && pg.totalPages > 1) {
                            item {
                                OutlinedCard(shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(horizontal = 12.dp, vertical = 10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.SpaceBetween
                                    ) {
                                        OutlinedButton(
                                            onClick = { scope.launch { loadPageNumber(pg.currentPage - 1) } },
                                            enabled = !querySubmitting && pg.currentPage > 1,
                                            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                                        ) {
                                            Icon(Icons.Rounded.ChevronLeft, null, modifier = Modifier.size(18.dp))
                                            Text("上一页")
                                        }
                                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                            Text(
                                                "第 ${pg.currentPage} / ${pg.totalPages} 页",
                                                style = MaterialTheme.typography.labelMedium,
                                                fontWeight = FontWeight.SemiBold
                                            )
                                            if (pg.totalCount != null) {
                                                Text(
                                                    "共 ${pg.totalCount} 条",
                                                    style = MaterialTheme.typography.labelSmall,
                                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                                )
                                            }
                                        }
                                        OutlinedButton(
                                            onClick = { scope.launch { loadPageNumber(pg.currentPage + 1) } },
                                            enabled = !querySubmitting && pg.currentPage < pg.totalPages,
                                            contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                                        ) {
                                            Text("下一页")
                                            Icon(Icons.Rounded.ChevronRight, null, modifier = Modifier.size(18.dp))
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            else -> {
                openWeb = true
            }
        }
    }

    if (detailRow != null) {
        val (dTitle, dPairs, dLinks) = detailRow!!
        AlertDialog(
            onDismissRequest = { detailRow = null },
            title = { Text(dTitle, maxLines = 2, overflow = TextOverflow.Ellipsis) },
            text = {
                Column(
                    modifier = Modifier.verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    dPairs.forEach { (k, v) ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(k, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.width(84.dp))
                            Text(v.ifEmpty { "—" }, style = MaterialTheme.typography.bodySmall, modifier = Modifier.weight(1f))
                        }
                    }
                    if (dLinks.isNotEmpty()) {
                        HorizontalDivider(thickness = 0.5.dp)
                        dLinks.forEach { link ->
                            TextButton(onClick = {
                                detailRow = null
                                drillTarget = link
                            }) {
                                Icon(Icons.AutoMirrored.Rounded.OpenInNew, null, modifier = Modifier.size(16.dp))
                                Spacer(Modifier.width(6.dp))
                                Text(link.label)
                            }
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    val clipText = dPairs.joinToString("\n") { "${it.first}：${it.second}" }
                    val cm = context.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                    cm.setPrimaryClip(android.content.ClipData.newPlainText("row", clipText))
                    detailRow = null
                }) { Text("复制全部") }
            },
            dismissButton = {
                TextButton(onClick = { detailRow = null }) { Text("关闭") }
            }
        )
    }

    if (showSubmitConfirm && pageData != null) {
        val targetPath = pageData!!.formAction?.takeIf { it.isNotBlank() } ?: fullPath
        AlertDialog(
            onDismissRequest = { showSubmitConfirm = false },
            icon = { Icon(Icons.Rounded.Warning, null, tint = Color(0xFFE65100)) },
            title = { Text("确认发送真实写请求？") },
            text = {
                Text(
                    "即将向教务接口提交表单：$targetPath\n请确认所有字段填写无误。",
                    style = MaterialTheme.typography.bodySmall
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    showSubmitConfirm = false
                    submitting = true
                    submitResult = null
                    scope.launch {
                        runCatching {
                            val respHtml = AcademicNet.post(targetPath, editableValues)
                            HTMLHelper.strip(respHtml).take(180).ifEmpty { "请求已返回（HTTP 200）" }
                        }.onSuccess { msg ->
                            submitResult = "已提交，服务器返回：$msg"
                        }.onFailure { err ->
                            submitResult = "提交失败：${err.message ?: "未知错误"}"
                        }
                        submitting = false
                    }
                }) { Text("确认提交", color = Color(0xFFE65100)) }
            },
            dismissButton = {
                TextButton(onClick = { showSubmitConfirm = false }) { Text("取消") }
            }
        )
    }

    if (safetyPreview != null) {
        val sp = safetyPreview!!
        AlertDialog(
            onDismissRequest = { safetyPreview = null },
            icon = { Icon(Icons.Rounded.VerifiedUser, null) },
            title = { Text("安全只读参数预览") },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(sp.notice, style = MaterialTheme.typography.bodySmall)
                    Text("目标接口：${sp.targetPath}", style = MaterialTheme.typography.labelSmall)
                    if (sp.payloadPreview.isNotEmpty()) {
                        HorizontalDivider(thickness = 0.5.dp)
                        sp.payloadPreview.entries.take(12).forEach { (k, v) ->
                            Text("$k = $v", style = MaterialTheme.typography.labelSmall)
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    safetyPreview = null
                    openWeb = true
                }) { Text("前往网页端") }
            },
            dismissButton = {
                TextButton(onClick = { safetyPreview = null }) { Text("关闭") }
            }
        )
    }
}

private fun academicStatusBadgeColor(value: String, header: String): Color? {
    val v = value.trim()
    if (v.isEmpty() || v.length > 10) return null
    val isStatusCol = listOf("状态", "结果", "审核", "结论", "考勤", "全勤").any { header.contains(it) }
    val green = listOf("已通过", "审核通过", "通过", "正常", "已确认", "已完成", "同意", "合格", "已提交", "已发布", "出勤")
    val orange = listOf("待审核", "审核中", "未提交", "迟到", "早退", "请假", "草稿", "处理中", "待确认", "待审批", "未审核")
    val red = listOf("驳回", "不通过", "未通过", "失败", "旷课", "缺勤", "异常", "退回", "已驳回", "不合格", "拒绝")
    if (isStatusCol) {
        if (green.any { v == it || v.contains(it) }) return Color(0xFF2E7D32)
        if (red.any { v == it || v.contains(it) }) return Color(0xFFC62828)
        if (orange.any { v == it || v.contains(it) }) return Color(0xFFEF6C00)
    } else if (v in setOf("已通过", "审核通过", "待审核", "已驳回", "未通过", "不通过", "已确认")) {
        return when {
            v.contains("通过") || v == "已确认" -> Color(0xFF2E7D32)
            v.contains("待") -> Color(0xFFEF6C00)
            else -> Color(0xFFC62828)
        }
    }
    return null
}

private data class AcademicRouteMeta(
    val category: String,
    val subtitleHint: String,
    val icon: ImageVector,
    val tint: Color,
    val queryPostPath: String? = null
)

private data class AcademicRouteRule(
    val needle: String,
    val meta: AcademicRouteMeta
)

private val academicRouteRules: List<AcademicRouteRule> = listOf(
    // 核心授课与课务 (15)
    AcademicRouteRule("jskb_list", AcademicRouteMeta("课务", "个人周课表与节次安排", Icons.Rounded.CalendarMonth, Color(0xFF1D4ED8))),
    AcademicRouteRule("jxzl", AcademicRouteMeta("课务", "学期教学周历与放假安排", Icons.Rounded.DateRange, Color(0xFF0F766E))),
    AcademicRouteRule("kbxx_teacher", AcademicRouteMeta("课务", "全校教师课表检索", Icons.Rounded.Badge, Color(0xFF0F766E))),
    AcademicRouteRule("kbxx_xzb", AcademicRouteMeta("课务", "行政班级课表检索", Icons.Rounded.Groups, Color(0xFF0F766E))),
    AcademicRouteRule("kbxx_classroom", AcademicRouteMeta("课务", "教室占用与课表查询", Icons.Rounded.MeetingRoom, Color(0xFF0F766E))),
    AcademicRouteRule("kbxx_kc", AcademicRouteMeta("课务", "课程开课与课表查询", Icons.Rounded.MenuBook, Color(0xFF0F766E))),
    AcademicRouteRule("kqglfind", AcademicRouteMeta("课务", "课堂考勤记录查询", Icons.Rounded.FactCheck, Color(0xFF2E7D32))),
    AcademicRouteRule("jstksqcx_sd", AcademicRouteMeta("课务", "调课与代课申请记录", Icons.Rounded.SwapHoriz, Color(0xFFF57C00))),
    AcademicRouteRule("jsjyjl_query", AcademicRouteMeta("课务", "教室借用审批记录", Icons.Rounded.History, Color(0xFF1D4ED8))),
    AcademicRouteRule("jsjy_query", AcademicRouteMeta("课务", "空闲教室查询与借用", Icons.Rounded.Domain, Color(0xFF1D4ED8))),
    AcademicRouteRule("xkxszj_list", AcademicRouteMeta("课务", "选课学生名单与增加", Icons.Rounded.PersonAdd, Color(0xFF1D4ED8))),
    AcademicRouteRule("xstksh_list", AcademicRouteMeta("课务", "学生退课审核列表", Icons.Rounded.PersonRemove, Color(0xFFEF6C00))),
    AcademicRouteRule("skjhcx", AcademicRouteMeta("课务", "授课计划与教学进度", Icons.Rounded.Timeline, Color(0xFF1D4ED8), "/jsxsd/skjh/skjhxx")),
    AcademicRouteRule("skjhxx", AcademicRouteMeta("课务", "授课计划明细", Icons.Rounded.Timeline, Color(0xFF1D4ED8))),
    AcademicRouteRule("jxapcx", AcademicRouteMeta("课务", "教学任务与课程安排", Icons.Rounded.Schedule, Color(0xFF1D4ED8), "/jsxsd/kbcx/jxapxx")),
    AcademicRouteRule("jxapxx", AcademicRouteMeta("课务", "教学安排明细", Icons.Rounded.Schedule, Color(0xFF1D4ED8))),
    AcademicRouteRule("grjxrw", AcademicRouteMeta("课务", "个人承担教学任务汇总", Icons.Rounded.FormatListNumbered, Color(0xFF1D4ED8))),
    AcademicRouteRule("llsykb", AcademicRouteMeta("课务", "理论与实验课表对照", Icons.Rounded.GridView, Color(0xFF0F766E))),
    // 会议 (2)
    AcademicRouteRule("isYxMeeting", AcademicRouteMeta("会议", "院系教研与会议核验", Icons.Rounded.Verified, Color(0xFF5E35B1))),
    AcademicRouteRule("creatMeeting", AcademicRouteMeta("会议", "发起教研或教学会议", Icons.Rounded.VideoCall, Color(0xFF5E35B1))),
    // 考试事务 (9)
    AcademicRouteRule("stkssqxx", AcademicRouteMeta("考试", "随堂考试申请信息", Icons.Rounded.EditNote, Color(0xFFEF6C00))),
    AcademicRouteRule("jskwap_query", AcademicRouteMeta("考试", "教师监考任务查询", Icons.Rounded.Visibility, Color(0xFFEF6C00), "/jsxsd/jskw/jskwap_list")),
    AcademicRouteRule("jskwap_list", AcademicRouteMeta("考试", "教师监考任务列表", Icons.Rounded.Visibility, Color(0xFFEF6C00))),
    AcademicRouteRule("jskckwap_query", AcademicRouteMeta("考试", "课程考务安排查询", Icons.Rounded.Assignment, Color(0xFFEF6C00), "/jsxsd/jskw/jskckwap_list")),
    AcademicRouteRule("jskckwap_list", AcademicRouteMeta("考试", "课程考务安排列表", Icons.Rounded.Assignment, Color(0xFFEF6C00))),
    AcademicRouteRule("jsxxap_query", AcademicRouteMeta("考试", "考务详细信息查询", Icons.Rounded.Info, Color(0xFFEF6C00), "/jsxsd/jskw/jsxxap_list")),
    AcademicRouteRule("jsxxap_list", AcademicRouteMeta("考试", "考务详细信息列表", Icons.Rounded.Info, Color(0xFFEF6C00))),
    AcademicRouteRule("stk_query", AcademicRouteMeta("考试", "随堂考试查询", Icons.Rounded.Search, Color(0xFFEF6C00), "/jsxsd/jskw/stk_list")),
    AcademicRouteRule("stk_list", AcademicRouteMeta("考试", "随堂考试列表", Icons.Rounded.Search, Color(0xFFEF6C00))),
    // 成绩 (9)
    AcademicRouteRule("cjdfccx", AcademicRouteMeta("成绩", "课程成绩登分册查询", Icons.Rounded.TableChart, Color(0xFFD81B60))),
    AcademicRouteRule("cjlrcx", AcademicRouteMeta("成绩", "课程成绩录入入口", Icons.Rounded.Edit, Color(0xFFD81B60))),
    AcademicRouteRule("cjxggl_query", AcademicRouteMeta("成绩", "成绩修改申请与记录", Icons.Rounded.EditNote, Color(0xFFD81B60), "/jsxsd/cjgl/cjxggl_list")),
    AcademicRouteRule("cjxggl_list", AcademicRouteMeta("成绩", "成绩修改审核列表", Icons.Rounded.EditNote, Color(0xFFD81B60))),
    AcademicRouteRule("bjcjck_query", AcademicRouteMeta("成绩", "班级成绩汇总查看", Icons.Rounded.GridOn, Color(0xFFD81B60), "/jsxsd/cjgl/bjcjck_list")),
    AcademicRouteRule("bjcjck_list", AcademicRouteMeta("成绩", "班级成绩明细列表", Icons.Rounded.GridOn, Color(0xFFD81B60))),
    AcademicRouteRule("js_cjqr_query", AcademicRouteMeta("成绩", "教师成绩确认复核", Icons.Rounded.FactCheck, Color(0xFFD81B60), "/jsxsd/cjgl/js_cjqr_list")),
    AcademicRouteRule("js_cjqr_list", AcademicRouteMeta("成绩", "教师成绩确认列表", Icons.Rounded.FactCheck, Color(0xFFD81B60))),
    AcademicRouteRule("pscjlr_list", AcademicRouteMeta("成绩", "平时与过程性成绩管理", Icons.Rounded.Tune, Color(0xFFD81B60))),
    // 培养方案 (10)
    AcademicRouteRule("pyfadg_query", AcademicRouteMeta("培养方案", "人才培养方案版本与大纲", Icons.Rounded.LibraryBooks, Color(0xFF3949AB))),
    AcademicRouteRule("pyfa_find", AcademicRouteMeta("培养方案", "专业人才培养方案查询", Icons.Rounded.Map, Color(0xFF3949AB), "/jsxsd/jspyfa/zypyfa_query")),
    AcademicRouteRule("zypyfa_query", AcademicRouteMeta("培养方案", "专业培养方案详情", Icons.Rounded.Map, Color(0xFF3949AB))),
    AcademicRouteRule("zyjxjc_query", AcademicRouteMeta("培养方案", "专业教学进程查询", Icons.Rounded.AccountTree, Color(0xFF3949AB), "/jsxsd/jspyfa/zyjxjc_list")),
    AcademicRouteRule("zyjxjc_list", AcademicRouteMeta("培养方案", "专业教学进程列表", Icons.Rounded.AccountTree, Color(0xFF3949AB))),
    AcademicRouteRule("jxjh_query", AcademicRouteMeta("培养方案", "执行教学计划查询", Icons.Rounded.Checklist, Color(0xFF3949AB), "/jsxsd/jspyfa/jxjh_list")),
    AcademicRouteRule("jxjh_list", AcademicRouteMeta("培养方案", "执行教学计划列表", Icons.Rounded.Checklist, Color(0xFF3949AB))),
    AcademicRouteRule("szkksq_query", AcademicRouteMeta("培养方案", "素质选修开课申请", Icons.Rounded.LibraryAdd, Color(0xFF3949AB))),
    AcademicRouteRule("tskk_list", AcademicRouteMeta("培养方案", "特殊课程开课申请", Icons.Rounded.AddBox, Color(0xFF3949AB))),
    AcademicRouteRule("zysq_list", AcademicRouteMeta("培养方案", "专业申报与调整记录", Icons.Rounded.School, Color(0xFF3949AB))),
    // 评价教材与科研 (11)
    AcademicRouteRule("jspj_find", AcademicRouteMeta("评价教材", "教师教学质量评价任务", Icons.Rounded.StarHalf, Color(0xFF2E7D32))),
    AcademicRouteRule("pjjg_list", AcademicRouteMeta("评价教材", "教学评价结果统计", Icons.Rounded.PieChart, Color(0xFF2E7D32), "/jsxsd/jspj/pjjg_list.do")),
    AcademicRouteRule("jsgzl_find", AcademicRouteMeta("评价教材", "教师教学工作量核算", Icons.Rounded.HourglassBottom, Color(0xFF2E7D32), "/jsxsd/jspj/jsgzl_list")),
    AcademicRouteRule("jsgzl_list", AcademicRouteMeta("评价教材", "教师教学工作量列表", Icons.Rounded.HourglassBottom, Color(0xFF2E7D32))),
    AcademicRouteRule("jcsm_sq", AcademicRouteMeta("评价教材", "教材选用与书目申报", Icons.Rounded.PostAdd, Color(0xFF2E7D32))),
    AcademicRouteRule("njsjcxy", AcademicRouteMeta("评价教材", "教师教材征订查询", Icons.Rounded.AutoStories, Color(0xFF2E7D32))),
    AcademicRouteRule("njcxy", AcademicRouteMeta("评价教材", "班级教材选用与征订", Icons.Rounded.ShoppingCart, Color(0xFF2E7D32))),
    AcademicRouteRule("xmsbsq_list", AcademicRouteMeta("评价教材", "教改与科研项目申报", Icons.Rounded.Description, Color(0xFF2E7D32))),
    AcademicRouteRule("xmjlsq_list", AcademicRouteMeta("评价教材", "教学科研成果奖励申报", Icons.Rounded.EmojiEvents, Color(0xFF2E7D32))),
    AcademicRouteRule("sxjdcxjs", AcademicRouteMeta("评价教材", "实习实训基地查询", Icons.Rounded.Work, Color(0xFF2E7D32))),
    // 毕业设计 (12)
    AcademicRouteRule("bysj/jskt", AcademicRouteMeta("毕业设计", "毕业设计课题申报与管理", Icons.Rounded.Lightbulb, Color(0xFF6A1B9A))),
    AcademicRouteRule("xsxt_find", AcademicRouteMeta("毕业设计", "学生选题审核与确认", Icons.Rounded.HowToReg, Color(0xFF6A1B9A), "/jsxsd/bysj/xsxtcl.do")),
    AcademicRouteRule("xsxtcl", AcademicRouteMeta("毕业设计", "学生选题处理明细", Icons.Rounded.HowToReg, Color(0xFF6A1B9A))),
    AcademicRouteRule("rws_find", AcademicRouteMeta("毕业设计", "毕业设计任务书管理", Icons.Rounded.Article, Color(0xFF6A1B9A))),
    AcademicRouteRule("ktbg_find", AcademicRouteMeta("毕业设计", "开题报告审核与查看", Icons.Rounded.MenuBook, Color(0xFF6A1B9A))),
    AcademicRouteRule("sjzd_find", AcademicRouteMeta("毕业设计", "毕业设计指导过程记录", Icons.Rounded.RecordVoiceOver, Color(0xFF6A1B9A))),
    AcademicRouteRule("zqbg_find", AcademicRouteMeta("毕业设计", "中期检查报告管理", Icons.Rounded.Flag, Color(0xFF6A1B9A))),
    AcademicRouteRule("sjpy_find", AcademicRouteMeta("毕业设计", "公开评阅审核管理", Icons.Rounded.RateReview, Color(0xFF6A1B9A))),
    AcademicRouteRule("sjmpzd_find", AcademicRouteMeta("毕业设计", "盲审评阅指导管理", Icons.Rounded.VisibilityOff, Color(0xFF6A1B9A))),
    AcademicRouteRule("gkpy_query", AcademicRouteMeta("毕业设计", "公开论文评阅打分", Icons.Rounded.Grading, Color(0xFF6A1B9A))),
    AcademicRouteRule("mppy_query", AcademicRouteMeta("毕业设计", "盲审论文评阅打分", Icons.Rounded.Shield, Color(0xFF6A1B9A))),
    AcademicRouteRule("bysjcjlr_find", AcademicRouteMeta("毕业设计", "毕业设计最终成绩录入", Icons.Rounded.WorkspacePremium, Color(0xFF6A1B9A))),
    // 消息安全与个人资料 (7)
    AcademicRouteRule("grsz_xggrxx", AcademicRouteMeta("消息安全", "个人账号信息查看与维护", Icons.Rounded.Person, Color(0xFF00838F))),
    AcademicRouteRule("queryjsxxjb", AcademicRouteMeta("消息安全", "教师人事与教学档案", Icons.Rounded.Badge, Color(0xFF00838F))),
    AcademicRouteRule("ysgg_query", AcademicRouteMeta("消息安全", "教务处与院系公告", Icons.Rounded.Campaign, Color(0xFF00838F))),
    AcademicRouteRule("ysly_query", AcademicRouteMeta("消息安全", "院系留言与反馈", Icons.Rounded.MailOutline, Color(0xFF00838F))),
    AcademicRouteRule("xxtz_query", AcademicRouteMeta("消息安全", "站内系统消息通知", Icons.Rounded.Notifications, Color(0xFF00838F))),
    AcademicRouteRule("zxwd_opt", AcademicRouteMeta("消息安全", "教务在线问答互动", Icons.Rounded.QuestionAnswer, Color(0xFF00838F))),
    AcademicRouteRule("grsz_xgmm", AcademicRouteMeta("消息安全", "教务登录密码安全设置", Icons.Rounded.Key, Color(0xFFC62828)))
)

private fun resolveAcademicRouteMeta(path: String, title: String): AcademicRouteMeta {
    academicRouteRules.firstOrNull { path.contains(it.needle, ignoreCase = true) }?.let { return it.meta }
    return when {
        title.contains("会议") -> AcademicRouteMeta("会议", "教研与教学会议管理", Icons.Rounded.Groups, Color(0xFF5E35B1))
        title.contains("考试") || title.contains("监考") || title.contains("考务") ->
            AcademicRouteMeta("考试", "考试与考务查询", Icons.Rounded.Assignment, Color(0xFFEF6C00))
        title.contains("成绩") -> AcademicRouteMeta("成绩", "课程与班级成绩信息", Icons.Rounded.TableChart, Color(0xFFD81B60))
        title.contains("培养") || title.contains("计划") || title.contains("开课") ->
            AcademicRouteMeta("培养方案", "培养方案与开课管理", Icons.Rounded.Map, Color(0xFF3949AB))
        title.contains("评价") || title.contains("教材") || title.contains("工作量") || title.contains("项目") ->
            AcademicRouteMeta("评价教材", "教学评价、教材与科研", Icons.Rounded.StarHalf, Color(0xFF2E7D32))
        title.contains("毕业") || title.contains("论文") || title.contains("课题") || title.contains("答辩") ->
            AcademicRouteMeta("毕业设计", "毕业设计全流程管理", Icons.Rounded.School, Color(0xFF6A1B9A))
        title.contains("公告") || title.contains("消息") || title.contains("密码") || title.contains("个人") ->
            AcademicRouteMeta("消息安全", "消息通知与账号安全", Icons.Rounded.Notifications, Color(0xFF00838F))
        title.contains("课表") || title.contains("教室") || title.contains("考勤") || title.contains("调课") ->
            AcademicRouteMeta("课务", "授课安排与课务查询", Icons.Rounded.CalendarMonth, Color(0xFF1D4ED8))
        else -> AcademicRouteMeta("课务", "教务数据浏览与筛选", Icons.Rounded.Description, Color(0xFF1D4ED8))
    }
}

private fun resolveAcademicFormAction(rawAction: String, basePath: String): String {
    val act = rawAction.trim()
    if (act.startsWith("http://") || act.startsWith("https://") || act.startsWith("/")) return act
    val cleanBase = basePath.substringBefore('?')
    val dir = cleanBase.substringBeforeLast('/', missingDelimiterValue = "/jsxsd")
    return if (dir.startsWith("http") || dir.startsWith("/")) "$dir/$act" else "/jsxsd/$act"
}

private data class AcademicPaginationInfo(
    val currentPage: Int,
    val totalPages: Int,
    val totalCount: Int? = null,
    val paramName: String = "pageIndex",
    val secondaryParamName: String? = null
)

private fun parseAcademicPagination(html: String): AcademicPaginationInfo? {
    val totalPages = Regex("共\\s*(\\d+)\\s*页").find(html)?.groupValues?.getOrNull(1)?.toIntOrNull()
        ?: Regex("/\\s*(\\d+)\\s*页").find(html)?.groupValues?.getOrNull(1)?.toIntOrNull()
        ?: return null
    val totalCount = Regex("共\\s*(\\d+)\\s*条").find(html)?.groupValues?.getOrNull(1)?.toIntOrNull()
    val hasPageIndex = html.contains("pageIndex", ignoreCase = true)
    val hasPageNo = html.contains("pageNo", ignoreCase = true)
    val currentPage = Regex("(?:pageIndex|pageNo|currentPage)\\s*[\"']?\\s*[:=]\\s*[\"']?(\\d+)", RegexOption.IGNORE_CASE)
        .find(html)?.groupValues?.getOrNull(1)?.toIntOrNull()
        ?: Regex("第\\s*(\\d+)\\s*页").find(html)?.groupValues?.getOrNull(1)?.toIntOrNull()
        ?: Regex("(\\d+)\\s*/\\s*\\d+\\s*页").find(html)?.groupValues?.getOrNull(1)?.toIntOrNull()
        ?: 1
    if (totalPages <= 1 && totalCount == null) return null
    val primary = when {
        hasPageIndex -> "pageIndex"
        hasPageNo -> "pageNo"
        else -> "pageIndex"
    }
    val secondary = if (hasPageIndex && hasPageNo) "pageNo" else null
    return AcademicPaginationInfo(
        currentPage = currentPage.coerceIn(1, maxOf(1, totalPages)),
        totalPages = maxOf(1, totalPages),
        totalCount = totalCount,
        paramName = primary,
        secondaryParamName = secondary
    )
}

private data class AcademicTableKpi(
    val totalRows: Int,
    val passCount: Int,
    val pendingCount: Int,
    val rejectCount: Int
)

private fun computeAcademicTableKpi(table: ParsedHTMLTable): AcademicTableKpi {
    var pass = 0
    var pending = 0
    var reject = 0
    val green = Color(0xFF2E7D32)
    val orange = Color(0xFFEF6C00)
    val red = Color(0xFFC62828)
    for (row in table.rows) {
        var rowMatched = false
        for (cIdx in row.indices) {
            val h = table.headers.getOrNull(cIdx).orEmpty()
            val c = academicStatusBadgeColor(row[cIdx], h) ?: continue
            when (c) {
                green -> pass++
                orange -> pending++
                red -> reject++
            }
            rowMatched = true
            break
        }
        if (!rowMatched) continue
    }
    return AcademicTableKpi(table.rows.size, pass, pending, reject)
}

@Composable
private fun AcademicRouteMetaBanner(meta: AcademicRouteMeta) {
    Surface(
        color = meta.tint.copy(alpha = 0.08f),
        shape = RoundedCornerShape(14.dp),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Surface(
                color = meta.tint.copy(alpha = 0.16f),
                shape = RoundedCornerShape(10.dp),
                modifier = Modifier.size(36.dp)
            ) {
                Box(contentAlignment = Alignment.Center) {
                    Icon(meta.icon, null, tint = meta.tint, modifier = Modifier.size(20.dp))
                }
            }
            Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Surface(color = meta.tint.copy(alpha = 0.16f), shape = RoundedCornerShape(999.dp)) {
                    Text(
                        meta.category,
                        style = MaterialTheme.typography.labelSmall,
                        fontWeight = FontWeight.SemiBold,
                        color = meta.tint,
                        modifier = Modifier.padding(horizontal = 8.dp, vertical = 2.dp)
                    )
                }
                Text(
                    meta.subtitleHint,
                    style = MaterialTheme.typography.bodySmall,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
private fun AcademicKpiChip(label: String, tint: Color) {
    Surface(
        color = tint.copy(alpha = 0.12f),
        shape = RoundedCornerShape(999.dp)
    ) {
        Text(
            label,
            style = MaterialTheme.typography.labelSmall,
            fontWeight = FontWeight.SemiBold,
            color = tint,
            modifier = Modifier.padding(horizontal = 10.dp, vertical = 5.dp)
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AcademicSelectDropdownField(
    field: ParsedField,
    selectedValue: String,
    onSelected: (String) -> Unit
) {
    var expanded by remember { mutableStateOf(false) }
    val selectedLabel = field.options.firstOrNull { it.first == selectedValue }?.second
        ?: selectedValue.ifEmpty { "请选择" }
    ExposedDropdownMenuBox(
        expanded = expanded,
        onExpandedChange = { expanded = !expanded },
        modifier = Modifier.fillMaxWidth()
    ) {
        OutlinedTextField(
            value = selectedLabel,
            onValueChange = {},
            readOnly = true,
            label = { Text(field.label.ifEmpty { field.name }) },
            trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(expanded = expanded) },
            singleLine = true,
            modifier = Modifier
                .fillMaxWidth()
                .menuAnchor(MenuAnchorType.PrimaryNotEditable)
        )
        ExposedDropdownMenu(
            expanded = expanded,
            onDismissRequest = { expanded = false }
        ) {
            field.options.forEach { (optVal, optLbl) ->
                DropdownMenuItem(
                    text = { Text(optLbl, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    onClick = {
                        onSelected(optVal)
                        expanded = false
                    }
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    auth: AuthUiState,
    vm: MainViewModel
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val keepAlive by vm.keepAliveEnabled.collectAsState()
    val chatState by vm.chat.collectAsState()
    val oaState by vm.oa.collectAsState()
    var showAccounts by remember { mutableStateOf(false) }
    var showProfileEditor by remember { mutableStateOf(false) }
    var showAppSettings by remember { mutableStateOf(false) }
    var isRefreshing by remember { mutableStateOf(false) }
    var avatarBmp by remember { mutableStateOf<android.graphics.Bitmap?>(null) }
    val safetyUnlocked by SafetyLock.unlockedFlow.collectAsState()
    var checkingUpdate by remember { mutableStateOf(false) }
    var updateStatusText by remember { mutableStateOf<String?>(null) }
    var updateRelease by remember { mutableStateOf<AppReleaseCheckResult?>(null) }

    val profile = chatState.myEmpProfile
    val resolvedWorkCode = remember(profile?.workCode, oaState.user.loginId, auth.activeUsername) {
        profile?.workCode?.takeIf { it.isNotBlank() }
            ?: oaState.user.loginId.takeIf { it.isNotBlank() }
            ?: auth.activeUsername.takeIf { it.isNotBlank() && it != "网页登录" }
            ?: ""
    }
    LaunchedEffect(oaState.loaded, chatState.isConnected) {
        if ((oaState.loaded || chatState.isConnected) && chatState.myEmpProfile == null) {
            vm.fetchMyOAProfileDetail()
        }
    }
    LaunchedEffect(profile?.avatarMediaId) {
        val mid = profile?.avatarMediaId.orEmpty()
        avatarBmp = if (mid.isNotEmpty()) {
            vm.loadEMPMediaBytes(mid)?.let { bytes ->
                withContext(Dispatchers.Default) { BitmapFactory.decodeByteArray(bytes, 0, bytes.size) }
            }
        } else {
            null
        }
    }

    Scaffold(
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        topBar = {
            TopAppBar(
                expandedHeight = 50.dp,
                title = { Text("我的", fontWeight = FontWeight.Bold) },
                actions = {
                    IconButton(
                        onClick = {
                            scope.launch {
                                isRefreshing = true
                                vm.loadOAOverview(force = true)
                                vm.fetchMyOAProfileDetail()
                                isRefreshing = false
                            }
                        }
                    ) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "刷新")
                    }
                }
            )
        }
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = isRefreshing,
            onRefresh = {
                scope.launch {
                    isRefreshing = true
                    vm.loadOAOverview(force = true)
                    vm.fetchMyOAProfileDetail()
                    isRefreshing = false
                }
            },
            modifier = Modifier.fillMaxSize().padding(padding)
        ) {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 10.dp),
                verticalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                item {
                    val displayName = profile?.name?.ifEmpty { null }
                        ?: oaState.user.name.ifEmpty { null }
                        ?: auth.activeUsername.ifEmpty { "未登录" }
                    val deptRole = listOf(profile?.department.orEmpty(), profile?.position.orEmpty())
                        .filter { it.isNotEmpty() }
                        .joinToString(" · ")
                        .ifEmpty { "CAS · 教务 · OA · 学工" }

                    OutlinedCard(shape = RoundedCornerShape(18.dp), modifier = Modifier.fillMaxWidth()) {
                        Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                Surface(
                                    modifier = Modifier.size(54.dp),
                                    shape = CircleShape,
                                    color = MaterialTheme.colorScheme.primaryContainer
                                ) {
                                    if (avatarBmp != null) {
                                        Image(
                                            bitmap = avatarBmp!!.asImageBitmap(),
                                            contentDescription = "个人头像",
                                            contentScale = ContentScale.Crop,
                                            modifier = Modifier.fillMaxSize().clip(CircleShape)
                                        )
                                    } else {
                                        Box(contentAlignment = Alignment.Center) {
                                            val initials = profile?.avatarShowName?.ifEmpty { null }
                                                ?: profile?.name?.takeLast(2)?.ifEmpty { null }
                                            if (initials != null) {
                                                Text(initials, fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                                            } else {
                                                Icon(Icons.Rounded.Person, null, tint = MaterialTheme.colorScheme.primary)
                                            }
                                        }
                                    }
                                }
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                    Text(
                                        displayName,
                                        style = MaterialTheme.typography.titleMedium,
                                        fontWeight = FontWeight.Bold,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        deptRole,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                FilledTonalButton(
                                    onClick = { showProfileEditor = true },
                                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 6.dp)
                                ) {
                                    Icon(Icons.Rounded.Edit, contentDescription = null, modifier = Modifier.size(15.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text("编辑", style = MaterialTheme.typography.labelMedium, maxLines = 1, softWrap = false)
                                }
                            }

                            if (profile != null || resolvedWorkCode.isNotEmpty()) {
                                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)
                                Column(verticalArrangement = Arrangement.spacedBy(7.dp)) {
                                    if (resolvedWorkCode.isNotEmpty()) {
                                        OAProfileInfoRow(label = "工号", value = resolvedWorkCode)
                                    }
                                    if (profile != null) {
                                        val cleanIcon = profile.workCondIcon.trim().let {
                                            if (it.contains("/") || it.contains(".")) "" else it
                                        }
                                        val statusText = profile.workCondText.trim().let { txt ->
                                            when {
                                                txt.isNotEmpty() -> if (cleanIcon.isEmpty()) txt else "$cleanIcon $txt"
                                                else -> chatState.conversations.firstOrNull {
                                                    it.targetId == chatState.currentUserId && it.workStatus.isNotEmpty()
                                                }?.workStatus ?: "在线（未设置自定义状态）"
                                            }
                                        }
                                        OAProfileInfoRow(
                                            label = "工作状态",
                                            value = statusText
                                        )
                                        if (profile.mobile.isNotEmpty()) {
                                            OAProfileInfoRow(label = "手机号码", value = profile.mobile)
                                        }
                                        if (profile.telephone.isNotEmpty()) {
                                            OAProfileInfoRow(label = "办公电话", value = profile.telephone)
                                        }
                                        if (profile.email.isNotEmpty()) {
                                            OAProfileInfoRow(label = "电子邮箱", value = profile.email)
                                        }
                                        if (profile.nickName.isNotEmpty()) {
                                            OAProfileInfoRow(label = "个人昵称", value = profile.nickName)
                                        }
                                    }
                                }
                            } else if (oaState.loaded || chatState.isConnected) {
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text(
                                        "正在同步 OA 个人资料…",
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                    TextButton(onClick = { scope.launch { vm.fetchMyOAProfileDetail() } }) {
                                        Text("刷新")
                                    }
                                }
                            }
                        }
                    }
                }

                item {
                    OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                        Column {
                            Row(
                                modifier = Modifier.fillMaxWidth().clickable { showAccounts = !showAccounts }.padding(16.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Icon(Icons.Rounded.SwitchAccount, null, tint = MaterialTheme.colorScheme.primary)
                                Spacer(Modifier.width(12.dp))
                                Text("切换账号（保留本机登录缓存）", modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                                Icon(if (showAccounts) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore, null)
                            }
                            if (showAccounts) {
                                HorizontalDivider()
                                auth.savedUsernames.forEach { u ->
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .clickable { vm.switchAccount(u) }
                                            .padding(horizontal = 16.dp, vertical = 12.dp),
                                        verticalAlignment = Alignment.CenterVertically
                                    ) {
                                        Text(u, modifier = Modifier.weight(1f))
                                        val hint = if (u == auth.activeUsername) "当前" else if (SessionStorage.hasCachedJwglCookies(u)) "已缓存" else "需校验"
                                        Text(hint, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.primary)
                                    }
                                }
                            }
                        }
                    }
                }

                item {
                    OutlinedCard(
                        onClick = { showAppSettings = true },
                        shape = RoundedCornerShape(16.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth().padding(16.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Rounded.Settings, null, tint = MaterialTheme.colorScheme.primary)
                            Spacer(Modifier.width(12.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text("设置", fontWeight = FontWeight.Medium)
                                Text(
                                    "消息通知保活、已读隐私、安全保护与版本信息",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                            Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }

                item {
                    Button(
                        onClick = { vm.logout() },
                        colors = ButtonDefaults.buttonColors(containerColor = MaterialTheme.colorScheme.error),
                        modifier = Modifier.fillMaxWidth().height(48.dp),
                        shape = RoundedCornerShape(14.dp)
                    ) {
                        Icon(Icons.AutoMirrored.Rounded.Logout, null)
                        Spacer(Modifier.width(8.dp))
                        Text("退出登录")
                    }
                }
            }
        }
    }

    if (showAppSettings) {
        Dialog(
            onDismissRequest = { showAppSettings = false },
            properties = DialogProperties(usePlatformDefaultWidth = false)
        ) {
            Scaffold(
                topBar = {
                    TopAppBar(
                        title = { Text("设置", fontWeight = FontWeight.Bold) },
                        navigationIcon = {
                            IconButton(onClick = { showAppSettings = false }) {
                                Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                            }
                        }
                    )
                }
            ) { innerPadding ->
                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(innerPadding),
                    contentPadding = PaddingValues(16.dp),
                    verticalArrangement = Arrangement.spacedBy(12.dp)
                ) {
                    item {
                        OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("OA 消息后台保活通知", fontWeight = FontWeight.Bold)
                                        Text(
                                            "保持通知栏常驻服务，息屏或退到后台时也能收到 OA 私信提醒",
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    }
                                    Switch(checked = keepAlive, onCheckedChange = vm::setKeepAliveEnabled)
                                }
                                HorizontalDivider()
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text("向对方显示消息已读状态", fontWeight = FontWeight.Bold)
                                        Text(
                                            "关闭后，你点开同事私信不会回传已读（对方显示未读），但本地红点与角标仍正常清除",
                                            style = MaterialTheme.typography.bodySmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    }
                                    Switch(checked = chatState.sendReadReceipts, onCheckedChange = vm::setSendReadReceipts)
                                }
                                OutlinedButton(
                                    onClick = {
                                        runCatching {
                                            context.startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                                        }
                                    },
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Icon(Icons.Rounded.BatteryChargingFull, null, modifier = Modifier.size(18.dp))
                                    Spacer(Modifier.width(6.dp))
                                    Text("前往系统电池优化设置（设为无限制）")
                                }
                            }
                        }
                    }

                    item {
                        OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    Icon(
                                        if (safetyUnlocked) Icons.Rounded.LockOpen else Icons.Rounded.Shield,
                                        null,
                                        tint = if (safetyUnlocked) Color(0xFFE65100) else Color(0xFF0F766E)
                                    )
                                    Text(
                                        if (safetyUnlocked) "写操作保护已临时解锁" else "只读安全保护",
                                        fontWeight = FontWeight.Bold
                                    )
                                }
                                Text(
                                    if (safetyUnlocked) {
                                        "当前已通过隐藏口令临时解锁受保护写接口；在工作台再次连续点击 5 次即可重新锁定。"
                                    } else {
                                        "个人调课送审、教室借用申请、成绩录入、修改密码等写接口均强制拦截为只读预览，不会向服务器发送真实写入。"
                                    },
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                    }

                    item {
                        OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                            Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                                Row(modifier = Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                                    Text("版本信息", modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                                    Text("Android ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                OutlinedButton(
                                    enabled = !checkingUpdate,
                                    onClick = {
                                        checkingUpdate = true
                                        updateStatusText = null
                                        scope.launch {
                                            AppUpdateChecker.check(BuildConfig.VERSION_NAME)
                                                .onSuccess { res ->
                                                    if (res.hasUpdate) {
                                                        updateRelease = res
                                                        updateStatusText = "发现新版本 ${res.tagName}"
                                                    } else {
                                                        updateStatusText = "当前已是最新版本（v${res.currentVersion}）"
                                                    }
                                                }
                                                .onFailure { err ->
                                                    updateStatusText = "检查失败：${err.message ?: "网络异常"}"
                                                }
                                            checkingUpdate = false
                                        }
                                    },
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    if (checkingUpdate) {
                                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                                        Spacer(Modifier.width(8.dp))
                                        Text("正在检查…")
                                    } else {
                                        Icon(Icons.Rounded.SystemUpdate, null, modifier = Modifier.size(18.dp))
                                        Spacer(Modifier.width(6.dp))
                                        Text("检查新版本")
                                    }
                                }
                                updateStatusText?.let { status ->
                                    Text(
                                        status,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = if (status.startsWith("发现新版本")) MaterialTheme.colorScheme.primary
                                        else if (status.startsWith("检查失败")) MaterialTheme.colorScheme.error
                                        else Color(0xFF0F766E)
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (updateRelease != null) {
        val rel = updateRelease!!
        AlertDialog(
            onDismissRequest = { updateRelease = null },
            icon = { Icon(Icons.Rounded.SystemUpdate, null, tint = MaterialTheme.colorScheme.primary) },
            title = { Text("发现新版本 ${rel.tagName}", fontWeight = FontWeight.Bold) },
            text = {
                Column(
                    modifier = Modifier.heightIn(max = 260.dp).verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    Text("当前版本：v${rel.currentVersion} → 最新版本：v${rel.latestVersion}", style = MaterialTheme.typography.labelMedium)
                    if (rel.notes.isNotEmpty()) {
                        Text(rel.notes, style = MaterialTheme.typography.bodySmall)
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    val url = rel.downloadUrl
                    updateRelease = null
                    runCatching { context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url))) }
                }) { Text("前往下载") }
            },
            dismissButton = {
                TextButton(onClick = { updateRelease = null }) { Text("稍后") }
            }
        )
    }

    if (showProfileEditor) {
        AndroidOAProfileEditorDialog(
            initialProfile = profile,
            fallbackWorkCode = resolvedWorkCode,
            initialAvatarBmp = avatarBmp,
            presets = chatState.workCondPresets,
            vm = vm,
            onDismiss = { showProfileEditor = false }
        )
    }
}

@Composable
private fun OAProfileInfoRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        Text(
            label,
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            softWrap = false
        )
        Text(
            value,
            style = MaterialTheme.typography.bodySmall,
            fontWeight = FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.End,
            modifier = Modifier.weight(1f)
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AndroidOAProfileEditorDialog(
    initialProfile: OAEmpUserDetail?,
    fallbackWorkCode: String,
    initialAvatarBmp: android.graphics.Bitmap?,
    presets: List<OAWorkCondPreset>,
    vm: MainViewModel,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()

    var hrmForm by remember { mutableStateOf<MainViewModel.OAHRMProfileForm?>(null) }
    val editedValues = remember { mutableStateMapOf<String, String>() }
    val browserOptionsByKey = remember { mutableStateMapOf<String, List<MainViewModel.OAHRMFormOption>>() }
    var loadingBrowserKeys by remember { mutableStateOf<Set<String>>(emptySet()) }
    var empProfile by remember { mutableStateOf(initialProfile) }
    var workStatusText by remember { mutableStateOf(initialProfile?.workCondText.orEmpty()) }
    var workStatusIcon by remember { mutableStateOf(initialProfile?.workCondIcon.orEmpty()) }
    var statusClearRequested by remember { mutableStateOf(false) }
    var pickedAvatarUri by remember { mutableStateOf<Uri?>(null) }
    var previewBmp by remember { mutableStateOf(initialAvatarBmp) }
    var loadingProfile by remember { mutableStateOf(false) }
    var reloadKey by remember { mutableIntStateOf(0) }
    var saving by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }
    var successMsg by remember { mutableStateOf<String?>(null) }

    fun triggerLoadBrowserOptions(field: MainViewModel.OAHRMFormField) {
        if (field.browserType.isEmpty() || field.key in loadingBrowserKeys) return
        loadingBrowserKeys = loadingBrowserKeys + field.key
        scope.launch {
            val opts = vm.fetchHRMBrowserOptions(field.browserType)
            if (opts.isNotEmpty()) browserOptionsByKey[field.key] = opts
            loadingBrowserKeys = loadingBrowserKeys - field.key
        }
    }

    LaunchedEffect(reloadKey) {
        loadingProfile = true
        errorMsg = null
        successMsg = null
        val errs = mutableListOf<String>()

        vm.fetchMyHRMProfileFormResult()
            .onSuccess { form ->
                hrmForm = form
                editedValues.clear()
                form.fields.forEach { f -> editedValues[f.key] = f.value }
                form.fields.filter { it.isEditable && it.conditionType == "BROWSER" && it.browserType.isNotEmpty() }
                    .forEach { f -> triggerLoadBrowserOptions(f) }
                if (previewBmp == null && form.avatarPath.isNotEmpty()) {
                    val bytes = vm.fetchOAAvatarBytes(form.avatarPath)
                    if (bytes != null && bytes.isNotEmpty()) {
                        previewBmp = withContext(Dispatchers.IO) {
                            runCatching { BitmapFactory.decodeByteArray(bytes, 0, bytes.size) }.getOrNull()
                        }
                    }
                }
            }
            .onFailure { err ->
                errs.add("读取 OA 人事卡片失败：${err.message ?: "请检查网络或重新登录"}")
            }

        vm.fetchMyOAProfileDetailResult()
            .onSuccess { fresh ->
                empProfile = fresh
                workStatusText = fresh.workCondText
                workStatusIcon = fresh.workCondIcon
            }
            .onFailure { err ->
                errs.add("读取在线状态失败：${err.message ?: "请检查网络或重新登录"}")
            }

        if (errs.isNotEmpty()) {
            errorMsg = errs.joinToString("；")
        }
        loadingProfile = false
    }

    val avatarPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            pickedAvatarUri = uri
            scope.launch {
                val bmp = withContext(Dispatchers.IO) {
                    runCatching {
                        context.contentResolver.openInputStream(uri)?.use { stream ->
                            BitmapFactory.decodeStream(stream)
                        }
                    }.getOrNull()
                }
                if (bmp != null) previewBmp = bmp
            }
        }
    }

    val canSaveAny = !saving && !loadingProfile && (hrmForm != null || empProfile != null)
    val editableFields = remember(hrmForm) { hrmForm?.fields?.filter { !it.isHidden && it.isEditable }.orEmpty() }
    val readOnlyFields = remember(hrmForm) {
        hrmForm?.fields?.filter { !it.isHidden && !it.isEditable && (it.displayValue.isNotEmpty() || it.value.isNotEmpty()) }.orEmpty()
    }
    val displayName = editedValues["lastname"]?.takeIf { it.isNotBlank() }
        ?: empProfile?.name?.takeIf { it.isNotBlank() }
        ?: "我"

    Dialog(
        onDismissRequest = { if (!saving) onDismiss() },
        properties = DialogProperties(usePlatformDefaultWidth = false)
    ) {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = { Text("编辑 OA 个人资料", fontWeight = FontWeight.Bold) },
                    navigationIcon = {
                        IconButton(onClick = { if (!saving) onDismiss() }) {
                            Icon(Icons.Rounded.Close, contentDescription = "关闭")
                        }
                    },
                    actions = {
                        TextButton(
                            enabled = canSaveAny,
                            onClick = {
                                saving = true
                                errorMsg = null
                                successMsg = null
                                scope.launch {
                                    val errs = mutableListOf<String>()
                                    var anySaved = false

                                    // 1) OA 头像 (/api/hrm/usericon/saveUserIcon)
                                    val uri = pickedAvatarUri
                                    if (uri != null) {
                                        val form = hrmForm
                                        if (form != null) {
                                            vm.saveMyHRMAvatar(form.hrmId, uri)
                                                .onSuccess { jpeg ->
                                                    pickedAvatarUri = null
                                                    anySaved = true
                                                    val bmp = withContext(Dispatchers.IO) {
                                                        runCatching { BitmapFactory.decodeByteArray(jpeg, 0, jpeg.size) }.getOrNull()
                                                    }
                                                    if (bmp != null) previewBmp = bmp
                                                }
                                                .onFailure { errs.add("头像保存失败：${it.message ?: "未知错误"}") }
                                        } else {
                                            errs.add("未读取到 OA 人事卡片，无法保存头像")
                                        }
                                    }

                                    // 2) OA 基本资料与联系方式 (/api/hrm/resource/editResource)
                                    val form = hrmForm
                                    if (form != null) {
                                        val changed = linkedMapOf<String, String>()
                                        for (f in form.fields) {
                                            if (!f.isEditable) continue
                                            val newVal = editedValues[f.key]?.trim() ?: f.value.trim()
                                            val oldVal = (form.rawDefaults[f.key] ?: f.value).trim()
                                            if (newVal != oldVal) changed[f.key] = newVal
                                        }
                                        if (changed.isNotEmpty()) {
                                            vm.saveMyHRMProfile(form, changed)
                                                .onSuccess {
                                                    anySaved = true
                                                    vm.fetchMyHRMProfileFormResult().onSuccess { refreshed ->
                                                        hrmForm = refreshed
                                                        editedValues.clear()
                                                        refreshed.fields.forEach { f -> editedValues[f.key] = f.value }
                                                    }
                                                }
                                                .onFailure { errs.add("资料保存失败：${it.message ?: "未知错误"}") }
                                        }
                                    }

                                    // 3) E-Mobile 在线工作状态 (/emp/api/baseuser/workcond/set)
                                    val baseEmp = empProfile
                                    if (baseEmp != null) {
                                        val trimmedStatus = workStatusText.trim()
                                        val targetIcon = if (trimmedStatus.isEmpty()) "" else workStatusIcon.trim()
                                        val statusChanged = statusClearRequested ||
                                            trimmedStatus != baseEmp.workCondText ||
                                            (if (trimmedStatus.isEmpty()) baseEmp.workCondIcon.isNotEmpty() else targetIcon != baseEmp.workCondIcon)
                                        if (statusChanged) {
                                            vm.saveMyWorkStatus(trimmedStatus, targetIcon)
                                                .onSuccess {
                                                    statusClearRequested = false
                                                    anySaved = true
                                                    vm.fetchMyOAProfileDetailResult()
                                                        .onSuccess { fresh ->
                                                            empProfile = fresh
                                                            workStatusText = fresh.workCondText
                                                            workStatusIcon = fresh.workCondIcon
                                                        }
                                                        .onFailure {
                                                            vm.chat.value.myEmpProfile?.let { updated ->
                                                                empProfile = updated
                                                                workStatusText = updated.workCondText
                                                                workStatusIcon = updated.workCondIcon
                                                            }
                                                        }
                                                }
                                                .onFailure { errs.add("状态保存失败：${it.message ?: "未知错误"}") }
                                        }
                                    }

                                    saving = false
                                    if (errs.isEmpty()) {
                                        successMsg = if (anySaved) "保存成功" else "保存成功（无变更）"
                                        onDismiss()
                                    } else {
                                        val prefix = if (anySaved) "部分保存成功；" else ""
                                        errorMsg = prefix + errs.joinToString("；")
                                    }
                                }
                            }
                        ) {
                            Text(if (saving) "保存中…" else "保存", fontWeight = FontWeight.Bold)
                        }
                    }
                )
            }
        ) { innerPadding ->
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(innerPadding)
                    .verticalScroll(rememberScrollState())
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(14.dp)
            ) {
                if (loadingProfile) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                        Text(
                            "正在读取最新 OA 资料与在线状态…",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }

                errorMsg?.let { err ->
                    Surface(
                        color = MaterialTheme.colorScheme.errorContainer,
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Text(
                                err,
                                color = MaterialTheme.colorScheme.onErrorContainer,
                                style = MaterialTheme.typography.bodySmall
                            )
                            if ((hrmForm == null || empProfile == null) && !loadingProfile) {
                                TextButton(
                                    onClick = { reloadKey++ },
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp)
                                ) {
                                    Text("重新读取")
                                }
                            }
                        }
                    }
                }

                successMsg?.let { ok ->
                    Text(ok, color = MaterialTheme.colorScheme.primary, style = MaterialTheme.typography.bodySmall)
                }

                // 头像区域
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(14.dp)
                ) {
                    Surface(
                        modifier = Modifier.size(68.dp),
                        shape = CircleShape,
                        color = MaterialTheme.colorScheme.primaryContainer
                    ) {
                        if (previewBmp != null) {
                            Image(
                                bitmap = previewBmp!!.asImageBitmap(),
                                contentDescription = "头像预览",
                                contentScale = ContentScale.Crop,
                                modifier = Modifier.fillMaxSize().clip(CircleShape)
                            )
                        } else {
                            Box(contentAlignment = Alignment.Center) {
                                Text(
                                    displayName.takeLast(2),
                                    style = MaterialTheme.typography.titleMedium,
                                    fontWeight = FontWeight.Bold,
                                    color = MaterialTheme.colorScheme.primary
                                )
                            }
                        }
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        if (hrmForm?.canEditAvatar == false) {
                            Text(
                                "当前账号无修改头像权限",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        } else {
                            FilledTonalButton(
                                onClick = {
                                    avatarPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                                }
                            ) {
                                Icon(Icons.Rounded.PhotoCamera, contentDescription = null, modifier = Modifier.size(18.dp))
                                Spacer(Modifier.width(6.dp))
                                Text("更换头像")
                            }
                        }
                        val dept = empProfile?.department.orEmpty()
                        val wc = empProfile?.workCode?.takeIf { it.isNotBlank() } ?: fallbackWorkCode
                        if (dept.isNotEmpty() || wc.isNotEmpty()) {
                            Text(
                                listOf(dept, if (wc.isNotEmpty()) "工号 $wc" else "").filter { it.isNotEmpty() }.joinToString(" · "),
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }

                // 在线工作状态（E-Mobile）
                val cleanCurIcon = workStatusIcon.trim().let {
                    if (it.contains("/") || it.contains(".")) "" else it
                }
                val iconChoices = listOf("", "💼", "💻", "📚", "🎓", "☕", "🏫", "📝", "🔧", "🏃", "🔕", "🌿", "✨", "😄", "🎯", "📅")
                Text("在线状态（E-Mobile）", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                Row(
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    FilterChip(
                        selected = workStatusText.isEmpty(),
                        onClick = {
                            workStatusText = ""
                            workStatusIcon = ""
                            statusClearRequested = true
                        },
                        label = { Text("默认在线") }
                    )
                    presets.forEach { preset ->
                        val selected = workStatusText == preset.text
                        val ic = preset.icon.trim()
                        val cleanIc = if (ic.isEmpty() || ic.contains("/") || ic.contains(".")) "" else ic
                        val labelTxt = if (cleanIc.isEmpty()) preset.text else "$cleanIc ${preset.text}"
                        FilterChip(
                            selected = selected,
                            onClick = {
                                workStatusText = preset.text
                                workStatusIcon = cleanIc
                                statusClearRequested = false
                            },
                            label = { Text(labelTxt) }
                        )
                    }
                }
                Text("状态图标（可自定义 emoji 或留空）", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Row(
                    modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(6.dp)
                ) {
                    iconChoices.forEach { ic ->
                        FilterChip(
                            selected = cleanCurIcon == ic,
                            onClick = {
                                workStatusIcon = ic
                                if (workStatusText.trim().isNotEmpty()) statusClearRequested = false
                            },
                            label = { Text(if (ic.isEmpty()) "无" else ic) }
                        )
                    }
                }
                OutlinedTextField(
                    value = workStatusIcon,
                    onValueChange = { workStatusIcon = it },
                    label = { Text("自定义图标（emoji，可留空）") },
                    trailingIcon = {
                        if (workStatusIcon.isNotEmpty()) {
                            IconButton(onClick = { workStatusIcon = "" }) {
                                Icon(Icons.Rounded.Close, contentDescription = "无图标")
                            }
                        }
                    },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = workStatusText,
                    onValueChange = { newVal ->
                        workStatusText = newVal
                        if (newVal.trim().isEmpty()) {
                            workStatusIcon = ""
                        } else {
                            statusClearRequested = false
                        }
                    },
                    label = { Text("自定义状态（留空即取消）") },
                    trailingIcon = {
                        IconButton(onClick = {
                            workStatusText = ""
                            workStatusIcon = ""
                            statusClearRequested = true
                        }) {
                            Icon(Icons.Rounded.Close, contentDescription = "清除状态")
                        }
                    },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                // OA 人事卡片动态可编辑字段
                if (editableFields.isNotEmpty()) {
                    Text("OA 个人资料（可编辑）", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                    editableFields.forEach { field ->
                        val title = if (field.isRequired) "${field.label} *" else field.label
                        when {
                            field.conditionType == "SELECT" && field.options.isNotEmpty() -> {
                                val curVal = editedValues[field.key] ?: field.value
                                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                    Text(title, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    Row(
                                        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                                    ) {
                                        field.options.forEach { opt ->
                                            FilterChip(
                                                selected = curVal == opt.key,
                                                onClick = { editedValues[field.key] = opt.key },
                                                label = { Text(opt.showname.ifEmpty { "（空）" }) }
                                            )
                                        }
                                    }
                                }
                            }
                            field.conditionType == "BROWSER" -> {
                                val opts = browserOptionsByKey[field.key].orEmpty()
                                val curVal = editedValues[field.key] ?: field.value
                                val curLabel = opts.firstOrNull { it.key == curVal }?.showname
                                    ?: field.displayValue.ifEmpty { curVal }.ifEmpty { "未设置" }
                                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text(title, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    if (opts.isNotEmpty()) {
                                        Row(
                                            modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                                        ) {
                                            opts.forEach { opt ->
                                                FilterChip(
                                                    selected = curVal == opt.key,
                                                    onClick = { editedValues[field.key] = opt.key },
                                                    label = { Text(opt.showname) }
                                                )
                                            }
                                        }
                                    } else {
                                        Row(
                                            modifier = Modifier.fillMaxWidth(),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.SpaceBetween
                                        ) {
                                            Text(curLabel, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                            if (field.key in loadingBrowserKeys) {
                                                CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                                            } else if (field.browserType.isNotEmpty()) {
                                                FilledTonalButton(
                                                    onClick = { triggerLoadBrowserOptions(field) },
                                                    contentPadding = PaddingValues(horizontal = 12.dp, vertical = 4.dp)
                                                ) {
                                                    Text("选择", style = MaterialTheme.typography.labelMedium)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                            else -> {
                                OutlinedTextField(
                                    value = editedValues[field.key] ?: field.value,
                                    onValueChange = { editedValues[field.key] = it },
                                    label = { Text(title) },
                                    singleLine = true,
                                    modifier = Modifier.fillMaxWidth()
                                )
                            }
                        }
                    }
                } else if (hrmForm != null) {
                    Text(
                        "当前 OA 人事卡片未开放可编辑字段",
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }

                if (readOnlyFields.isNotEmpty()) {
                    Text("OA 只读信息", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                    Surface(
                        color = MaterialTheme.colorScheme.surfaceContainerLow,
                        shape = RoundedCornerShape(12.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Column(
                            modifier = Modifier.padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp)
                        ) {
                            readOnlyFields.forEach { field ->
                                Row(
                                    modifier = Modifier.fillMaxWidth(),
                                    horizontalArrangement = Arrangement.SpaceBetween
                                ) {
                                    Text(
                                        field.label,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                    Spacer(Modifier.width(12.dp))
                                    Text(
                                        field.displayValue.ifEmpty { field.value },
                                        style = MaterialTheme.typography.bodySmall,
                                        maxLines = 2,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }
                        }
                    }
                }

                Spacer(Modifier.height(24.dp))
            }
        }
    }
}
