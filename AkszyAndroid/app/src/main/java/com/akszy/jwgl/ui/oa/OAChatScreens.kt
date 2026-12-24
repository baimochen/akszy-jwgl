package com.akszy.jwgl.ui.oa

import android.Manifest
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.BitmapFactory
import android.media.MediaRecorder
import android.net.Uri
import android.os.Build
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.webkit.MimeTypeMap
import android.widget.MediaController
import android.widget.VideoView
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.tween
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items as gridItems
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.Reply
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.automirrored.rounded.Undo
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.akszy.jwgl.core.FuzzySearch
import com.akszy.jwgl.data.OAContactPerson
import com.akszy.jwgl.network.OAChatConversation
import com.akszy.jwgl.network.OAChatMessage
import com.akszy.jwgl.network.OAChatUiState
import com.akszy.jwgl.network.OAIMClient
import com.akszy.jwgl.network.OAOnlineState
import com.akszy.jwgl.viewmodel.MainViewModel
import com.akszy.jwgl.viewmodel.OAUiState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.Locale
import kotlin.math.roundToInt

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OAChatTabScreen(
    chat: OAChatUiState,
    oaState: OAUiState,
    vm: MainViewModel,
    initialSegment: Int = 0,
    onSegmentConsumed: () -> Unit = {},
    onOpenConversation: (OAChatConversation) -> Unit
) {
    val scope = rememberCoroutineScope()
    var segment by remember { mutableIntStateOf(initialSegment) }
    var contactSubMode by remember { mutableIntStateOf(0) }
    var search by remember { mutableStateOf("") }
    var showPeerPicker by remember { mutableStateOf(false) }
    var isRefreshingChats by remember { mutableStateOf(false) }

    BackHandler(enabled = segment == 1 && contactSubMode != 0) {
        contactSubMode = 0
    }

    LaunchedEffect(initialSegment) {
        if (initialSegment != 0) {
            segment = initialSegment
            contactSubMode = 0
            onSegmentConsumed()
        }
    }

    LaunchedEffect(Unit) {
        vm.ensureIMConnected()
        vm.loadOAOverview()
    }

    if (segment == 1 && contactSubMode == 1) {
        OAMyDepartmentScreen(
            oaState = oaState,
            vm = vm,
            onOpenChat = { conv ->
                contactSubMode = 0
                segment = 0
                onOpenConversation(conv)
            }
        ) { contactSubMode = 0 }
        return
    }
    if (segment == 1 && contactSubMode == 2) {
        OAOrgTreeScreen(
            vm = vm,
            onOpenChat = { conv ->
                contactSubMode = 0
                segment = 0
                onOpenConversation(conv)
            }
        ) { contactSubMode = 0 }
        return
    }

    val filtered = remember(search, chat.conversations) {
        val q = search.trim()
        if (q.isEmpty()) chat.conversations
        else chat.conversations.filter { FuzzySearch.matches(q, listOf(it.title, it.lastContent, it.position)) }
    }

    Scaffold(
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        topBar = {
            TopAppBar(
                expandedHeight = 50.dp,
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(if (segment == 0) "信息" else "通讯录", fontWeight = FontWeight.Bold)
                        Surface(
                            shape = CircleShape,
                            color = if (chat.isConnected) Color(0xFF16A34A)
                            else if (chat.isConnecting) Color(0xFFF59E0B)
                            else MaterialTheme.colorScheme.outlineVariant,
                            modifier = Modifier.size(8.dp)
                        ) {}
                    }
                },
                actions = {
                    if (segment == 0) {
                        IconButton(onClick = { showPeerPicker = true }) {
                            Icon(Icons.Rounded.Edit, contentDescription = "发起聊天")
                        }
                    }
                    IconButton(onClick = {
                        if (segment == 0) vm.refreshIMConversations()
                        else vm.loadOAOverview(force = true)
                    }) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "刷新")
                    }
                }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            TabRow(selectedTabIndex = segment) {
                Tab(
                    selected = segment == 0,
                    onClick = { segment = 0 },
                    text = {
                        val unread = chat.totalUnreadCount
                        Text(if (unread > 0) "消息 ($unread)" else "消息")
                    }
                )
                Tab(
                    selected = segment == 1,
                    onClick = { segment = 1 },
                    text = { Text("通讯录") }
                )
            }

            if (segment == 1) {
                OAContactsTab(
                    vm = vm,
                    onOpenMyDept = { contactSubMode = 1 },
                    onOpenOrgTree = { contactSubMode = 2 },
                    onStartChat = { person ->
                        segment = 0
                        onOpenConversation(vm.openOrCreateIMConversation(person))
                    }
                )
                return@Column
            }
            OutlinedTextField(
                value = search,
                onValueChange = { search = it },
                placeholder = { Text("搜索同事 / 消息…", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis) },
                leadingIcon = { Icon(Icons.Rounded.Search, null) },
                trailingIcon = {
                    if (search.isNotEmpty()) {
                        IconButton(onClick = { search = "" }) { Icon(Icons.Rounded.Clear, null) }
                    }
                },
                singleLine = true,
                shape = RoundedCornerShape(14.dp),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)
            )

            if (!chat.errorMessage.isNullOrEmpty()) {
                Surface(
                    color = MaterialTheme.colorScheme.errorContainer,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp)
                ) {
                    Row(
                        modifier = Modifier.padding(10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(Icons.Rounded.Warning, null, tint = MaterialTheme.colorScheme.onErrorContainer, modifier = Modifier.size(16.dp))
                        Text(chat.errorMessage, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onErrorContainer, modifier = Modifier.weight(1f))
                        TextButton(onClick = { vm.refreshIMConversations() }) { Text("重连") }
                    }
                }
            }

            PullToRefreshBox(
                isRefreshing = isRefreshingChats || chat.isLoadingConversations,
                onRefresh = {
                    scope.launch {
                        isRefreshingChats = true
                        vm.refreshIMConversations()
                        delay(450L)
                        isRefreshingChats = false
                    }
                },
                modifier = Modifier.weight(1f).fillMaxWidth()
            ) {
                if (chat.isLoadingConversations && chat.conversations.isEmpty()) {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        CircularProgressIndicator()
                    }
                } else if (filtered.isEmpty()) {
                    LazyColumn(modifier = Modifier.fillMaxSize()) {
                        item {
                            Box(
                                modifier = Modifier.fillMaxWidth().padding(vertical = 80.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                                    Icon(Icons.Rounded.Forum, null, modifier = Modifier.size(44.dp), tint = MaterialTheme.colorScheme.outline)
                                    Text("暂无同事私信记录，下拉刷新同步", color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    FilledTonalButton(onClick = { showPeerPicker = true }) {
                                        Icon(Icons.Rounded.PersonAdd, null, modifier = Modifier.size(16.dp))
                                        Spacer(Modifier.width(6.dp))
                                        Text("发起聊天")
                                    }
                                }
                            }
                        }
                    }
                } else {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(horizontal = 16.dp, vertical = 8.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        items(filtered, key = { it.id }) { conv ->
                            OutlinedCard(
                                onClick = { onOpenConversation(conv) },
                                shape = RoundedCornerShape(16.dp),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                val onlineState = if (!conv.isGroup) chat.onlineState(conv.id) else OAOnlineState.OFFLINE
                                Row(
                                    modifier = Modifier.padding(12.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(12.dp)
                                ) {
                                    Box(modifier = Modifier.size(44.dp)) {
                                        Surface(
                                            modifier = Modifier.fillMaxSize(),
                                            shape = CircleShape,
                                            color = (if (conv.isGroup) Color(0xFF4F46E5) else Color(0xFF1D4ED8)).copy(alpha = 0.14f)
                                        ) {
                                            Box(contentAlignment = Alignment.Center) {
                                                Text(
                                                    conv.shortTitle,
                                                    fontWeight = FontWeight.Bold,
                                                    color = if (conv.isGroup) Color(0xFF4F46E5) else Color(0xFF1D4ED8)
                                                )
                                            }
                                        }
                                        if (onlineState.isOnline) {
                                            Surface(
                                                modifier = Modifier
                                                    .size(12.dp)
                                                    .align(Alignment.BottomEnd),
                                                shape = CircleShape,
                                                color = Color(0xFF22C55E),
                                                border = BorderStroke(2.dp, MaterialTheme.colorScheme.surface)
                                            ) {}
                                        }
                                    }
                                    Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(conv.title, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                            if (onlineState.shortLabel.isNotEmpty()) {
                                                Spacer(Modifier.width(6.dp))
                                                Surface(
                                                    shape = RoundedCornerShape(999.dp),
                                                    color = Color(0xFF22C55E).copy(alpha = 0.14f)
                                                ) {
                                                    Text(
                                                        onlineState.shortLabel,
                                                        style = MaterialTheme.typography.labelSmall,
                                                        color = Color(0xFF16A34A),
                                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 1.dp),
                                                        maxLines = 1
                                                    )
                                                }
                                            }
                                            if (conv.workStatus.isNotEmpty()) {
                                                Spacer(Modifier.width(6.dp))
                                                Text(conv.workStatus, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
                                            }
                                            Spacer(Modifier.weight(1f))
                                            Text(conv.formattedTime(), style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                        }
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(
                                                conv.lastContent,
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                                modifier = Modifier.weight(1f)
                                            )
                                            if (conv.unreadCount > 0) {
                                                Spacer(Modifier.width(8.dp))
                                                Badge { Text("${conv.unreadCount}") }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    if (showPeerPicker) {
        OAChatPeerPickerDialog(
            vm = vm,
            onSelect = { person ->
                showPeerPicker = false
                val conv = vm.openOrCreateIMConversation(person)
                onOpenConversation(conv)
            },
            onDismiss = { showPeerPicker = false }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class, ExperimentalFoundationApi::class)
@Composable
fun OAChatThreadScreen(
    conversation: OAChatConversation,
    chat: OAChatUiState,
    vm: MainViewModel,
    onOpenTeacherTimetable: ((String) -> Unit)? = null,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val clipboardManager = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    var draft by remember { mutableStateOf("") }
    val messages = chat.messagesByPeer[conversation.id] ?: emptyList()
    val listState = rememberLazyListState()
    val shakeOffsetX = remember { Animatable(0f) }

    var previewImageMsg by remember { mutableStateOf<OAChatMessage?>(null) }
    var previewVideoFile by remember { mutableStateOf<File?>(null) }
    var downloadingMsgId by remember { mutableStateOf<String?>(null) }
    var localActionError by remember { mutableStateOf<String?>(null) }
    var replyingToMessage by remember { mutableStateOf<OAChatMessage?>(null) }
    var actionMenuMessage by remember { mutableStateOf<OAChatMessage?>(null) }
    var showTopMenu by remember { mutableStateOf(false) }
    var peerContactDetail by remember { mutableStateOf<OAContactPerson?>(null) }
    var loadingPeerContact by remember { mutableStateOf(false) }

    // 语音录制 & 微信式底部输入栏状态（AMR-NB 8kHz 单声道 12.2kbps）
    var isVoiceMode by remember { mutableStateOf(false) }
    var voiceCancelHover by remember { mutableStateOf(false) }
    var showPlusPanel by remember { mutableStateOf(false) }
    var showEmojiPanel by remember { mutableStateOf(false) }
    var isRecordingVoice by remember { mutableStateOf(false) }
    var recordElapsedSec by remember { mutableStateOf(0) }
    var mediaRecorder by remember { mutableStateOf<MediaRecorder?>(null) }
    var recordingFile by remember { mutableStateOf<File?>(null) }
    var recordStartMs by remember { mutableStateOf(0L) }

    fun beginVoiceRecording() {
        runCatching { mediaRecorder?.release() }
        val dir = File(context.cacheDir, "oa_voice_out").apply { mkdirs() }
        val outFile = File(dir, "rec_${System.currentTimeMillis()}.amr")
        try {
            val rec = if (Build.VERSION.SDK_INT >= 31) {
                MediaRecorder(context)
            } else {
                @Suppress("DEPRECATION")
                MediaRecorder()
            }
            rec.setAudioSource(MediaRecorder.AudioSource.MIC)
            rec.setOutputFormat(MediaRecorder.OutputFormat.AMR_NB)
            rec.setAudioEncoder(MediaRecorder.AudioEncoder.AMR_NB)
            rec.setAudioSamplingRate(8000)
            rec.setAudioChannels(1)
            rec.setAudioEncodingBitRate(12200)
            rec.setOutputFile(outFile.absolutePath)
            rec.prepare()
            rec.start()
            mediaRecorder = rec
            recordingFile = outFile
            recordStartMs = System.currentTimeMillis()
            recordElapsedSec = 0
            isRecordingVoice = true
        } catch (e: Exception) {
            localActionError = "无法启动录音：${e.message}"
        }
    }

    fun finishVoiceRecording(cancel: Boolean) {
        val rec = mediaRecorder
        val file = recordingFile
        val elapsed = maxOf(1, ((System.currentTimeMillis() - recordStartMs) / 1000L).toInt())
        mediaRecorder = null
        recordingFile = null
        isRecordingVoice = false
        recordElapsedSec = 0
        runCatching { rec?.stop() }
        runCatching { rec?.release() }
        if (cancel || file == null || !file.exists()) {
            file?.delete()
            return
        }
        vm.sendIMVoice(conversation, file, elapsed)
    }

    LaunchedEffect(isRecordingVoice) {
        while (isRecordingVoice) {
            recordElapsedSec = maxOf(0, ((System.currentTimeMillis() - recordStartMs) / 1000L).toInt())
            delay(250)
        }
    }

    val imagePicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) vm.sendIMImage(conversation, uri)
    }
    val videoPicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) vm.sendIMFile(conversation, uri)
    }
    val docPicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) vm.sendIMFile(conversation, uri)
    }
    val micPermLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) beginVoiceRecording()
        else localActionError = "未授予麦克风权限，无法发送语音消息"
    }

    LaunchedEffect(conversation.id) {
        vm.enterIMConversation(conversation)
        vm.loadIMHistory(conversation)
    }
    DisposableEffect(conversation.id) {
        onDispose {
            if (isRecordingVoice) finishVoiceRecording(cancel = true)
            vm.stopIMVoice()
            vm.leaveIMConversation(conversation.id)
        }
    }
    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) {
            listState.animateScrollToItem(messages.size - 1)
        }
    }
    LaunchedEffect(chat.shakeEventCount) {
        if (chat.shakeEventCount > 0 && (chat.lastShakePeerId == conversation.id || chat.lastShakePeerId == null)) {
            triggerAndroidVibration(context)
            for (dx in listOf(22f, -22f, 16f, -16f, 10f, -10f, 0f)) {
                shakeOffsetX.animateTo(dx, animationSpec = tween(42))
            }
        }
    }

    fun sendNow() {
        val text = draft.trim()
        if (text.isEmpty()) return
        val replyId = replyingToMessage?.id
        draft = ""
        replyingToMessage = null
        vm.sendIMText(conversation, text, replyToMsgId = replyId)
    }

    val liveConv = chat.conversations.firstOrNull { it.id == conversation.id } ?: conversation

    fun openPeerProfile() {
        if (liveConv.isGroup || loadingPeerContact) return
        loadingPeerContact = true
        scope.launch {
            val detail = vm.fetchOAContactDetail(
                userId = liveConv.id,
                fallbackTitle = liveConv.title,
                fallbackPosition = liveConv.position
            )
            peerContactDetail = detail
            loadingPeerContact = false
        }
    }

    fun snippetForQuote(m: OAChatMessage): String = when {
        m.isWithdrawMessage -> "该消息已撤回"
        m.isDeletedMessage -> "该消息已删除"
        m.isImageMessage -> "[图片]"
        m.isVoiceMessage -> "[语音] ${maxOf(1, m.voiceDuration)}\""
        m.isVideoAttachment -> "[视频] ${m.resolvedFileName}"
        m.isAttachmentMessage -> "[文件] ${m.resolvedFileName}"
        else -> m.content.trim().ifEmpty { "[消息]" }
    }

    fun withdrawBannerText(m: OAChatMessage): String {
        if (m.isDeletedMessage) return "消息已删除"
        return OAIMClient.formatWithdrawText(
            fromUserId = m.fromUserId,
            withdrawUserId = m.withdrawUserId,
            withdrawFromUserId = m.withdrawFromUserId,
            myUserId = chat.currentUserId,
            peerTitle = liveConv.title
        )
    }

    Scaffold(
        modifier = Modifier.offset { IntOffset(shakeOffsetX.value.roundToInt(), 0) },
        topBar = {
            val online = if (!liveConv.isGroup) chat.onlineState(liveConv.id) else OAOnlineState.OFFLINE
            val isTeacher = !liveConv.isGroup && (
                liveConv.position.contains("教师") || liveConv.position.contains("老师")
                    || liveConv.position.contains("讲师") || liveConv.position.contains("教授")
                    || liveConv.position.contains("辅导员") || liveConv.position.contains("教研")
                )
            val statusLine = when {
                liveConv.workStatus.isNotEmpty() -> liveConv.workStatus
                liveConv.isGroup -> "群聊"
                online.isOnline -> "在线"
                else -> "离线"
            }
            TopAppBar(
                title = {
                    Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp)
                        ) {
                            if (isTeacher) {
                                Icon(
                                    Icons.Rounded.School,
                                    contentDescription = "教师",
                                    tint = Color(0xFF007AFF),
                                    modifier = Modifier.size(16.dp)
                                )
                            }
                            Text(
                                liveConv.title,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f, fill = false)
                            )
                            if (!liveConv.isGroup && online.isOnline) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(3.dp)
                                ) {
                                    if (online == OAOnlineState.MOBILE || online == OAOnlineState.BOTH) {
                                        Icon(
                                            Icons.Rounded.Smartphone,
                                            contentDescription = "手机在线",
                                            tint = Color(0xFF16A34A),
                                            modifier = Modifier.size(15.dp)
                                        )
                                    }
                                    if (online == OAOnlineState.PC || online == OAOnlineState.BOTH) {
                                        Icon(
                                            Icons.Rounded.Laptop,
                                            contentDescription = "电脑在线",
                                            tint = Color(0xFF16A34A),
                                            modifier = Modifier.size(16.dp)
                                        )
                                    }
                                }
                            }
                        }
                        Text(
                            statusLine,
                            style = MaterialTheme.typography.labelSmall,
                            color = if (liveConv.workStatus.isNotEmpty()) {
                                MaterialTheme.colorScheme.onSurfaceVariant
                            } else if (online.isOnline) {
                                Color(0xFF16A34A)
                            } else {
                                MaterialTheme.colorScheme.onSurfaceVariant
                            },
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }
                },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                    }
                },
                actions = {
                    if (loadingPeerContact) {
                        CircularProgressIndicator(
                            strokeWidth = 2.dp,
                            modifier = Modifier.padding(end = 8.dp).size(18.dp)
                        )
                    }
                    Box {
                        IconButton(onClick = { showTopMenu = true }) {
                            Icon(Icons.Rounded.MoreHoriz, contentDescription = "聊天菜单")
                        }
                        DropdownMenu(
                            expanded = showTopMenu,
                            onDismissRequest = { showTopMenu = false }
                        ) {
                            if (!liveConv.isGroup) {
                                DropdownMenuItem(
                                    text = { Text("查看个人信息") },
                                    leadingIcon = { Icon(Icons.Rounded.Person, contentDescription = null) },
                                    onClick = {
                                        showTopMenu = false
                                        openPeerProfile()
                                    }
                                )
                                if (onOpenTeacherTimetable != null) {
                                    DropdownMenuItem(
                                        text = { Text("查看该老师课表") },
                                        leadingIcon = { Icon(Icons.Rounded.CalendarMonth, contentDescription = null) },
                                        onClick = {
                                            showTopMenu = false
                                            onOpenTeacherTimetable(liveConv.title)
                                        }
                                    )
                                }
                                DropdownMenuItem(
                                    text = { Text("复制姓名") },
                                    leadingIcon = { Icon(Icons.Rounded.ContentCopy, contentDescription = null) },
                                    onClick = {
                                        showTopMenu = false
                                        clipboardManager.setText(androidx.compose.ui.text.AnnotatedString(liveConv.title))
                                    }
                                )
                                if (chat.secretRecallUnlocked) {
                                    val isAutoWithdrawOn = chat.autoWithdrawPeerId == liveConv.id
                                    DropdownMenuItem(
                                        text = { Text(if (isAutoWithdrawOn) "关闭鬼畜撤回模式" else "开启鬼畜撤回模式（仅对此人）") },
                                        leadingIcon = { Icon(Icons.Rounded.Bolt, contentDescription = null) },
                                        onClick = {
                                            showTopMenu = false
                                            vm.toggleIMAutoWithdraw(liveConv.id)
                                        }
                                    )
                                }
                                DropdownMenuItem(
                                    text = { Text(if (chat.sendReadReceipts) "发送已读回执：已开启" else "发送已读回执：已关闭") },
                                    leadingIcon = {
                                        Icon(
                                            if (chat.sendReadReceipts) Icons.Rounded.Visibility else Icons.Rounded.VisibilityOff,
                                            contentDescription = null
                                        )
                                    },
                                    onClick = {
                                        showTopMenu = false
                                        vm.setSendReadReceipts(!chat.sendReadReceipts)
                                    }
                                )
                            }
                            DropdownMenuItem(
                                text = { Text("刷新聊天记录") },
                                leadingIcon = { Icon(Icons.Rounded.Refresh, contentDescription = null) },
                                onClick = {
                                    showTopMenu = false
                                    vm.loadIMHistory(conversation)
                                }
                            )
                        }
                    }
                }
            )
        },
        bottomBar = {
            Surface(tonalElevation = 3.dp, modifier = Modifier.fillMaxWidth().imePadding()) {
                Column(modifier = Modifier.fillMaxWidth().navigationBarsPadding()) {
                    localActionError?.let { err ->
                        Text(
                            err,
                            color = MaterialTheme.colorScheme.error,
                            style = MaterialTheme.typography.labelSmall,
                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 4.dp)
                        )
                    }

                    replyingToMessage?.let { quoted ->
                        val senderLabel = if (quoted.fromUserId == chat.currentUserId) "我" else liveConv.title
                        Surface(
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.72f),
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 12.dp, vertical = 4.dp)
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .width(3.dp)
                                        .height(26.dp)
                                        .clip(RoundedCornerShape(2.dp))
                                        .background(MaterialTheme.colorScheme.primary)
                                )
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        "引用 $senderLabel",
                                        style = MaterialTheme.typography.labelSmall,
                                        fontWeight = FontWeight.SemiBold,
                                        color = MaterialTheme.colorScheme.primary,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        snippetForQuote(quoted),
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                IconButton(
                                    onClick = { replyingToMessage = null },
                                    modifier = Modifier.size(26.dp)
                                ) {
                                    Icon(
                                        Icons.Rounded.Close,
                                        contentDescription = "取消引用",
                                        modifier = Modifier.size(16.dp),
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                            }
                        }
                    }

                    if (isRecordingVoice) {
                        Surface(
                            color = if (voiceCancelHover) MaterialTheme.colorScheme.errorContainer else MaterialTheme.colorScheme.secondaryContainer,
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 14.dp, vertical = 6.dp)
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(9.dp)
                                        .clip(CircleShape)
                                        .background(MaterialTheme.colorScheme.error)
                                )
                                Text(
                                    if (voiceCancelHover) "松开手指，取消发送" else "正在录音 ${recordElapsedSec}\" · 上滑取消",
                                    style = MaterialTheme.typography.bodySmall,
                                    fontWeight = FontWeight.SemiBold,
                                    color = if (voiceCancelHover) MaterialTheme.colorScheme.onErrorContainer else MaterialTheme.colorScheme.onSecondaryContainer
                                )
                            }
                        }
                    }

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 10.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        // 左：语音 / 键盘 切换圆钮
                        Surface(
                            onClick = {
                                isVoiceMode = !isVoiceMode
                                showEmojiPanel = false
                                showPlusPanel = false
                            },
                            modifier = Modifier.size(38.dp),
                            shape = CircleShape,
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.85f)
                        ) {
                            Box(contentAlignment = Alignment.Center) {
                                Icon(
                                    if (isVoiceMode) Icons.Rounded.Keyboard else Icons.Rounded.GraphicEq,
                                    contentDescription = if (isVoiceMode) "切换键盘" else "切换语音",
                                    modifier = Modifier.size(20.dp),
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }

                        if (isVoiceMode) {
                            // 中：按住 说话 胶囊
                            Surface(
                                modifier = Modifier
                                    .weight(1f)
                                    .height(40.dp)
                                    .pointerInput(Unit) {
                                        awaitEachGesture {
                                            val down = awaitFirstDown(requireUnconsumed = false)
                                            if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) != PackageManager.PERMISSION_GRANTED) {
                                                micPermLauncher.launch(Manifest.permission.RECORD_AUDIO)
                                                return@awaitEachGesture
                                            }
                                            beginVoiceRecording()
                                            var cancelled = false
                                            val startY = down.position.y
                                            while (true) {
                                                val event = awaitPointerEvent()
                                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                                if (!change.pressed) break
                                                cancelled = (change.position.y - startY) < -70f
                                                voiceCancelHover = cancelled
                                            }
                                            finishVoiceRecording(cancel = cancelled)
                                            voiceCancelHover = false
                                        }
                                    },
                                shape = RoundedCornerShape(20.dp),
                                color = when {
                                    voiceCancelHover -> MaterialTheme.colorScheme.errorContainer
                                    isRecordingVoice -> MaterialTheme.colorScheme.primaryContainer
                                    else -> MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.85f)
                                }
                            ) {
                                Row(
                                    modifier = Modifier.fillMaxSize(),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.Center
                                ) {
                                    Icon(
                                        Icons.Rounded.GraphicEq,
                                        contentDescription = null,
                                        modifier = Modifier.size(18.dp),
                                        tint = if (voiceCancelHover) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                    Spacer(Modifier.width(6.dp))
                                    Text(
                                        when {
                                            voiceCancelHover -> "松开 取消"
                                            isRecordingVoice -> "松开 发送 (${recordElapsedSec}\")"
                                            else -> "按住 说话"
                                        },
                                        style = MaterialTheme.typography.bodyMedium,
                                        fontWeight = FontWeight.Medium,
                                        color = if (voiceCancelHover) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.onSurface
                                    )
                                }
                            }

                            // 右：表情圆钮（与微信语音态一致）
                            Surface(
                                onClick = {
                                    showEmojiPanel = !showEmojiPanel
                                    if (showEmojiPanel) showPlusPanel = false
                                },
                                modifier = Modifier.size(38.dp),
                                shape = CircleShape,
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.85f)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        Icons.Rounded.Mood,
                                        contentDescription = "表情",
                                        modifier = Modifier.size(21.dp),
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                            }
                        } else {
                            // 中：胶囊输入框 + 右侧内嵌表情按钮
                            Surface(
                                modifier = Modifier
                                    .weight(1f)
                                    .heightIn(min = 40.dp),
                                shape = RoundedCornerShape(20.dp),
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.85f)
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(start = 14.dp, end = 6.dp, top = 6.dp, bottom = 6.dp),
                                    verticalAlignment = Alignment.CenterVertically
                                ) {
                                    Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                                        if (draft.isEmpty()) {
                                            Text(
                                                "发消息…",
                                                style = MaterialTheme.typography.bodyMedium,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant.copy(alpha = 0.7f),
                                                maxLines = 1,
                                                softWrap = false
                                            )
                                        }
                                        BasicTextField(
                                            value = draft,
                                            onValueChange = { draft = it },
                                            singleLine = true,
                                            textStyle = MaterialTheme.typography.bodyMedium.copy(
                                                color = MaterialTheme.colorScheme.onSurface
                                            ),
                                            cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                                            keyboardActions = KeyboardActions(onSend = { sendNow() }),
                                            modifier = Modifier.fillMaxWidth()
                                        )
                                    }
                                    IconButton(
                                        onClick = {
                                            showEmojiPanel = !showEmojiPanel
                                            if (showEmojiPanel) showPlusPanel = false
                                        },
                                        modifier = Modifier.size(28.dp)
                                    ) {
                                        Icon(
                                            Icons.Rounded.Mood,
                                            contentDescription = "表情",
                                            modifier = Modifier.size(21.dp),
                                            tint = if (showEmojiPanel) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.onSurfaceVariant
                                        )
                                    }
                                }
                            }
                        }

                        // 最右：发送（有文本时）或 + 圆钮
                        if (!isVoiceMode && draft.isNotBlank()) {
                            Button(
                                onClick = { sendNow() },
                                shape = RoundedCornerShape(18.dp),
                                colors = ButtonDefaults.buttonColors(
                                    containerColor = Color(0xFF07C160),
                                    contentColor = Color.White
                                ),
                                contentPadding = PaddingValues(horizontal = 14.dp, vertical = 0.dp),
                                modifier = Modifier.height(38.dp)
                            ) {
                                Text("发送", fontWeight = FontWeight.SemiBold, style = MaterialTheme.typography.labelLarge)
                            }
                        } else {
                            Surface(
                                onClick = {
                                    showPlusPanel = !showPlusPanel
                                    if (showPlusPanel) showEmojiPanel = false
                                },
                                modifier = Modifier.size(38.dp),
                                shape = CircleShape,
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.85f)
                            ) {
                                Box(contentAlignment = Alignment.Center) {
                                    Icon(
                                        if (showPlusPanel) Icons.Rounded.Close else Icons.Rounded.Add,
                                        contentDescription = "更多功能",
                                        modifier = Modifier.size(22.dp),
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                            }
                        }
                    }

                    if (showEmojiPanel) {
                        HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)
                        val emojis = remember {
                            listOf("😀", "😁", "😂", "🤣", "😊", "😍", "😘", "🤔", "😅", "😭", "😡", "👍", "👏", "🙏", "🎉", "❤️", "🔥", "✨", "👌", "🤝", "💯", "📌", "⏰", "📄")
                        }
                        LazyVerticalGrid(
                            columns = GridCells.Fixed(8),
                            modifier = Modifier
                                .fillMaxWidth()
                                .height(144.dp)
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                            horizontalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            gridItems(emojis) { emoji ->
                                Box(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(8.dp))
                                        .clickable {
                                            isVoiceMode = false
                                            draft += emoji
                                        }
                                        .padding(vertical = 6.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text(emoji, fontSize = 22.sp, textAlign = TextAlign.Center)
                                }
                            }
                        }
                    } else if (showPlusPanel) {
                        HorizontalDivider(thickness = 0.5.dp, color = MaterialTheme.colorScheme.outlineVariant)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 18.dp, vertical = 14.dp),
                            horizontalArrangement = Arrangement.SpaceBetween,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            WeChatPlusGridItem(Icons.Rounded.Image, "照片") {
                                showPlusPanel = false
                                imagePicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                            }
                            WeChatPlusGridItem(Icons.Rounded.Videocam, "视频") {
                                showPlusPanel = false
                                videoPicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.VideoOnly))
                            }
                            WeChatPlusGridItem(Icons.Rounded.AttachFile, "文件") {
                                showPlusPanel = false
                                docPicker.launch(arrayOf("*/*"))
                            }
                            WeChatPlusGridItem(Icons.Rounded.Vibration, "抖一抖") {
                                showPlusPanel = false
                                vm.sendIMShake(conversation)
                            }
                        }
                    }
                }
            }
        }
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
        if (chat.loadingHistoryPeerId == conversation.id && messages.isEmpty()) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
        } else if (messages.isEmpty()) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                Text("暂无历史记录，在下方发一句试试吧", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        } else {
            LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                items(messages, key = { it.id }) { msg ->
                    val isMine = msg.fromUserId == chat.currentUserId
                    val groupId = if (conversation.isGroup) conversation.id else null
                    if (msg.isWithdrawMessage || msg.isDeletedMessage) {
                        Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                            Surface(
                                shape = RoundedCornerShape(999.dp),
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.7f)
                            ) {
                                Text(
                                    withdrawBannerText(msg),
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp)
                                )
                            }
                        }
                    } else if (msg.isShakeMessage || msg.isNoShakeHint) {
                        Box(modifier = Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                            Surface(
                                shape = RoundedCornerShape(999.dp),
                                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.7f)
                            ) {
                                Row(
                                    modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(5.dp)
                                ) {
                                    Icon(
                                        if (msg.isNoShakeHint) Icons.Rounded.ErrorOutline else Icons.Rounded.Vibration,
                                        contentDescription = null,
                                        modifier = Modifier.size(14.dp),
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                    Text(
                                        when {
                                            msg.isNoShakeHint -> msg.content
                                            isMine -> "您发送了一个窗口抖动"
                                            else -> "${liveConv.title} 给您发送了一个窗口抖动"
                                        },
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                            }
                        }
                    } else {
                        Column(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalAlignment = if (isMine) Alignment.End else Alignment.Start
                        ) {
                            if (msg.replyMsgId.isNotEmpty()) {
                                val targetIdx = messages.indexOfFirst { it.id == msg.replyMsgId }
                                val targetMsg = if (targetIdx >= 0) messages[targetIdx] else null
                                val quoteLabel = when {
                                    targetMsg == null -> "引用：原消息已删除或未加载"
                                    targetMsg.isWithdrawMessage -> "引用：原消息已撤回"
                                    else -> {
                                        val who = if (targetMsg.fromUserId == chat.currentUserId) "我" else liveConv.title
                                        "$who：${snippetForQuote(targetMsg)}"
                                    }
                                }
                                Surface(
                                    shape = RoundedCornerShape(10.dp),
                                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.65f),
                                    modifier = Modifier
                                        .widthIn(max = 260.dp)
                                        .padding(bottom = 4.dp)
                                        .clip(RoundedCornerShape(10.dp))
                                        .clickable(enabled = targetIdx >= 0) {
                                            if (targetIdx >= 0) {
                                                scope.launch { listState.animateScrollToItem(targetIdx) }
                                            }
                                        }
                                ) {
                                    Row(
                                        modifier = Modifier.padding(horizontal = 9.dp, vertical = 5.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .width(2.5.dp)
                                                .height(14.dp)
                                                .clip(RoundedCornerShape(2.dp))
                                                .background(MaterialTheme.colorScheme.primary)
                                        )
                                        Text(
                                            quoteLabel,
                                            style = MaterialTheme.typography.labelSmall,
                                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                                            maxLines = 2,
                                            overflow = TextOverflow.Ellipsis
                                        )
                                    }
                                }
                            }
                            when {
                                msg.isImageMessage -> {
                                    AndroidChatImageBubble(
                                        msg = msg,
                                        groupId = groupId,
                                        vm = vm,
                                        onLongClick = { actionMenuMessage = msg }
                                    ) {
                                        previewImageMsg = msg
                                    }
                                }
                                msg.isVideoAttachment -> {
                                    AndroidChatVideoBubble(
                                        msg = msg,
                                        groupId = groupId,
                                        vm = vm,
                                        isDownloading = downloadingMsgId == msg.id,
                                        onLongClick = { actionMenuMessage = msg }
                                    ) {
                                        if (msg.localFilePath.isNotEmpty() && File(msg.localFilePath).exists()) {
                                            previewVideoFile = File(msg.localFilePath)
                                        } else if (msg.fileId.isNotEmpty()) {
                                            downloadingMsgId = msg.id
                                            scope.launch {
                                                runCatching { vm.downloadIMMedia(msg.fileId, groupId, msg.resolvedFileName) }
                                                    .onSuccess { previewVideoFile = it }
                                                    .onFailure { localActionError = it.message }
                                                if (downloadingMsgId == msg.id) downloadingMsgId = null
                                            }
                                        }
                                    }
                                }
                                msg.isAttachmentMessage -> {
                                    AndroidChatFileBubble(
                                        msg = msg,
                                        isMine = isMine,
                                        isDownloading = downloadingMsgId == msg.id,
                                        onLongClick = { actionMenuMessage = msg }
                                    ) {
                                        if (msg.localFilePath.isNotEmpty() && File(msg.localFilePath).exists()) {
                                            openOrShareLocalFile(context, File(msg.localFilePath), msg.resolvedFileName)
                                        } else if (msg.fileId.isNotEmpty()) {
                                            downloadingMsgId = msg.id
                                            scope.launch {
                                                runCatching { vm.downloadIMMedia(msg.fileId, groupId, msg.resolvedFileName) }
                                                    .onSuccess { openOrShareLocalFile(context, it, msg.resolvedFileName) }
                                                    .onFailure { localActionError = it.message }
                                                if (downloadingMsgId == msg.id) downloadingMsgId = null
                                            }
                                        }
                                    }
                                }
                                msg.isVoiceMessage -> {
                                    val isPlaying = chat.playingVoiceMsgId == msg.id
                                    Surface(
                                        shape = RoundedCornerShape(16.dp),
                                        color = if (isMine) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceVariant,
                                        modifier = Modifier
                                            .widthIn(min = 120.dp, max = 230.dp)
                                            .clip(RoundedCornerShape(16.dp))
                                            .combinedClickable(
                                                onClick = { vm.togglePlayIMVoice(msg, groupId) },
                                                onLongClick = { actionMenuMessage = msg }
                                            )
                                    ) {
                                        Row(
                                            modifier = Modifier.padding(horizontal = 14.dp, vertical = 10.dp),
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                                        ) {
                                            Icon(
                                                if (isPlaying) Icons.Rounded.PauseCircle else Icons.Rounded.GraphicEq,
                                                contentDescription = null,
                                                tint = if (isMine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant,
                                                modifier = Modifier.size(20.dp)
                                            )
                                            Text(
                                                "${maxOf(1, msg.voiceDuration)}\" · ${if (isPlaying) "播放中" else "点击播放"}",
                                                color = if (isMine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant,
                                                style = MaterialTheme.typography.bodyMedium
                                            )
                                        }
                                    }
                                }
                                else -> {
                                    Box(
                                        modifier = Modifier
                                            .widthIn(max = 280.dp)
                                            .clip(RoundedCornerShape(16.dp))
                                            .background(
                                                if (isMine) MaterialTheme.colorScheme.primary
                                                else MaterialTheme.colorScheme.surfaceVariant
                                            )
                                            .combinedClickable(
                                                onClick = {},
                                                onLongClick = { actionMenuMessage = msg }
                                            )
                                            .padding(horizontal = 14.dp, vertical = 10.dp)
                                    ) {
                                        Text(
                                            msg.content,
                                            color = if (isMine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant,
                                            style = MaterialTheme.typography.bodyMedium
                                        )
                                    }
                                }
                            }
                            Spacer(Modifier.height(2.dp))
                            val status = when {
                                chat.withdrawingMsgIds.contains(msg.id) -> "正在验证撤回… · ${msg.formattedTime()}"
                                msg.isSending -> "发送中… · ${msg.formattedTime()}"
                                msg.sendError != null -> "${msg.sendError} · ${msg.formattedTime()}"
                                isMine && !conversation.isGroup -> "${if (msg.peerHasRead) "已读" else "未读"} · ${msg.formattedTime()}"
                                else -> msg.formattedTime()
                            }
                            Text(
                                status,
                                style = MaterialTheme.typography.labelSmall,
                                color = when {
                                    msg.sendError != null -> MaterialTheme.colorScheme.error
                                    isMine && !conversation.isGroup && msg.peerHasRead -> MaterialTheme.colorScheme.primary
                                    else -> MaterialTheme.colorScheme.onSurfaceVariant
                                }
                            )
                        }
                    }
                }
            }
        }
        Column(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 8.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(6.dp)
        ) {
            if (!liveConv.isGroup && chat.secretRecallUnlocked && chat.autoWithdrawPeerId == liveConv.id) {
                Surface(
                    onClick = { vm.toggleIMAutoWithdraw(liveConv.id) },
                    color = Color(0xFFF97316),
                    shape = RoundedCornerShape(999.dp),
                    shadowElevation = 3.dp
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        Icon(
                            Icons.Rounded.Bolt,
                            contentDescription = null,
                            tint = Color.White,
                            modifier = Modifier.size(14.dp)
                        )
                        Text(
                            "鬼畜撤回中 · 点此关闭",
                            color = Color.White,
                            style = MaterialTheme.typography.labelMedium,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }
            }
            chat.transientNotice?.takeIf { it.isNotBlank() }?.let { toast ->
                Surface(
                    color = MaterialTheme.colorScheme.inverseSurface.copy(alpha = 0.92f),
                    shape = RoundedCornerShape(999.dp),
                    shadowElevation = 4.dp
                ) {
                    Text(
                        toast,
                        color = MaterialTheme.colorScheme.inverseOnSurface,
                        style = MaterialTheme.typography.bodySmall,
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 8.dp)
                    )
                }
            }
            chat.errorMessage?.takeIf { it.isNotBlank() }?.let { err ->
                Surface(
                    color = MaterialTheme.colorScheme.errorContainer,
                    shape = RoundedCornerShape(14.dp),
                    tonalElevation = 4.dp,
                    shadowElevation = 4.dp,
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 12.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        Icon(
                            Icons.Rounded.Warning,
                            contentDescription = null,
                            tint = MaterialTheme.colorScheme.onErrorContainer,
                            modifier = Modifier.size(18.dp)
                        )
                        Text(
                            err,
                            color = MaterialTheme.colorScheme.onErrorContainer,
                            style = MaterialTheme.typography.bodySmall,
                            modifier = Modifier.weight(1f)
                        )
                        IconButton(
                            onClick = { vm.clearIMError() },
                            modifier = Modifier.size(24.dp)
                        ) {
                            Icon(
                                Icons.Rounded.Close,
                                contentDescription = "关闭提示",
                                tint = MaterialTheme.colorScheme.onErrorContainer,
                                modifier = Modifier.size(16.dp)
                            )
                        }
                    }
                }
            }
        }
        }
    }

    previewImageMsg?.let { imgMsg ->
        AndroidImagePreviewDialog(
            msg = imgMsg,
            groupId = if (conversation.isGroup) conversation.id else null,
            vm = vm,
            onDismiss = { previewImageMsg = null }
        )
    }

    previewVideoFile?.let { vf ->
        AndroidVideoPlayerDialog(
            file = vf,
            onDismiss = { previewVideoFile = null }
        )
    }

    actionMenuMessage?.let { target ->
        val isFromMe = target.fromUserId == chat.currentUserId
        val isPlainText = !target.isImageMessage && !target.isVoiceMessage && !target.isAttachmentMessage
        AlertDialog(
            onDismissRequest = { actionMenuMessage = null },
            title = { Text("消息操作", fontWeight = FontWeight.Bold) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    if (isPlainText && target.content.isNotEmpty()) {
                        ListItem(
                            headlineContent = { Text("复制文本") },
                            leadingContent = { Icon(Icons.Rounded.ContentCopy, contentDescription = null) },
                            modifier = Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .clickable {
                                    clipboardManager.setText(AnnotatedString(target.content))
                                    actionMenuMessage = null
                                }
                        )
                    }
                    ListItem(
                        headlineContent = { Text("引用") },
                        leadingContent = { Icon(Icons.AutoMirrored.Rounded.Reply, contentDescription = null) },
                        modifier = Modifier
                            .clip(RoundedCornerShape(10.dp))
                            .clickable {
                                replyingToMessage = target
                                isVoiceMode = false
                                actionMenuMessage = null
                            }
                    )
                    if (isFromMe || chat.secretRecallUnlocked) {
                        ListItem(
                            headlineContent = { Text(if (isFromMe) "撤回" else "撤回对方消息") },
                            leadingContent = { Icon(Icons.AutoMirrored.Rounded.Undo, contentDescription = null) },
                            modifier = Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .clickable {
                                    vm.withdrawIMMessage(conversation, target)
                                    if (replyingToMessage?.id == target.id) replyingToMessage = null
                                    actionMenuMessage = null
                                }
                        )
                    }
                    ListItem(
                        headlineContent = { Text("删除", color = MaterialTheme.colorScheme.error) },
                        leadingContent = {
                            Icon(
                                Icons.Rounded.DeleteOutline,
                                contentDescription = null,
                                tint = MaterialTheme.colorScheme.error
                            )
                        },
                        modifier = Modifier
                            .clip(RoundedCornerShape(10.dp))
                            .clickable {
                                vm.deleteIMMessage(conversation, target)
                                if (replyingToMessage?.id == target.id) replyingToMessage = null
                                actionMenuMessage = null
                            }
                    )
                }
            },
            confirmButton = {},
            dismissButton = {
                TextButton(onClick = { actionMenuMessage = null }) { Text("取消") }
            }
        )
    }

    peerContactDetail?.let { person ->
        PersonDetailDialog(
            p = person,
            showChatButton = false,
            onDismiss = { peerContactDetail = null }
        )
    }
}

