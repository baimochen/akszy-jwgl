package com.akszy.jwgl.ui.xg

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.akszy.jwgl.core.FuzzySearch
import com.akszy.jwgl.data.XGDestination
import com.akszy.jwgl.data.XGRecordItem
import com.akszy.jwgl.network.XGNet
import com.akszy.jwgl.ui.components.WebFallbackScreen
import com.akszy.jwgl.viewmodel.MainViewModel
import com.akszy.jwgl.viewmodel.XGUiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun XGHubScreen(
    initialDest: XGDestination = XGDestination.HOME,
    initialApp: Pair<String, String>? = null,
    xgState: XGUiState,
    vm: MainViewModel,
    onBack: () -> Unit
) {
    var selectedTab by remember(initialDest) {
        mutableIntStateOf(
            when (initialDest) {
                XGDestination.AFFAIRS -> 1
                XGDestination.CONTACTS -> 2
                else -> 0
            }
        )
    }
    var subRoute by remember(initialDest, initialApp) {
        mutableStateOf(
            initialApp ?: when (initialDest) {
                XGDestination.PROCESS_CENTER -> "事务中心" to "#/processCenter/index"
                XGDestination.HOLIDAY -> "请假管理" to "#/sm-holiday/teacher/main"
                XGDestination.STUDENT_STATS -> "学生信息统计" to "#/sm-student/stuInforStatis"
                else -> null
            }
        )
    }
    var webTarget by remember { mutableStateOf<Pair<String, String>?>(null) }

    LaunchedEffect(Unit) { vm.loadXGOverview() }

    val handleSubRouteBack: () -> Unit = {
        if (initialApp != null || initialDest in listOf(XGDestination.PROCESS_CENTER, XGDestination.HOLIDAY, XGDestination.STUDENT_STATS)) {
            subRoute = null
            onBack()
        } else {
            subRoute = null
        }
    }

    BackHandler(enabled = webTarget != null || subRoute != null) {
        when {
            webTarget != null -> webTarget = null
            subRoute != null -> handleSubRouteBack()
        }
    }

    if (webTarget != null) {
        WebFallbackScreen(webTarget!!.first, webTarget!!.second) { webTarget = null }
        return
    }
    if (subRoute != null) {
        XGModuleDetailScreen(
            title = subRoute!!.first,
            route = subRoute!!.second,
            xgState = xgState,
            vm = vm,
            onOpenWeb = { url -> webTarget = subRoute!!.first to url },
            onBack = handleSubRouteBack
        )
        return
    }

    Scaffold(
        topBar = {
            TopAppBar(
                expandedHeight = 50.dp,
                title = { Text("移动学工", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                    }
                },
                actions = {
                    IconButton(onClick = { vm.loadXGOverview(force = true) }) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "刷新")
                    }
                }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            TabRow(selectedTabIndex = selectedTab) {
                Tab(selected = selectedTab == 0, onClick = { selectedTab = 0 }, text = { Text("首页") })
                Tab(selected = selectedTab == 1, onClick = { selectedTab = 1 }, text = { Text("应用") })
                Tab(selected = selectedTab == 2, onClick = { selectedTab = 2 }, text = { Text("通讯录") })
            }

            if (xgState.error != null) {
                Surface(
                    color = MaterialTheme.colorScheme.errorContainer,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth().padding(14.dp)
                ) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(xgState.error, style = MaterialTheme.typography.bodySmall)
                        OutlinedButton(onClick = { vm.loadXGOverview(force = true) }) { Text("重试") }
                    }
                }
            }

            when (selectedTab) {
                0 -> XGHomeTab(
                    xgState = xgState,
                    onOpenModule = { title, route -> subRoute = title to route },
                    onOpenWeb = { title, url -> webTarget = title to url }
                )
                1 -> XGAffairsTab(xgState) { title, route -> subRoute = title to route }
                else -> XGContactsTab(xgState)
            }
        }
    }
}

