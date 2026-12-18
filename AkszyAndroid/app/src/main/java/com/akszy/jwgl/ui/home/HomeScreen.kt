package com.akszy.jwgl.ui.home

import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.akszy.jwgl.data.*
import com.akszy.jwgl.network.OAChatConversation
import com.akszy.jwgl.network.OAChatUiState
import com.akszy.jwgl.ui.components.CustomShortcutsDialog
import com.akszy.jwgl.ui.components.shortcutIcon
import com.akszy.jwgl.viewmodel.HomeUiState
import com.akszy.jwgl.viewmodel.OAUiState
import com.akszy.jwgl.viewmodel.XGUiState
import java.time.LocalDate
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun HomeScreen(
    username: String,
    home: HomeUiState,
    oa: OAUiState,
    chat: OAChatUiState,
    xg: XGUiState,
    menuGroups: List<MenuGroup>,
    shortcuts: List<QuickShortcutItem>,
    onSaveShortcuts: (List<QuickShortcutItem>) -> Unit,
    onResetShortcuts: () -> Unit,
    onOpenShortcut: (QuickShortcutItem) -> Unit,
    onRefresh: () -> Unit,
    onOpenTimetable: () -> Unit,
    onOpenLookup: (LookupKind) -> Unit,
    onOpenAcademicPath: (String, String) -> Unit,
    onOpenOA: (OADestination) -> Unit,
    onOpenOAChat: (OAChatConversation?) -> Unit,
    onOpenXG: (XGDestination) -> Unit,
    onVerifySecretRecall: (String) -> Boolean = { false },
    onLockSecretRecall: () -> Unit = {}
) {
    var showShortcutEditor by remember { mutableStateOf(false) }
    var secretTapCount by remember { mutableStateOf(0) }
    var lastSecretTapMs by remember { mutableStateOf(0L) }
    var showSecretDialog by remember { mutableStateOf(false) }
    var secretPassword by remember { mutableStateOf("") }
    var secretError by remember { mutableStateOf<String?>(null) }

    fun handleSecretTap() {
        val now = System.currentTimeMillis()
        secretTapCount = if (now - lastSecretTapMs > 1500L) 1 else secretTapCount + 1
        lastSecretTapMs = now
        if (secretTapCount >= 5) {
            secretTapCount = 0
            secretPassword = ""
            secretError = null
            showSecretDialog = true
        }
    }
    val todayDayOfWeek = LocalDate.now().dayOfWeek.value // 1..7
    val tomorrowDayOfWeek = if (todayDayOfWeek == 7) 1 else todayDayOfWeek + 1
    val cw = home.currentWeek
    val tomorrowWeek = cw?.let { if (todayDayOfWeek == 7) it + 1 else it }

    val todayCourses = home.table.courses
        .filter { it.day == todayDayOfWeek && (cw == null || it.weekSet.contains(cw)) }
        .sortedBy { it.period }
    val tomorrowCourses = home.table.courses
        .filter { it.day == tomorrowDayOfWeek && (tomorrowWeek == null || it.weekSet.contains(tomorrowWeek)) }
        .sortedBy { it.period }
    val thisWeekCount = if (cw == null) home.table.courses.size
    else home.table.courses.count { it.weekSet.contains(cw) }

    val greeting = when (LocalTime.now().hour) {
        in 0..11 -> "早上好"
        in 12..17 -> "下午好"
        else -> "晚上好"
    }
    val todayStr = LocalDate.now().format(DateTimeFormatter.ofPattern("M月d日 EEEE", Locale.CHINESE))

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Text(
                        "工作台",
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier.clickable(
                            indication = null,
                            interactionSource = remember { MutableInteractionSource() }
                        ) { handleSecretTap() }
                    )
                },
                actions = {
                    if (home.loading) {
                        CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                        Spacer(Modifier.width(12.dp))
                    }
                    IconButton(onClick = onRefresh) {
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
                .verticalScroll(rememberScrollState())
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            // 欢迎卡
            Card(
                shape = RoundedCornerShape(20.dp),
                colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.primaryContainer.copy(alpha = 0.55f))
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(18.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .clickable(
                                indication = null,
                                interactionSource = remember { MutableInteractionSource() }
                            ) { handleSecretTap() },
                        verticalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        val display = home.realName.ifEmpty { username.ifEmpty { "老师" } }
                        Text("$greeting，$display", style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
                        Text(
                            listOf(todayStr, home.termName).filter { it.isNotEmpty() }.joinToString(" · "),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    if (cw != null) {
                        AssistChip(
                            onClick = { onOpenAcademicPath("教学周历", "/jsxsd/jxzl/jxzl_query") },
                            label = { Text("第 $cw 周", fontWeight = FontWeight.SemiBold) }
                        )
                    }
                }
            }

            // 自定义快捷芯片栏
            Row(
                modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                shortcuts.forEach { sc ->
                    QuickChip(sc.title, shortcutIcon(sc)) { onOpenShortcut(sc) }
                }
                AssistChip(
                    onClick = { showShortcutEditor = true },
                    label = { Text("自定义") },
                    leadingIcon = { Icon(Icons.Rounded.Tune, null, modifier = Modifier.size(16.dp)) }
                )
            }

            // 四宫格概览
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                MetricBox("今日课程", "${todayCourses.size} 节", Icons.Rounded.WbSunny, Color(0xFFF57C00), Modifier.weight(1f), onOpenTimetable)
                MetricBox("明日课程", "${tomorrowCourses.size} 节", Icons.Rounded.WbTwilight, Color(0xFF00897B), Modifier.weight(1f), onOpenTimetable)
            }
            Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                MetricBox("本周授课", "$thisWeekCount 节", Icons.Rounded.DateRange, Color(0xFF1D4ED8), Modifier.weight(1f), onOpenTimetable)
                MetricBox(
                    "调课记录",
                    if (home.pendingReschedules > 0) "待审 ${home.pendingReschedules}" else "${home.rescheduleCount} 条",
                    Icons.Rounded.SwapHoriz,
                    Color(0xFF7C3AED),
                    Modifier.weight(1f)
                ) { onOpenAcademicPath("个人调课", "/jsxsd/kbxx/jstksqcx_sd") }
            }

            // 今日课程卡片
            OutlinedCard(shape = RoundedCornerShape(18.dp), modifier = Modifier.fillMaxWidth()) {
                Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("今日课程", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.weight(1f))
                        TextButton(onClick = onOpenTimetable) { Text("完整课表") }
                    }
                    if (todayCourses.isEmpty()) {
                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Icon(Icons.Rounded.WbSunny, null, tint = Color(0xFFF57C00))
                            Text(
                                if (tomorrowCourses.isEmpty()) "今天与明天均无排课" else "今日无课 · 明日共 ${tomorrowCourses.size} 节",
                                style = MaterialTheme.typography.bodyMedium,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                        if (tomorrowCourses.isNotEmpty()) {
                            HorizontalDivider()
                            tomorrowCourses.take(2).forEach { CourseMiniRow(it, home.table.periods) }
                        }
                    } else {
                        todayCourses.forEach { CourseMiniRow(it, home.table.periods) }
                    }
                }
            }

            // 聚合公告与消息（教务 + OA + 移动学工）
            val oaTodo = oa.flowCounts["1"] ?: 0
            val xgTodo = xg.audit.todoCount
            val xgUnread = xg.msgBadgeCount
            OutlinedCard(shape = RoundedCornerShape(18.dp), modifier = Modifier.fillMaxWidth()) {
                Column(modifier = Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text("最近公告与消息", style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                        Spacer(Modifier.weight(1f))
                        TextButton(onClick = { onOpenOAChat(null) }) { Text("私信") }
                        TextButton(onClick = { onOpenOA(OADestination.MESSAGES) }) { Text("通知") }
                        TextButton(onClick = { onOpenXG(XGDestination.HOME) }) { Text("学工") }
                    }

                    chat.conversations.take(2).forEach { conv ->
                        NoticeRow(
                            icon = Icons.Rounded.Forum,
                            tint = if (conv.unreadCount > 0) Color(0xFFDC2626) else Color(0xFF1D4ED8),
                            title = "${conv.title}：${conv.lastContent}",
                            sub = if (conv.unreadCount > 0) "${conv.unreadCount} 未读" else "OA 私信"
                        ) { onOpenOAChat(conv) }
                    }

                    NoticeRow(
                        icon = if (oaTodo > 0) Icons.Rounded.PendingActions else Icons.Rounded.Notifications,
                        tint = if (oaTodo > 0) Color(0xFFF57C00) else Color(0xFF1D4ED8),
                        title = when {
                            oaTodo > 0 -> "OA 待办事宜（$oaTodo 项）"
                            oa.msgCount > 0 -> "OA 未读消息（${oa.msgCount} 条）"
                            else -> "OA 暂无待办与未读消息"
                        },
                        sub = "办公 OA"
                    ) { onOpenOA(if (oaTodo > 0) OADestination.TODO else OADestination.MESSAGES) }

                    NoticeRow(
                        icon = Icons.Rounded.School,
                        tint = if (xgTodo > 0) Color(0xFFF57C00) else Color(0xFF4F46E5),
                        title = when {
                            xgTodo > 0 -> "学工待办事务（$xgTodo 项）"
                            xgUnread > 0 -> "学工未读提醒（$xgUnread 条）"
                            else -> "学工暂无待办与新消息"
                        },
                        sub = "移动学工"
                    ) { onOpenXG(if (xgTodo > 0) XGDestination.PROCESS_CENTER else XGDestination.HOME) }

                    xg.notices.take(2).forEach { n ->
                        NoticeRow(Icons.Rounded.Campaign, Color(0xFF4F46E5), n.title, n.subtitle.ifEmpty { "学工公告" }) {
                            onOpenXG(XGDestination.HOME)
                        }
                    }
                    xg.reminds.take(2).forEach { n ->
                        NoticeRow(Icons.Rounded.NotificationsActive, Color(0xFF00ACC1), n.title, n.subtitle.ifEmpty { "学工提醒" }) {
                            onOpenXG(XGDestination.HOME)
                        }
                    }
                    oa.recentTodos.take(2).forEach { row ->
                        NoticeRow(
                            Icons.Rounded.TaskAlt,
                            Color(0xFFF57C00),
                            row.firstValue(listOf("requestname", "requestnamenew", "workflowname")).ifEmpty { "OA 流程" },
                            row.firstValue(listOf("createdate")).ifEmpty { "OA待办" }
                        ) { onOpenOA(OADestination.TODO) }
                    }
                    oa.recentNews.take(2).forEach { news ->
                        NoticeRow(
                            Icons.Rounded.Newspaper,
                            Color(0xFF7C3AED),
                            news.firstValue(listOf("subject", "docsubject", "title", "name")),
                            news.firstValue(listOf("doclastmoddate", "createdate")).ifEmpty { "OA新闻" }
                        ) { onOpenOA(OADestination.WORKBENCH) }
                    }
                    home.notices.take(3).forEach { n ->
                        NoticeRow(Icons.Rounded.Announcement, Color(0xFF0F766E), n.title, n.subtitle.ifEmpty { home.noticeTitle }) {
                            onOpenAcademicPath(home.noticeTitle, n.path)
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
            xgCategories = xg.appCategories,
            onSave = onSaveShortcuts,
            onResetDefaults = onResetShortcuts,
            onDismiss = { showShortcutEditor = false }
        )
    }

    if (showSecretDialog) {
        AlertDialog(
            onDismissRequest = {
                showSecretDialog = false
                secretPassword = ""
                secretError = null
            },
            title = { Text(if (chat.secretRecallUnlocked) "实验室模式" else "验证口令", fontWeight = FontWeight.Bold) },
            text = {
                if (chat.secretRecallUnlocked) {
                    Text("当前已开启隐藏功能，是否立即重新隐藏？")
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        OutlinedTextField(
                            value = secretPassword,
                            onValueChange = {
                                secretPassword = it
                                secretError = null
                            },
                            placeholder = { Text("请输入口令") },
                            singleLine = true,
                            visualTransformation = PasswordVisualTransformation(),
                            modifier = Modifier.fillMaxWidth()
                        )
                        secretError?.let { err ->
                            Text(err, color = MaterialTheme.colorScheme.error, style = MaterialTheme.typography.bodySmall)
                        }
                    }
                }
            },
            confirmButton = {
                if (chat.secretRecallUnlocked) {
                    TextButton(onClick = {
                        onLockSecretRecall()
                        showSecretDialog = false
                    }) { Text("重新隐藏") }
                } else {
                    TextButton(onClick = {
                        if (onVerifySecretRecall(secretPassword)) {
                            secretPassword = ""
                            secretError = null
                            showSecretDialog = false
                        } else {
                            secretError = "口令不正确"
                        }
                    }) { Text("确认") }
                }
            },
            dismissButton = {
                TextButton(onClick = {
                    showSecretDialog = false
                    secretPassword = ""
                    secretError = null
                }) { Text("取消") }
            }
        )
    }
}

