package com.akszy.jwgl.ui.hub

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.akszy.jwgl.core.FuzzySearch
import com.akszy.jwgl.core.SessionStorage
import com.akszy.jwgl.data.*
import com.akszy.jwgl.ui.components.CustomShortcutsDialog
import com.akszy.jwgl.ui.components.shortcutIcon
import com.akszy.jwgl.viewmodel.OAUiState
import com.akszy.jwgl.viewmodel.XGUiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ModulesHubScreen(
    menuGroups: List<MenuGroup>,
    shortcuts: List<QuickShortcutItem>,
    oaState: OAUiState,
    xgState: XGUiState,
    onRefreshMenus: () -> Unit,
    onSaveShortcuts: (List<QuickShortcutItem>) -> Unit,
    onResetShortcuts: () -> Unit,
    onOpenShortcut: (QuickShortcutItem) -> Unit,
    onOpenAcademicItem: (MenuItem) -> Unit,
    onOpenOADest: (OADestination) -> Unit,
    onOpenOAEntry: (OAWorkbenchEntry) -> Unit,
    onOpenXGDest: (XGDestination) -> Unit,
    onOpenXGApp: (String, String) -> Unit
) {
    var searchText by remember { mutableStateOf("") }
    var expandedSections by remember { mutableStateOf(SessionStorage.loadExpandedSections()) }
    var showShortcutEditor by remember { mutableStateOf(false) }
    var sheetGroup by remember { mutableStateOf<MenuGroup?>(null) }

    val trimmed = searchText.trim()
    val isSearching = trimmed.isNotEmpty()

    fun isExpanded(section: String): Boolean = isSearching || expandedSections.contains(section)

    fun toggleSection(section: String) {
        val next = expandedSections.toMutableSet()
        if (next.contains(section)) next.remove(section) else next.add(section)
        expandedSections = next
        SessionStorage.saveExpandedSections(next)
    }

    val oaDests = if (isSearching) {
        OADestination.entries.filter { FuzzySearch.matches(trimmed, listOf(it.title, "办公 OA", "oa")) }
    } else OADestination.entries

    val oaExtras = if (isSearching) {
        val existing = OADestination.entries.map { it.title }.toSet()
        OAWorkbenchCatalog.allItems.filter {
            !existing.contains(it.title) && FuzzySearch.matches(trimmed, listOf(it.title, "办公 OA", "oa", "工作台"))
        }
    } else emptyList()

    val xgDests = if (isSearching) {
        XGDestination.entries.filter { FuzzySearch.matches(trimmed, listOf(it.title, "移动学工", "学工", "xg")) }
    } else XGDestination.entries

    val xgExtras = if (isSearching) {
        val existing = XGDestination.entries.map { it.title }.toSet()
        val dynamic = xgState.appCategories.flatMap { cat -> cat.items.map { Triple(it.name, cat.name, it.route) } }
        val defaults = listOf(
            Triple("请假统计", "移动学工", "#/sm-holiday/teacher/index"),
            Triple("学生信息采集", "移动学工", "#/studentInfoCollect/record"),
            Triple("公寓管理", "移动学工", "#/apartment"),
            Triple("通知公告", "移动学工", "notices")
        )
        (dynamic + defaults).distinctBy { it.first }
            .filter { !existing.contains(it.first) && FuzzySearch.matches(trimmed, listOf(it.first, it.second, "移动学工", "学工", "xg")) }
    } else emptyList()

    val filteredGroups = if (isSearching) {
        menuGroups.mapNotNull { g ->
            val hits = g.items.filter { FuzzySearch.matches(trimmed, listOf(it.name, g.name, it.path)) }
            if (hits.isEmpty()) null else MenuGroup(g.name, hits)
        }
    } else menuGroups

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("教务大厅", fontWeight = FontWeight.Bold) },
                actions = {
                    TextButton(onClick = { showShortcutEditor = true }) {
                        Text("自定义常用")
                    }
                    IconButton(onClick = onRefreshMenus) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "刷新菜单")
                    }
                }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            OutlinedTextField(
                value = searchText,
                onValueChange = { searchText = it },
                placeholder = { Text("模糊搜索全部功能（教务 / OA / 学工 / 拼音）") },
                leadingIcon = { Icon(Icons.Rounded.Search, null) },
                trailingIcon = {
                    if (searchText.isNotEmpty()) {
                        IconButton(onClick = { searchText = "" }) {
                            Icon(Icons.Rounded.Clear, contentDescription = "清除")
                        }
                    }
                },
                singleLine = true,
                shape = RoundedCornerShape(14.dp),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)
            )

            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                if (!isSearching) {
                    // 1. 自定义常用功能卡片网格
                    item(key = "custom-shortcuts") {
                        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text("常用功能", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold)
                                Spacer(Modifier.weight(1f))
                                TextButton(
                                    onClick = { showShortcutEditor = true },
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 0.dp)
                                ) {
                                    Icon(Icons.Rounded.Edit, null, modifier = Modifier.size(14.dp))
                                    Spacer(Modifier.width(4.dp))
                                    Text("自定义 (${shortcuts.size})", style = MaterialTheme.typography.labelMedium)
                                }
                            }
                            if (shortcuts.isEmpty()) {
                                OutlinedCard(
                                    onClick = { showShortcutEditor = true },
                                    shape = RoundedCornerShape(14.dp),
                                    modifier = Modifier.fillMaxWidth()
                                ) {
                                    Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        Icon(Icons.Rounded.AddCircleOutline, null, tint = MaterialTheme.colorScheme.primary)
                                        Text("点击添加你自己的常用功能入口", style = MaterialTheme.typography.bodySmall)
                                    }
                                }
                            } else {
                                shortcuts.chunked(4).forEach { row ->
                                    Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                        row.forEach { sc ->
                                            val tint = Color(sc.tintHex)
                                            OutlinedCard(
                                                onClick = { onOpenShortcut(sc) },
                                                shape = RoundedCornerShape(14.dp),
                                                modifier = Modifier.weight(1f)
                                            ) {
                                                Column(
                                                    modifier = Modifier.fillMaxWidth().padding(vertical = 10.dp, horizontal = 4.dp),
                                                    horizontalAlignment = Alignment.CenterHorizontally,
                                                    verticalArrangement = Arrangement.spacedBy(6.dp)
                                                ) {
                                                    Surface(
                                                        modifier = Modifier.size(34.dp),
                                                        shape = RoundedCornerShape(10.dp),
                                                        color = tint.copy(alpha = 0.14f)
                                                    ) {
                                                        Box(contentAlignment = Alignment.Center) {
                                                            Icon(shortcutIcon(sc), null, tint = tint, modifier = Modifier.size(18.dp))
                                                        }
                                                    }
                                                    Text(
                                                        sc.title,
                                                        style = MaterialTheme.typography.labelSmall,
                                                        maxLines = 1,
                                                        overflow = TextOverflow.Ellipsis
                                                    )
                                                }
                                            }
                                        }
                                        repeat(4 - row.size) { Spacer(Modifier.weight(1f)) }
                                    }
                                }
                            }
                        }
                    }

                    // 2. 办公 OA & 移动学工双栏主题卡
                    item(key = "platform-bento") {
                        val oaTodo = oaState.flowCounts["1"] ?: 0
                        val xgTodo = xgState.audit.todoCount
                        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            PlatformBentoCard(
                                title = "办公 OA",
                                subtitle = if (oaTodo > 0) "待办 $oaTodo 项 · 工作台/通讯录" else "工作台 · 通讯录 · 消息",
                                icon = Icons.Rounded.Work,
                                tint = Color(0xFF1D4ED8),
                                modifier = Modifier.weight(1f),
                                onClick = { onOpenOADest(OADestination.WORKBENCH) }
                            )
                            PlatformBentoCard(
                                title = "移动学工",
                                subtitle = if (xgTodo > 0) "待办 $xgTodo 项 · 请假/统计" else "学工首页 · 请假 · 通讯录",
                                icon = Icons.Rounded.School,
                                tint = Color(0xFF4F46E5),
                                modifier = Modifier.weight(1f),
                                onClick = { onOpenXGDest(XGDestination.HOME) }
                            )
                        }
                    }

                    // 3. 哪怕菜单不展开也呈现的 2 列教务功能板块 Bento 卡片网格
                    if (menuGroups.isNotEmpty()) {
                        item(key = "academic-bento-title") {
                            Text(
                                "教务板块概览（点击卡片直达功能）",
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.Bold,
                                modifier = Modifier.padding(top = 4.dp)
                            )
                        }
                        items(menuGroups.chunked(2), key = { row -> "bento-${row.joinToString("-") { it.name }}" }) { row ->
                            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                row.forEach { grp ->
                                    AcademicBentoCard(
                                        group = grp,
                                        modifier = Modifier.weight(1f),
                                        onClick = { sheetGroup = grp }
                                    )
                                }
                                if (row.size == 1) Spacer(Modifier.weight(1f))
                            }
                        }
                    }

                    item(key = "full-dir-title") {
                        Text(
                            "全部折叠目录",
                            style = MaterialTheme.typography.titleSmall,
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(top = 6.dp)
                        )
                    }
                }

                // 可折叠目录（默认全折叠；搜索时自动展开命中项）
                val oaTotal = oaDests.size + oaExtras.size
                if (oaTotal > 0) {
                    item(key = "header-oa") {
                        CollapsibleSectionCard(
                            title = "办公 OA",
                            icon = Icons.Rounded.Work,
                            tint = Color(0xFF1D4ED8),
                            count = oaTotal,
                            expanded = isExpanded("办公 OA"),
                            onToggle = { toggleSection("办公 OA") }
                        ) {
                            oaDests.forEach { d ->
                                HubChildRow(title = d.title, icon = oaDestIcon(d), tint = Color(0xFF1D4ED8), tag = "OA") {
                                    onOpenOADest(d)
                                }
                            }
                            oaExtras.forEach { e ->
                                HubChildRow(title = e.title, icon = Icons.Rounded.Apps, tint = Color(e.tintHex), tag = "OA") {
                                    onOpenOAEntry(e)
                                }
                            }
                        }
                    }
                }

                val xgTotal = xgDests.size + xgExtras.size
                if (xgTotal > 0) {
                    item(key = "header-xg") {
                        CollapsibleSectionCard(
                            title = "移动学工",
                            icon = Icons.Rounded.School,
                            tint = Color(0xFF4F46E5),
                            count = xgTotal,
                            expanded = isExpanded("移动学工"),
                            onToggle = { toggleSection("移动学工") }
                        ) {
                            xgDests.forEach { d ->
                                HubChildRow(title = d.title, icon = xgDestIcon(d), tint = Color(0xFF4F46E5), tag = "学工") {
                                    onOpenXGDest(d)
                                }
                            }
                            xgExtras.forEach { app ->
                                HubChildRow(title = app.first, icon = Icons.Rounded.Apps, tint = Color(0xFF4F46E5), tag = "学工") {
                                    onOpenXGApp(app.first, app.third)
                                }
                            }
                        }
                    }
                }

                items(filteredGroups, key = { "grp-${it.name}" }) { group ->
                    CollapsibleSectionCard(
                        title = group.name,
                        icon = groupIcon(group.name),
                        tint = groupTint(group.name),
                        count = group.items.size,
                        expanded = isExpanded(group.name),
                        onToggle = { toggleSection(group.name) }
                    ) {
                        group.items.forEach { item ->
                            HubChildRow(
                                title = item.name,
                                icon = itemIcon(item.name),
                                tint = groupTint(group.name),
                                tag = null
                            ) { onOpenAcademicItem(item) }
                        }
                    }
                }
            }
        }
    }

    if (sheetGroup != null) {
        val g = sheetGroup!!
        val tint = groupTint(g.name)
        ModalBottomSheet(onDismissRequest = { sheetGroup = null }) {
            Column(modifier = Modifier.fillMaxWidth().padding(bottom = 20.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Icon(groupIcon(g.name), null, tint = tint)
                    Text(g.name, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
                    Text("${g.items.size} 项", style = MaterialTheme.typography.labelMedium, color = tint)
                }
                HorizontalDivider()
                LazyColumn(modifier = Modifier.heightIn(max = 420.dp)) {
                    items(g.items) { item ->
                        HubChildRow(title = item.name, icon = itemIcon(item.name), tint = tint, tag = null) {
                            sheetGroup = null
                            onOpenAcademicItem(item)
                        }
                    }
                }
            }
        }
    }

    if (showShortcutEditor) {
        CustomShortcutsDialog(
            selected = shortcuts,
            menuGroups = menuGroups,
            xgCategories = xgState.appCategories,
            onSave = onSaveShortcuts,
            onResetDefaults = onResetShortcuts,
            onDismiss = { showShortcutEditor = false }
        )
    }
}