@Composable
private fun XGHomeTab(
    xgState: XGUiState,
    onOpenModule: (String, String) -> Unit,
    onOpenWeb: (String, String) -> Unit
) {
    var selectedNotice by remember { mutableStateOf<XGRecordItem?>(null) }
    Column(
        modifier = Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp)
    ) {
        OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
            Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Surface(modifier = Modifier.size(46.dp), shape = CircleShape, color = Color(0xFF4F46E5).copy(alpha = 0.14f)) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(Icons.Rounded.School, null, tint = Color(0xFF4F46E5))
                    }
                }
                Column {
                    Text(
                        if (xgState.user.displayName.isEmpty()) "阿克苏移动学工" else "你好，${xgState.user.displayName}",
                        fontWeight = FontWeight.Bold
                    )
                    val dept = xgState.user.departmentName.ifEmpty { "智慧学工平台" }
                    val stu = if (xgState.studentStats.total > 0) " · 全校学生 ${xgState.studentStats.total} 人" else ""
                    Text("$dept$stu", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }

        // 我的事务 6 格
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("我的事务", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            Spacer(Modifier.weight(1f))
            TextButton(onClick = { onOpenModule("事务中心", "#/processCenter/index") }) { Text("事务中心") }
        }
        val a = xgState.audit
        val cells = listOf(
            Triple("我的待办", a.todoCount, Color(0xFFF57C00)),
            Triple("我的申请", a.applyCount, Color(0xFF1D4ED8)),
            Triple("我的待阅", a.waitReadCount, Color(0xFFD81B60)),
            Triple("我的参与", a.participatedCount, Color(0xFF00897B)),
            Triple("我的已办", a.businessCount, Color(0xFF43A047)),
            Triple("我的草稿", a.draftCount, Color(0xFF64748B))
        )
        cells.chunked(3).forEach { row ->
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { (label, cnt, tint) ->
                    val tabIndex = when (label) {
                        "我的待办" -> 0
                        "我的申请" -> 1
                        "我的待阅" -> 2
                        "我的参与" -> 3
                        "我的已办" -> 4
                        else -> 5
                    }
                    OutlinedCard(
                        onClick = { onOpenModule(label, "#/processCenter/index?tabIndex=$tabIndex") },
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.weight(1f)
                    ) {
                        Column(
                            modifier = Modifier.fillMaxWidth().padding(vertical = 10.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Text("$cnt", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = tint)
                            Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
        }

        // 快捷应用
        val merged = (xgState.collects + xgState.recommends).ifEmpty {
            listOf(
                com.akszy.jwgl.data.XGAppItem("1", "请假管理", "#/sm-holiday/teacher/main", "常用"),
                com.akszy.jwgl.data.XGAppItem("2", "学生信息统计", "#/sm-student/stuInforStatis", "常用"),
                com.akszy.jwgl.data.XGAppItem("3", "公寓管理", "#/apartment", "常用"),
                com.akszy.jwgl.data.XGAppItem("4", "请假统计", "#/sm-holiday/teacher/index", "常用")
            )
        }
        OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("常用与推荐应用", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
                merged.take(8).chunked(4).forEach { row ->
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        row.forEach { item ->
                            Column(
                                modifier = Modifier.weight(1f).clickable { onOpenModule(item.name, item.route) }.padding(vertical = 4.dp),
                                horizontalAlignment = Alignment.CenterHorizontally,
                                verticalArrangement = Arrangement.spacedBy(6.dp)
                            ) {
                                Surface(
                                    modifier = Modifier.size(42.dp),
                                    shape = RoundedCornerShape(12.dp),
                                    color = Color(0xFF4F46E5).copy(alpha = 0.12f)
                                ) {
                                    Box(contentAlignment = Alignment.Center) {
                                        Icon(xgIcon(item.name), null, tint = Color(0xFF4F46E5), modifier = Modifier.size(20.dp))
                                    }
                                }
                                Text(item.name, style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            }
                        }
                        repeat(4 - row.size) { Spacer(Modifier.weight(1f)) }
                    }
                }
            }
        }

        // 学工通知与提醒（空消息时不显示角标）
        OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("学工通知与提醒", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
                    Spacer(Modifier.weight(1f))
                    if (xgState.msgBadgeCount > 0 && !(xgState.notices.isEmpty() && xgState.reminds.isEmpty())) {
                        Badge { Text("消息 ${xgState.msgBadgeCount}") }
                        Spacer(Modifier.width(8.dp))
                    }
                    TextButton(onClick = { onOpenModule("通知公告", "notices") }) { Text("全部") }
                }
                if (xgState.notices.isEmpty() && xgState.reminds.isEmpty()) {
                    Text("当前暂无新通知公告或站内提醒", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                } else {
                    (xgState.notices + xgState.reminds).take(5).forEach { n ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable { selectedNotice = n }.padding(vertical = 4.dp),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Icon(Icons.Rounded.Campaign, null, tint = Color(0xFF4F46E5), modifier = Modifier.size(16.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(n.title, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.Medium)
                                if (n.subtitle.isNotEmpty()) {
                                    Text(n.subtitle, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                            Icon(Icons.Rounded.ChevronRight, null, modifier = Modifier.size(16.dp), tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
        }
    }

    selectedNotice?.let { item ->
        XGRecordDetailDialog(
            item = item,
            sectionTitle = "通知公告",
            webUrl = "${XGNet.XG_BASE}/#/index",
            onOpenWeb = { url ->
                selectedNotice = null
                onOpenWeb(item.title, url)
            },
            onDismiss = { selectedNotice = null }
        )
    }
}

@Composable
private fun XGAffairsTab(xgState: XGUiState, onOpenModule: (String, String) -> Unit) {
    var search by remember { mutableStateOf("") }
    val cats = remember(search, xgState.appCategories) {
        if (search.isBlank()) xgState.appCategories
        else xgState.appCategories.mapNotNull { c ->
            val hits = c.items.filter { FuzzySearch.matches(search, listOf(it.name, c.name)) }
            if (hits.isEmpty()) null else c.copy(items = hits)
        }
    }

    Column(modifier = Modifier.fillMaxSize().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        OutlinedTextField(
            value = search,
            onValueChange = { search = it },
            placeholder = { Text("搜索应用…", maxLines = 1, softWrap = false) },
            leadingIcon = { Icon(Icons.Rounded.Search, null) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(14.dp)
        )
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (cats.isEmpty()) {
                val fallbacks = listOf(
                    "事务中心" to "#/processCenter/index",
                    "请假管理" to "#/sm-holiday/teacher/main",
                    "请假统计" to "#/sm-holiday/teacher/index",
                    "学生信息统计" to "#/sm-student/stuInforStatis",
                    "学生信息采集" to "#/studentInfoCollect/record",
                    "公寓管理" to "#/apartment"
                )
                items(fallbacks) { (n, r) ->
                    OutlinedCard(onClick = { onOpenModule(n, r) }, shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                        Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(xgIcon(n), null, tint = Color(0xFF4F46E5))
                            Spacer(Modifier.width(10.dp))
                            Text(n, modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                            Icon(Icons.Rounded.ChevronRight, null)
                        }
                    }
                }
            } else {
                cats.forEach { cat ->
                    item(key = "cat-${cat.id}") {
                        Text(cat.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 6.dp))
                    }
                    items(cat.items, key = { it.id }) { app ->
                        OutlinedCard(onClick = { onOpenModule(app.name, app.route) }, shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                            Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                                Icon(xgIcon(app.name), null, tint = Color(0xFF4F46E5))
                                Spacer(Modifier.width(10.dp))
                                Text(app.name, modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                                Icon(Icons.Rounded.ChevronRight, null)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun XGContactsTab(xgState: XGUiState) {
    var search by remember { mutableStateOf("") }
    val filtered = remember(search, xgState.colleges) {
        if (search.isBlank()) xgState.colleges
        else xgState.colleges.filter { FuzzySearch.matches(search, listOf(it.name)) }
    }
    Column(modifier = Modifier.fillMaxSize().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        OutlinedTextField(
            value = search,
            onValueChange = { search = it },
            placeholder = { Text("搜索学院…", maxLines = 1, softWrap = false) },
            leadingIcon = { Icon(Icons.Rounded.Search, null) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(14.dp)
        )
        LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            if (xgState.colleges.isNotEmpty()) {
                item {
                    OutlinedCard(shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                        Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("全校学院汇总", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                            Text("${xgState.colleges.sumOf { it.count }} 人", color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.Bold)
                        }
                    }
                }
            }
            items(filtered) { col ->
                var expanded by remember(col.name) { mutableStateOf(false) }
                OutlinedCard(
                    shape = RoundedCornerShape(14.dp),
                    modifier = Modifier.fillMaxWidth(),
                    onClick = { if (col.classes.isNotEmpty()) expanded = !expanded }
                ) {
                    Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(col.name, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                            Text("${col.count} 人", color = Color(0xFF4F46E5), fontWeight = FontWeight.Medium)
                        }
                        if (col.classes.isNotEmpty()) {
                            val listToShow = if (expanded) col.classes else col.classes.take(5)
                            Text(
                                listToShow.joinToString("、") + if (!expanded && col.classes.size > 5) "（共 ${col.classes.size} 班，点击展开）" else "",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = if (expanded) Int.MAX_VALUE else 2
                            )
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun XGModuleDetailScreen(
    title: String,
    route: String,
    xgState: XGUiState,
    vm: MainViewModel,
    onOpenWeb: (String) -> Unit,
    onBack: () -> Unit
) {
    val isApartmentHub = route == "#/apartment" || route == "#/apartment/"
    val isProcessCenter = route.contains("processCenter")
    val isHoliday = route.contains("sm-holiday")
    val isStudentStats = route.contains("stuInforStatis")
    val initialTab = remember(route) {
        Regex("tabIndex=(\\d+)").find(route)?.groupValues?.getOrNull(1)?.toIntOrNull()?.coerceIn(0, 5) ?: 0
    }

    var loading by remember { mutableStateOf(true) }
    var items by remember { mutableStateOf<List<XGRecordItem>>(emptyList()) }
    var error by remember { mutableStateOf<String?>(null) }
    var tab by remember(route) { mutableIntStateOf(initialTab) }
    var selectedRecord by remember { mutableStateOf<XGRecordItem?>(null) }

    val webUrl = when {
        route.startsWith("http") -> route
        isProcessCenter -> "${XGNet.XG_BASE}/#/processCenter/index?tabIndex=$tab"
        route.startsWith("#") -> "${XGNet.XG_BASE}/$route"
        else -> "${XGNet.XG_BASE}/#/index"
    }

    LaunchedEffect(route, tab) {
        if (route == "notices" || isStudentStats || isApartmentHub) {
            loading = false
            return@LaunchedEffect
        }
        if (isProcessCenter && tab >= 2) {
            items = emptyList()
            error = null
            loading = false
            return@LaunchedEffect
        }
        loading = true
        error = null
        runCatching {
            when {
                isProcessCenter -> vm.fetchXGProcessList(waiting = tab == 0)
                isHoliday -> vm.fetchXGHolidayRecords(waitingOnly = tab == 0)
                route.contains("studentInfoCollect") -> vm.fetchXGCollectTasks()
                else -> emptyList()
            }
        }.onSuccess { items = it }.onFailure { error = it.message }
        loading = false
    }

    val processTabs = remember(xgState.audit) {
        val a = xgState.audit
        listOf(
            "我的待办 (${a.todoCount})",
            "我的申请 (${a.applyCount})",
            "我的待阅 (${a.waitReadCount})",
            "我的参与 (${a.participatedCount})",
            "我的已办 (${a.businessCount})",
            "我的草稿 (${a.draftCount})"
        )
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(title, fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                    }
                },
                actions = {
                    IconButton(onClick = { onOpenWeb(webUrl) }) {
                        Icon(Icons.Rounded.Language, contentDescription = "网页版")
                    }
                }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            if (isProcessCenter) {
                ScrollableTabRow(selectedTabIndex = tab, edgePadding = 12.dp) {
                    processTabs.forEachIndexed { idx, label ->
                        Tab(
                            selected = tab == idx,
                            onClick = { tab = idx },
                            text = { Text(label, maxLines = 1, softWrap = false) }
                        )
                    }
                }
            } else if (isHoliday) {
                TabRow(selectedTabIndex = tab) {
                    Tab(selected = tab == 0, onClick = { tab = 0 }, text = { Text("待我审批") })
                    Tab(selected = tab == 1, onClick = { tab = 1 }, text = { Text("请假记录") })
                }
            }
            when {
                isApartmentHub -> {
                    XGApartmentHubContent { _, hashRoute ->
                        onOpenWeb("${XGNet.XG_BASE}/$hashRoute")
                    }
                }
                route == "notices" -> {
                    val all = xgState.notices + xgState.reminds
                    if (all.isEmpty()) {
                        Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text("暂无通知公告或站内提醒", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    } else {
                        LazyColumn(contentPadding = PaddingValues(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            if (xgState.notices.isNotEmpty()) {
                                item {
                                    Text("通知公告", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
                                }
                                items(xgState.notices) { RecordCard(it) { selectedRecord = it } }
                            }
                            if (xgState.reminds.isNotEmpty()) {
                                item {
                                    Text("提醒通知", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold, modifier = Modifier.padding(top = 6.dp))
                                }
                                items(xgState.reminds) { RecordCard(it) { selectedRecord = it } }
                            }
                        }
                    }
                }
                isStudentStats -> {
                    XGStudentStatsContent(xgState)
                }
                isProcessCenter && tab >= 2 -> {
                    val count = when (tab) {
                        2 -> xgState.audit.waitReadCount
                        3 -> xgState.audit.participatedCount
                        4 -> xgState.audit.businessCount
                        else -> xgState.audit.draftCount
                    }
                    val tabName = processTabs.getOrNull(tab)?.substringBefore(" (") ?: "事务"
                    Column(
                        modifier = Modifier.fillMaxSize().padding(24.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center
                    ) {
                        Surface(
                            shape = CircleShape,
                            color = Color(0xFF4F46E5).copy(alpha = 0.12f),
                            modifier = Modifier.size(64.dp)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Text("$count", style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.Bold, color = Color(0xFF4F46E5))
                            }
                        }
                        Spacer(Modifier.height(12.dp))
                        Text("「$tabName」共 $count 条记录", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold)
                        Spacer(Modifier.height(6.dp))
                        Text(
                            "该页签明细暂需在学工移动网页中查看与处理",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        Spacer(Modifier.height(16.dp))
                        Button(onClick = { onOpenWeb(webUrl) }) {
                            Text("在学工网页中打开「$tabName」")
                        }
                    }
                }
                loading -> Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
                error != null -> Column(
                    modifier = Modifier.fillMaxSize().padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Text(error ?: "", color = MaterialTheme.colorScheme.error)
                    Spacer(Modifier.height(10.dp))
                    Button(onClick = { onOpenWeb(webUrl) }) { Text("打开网页版") }
                }
                items.isEmpty() -> Column(
                    modifier = Modifier.fillMaxSize().padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Text("当前「$title」暂无数据或该模块需网页交互", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(10.dp))
                    OutlinedButton(onClick = { onOpenWeb(webUrl) }) { Text("在学工网页中打开") }
                }
                else -> LazyColumn(contentPadding = PaddingValues(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    if (isHoliday) {
                        item { XGHolidayStatsCard(items) }
                    }
                    items(items) { RecordCard(it) { selectedRecord = it } }
                }
            }
        }
    }

    selectedRecord?.let { item ->
        XGRecordDetailDialog(
            item = item,
            sectionTitle = title,
            webUrl = webUrl,
            onOpenWeb = { url ->
                selectedRecord = null
                onOpenWeb(url)
            },
            onDismiss = { selectedRecord = null }
        )
    }
}

@Composable
private fun XGApartmentHubContent(onSelect: (String, String) -> Unit) {
    val sections: List<Pair<String, List<Triple<String, String, ImageVector>>>> = remember {
        listOf(
            "信息查询" to listOf(
                Triple("住宿信息", "#/apartment/queryInfo", Icons.Rounded.Bed),
                Triple("床源信息", "#/apartment/bedInfo", Icons.Rounded.GridView)
            ),
            "公寓管理" to listOf(
                Triple("假期留宿申请", "#/apartment/holidayStay", Icons.Rounded.EventAvailable),
                Triple("宿舍卫生检查评比", "#/apartment/hygieneCheck", Icons.Rounded.FactCheck),
                Triple("宿舍卫生检查统计", "#/apartment/hygieneStat", Icons.Rounded.BarChart)
            ),
            "违纪登记" to listOf(
                Triple("宿舍违纪登记", "#/apartment/discipline", Icons.Rounded.Warning),
                Triple("违纪统计", "#/apartment/disciplineStat", Icons.Rounded.PieChart),
                Triple("晚归情况统计", "#/apartment/lateReturn", Icons.Rounded.NightsStay)
            )
        )
    }
    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        sections.forEach { (secTitle, entries) ->
            item(key = "apt-$secTitle") {
                OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(vertical = 10.dp, horizontal = 14.dp)) {
                        Text(
                            secTitle,
                            style = MaterialTheme.typography.titleSmall,
                            fontWeight = FontWeight.Bold,
                            color = Color(0xFF00897B),
                            modifier = Modifier.padding(vertical = 4.dp)
                        )
                        entries.forEachIndexed { idx, (label, hashRoute, icon) ->
                            if (idx > 0) {
                                HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)
                            }
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { onSelect(label, hashRoute) }
                                    .padding(vertical = 12.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                Surface(
                                    color = Color(0xFF00897B).copy(alpha = 0.12f),
                                    shape = RoundedCornerShape(10.dp),
                                    modifier = Modifier.size(34.dp)
                                ) {
                                    Box(contentAlignment = Alignment.Center) {
                                        Icon(icon, null, tint = Color(0xFF00897B), modifier = Modifier.size(18.dp))
                                    }
                                }
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(label, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.Medium)
                                    Text(hashRoute, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun XGHolidayStatsCard(records: List<XGRecordItem>) {
    val stats = remember(records) {
        var pending = 0
        var approved = 0
        var rejected = 0
        records.forEach { r ->
            val s = listOf(r.badge, r.rawFields["qjztmc"], r.rawFields["ztmc"], r.rawFields["statusName"], r.rawFields["hjmc"])
                .filterNotNull()
                .joinToString(" ")
            when {
                listOf("驳回", "拒绝", "不通过", "未通过", "退回").any { s.contains(it) } -> rejected++
                listOf("已通过", "通过", "同意", "完成", "已销假", "批准").any { s.contains(it) } -> approved++
                listOf("待", "审批中", "审核中", "提交").any { s.contains(it) } -> pending++
            }
        }
        listOf(
            Triple("总数", records.size, Color(0xFF1D4ED8)),
            Triple("待审批", pending, Color(0xFFEF6C00)),
            Triple("已通过", approved, Color(0xFF2E7D32)),
            Triple("已驳回", rejected, Color(0xFFC62828))
        )
    }
    val total = maxOf(1, records.size)
    OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text("请假统计（当前列表）", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                stats.forEach { (label, count, tint) ->
                    Surface(
                        color = tint.copy(alpha = 0.1f),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.weight(1f)
                    ) {
                        Column(
                            modifier = Modifier.padding(vertical = 8.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Text("$count", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = tint)
                            Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
            }
            stats.drop(1).forEach { (label, count, tint) ->
                val ratio = count.toFloat() / total.toFloat()
                val pct = (ratio * 100f).toInt()
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Text("$count 条 ($pct%)", style = MaterialTheme.typography.labelSmall, fontWeight = FontWeight.Medium, color = tint)
                    }
                    LinearProgressIndicator(
                        progress = { ratio.coerceIn(0f, 1f) },
                        color = tint,
                        trackColor = tint.copy(alpha = 0.14f),
                        modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(999.dp))
                    )
                }
            }
        }
    }
}

@Composable
private fun XGStudentStatsContent(xgState: XGUiState) {
    val s = xgState.studentStats
    val total = maxOf(1, s.total)
    val boysRatio = s.boys.toFloat() / total.toFloat()
    val girlsRatio = s.girls.toFloat() / total.toFloat()
    val sortedColleges = remember(xgState.colleges) {
        xgState.colleges.sortedByDescending { it.count }
    }
    val maxCollege = maxOf(1, sortedColleges.maxOfOrNull { it.count } ?: 1)

    LazyColumn(
        modifier = Modifier.fillMaxSize(),
        contentPadding = PaddingValues(14.dp),
        verticalArrangement = Arrangement.spacedBy(12.dp)
    ) {
        item {
            OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text("全校学生统计", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        listOf(
                            Triple("总人数", s.total, Color(0xFF4F46E5)),
                            Triple("男生", s.boys, Color(0xFF1D4ED8)),
                            Triple("女生", s.girls, Color(0xFFD81B60))
                        ).forEach { (label, cnt, tint) ->
                            Surface(
                                color = tint.copy(alpha = 0.1f),
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.weight(1f)
                            ) {
                                Column(
                                    modifier = Modifier.padding(vertical = 10.dp),
                                    horizontalAlignment = Alignment.CenterHorizontally
                                ) {
                                    Text("$cnt", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold, color = tint)
                                    Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }
                    }
                    if (s.total > 0) {
                        Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                Text("男生占比 ${(boysRatio * 100f).toInt()}%", style = MaterialTheme.typography.labelSmall, color = Color(0xFF1D4ED8))
                                Text("女生占比 ${(girlsRatio * 100f).toInt()}%", style = MaterialTheme.typography.labelSmall, color = Color(0xFFD81B60))
                            }
                            LinearProgressIndicator(
                                progress = { boysRatio.coerceIn(0f, 1f) },
                                color = Color(0xFF1D4ED8),
                                trackColor = Color(0xFFD81B60).copy(alpha = 0.35f),
                                modifier = Modifier.fillMaxWidth().height(8.dp).clip(RoundedCornerShape(999.dp))
                            )
                        }
                    }
                }
            }
        }
        if (sortedColleges.isNotEmpty()) {
            item {
                OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                    Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Text("按二级学院人数分布", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
                        val sumAll = maxOf(1, sortedColleges.sumOf { it.count })
                        sortedColleges.forEach { col ->
                            val barRatio = col.count.toFloat() / maxCollege.toFloat()
                            val pct = (col.count.toFloat() / sumAll.toFloat() * 100f).toInt()
                            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                                    Text(
                                        col.name,
                                        style = MaterialTheme.typography.bodySmall,
                                        fontWeight = FontWeight.Medium,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f)
                                    )
                                    Spacer(Modifier.width(8.dp))
                                    Text(
                                        "${col.count} 人 ($pct%)",
                                        style = MaterialTheme.typography.labelSmall,
                                        color = Color(0xFF4F46E5),
                                        fontWeight = FontWeight.SemiBold
                                    )
                                }
                                LinearProgressIndicator(
                                    progress = { barRatio.coerceIn(0f, 1f) },
                                    color = Color(0xFF4F46E5),
                                    trackColor = Color(0xFF4F46E5).copy(alpha = 0.14f),
                                    modifier = Modifier.fillMaxWidth().height(7.dp).clip(RoundedCornerShape(999.dp))
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun XGRecordDetailDialog(
    item: XGRecordItem,
    sectionTitle: String,
    webUrl: String,
    onOpenWeb: (String) -> Unit,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    val copyText = remember(item) {
        buildString {
            appendLine(item.title)
            if (item.badge.isNotEmpty()) appendLine("状态：${item.badge}")
            if (item.subtitle.isNotEmpty()) appendLine("摘要：${item.subtitle}")
            item.rawFields.forEach { (k, v) ->
                if (v.isNotBlank()) appendLine("$k：$v")
            }
        }.trim()
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(sectionTitle, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Text(item.title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
            }
        },
        text = {
            Column(
                modifier = Modifier.verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(6.dp)
            ) {
                if (item.badge.isNotEmpty()) {
                    Surface(color = Color(0xFF4F46E5).copy(alpha = 0.12f), shape = RoundedCornerShape(8.dp)) {
                        Text(
                            item.badge,
                            style = MaterialTheme.typography.labelSmall,
                            color = Color(0xFF4F46E5),
                            modifier = Modifier.padding(horizontal = 8.dp, vertical = 3.dp)
                        )
                    }
                }
                if (item.subtitle.isNotEmpty()) {
                    Text(item.subtitle, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                if (item.rawFields.isNotEmpty()) {
                    HorizontalDivider(thickness = 0.5.dp)
                    item.rawFields.entries.filter { it.value.isNotBlank() }.forEach { (k, v) ->
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            Text(
                                k,
                                style = MaterialTheme.typography.labelSmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.width(86.dp)
                            )
                            Text(v, style = MaterialTheme.typography.bodySmall, modifier = Modifier.weight(1f))
                        }
                    }
                }
            }
        },
        confirmButton = {
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                TextButton(onClick = {
                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
                    cm.setPrimaryClip(ClipData.newPlainText("xg_record", copyText))
                    Toast.makeText(context, "已复制记录内容", Toast.LENGTH_SHORT).show()
                }) { Text("复制") }
                TextButton(onClick = { onOpenWeb(webUrl) }) { Text("打开网页") }
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("关闭") }
        }
    )
}

@Composable
private fun RecordCard(item: XGRecordItem, onClick: () -> Unit = {}) {
    OutlinedCard(onClick = onClick, shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(item.title, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                if (item.badge.isNotEmpty()) {
                    Surface(color = Color(0xFF4F46E5).copy(alpha = 0.12f), shape = RoundedCornerShape(8.dp)) {
                        Text(item.badge, style = MaterialTheme.typography.labelSmall, color = Color(0xFF4F46E5), modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
                    }
                }
            }
            if (item.subtitle.isNotEmpty()) {
                Text(item.subtitle, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

private fun xgIcon(name: String): ImageVector = when {
    name.contains("请假") -> Icons.Rounded.EventBusy
    name.contains("待办") || name.contains("事务") -> Icons.Rounded.PendingActions
    name.contains("公寓") || name.contains("宿舍") -> Icons.Rounded.Bed
    name.contains("统计") -> Icons.Rounded.PieChart
    name.contains("采集") -> Icons.Rounded.Checklist
    else -> Icons.Rounded.Apps
}