@Composable
private fun QuickChip(title: String, icon: ImageVector, onClick: () -> Unit) {
    ElevatedAssistChip(
        onClick = onClick,
        label = { Text(title, maxLines = 1) },
        leadingIcon = { Icon(icon, null, modifier = Modifier.size(18.dp)) }
    )
}

@Composable
private fun MetricBox(
    title: String,
    value: String,
    icon: ImageVector,
    tint: Color,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    OutlinedCard(onClick = onClick, shape = RoundedCornerShape(16.dp), modifier = modifier) {
        Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(title, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.weight(1f))
                Icon(icon, null, tint = tint, modifier = Modifier.size(18.dp))
            }
            Text(value, style = MaterialTheme.typography.titleLarge, fontWeight = FontWeight.Bold)
        }
    }
}

@Composable
private fun CourseMiniRow(course: KBCourse, periods: List<Pair<String, String>>) {
    val p = periods.getOrNull(course.period)
    val pName = p?.first ?: "第${course.period + 1}节"
    val pTime = p?.second ?: ""
    val meta = listOf(course.shortClasses, course.room, course.weeks).filter { it.isNotEmpty() }.joinToString(" · ")
    Surface(
        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.55f),
        shape = RoundedCornerShape(12.dp),
        modifier = Modifier.fillMaxWidth()
    ) {
        Row(modifier = Modifier.padding(12.dp), horizontalArrangement = Arrangement.spacedBy(10.dp), verticalAlignment = Alignment.CenterVertically) {
            Column(horizontalAlignment = Alignment.End, modifier = Modifier.width(68.dp)) {
                Text(pName, style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.SemiBold)
                if (pTime.isNotEmpty()) {
                    Text(pTime, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(course.name, style = MaterialTheme.typography.bodyMedium, fontWeight = FontWeight.SemiBold)
                if (meta.isNotEmpty()) {
                    Text(meta, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

@Composable
private fun NoticeRow(icon: ImageVector, tint: Color, title: String, sub: String, onClick: () -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(onClick = onClick)
            .padding(vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        Icon(icon, null, tint = tint, modifier = Modifier.size(18.dp))
        Column(modifier = Modifier.weight(1f)) {
            Text(title, style = MaterialTheme.typography.bodyMedium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (sub.isNotEmpty()) {
                Text(sub, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
            }
        }
        Icon(Icons.Rounded.ChevronRight, null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(18.dp))
    }
}