@Composable
private fun PlatformBentoCard(
    title: String,
    subtitle: String,
    icon: ImageVector,
    tint: Color,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Card(
        onClick = onClick,
        shape = RoundedCornerShape(18.dp),
        colors = CardDefaults.cardColors(containerColor = tint.copy(alpha = 0.10f)),
        modifier = modifier
    ) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Surface(shape = RoundedCornerShape(10.dp), color = tint.copy(alpha = 0.16f), modifier = Modifier.size(34.dp)) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(icon, null, tint = tint, modifier = Modifier.size(18.dp))
                    }
                }
                Spacer(Modifier.weight(1f))
                Icon(Icons.Rounded.ChevronRight, null, tint = tint)
            }
            Text(title, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold, color = tint)
            Text(subtitle, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun AcademicBentoCard(
    group: MenuGroup,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    val tint = groupTint(group.name)
    val preview = group.items.take(3).joinToString(" · ") { it.name }
    OutlinedCard(onClick = onClick, shape = RoundedCornerShape(16.dp), modifier = modifier) {
        Column(modifier = Modifier.padding(13.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Surface(shape = RoundedCornerShape(9.dp), color = tint.copy(alpha = 0.14f), modifier = Modifier.size(30.dp)) {
                    Box(contentAlignment = Alignment.Center) {
                        Icon(groupIcon(group.name), null, tint = tint, modifier = Modifier.size(16.dp))
                    }
                }
                Spacer(Modifier.weight(1f))
                Surface(shape = RoundedCornerShape(8.dp), color = tint.copy(alpha = 0.10f)) {
                    Text(
                        "${group.items.size}",
                        style = MaterialTheme.typography.labelSmall,
                        color = tint,
                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                    )
                }
            }
            Text(group.name, style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Text(preview, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2, overflow = TextOverflow.Ellipsis)
        }
    }
}

@Composable
private fun CollapsibleSectionCard(
    title: String,
    icon: ImageVector,
    tint: Color,
    count: Int,
    expanded: Boolean,
    onToggle: () -> Unit,
    content: @Composable ColumnScope.() -> Unit
) {
    OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
        Column(modifier = Modifier.fillMaxWidth()) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(onClick = onToggle)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                Icon(icon, null, tint = tint, modifier = Modifier.size(20.dp))
                Text(title, fontSize = 15.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                Surface(color = tint.copy(alpha = 0.12f), shape = RoundedCornerShape(10.dp)) {
                    Text(
                        "$count",
                        style = MaterialTheme.typography.labelSmall,
                        color = tint,
                        modifier = Modifier.padding(horizontal = 7.dp, vertical = 2.dp)
                    )
                }
                Icon(
                    if (expanded) Icons.Rounded.ExpandLess else Icons.Rounded.ExpandMore,
                    contentDescription = null,
                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                )
            }
            if (expanded) {
                HorizontalDivider(modifier = Modifier.padding(horizontal = 14.dp))
                Column(modifier = Modifier.padding(bottom = 6.dp), content = content)
            }
        }
    }
}

