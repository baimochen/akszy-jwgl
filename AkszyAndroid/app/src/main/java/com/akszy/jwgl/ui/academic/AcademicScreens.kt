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
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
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
    val safetyUnlocked by SafetyLock.unlockedFlow.collectAsState()

    var loading by remember { mutableStateOf(true) }
    var pageData by remember { mutableStateOf<ParsedPageData?>(null) }
    var weeksList by remember { mutableStateOf<List<WeekRow>>(emptyList()) }
    var error by remember { mutableStateOf<String?>(null) }
    var openWeb by remember { mutableStateOf(false) }
    var safetyPreview by remember { mutableStateOf<SafetyLock.ReadOnlyPreview?>(null) }
    var editableValues by remember { mutableStateOf<Map<String, String>>(emptyMap()) }
    var showSubmitConfirm by remember { mutableStateOf(false) }
    var submitting by remember { mutableStateOf(false) }
    var submitResult by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(fullPath) {
        loading = true
        error = null
        submitResult = null
        runCatching {
            val html = AcademicNet.get(fullPath)
            if (fullPath.contains("jxzl_query")) {
                weeksList = TimetableParser.parseWeeks(html)
            }
            HTMLHelper.parsePage(html, fullPath)
        }.onSuccess {
            pageData = it
            editableValues = it.fields.associate { f -> f.name to f.value }
        }.onFailure { error = it.message }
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
                                    Text(
                                        if (isProtected && safetyUnlocked) "页面字段（已解锁可编辑）" else "页面字段（只读）",
                                        fontWeight = FontWeight.Bold
                                    )
                                    pd.fields.forEach { f ->
                                        if (isProtected && safetyUnlocked) {
                                            OutlinedTextField(
                                                value = editableValues[f.name] ?: f.value,
                                                onValueChange = { v -> editableValues = editableValues + (f.name to v) },
                                                label = { Text(f.label.ifEmpty { f.name }) },
                                                singleLine = true,
                                                modifier = Modifier.fillMaxWidth()
                                            )
                                        } else {
                                            Row(modifier = Modifier.fillMaxWidth()) {
                                                Text(f.label, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.weight(1f))
                                                Text(f.value.ifEmpty { "-" }, style = MaterialTheme.typography.bodySmall, fontWeight = FontWeight.Medium)
                                            }
                                        }
                                    }
                                    if (isProtected) {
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
                                        OAProfileInfoRow(
                                            label = "工作状态",
                                            value = profile.workCondText.ifEmpty { "在线（未设置自定义状态）" }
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

    var loadedDetail by remember { mutableStateOf(initialProfile) }
    var name by remember { mutableStateOf(initialProfile?.name.orEmpty()) }
    var gender by remember { mutableIntStateOf(initialProfile?.gender ?: 1) }
    var nickName by remember { mutableStateOf(initialProfile?.nickName.orEmpty()) }
    var mobile by remember { mutableStateOf(initialProfile?.mobile.orEmpty()) }
    var telephone by remember { mutableStateOf(initialProfile?.telephone.orEmpty()) }
    var otherphone by remember { mutableStateOf(initialProfile?.otherphone.orEmpty()) }
    var email by remember { mutableStateOf(initialProfile?.email.orEmpty()) }
    var workStatusText by remember { mutableStateOf(initialProfile?.workCondText.orEmpty()) }
    var workStatusIcon by remember { mutableStateOf(initialProfile?.workCondIcon.orEmpty()) }
    var pickedAvatarUri by remember { mutableStateOf<Uri?>(null) }
    var previewBmp by remember { mutableStateOf(initialAvatarBmp) }
    var loadingProfile by remember { mutableStateOf(false) }
    var reloadKey by remember { mutableIntStateOf(0) }
    var saving by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(reloadKey) {
        loadingProfile = true
        errorMsg = null
        vm.fetchMyOAProfileDetailResult()
            .onSuccess { fresh ->
                loadedDetail = fresh
                if (name.isEmpty()) name = fresh.name
                gender = fresh.gender
                if (nickName.isEmpty()) nickName = fresh.nickName
                if (mobile.isEmpty()) mobile = fresh.mobile
                if (telephone.isEmpty()) telephone = fresh.telephone
                if (otherphone.isEmpty()) otherphone = fresh.otherphone
                if (email.isEmpty()) email = fresh.email
                if (workStatusText.isEmpty()) workStatusText = fresh.workCondText
                if (workStatusIcon.isEmpty()) workStatusIcon = fresh.workCondIcon
            }
            .onFailure { err ->
                errorMsg = "读取 OA 资料失败：${err.message ?: "请检查网络或重新登录"}"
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
                            enabled = !saving && !loadingProfile && loadedDetail != null,
                            onClick = {
                                val base = loadedDetail ?: run {
                                    errorMsg = "未读取到 OA 原始资料，已禁止保存以避免覆盖服务端数据"
                                    return@TextButton
                                }
                                saving = true
                                errorMsg = null
                                scope.launch {
                                    val changedName = name.trim().takeIf { it != base.name }
                                    val changedGender = gender.takeIf { it != base.gender }
                                    val changedEmail = email.trim().takeIf { it != base.email }
                                    val changedMobile = mobile.trim().takeIf { it != base.mobile }
                                    val changedTelephone = telephone.trim().takeIf { it != base.telephone }
                                    val changedOtherphone = otherphone.trim().takeIf { it != base.otherphone }
                                    val changedNickName = nickName.trim().takeIf { it != base.nickName }
                                    val profileChanged = pickedAvatarUri != null ||
                                        changedName != null ||
                                        changedGender != null ||
                                        changedEmail != null ||
                                        changedMobile != null ||
                                        changedTelephone != null ||
                                        changedOtherphone != null ||
                                        changedNickName != null
                                    val statusChanged =
                                        workStatusText.trim() != base.workCondText ||
                                        workStatusIcon != base.workCondIcon
                                    val res = vm.saveMyOAProfileAndStatus(
                                        name = changedName,
                                        gender = changedGender,
                                        email = changedEmail,
                                        mobile = changedMobile,
                                        telephone = changedTelephone,
                                        otherphone = changedOtherphone,
                                        nickName = changedNickName,
                                        workStatusText = workStatusText.trim(),
                                        workStatusIcon = workStatusIcon,
                                        newAvatarUri = pickedAvatarUri,
                                        saveProfile = profileChanged,
                                        saveStatus = statusChanged
                                    )
                                    saving = false
                                    res.onSuccess { onDismiss() }
                                        .onFailure { err ->
                                            val updated = vm.chat.value.myEmpProfile
                                            if (updated != null) {
                                                loadedDetail = updated
                                                if (err.message?.startsWith("部分保存成功") == true) {
                                                    pickedAvatarUri = null
                                                }
                                            }
                                            errorMsg = err.message ?: "保存失败"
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
                            "正在读取最新 OA 资料…",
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
                            if (loadedDetail == null && !loadingProfile) {
                                TextButton(
                                    onClick = { reloadKey++ },
                                    contentPadding = PaddingValues(horizontal = 8.dp, vertical = 2.dp)
                                ) {
                                    Text("重新读取 OA 资料")
                                }
                            }
                        }
                    }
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
                                    name.takeLast(2).ifEmpty { "我" },
                                    style = MaterialTheme.typography.titleMedium,
                                    fontWeight = FontWeight.Bold,
                                    color = MaterialTheme.colorScheme.primary
                                )
                            }
                        }
                    }
                    Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        FilledTonalButton(
                            onClick = {
                                avatarPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                            }
                        ) {
                            Icon(Icons.Rounded.PhotoCamera, contentDescription = null, modifier = Modifier.size(18.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("更换头像")
                        }
                        val dept = loadedDetail?.department.orEmpty()
                        val wc = loadedDetail?.workCode?.takeIf { it.isNotBlank() } ?: fallbackWorkCode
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

                // 工作状态快捷选择
                Text("工作状态", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                if (presets.isNotEmpty()) {
                    Row(
                        modifier = Modifier.fillMaxWidth().horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        FilterChip(
                            selected = workStatusText.isEmpty(),
                            onClick = {
                                workStatusText = ""
                                workStatusIcon = ""
                            },
                            label = { Text("默认在线") }
                        )
                        presets.forEach { preset ->
                            val selected = workStatusText == preset.text
                            FilterChip(
                                selected = selected,
                                onClick = {
                                    workStatusText = preset.text
                                    workStatusIcon = preset.icon
                                },
                                label = { Text(preset.text) }
                            )
                        }
                    }
                }
                OutlinedTextField(
                    value = workStatusText,
                    onValueChange = { workStatusText = it },
                    label = { Text("自定义工作状态") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )

                Text("基本信息", style = MaterialTheme.typography.titleSmall, fontWeight = FontWeight.SemiBold)
                OutlinedTextField(
                    value = name,
                    onValueChange = { name = it },
                    label = { Text("姓名") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                ) {
                    Text("性别", style = MaterialTheme.typography.bodyMedium)
                    FilterChip(
                        selected = gender == 1,
                        onClick = { gender = 1 },
                        label = { Text("男") }
                    )
                    FilterChip(
                        selected = gender == 2,
                        onClick = { gender = 2 },
                        label = { Text("女") }
                    )
                }
                OutlinedTextField(
                    value = nickName,
                    onValueChange = { nickName = it },
                    label = { Text("个人昵称") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = mobile,
                    onValueChange = { mobile = it },
                    label = { Text("手机号码") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = telephone,
                    onValueChange = { telephone = it },
                    label = { Text("办公电话") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = otherphone,
                    onValueChange = { otherphone = it },
                    label = { Text("备用电话") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = email,
                    onValueChange = { email = it },
                    label = { Text("电子邮箱") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth()
                )
                Spacer(Modifier.height(24.dp))
            }
        }
    }
}
