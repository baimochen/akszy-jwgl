package com.akszy.jwgl.ui.academic

import android.content.Intent
import android.net.Uri
import android.provider.Settings
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.akszy.jwgl.BuildConfig
import com.akszy.jwgl.core.SafetyLock
import com.akszy.jwgl.core.SessionStorage
import com.akszy.jwgl.data.*
import com.akszy.jwgl.network.AcademicNet
import com.akszy.jwgl.network.CASClient
import com.akszy.jwgl.ui.components.WebFallbackScreen
import com.akszy.jwgl.viewmodel.AuthUiState
import com.akszy.jwgl.viewmodel.MainViewModel
import java.time.format.DateTimeFormatter

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GenericAcademicScreen(
    title: String,
    path: String,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val fullPath = if (path.startsWith("http") || path.startsWith("/jsxsd")) path else "/jsxsd$path"
    val fullUrl = if (fullPath.startsWith("http")) fullPath else "${CASClient.JWGL_BASE}$fullPath"

    var loading by remember { mutableStateOf(true) }
    var pageData by remember { mutableStateOf<ParsedPageData?>(null) }
    var weeksList by remember { mutableStateOf<List<WeekRow>>(emptyList()) }
    var error by remember { mutableStateOf<String?>(null) }
    var openWeb by remember { mutableStateOf(false) }
    var safetyPreview by remember { mutableStateOf<SafetyLock.ReadOnlyPreview?>(null) }

    LaunchedEffect(fullPath) {
        loading = true
        error = null
        runCatching {
            val html = AcademicNet.get(fullPath)
            if (fullPath.contains("jxzl_query")) {
                weeksList = TimetableParser.parseWeeks(html)
            }
            HTMLHelper.parsePage(html, fullPath)
        }.onSuccess { pageData = it }.onFailure { error = it.message }
        loading = false
    }

    if (openWeb) {
        WebFallbackScreen(title, fullUrl) { openWeb = false }
        return
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(title, fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, null) }
                },
                actions = {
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
                val isProtected = SafetyLock.isProtectedWriteAction(fullPath) ||
                    pd.formAction?.let { SafetyLock.isProtectedWriteAction(it) } == true
                LazyColumn(
                    modifier = Modifier.fillMaxSize().padding(padding),
                    contentPadding = PaddingValues(14.dp),
                    verticalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    if (isProtected) {
                        item {
                            Surface(
                                color = MaterialTheme.colorScheme.tertiaryContainer,
                                shape = RoundedCornerShape(12.dp),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier.padding(12.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Icon(Icons.Rounded.VerifiedUser, null)
                                    Text(
                                        "已开启写操作安全保护：仅支持只读浏览与参数预览，不会向服务器发送写入提交。",
                                        style = MaterialTheme.typography.bodySmall
                                    )
                                }
                            }
                        }
                    }
                    if (pd.fields.isNotEmpty()) {
                        item {
                            OutlinedCard(shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                                    Text("页面字段（只读）", fontWeight = FontWeight.Bold)
                                    pd.fields.forEach { f ->
                                        Row(modifier = Modifier.fillMaxWidth()) {
                                            Text(f.label, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                                            Text(f.value.ifEmpty { "-" }, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.Medium)
                                        }
                                    }
                                    if (isProtected) {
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
                    pd.tables.forEachIndexed { idx, tb ->
                        item {
                            if (pd.tables.size > 1) {
                                Text("数据表 ${idx + 1} (${tb.rows.size} 行)", style = MaterialTheme.typography.labelMedium, fontWeight = FontWeight.Bold)
                            }
                        }
                        items(tb.rows) { row ->
                            OutlinedCard(shape = RoundedCornerShape(12.dp), modifier = Modifier.fillMaxWidth()) {
                                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                    row.forEachIndexed { cIdx, cell ->
                                        if (cell.isNotEmpty()) {
                                            val h = tb.headers.getOrNull(cIdx)
                                            Text(
                                                if (!h.isNullOrEmpty()) "$h：$cell" else cell,
                                                style = if (cIdx == 0) MaterialTheme.typography.bodyMedium else MaterialTheme.typography.bodySmall,
                                                fontWeight = if (cIdx == 0) FontWeight.SemiBold else FontWeight.Normal
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            else -> {
                WebFallbackScreen(title, fullUrl, onBack)
            }
        }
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

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsScreen(
    auth: AuthUiState,
    vm: MainViewModel
) {
    val context = LocalContext.current
    val keepAlive by vm.keepAliveEnabled.collectAsState()
    val chatState by vm.chat.collectAsState()
    var showAccounts by remember { mutableStateOf(false) }

    Scaffold(
        topBar = { TopAppBar(title = { Text("我的", fontWeight = FontWeight.Bold) }) }
    ) { padding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize().padding(padding),
            contentPadding = PaddingValues(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item {
                OutlinedCard(shape = RoundedCornerShape(18.dp), modifier = Modifier.fillMaxWidth()) {
                    Row(
                        modifier = Modifier.padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(14.dp)
                    ) {
                        Surface(modifier = Modifier.size(50.dp), shape = CircleShape, color = MaterialTheme.colorScheme.primaryContainer) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(Icons.Rounded.Person, null, tint = MaterialTheme.colorScheme.primary)
                            }
                        }
                        Column {
                            Text(auth.activeUsername.ifEmpty { "未登录" }, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.Bold)
                            Text("CAS + 教务 + OA + 智慧学工", style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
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
                            Icon(Icons.Rounded.Shield, null, tint = Color(0xFF0F766E))
                            Text("只读安全保护", fontWeight = FontWeight.Bold)
                        }
                        Text(
                            "个人调课送审、教室借用申请、成绩录入、修改密码等写接口均强制拦截为只读预览，不会向服务器发送真实写入。",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
            }

            item {
                OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                    Row(modifier = Modifier.fillMaxWidth().padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
                        Text("版本信息", modifier = Modifier.weight(1f))
                        Text("Android ${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE})", color = MaterialTheme.colorScheme.onSurfaceVariant)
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
                    Icon(Icons.Rounded.Logout, null)
                    Spacer(Modifier.width(8.dp))
                    Text("退出登录")
                }
            }
        }
    }
}