@Composable
private fun HubChildRow(
    title: String,
    icon: ImageVector,
    tint: Color,
    tag: String?,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(start = 24.dp, end = 14.dp, top = 9.dp, bottom = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Icon(icon, null, tint = tint.copy(alpha = 0.85f), modifier = Modifier.size(17.dp))
        Text(title, fontSize = 13.5.sp, modifier = Modifier.weight(1f))
        if (!tag.isNullOrEmpty()) {
            Surface(color = tint.copy(alpha = 0.10f), shape = RoundedCornerShape(8.dp)) {
                Text(tag, style = MaterialTheme.typography.labelSmall, color = tint, modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp))
            }
        }
        Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(16.dp))
    }
}

private fun oaDestIcon(d: OADestination): ImageVector = when (d) {
    OADestination.WORKBENCH -> Icons.Rounded.Work
    OADestination.TODO -> Icons.Rounded.PendingActions
    OADestination.CONTACTS -> Icons.Rounded.Groups
    OADestination.MY_DEPARTMENT -> Icons.Rounded.Badge
    OADestination.ORG_TREE -> Icons.Rounded.AccountTree
    OADestination.MESSAGES -> Icons.Rounded.Notifications
}

private fun xgDestIcon(d: XGDestination): ImageVector = when (d) {
    XGDestination.HOME -> Icons.Rounded.School
    XGDestination.AFFAIRS -> Icons.Rounded.GridView
    XGDestination.PROCESS_CENTER -> Icons.Rounded.PendingActions
    XGDestination.HOLIDAY -> Icons.Rounded.EventBusy
    XGDestination.STUDENT_STATS -> Icons.Rounded.PieChart
    XGDestination.CONTACTS -> Icons.Rounded.Groups
}