@Composable
private fun WeChatPlusGridItem(
    icon: androidx.compose.ui.graphics.vector.ImageVector,
    label: String,
    onClick: () -> Unit
) {
    Column(
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(6.dp),
        modifier = Modifier
            .clip(RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 8.dp, vertical = 4.dp)
    ) {
        Surface(
            modifier = Modifier.size(52.dp),
            shape = RoundedCornerShape(14.dp),
            color = MaterialTheme.colorScheme.surface,
            tonalElevation = 1.dp
        ) {
            Box(contentAlignment = Alignment.Center) {
                Icon(icon, contentDescription = label, modifier = Modifier.size(24.dp), tint = MaterialTheme.colorScheme.onSurface)
            }
        }
        Text(label, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1)
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AndroidChatImageBubble(
    msg: OAChatMessage,
    groupId: String?,
    vm: MainViewModel,
    onLongClick: () -> Unit = {},
    onClick: () -> Unit
) {
    var bmp by remember(msg.id, msg.thumbnailId, msg.imgUri) { mutableStateOf<android.graphics.Bitmap?>(null) }
    var loading by remember(msg.id) { mutableStateOf(true) }

    LaunchedEffect(msg.id, msg.thumbnailId, msg.imgUri) {
        loading = true
        val bytes = vm.loadIMImageBytes(msg, fullResolution = false, groupId = groupId)
        bmp = bytes?.let { withContext(Dispatchers.Default) { BitmapFactory.decodeByteArray(it, 0, it.size) } }
        loading = false
    }

    Box(
        modifier = Modifier
            .sizeIn(maxWidth = 210.dp, maxHeight = 210.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .combinedClickable(onClick = onClick, onLongClick = onLongClick),
        contentAlignment = Alignment.Center
    ) {
        if (bmp != null) {
            Image(
                bitmap = bmp!!.asImageBitmap(),
                contentDescription = "图片消息",
                contentScale = ContentScale.Crop,
                modifier = Modifier.sizeIn(minWidth = 100.dp, minHeight = 80.dp, maxWidth = 210.dp, maxHeight = 210.dp)
            )
        } else if (loading) {
            Box(Modifier.size(140.dp, 110.dp), contentAlignment = Alignment.Center) {
                CircularProgressIndicator(strokeWidth = 2.dp, modifier = Modifier.size(22.dp))
            }
        } else {
            Box(Modifier.size(140.dp, 100.dp), contentAlignment = Alignment.Center) {
                Text("点击查看图片", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AndroidChatVideoBubble(
    msg: OAChatMessage,
    groupId: String?,
    vm: MainViewModel,
    isDownloading: Boolean,
    onLongClick: () -> Unit = {},
    onClick: () -> Unit
) {
    var thumbBmp by remember(msg.id, msg.thumbnailId) { mutableStateOf<android.graphics.Bitmap?>(null) }

    LaunchedEffect(msg.id, msg.thumbnailId) {
        if (msg.thumbnailId.isNotEmpty() || msg.imageBase64.isNotEmpty()) {
            val bytes = vm.loadIMImageBytes(msg, fullResolution = false, groupId = groupId)
            thumbBmp = bytes?.let { withContext(Dispatchers.Default) { BitmapFactory.decodeByteArray(it, 0, it.size) } }
        }
    }

    Box(
        modifier = Modifier
            .size(210.dp, 136.dp)
            .clip(RoundedCornerShape(14.dp))
            .background(Color.Black.copy(alpha = 0.78f))
            .combinedClickable(onClick = onClick, onLongClick = onLongClick),
        contentAlignment = Alignment.Center
    ) {
        if (thumbBmp != null) {
            Image(
                bitmap = thumbBmp!!.asImageBitmap(),
                contentDescription = msg.resolvedFileName,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize()
            )
            Box(Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.28f)))
        }
        Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.padding(8.dp)) {
            if (isDownloading) {
                CircularProgressIndicator(color = Color.White, strokeWidth = 2.dp, modifier = Modifier.size(28.dp))
            } else {
                Icon(Icons.Rounded.PlayCircle, contentDescription = "播放视频", tint = Color.White, modifier = Modifier.size(40.dp))
            }
            Spacer(Modifier.height(4.dp))
            Text(
                msg.resolvedFileName,
                color = Color.White,
                style = MaterialTheme.typography.labelSmall,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Row(
            modifier = Modifier.align(Alignment.BottomCenter).fillMaxWidth().padding(8.dp),
            horizontalArrangement = Arrangement.SpaceBetween
        ) {
            if (msg.videoDuration > 0) {
                Surface(shape = RoundedCornerShape(999.dp), color = Color.Black.copy(alpha = 0.55f)) {
                    Text(
                        String.format(Locale.US, "%d:%02d", msg.videoDuration / 60, msg.videoDuration % 60),
                        color = Color.White,
                        style = MaterialTheme.typography.labelSmall,
                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                    )
                }
            }
            val fsize = msg.formattedFileSize()
            if (fsize.isNotEmpty()) {
                Surface(shape = RoundedCornerShape(999.dp), color = Color.Black.copy(alpha = 0.55f)) {
                    Text(
                        fsize,
                        color = Color.White,
                        style = MaterialTheme.typography.labelSmall,
                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun AndroidChatFileBubble(
    msg: OAChatMessage,
    isMine: Boolean,
    isDownloading: Boolean,
    onLongClick: () -> Unit = {},
    onClick: () -> Unit
) {
    Surface(
        shape = RoundedCornerShape(14.dp),
        color = if (isMine) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceVariant,
        modifier = Modifier
            .widthIn(max = 250.dp)
            .clip(RoundedCornerShape(14.dp))
            .combinedClickable(onClick = onClick, onLongClick = onLongClick)
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            Box(
                modifier = Modifier
                    .size(38.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (isMine) Color.White.copy(alpha = 0.2f) else MaterialTheme.colorScheme.primary.copy(alpha = 0.14f)),
                contentAlignment = Alignment.Center
            ) {
                if (isDownloading) {
                    CircularProgressIndicator(
                        strokeWidth = 2.dp,
                        color = if (isMine) Color.White else MaterialTheme.colorScheme.primary,
                        modifier = Modifier.size(18.dp)
                    )
                } else {
                    Icon(
                        Icons.Rounded.Description,
                        contentDescription = null,
                        tint = if (isMine) Color.White else MaterialTheme.colorScheme.primary
                    )
                }
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    msg.resolvedFileName,
                    color = if (isMine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant,
                    style = MaterialTheme.typography.bodyMedium,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
                val meta = listOf(msg.formattedFileSize(), if (isDownloading) "下载中…" else "点击打开 / 分享")
                    .filter { it.isNotEmpty() }
                    .joinToString(" · ")
                Text(
                    meta,
                    color = (if (isMine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant).copy(alpha = 0.78f),
                    style = MaterialTheme.typography.labelSmall
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AndroidImagePreviewDialog(
    msg: OAChatMessage,
    groupId: String?,
    vm: MainViewModel,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    var bmp by remember(msg.id) { mutableStateOf<android.graphics.Bitmap?>(null) }
    var savedFile by remember(msg.id) { mutableStateOf<File?>(null) }
    var loading by remember(msg.id) { mutableStateOf(true) }

    LaunchedEffect(msg.id) {
        loading = true
        val bytes = vm.loadIMImageBytes(msg, fullResolution = true, groupId = groupId)
        if (bytes != null) {
            bmp = withContext(Dispatchers.Default) { BitmapFactory.decodeByteArray(bytes, 0, bytes.size) }
            val dir = File(context.cacheDir, "exports").apply { mkdirs() }
            val f = File(dir, "${msg.id}.jpg").apply { writeBytes(bytes) }
            savedFile = f
        }
        loading = false
    }

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Scaffold(
            containerColor = Color.Black,
            topBar = {
                TopAppBar(
                    title = { Text("查看图片", color = Color.White) },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Black),
                    navigationIcon = {
                        IconButton(onClick = onDismiss) { Icon(Icons.Rounded.Close, contentDescription = "关闭", tint = Color.White) }
                    },
                    actions = {
                        savedFile?.let { file ->
                            IconButton(onClick = { openOrShareLocalFile(context, file, "${msg.id}.jpg") }) {
                                Icon(Icons.Rounded.Share, contentDescription = "分享/保存", tint = Color.White)
                            }
                        }
                    }
                )
            }
        ) { padding ->
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                if (bmp != null) {
                    Image(
                        bitmap = bmp!!.asImageBitmap(),
                        contentDescription = null,
                        contentScale = ContentScale.Fit,
                        modifier = Modifier.fillMaxSize()
                    )
                } else if (loading) {
                    CircularProgressIndicator(color = Color.White)
                } else {
                    Text("图片加载失败", color = Color.White)
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AndroidVideoPlayerDialog(file: File, onDismiss: () -> Unit) {
    val context = LocalContext.current
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Scaffold(
            containerColor = Color.Black,
            topBar = {
                TopAppBar(
                    title = { Text(file.name, color = Color.White, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                    colors = TopAppBarDefaults.topAppBarColors(containerColor = Color.Black),
                    navigationIcon = {
                        IconButton(onClick = onDismiss) { Icon(Icons.Rounded.Close, contentDescription = "关闭", tint = Color.White) }
                    },
                    actions = {
                        IconButton(onClick = { openOrShareLocalFile(context, file, file.name) }) {
                            Icon(Icons.Rounded.Share, contentDescription = "打开/分享", tint = Color.White)
                        }
                    }
                )
            }
        ) { padding ->
            Box(Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                AndroidView(
                    factory = { ctx ->
                        VideoView(ctx).apply {
                            val mc = MediaController(ctx)
                            mc.setAnchorView(this)
                            setMediaController(mc)
                            setVideoURI(Uri.fromFile(file))
                            setOnPreparedListener { mp ->
                                mp.isLooping = false
                                start()
                            }
                        }
                    },
                    modifier = Modifier.fillMaxSize()
                )
            }
        }
    }
}

private fun openOrShareLocalFile(context: Context, file: File, displayName: String) {
    val dir = File(context.cacheDir, "exports").apply { mkdirs() }
    val target = if (file.parentFile?.absolutePath == dir.absolutePath) file else File(dir, displayName).also {
        runCatching { file.copyTo(it, overwrite = true) }
    }
    val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", target)
    val ext = displayName.substringAfterLast('.', "").lowercase(Locale.ROOT)
    val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "*/*"
    val viewIntent = Intent(Intent.ACTION_VIEW).apply {
        setDataAndType(uri, mime)
        addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
    }
    runCatching {
        context.startActivity(Intent.createChooser(viewIntent, displayName).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
    }.onFailure {
        val shareIntent = Intent(Intent.ACTION_SEND).apply {
            type = mime
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        runCatching {
            context.startActivity(Intent.createChooser(shareIntent, displayName).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
    }
}

private fun triggerAndroidVibration(context: Context) {
    runCatching {
        if (Build.VERSION.SDK_INT >= 31) {
            val vm = context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager
            vm?.defaultVibrator?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 70, 50, 70, 50, 90), -1))
        } else {
            @Suppress("DEPRECATION")
            val v = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
            @Suppress("DEPRECATION")
            v?.vibrate(VibrationEffect.createWaveform(longArrayOf(0, 70, 50, 70, 50, 90), -1))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun OAChatPeerPickerDialog(
    vm: MainViewModel,
    onSelect: (OAContactPerson) -> Unit,
    onDismiss: () -> Unit
) {
    var query by remember { mutableStateOf("") }
    var people by remember { mutableStateOf<List<OAContactPerson>>(emptyList()) }
    var results by remember { mutableStateOf<List<OAContactPerson>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }

    LaunchedEffect(Unit) {
        people = runCatching { vm.fetchOAContacts("underling") }.getOrDefault(emptyList())
        loading = false
    }
    LaunchedEffect(query) {
        val q = query.trim()
        results = if (q.isEmpty()) emptyList()
        else runCatching { vm.fetchOAContacts("search", q) }.getOrDefault(emptyList())
    }

    val displayed = if (query.isBlank()) people else results
    val chatState by vm.chat.collectAsState()

    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        Scaffold(
            topBar = {
                TopAppBar(
                    title = { Text("选择聊天对象", fontWeight = FontWeight.Bold) },
                    navigationIcon = {
                        IconButton(onClick = onDismiss) { Icon(Icons.Rounded.Close, contentDescription = "关闭") }
                    }
                )
            }
        ) { padding ->
            Column(modifier = Modifier.fillMaxSize().padding(padding)) {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    placeholder = { Text("搜索同事…", maxLines = 1, softWrap = false) },
                    leadingIcon = { Icon(Icons.Rounded.Search, null) },
                    singleLine = true,
                    shape = RoundedCornerShape(14.dp),
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)
                )
                if (loading) {
                    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
                } else {
                    LazyColumn(
                        contentPadding = PaddingValues(16.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        items(displayed, key = { it.id }) { p ->
                            OutlinedCard(
                                onClick = { onSelect(p) },
                                shape = RoundedCornerShape(14.dp),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(
                                    modifier = Modifier.padding(12.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    val peerOnline = chatState.onlineState(p.id)
                                    Box(modifier = Modifier.size(36.dp)) {
                                        Surface(modifier = Modifier.fillMaxSize(), shape = CircleShape, color = MaterialTheme.colorScheme.primaryContainer) {
                                            Box(contentAlignment = Alignment.Center) {
                                                Text(p.name.takeLast(2), fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                                            }
                                        }
                                        if (peerOnline.isOnline) {
                                            Surface(
                                                modifier = Modifier.size(10.dp).align(Alignment.BottomEnd),
                                                shape = CircleShape,
                                                color = Color(0xFF22C55E),
                                                border = BorderStroke(1.5.dp, MaterialTheme.colorScheme.surface)
                                            ) {}
                                        }
                                    }
                                    Column(modifier = Modifier.weight(1f)) {
                                        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                            Text(p.name, fontWeight = FontWeight.SemiBold)
                                            if (peerOnline.shortLabel.isNotEmpty()) {
                                                Text(peerOnline.shortLabel, style = MaterialTheme.typography.labelSmall, color = Color(0xFF16A34A))
                                            }
                                        }
                                        val meta = listOf(p.department, p.jobTitle).filter { it.isNotEmpty() }.joinToString(" · ")
                                        if (meta.isNotEmpty()) Text(meta, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