private fun groupIcon(name: String): ImageVector = when {
    name.contains("授课") -> Icons.Rounded.CalendarToday
    name.contains("课表") || name.contains("周历") -> Icons.Rounded.Search
    name.contains("成绩") -> Icons.Rounded.BarChart
    name.contains("考试") -> Icons.Rounded.Quiz
    name.contains("培养") -> Icons.Rounded.Map
    name.contains("评价") || name.contains("科研") -> Icons.Rounded.MenuBook
    name.contains("毕业") -> Icons.Rounded.School
    else -> Icons.Rounded.Notifications
}

private fun groupTint(name: String): Color = when {
    name.contains("授课") -> Color(0xFF1D4ED8)
    name.contains("课表") -> Color(0xFF00897B)
    name.contains("成绩") -> Color(0xFF7C3AED)
    name.contains("考试") -> Color(0xFFF57C00)
    name.contains("培养") -> Color(0xFF3949AB)
    name.contains("评价") -> Color(0xFFD81B60)
    name.contains("毕业") -> Color(0xFF43A047)
    else -> Color(0xFF546E7A)
}

private fun itemIcon(name: String): ImageVector = when {
    name.contains("课表") -> Icons.Rounded.CalendarMonth
    name.contains("调课") -> Icons.Rounded.SwapHoriz
    name.contains("考勤") -> Icons.Rounded.Verified
    name.contains("成绩") -> Icons.Rounded.Assessment
    name.contains("密码") -> Icons.Rounded.Key
    name.contains("公告") || name.contains("消息") -> Icons.Rounded.Campaign
    else -> Icons.Rounded.Description
}
