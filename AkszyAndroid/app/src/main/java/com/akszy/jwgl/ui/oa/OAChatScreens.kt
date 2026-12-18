package com.akszy.jwgl.ui.oa

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
import androidx.compose.material.icons.automirrored.rounded.Send
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.akszy.jwgl.core.FuzzySearch
import com.akszy.jwgl.data.OAContactPerson
import com.akszy.jwgl.network.OAChatConversation
import com.akszy.jwgl.network.OAChatUiState
import com.akszy.jwgl.viewmodel.MainViewModel
import com.akszy.jwgl.viewmodel.OAUiState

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
    var segment by remember { mutableIntStateOf(initialSegment) }
    var contactSubMode by remember { mutableIntStateOf(0) }
    var search by remember { mutableStateOf("") }
    var showPeerPicker by remember { mutableStateOf(false) }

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
        topBar = {
            TopAppBar(
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(if (segment == 0) "OA 消息" else "通讯录", fontWeight = FontWeight.Bold)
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

            if (chat.isLoadingConversations && chat.conversations.isEmpty()) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator()
                }
            } else if (filtered.isEmpty()) {
                Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        Icon(Icons.Rounded.Forum, null, modifier = Modifier.size(44.dp), tint = MaterialTheme.colorScheme.outline)
                        Text("暂无同事私信记录", color = MaterialTheme.colorScheme.onSurfaceVariant)
                        FilledTonalButton(onClick = { showPeerPicker = true }) {
                            Icon(Icons.Rounded.PersonAdd, null, modifier = Modifier.size(16.dp))
                            Spacer(Modifier.width(6.dp))
                            Text("发起聊天")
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
                            Row(
                                modifier = Modifier.padding(12.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                Surface(
                                    modifier = Modifier.size(44.dp),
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
                                Column(modifier = Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
                                    Row(verticalAlignment = Alignment.CenterVertically) {
                                        Text(conv.title, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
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

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OAChatThreadScreen(
    conversation: OAChatConversation,
    chat: OAChatUiState,
    vm: MainViewModel,
    onBack: () -> Unit
) {
    var draft by remember { mutableStateOf("") }
    val messages = chat.messagesByPeer[conversation.id] ?: emptyList()
    val listState = rememberLazyListState()

    LaunchedEffect(conversation.id) {
        vm.enterIMConversation(conversation)
        vm.loadIMHistory(conversation)
    }
    DisposableEffect(conversation.id) {
        onDispose { vm.leaveIMConversation(conversation.id) }
    }
    LaunchedEffect(messages.size) {
        if (messages.isNotEmpty()) {
            listState.animateScrollToItem(messages.size - 1)
        }
    }

    fun sendNow() {
        val text = draft.trim()
        if (text.isEmpty()) return
        draft = ""
        vm.sendIMText(conversation, text)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Column {
                        Text(conversation.title, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        val meta = listOf(conversation.position, conversation.workStatus).filter { it.isNotEmpty() }.joinToString(" · ")
                        if (meta.isNotEmpty()) {
                            Text(meta, style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                    }
                },
                actions = {
                    if (!conversation.isGroup) {
                        TextButton(onClick = { vm.setSendReadReceipts(!chat.sendReadReceipts) }) {
                            Icon(
                                if (chat.sendReadReceipts) Icons.Rounded.Visibility else Icons.Rounded.VisibilityOff,
                                contentDescription = null,
                                modifier = Modifier.size(16.dp)
                            )
                            Spacer(Modifier.width(4.dp))
                            Text(if (chat.sendReadReceipts) "回执开" else "回执关", style = MaterialTheme.typography.labelMedium)
                        }
                    }
                    IconButton(onClick = { vm.loadIMHistory(conversation) }) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "刷新记录")
                    }
                }
            )
        },
        bottomBar = {
            Surface(tonalElevation = 3.dp, modifier = Modifier.fillMaxWidth().imePadding()) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 8.dp).navigationBarsPadding(),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    OutlinedTextField(
                        value = draft,
                        onValueChange = { draft = it },
                        placeholder = { Text("输入消息…", maxLines = 1, softWrap = false) },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                        keyboardActions = KeyboardActions(onSend = { sendNow() }),
                        shape = RoundedCornerShape(22.dp),
                        modifier = Modifier.weight(1f)
                    )
                    FilledIconButton(
                        onClick = { sendNow() },
                        enabled = draft.isNotBlank()
                    ) {
                        Icon(Icons.AutoMirrored.Rounded.Send, contentDescription = "发送")
                    }
                }
            }
        }
    ) { padding ->
        if (chat.loadingHistoryPeerId == conversation.id && messages.isEmpty()) {
            Box(modifier = Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
        } else if (messages.isEmpty()) {
            Box(modifier = Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) {
                Text("暂无历史记录，在下方发一句试试吧", color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        } else {
            LazyColumn(
                state = listState,
                modifier = Modifier.fillMaxSize().padding(padding),
                contentPadding = PaddingValues(14.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                items(messages, key = { it.id }) { msg ->
                    val isMine = msg.fromUserId == chat.currentUserId
                    Column(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalAlignment = if (isMine) Alignment.End else Alignment.Start
                    ) {
                        Box(
                            modifier = Modifier
                                .widthIn(max = 280.dp)
                                .clip(RoundedCornerShape(16.dp))
                                .background(
                                    if (isMine) MaterialTheme.colorScheme.primary
                                    else MaterialTheme.colorScheme.surfaceVariant
                                )
                                .padding(horizontal = 14.dp, vertical = 10.dp)
                        ) {
                            Text(
                                msg.content,
                                color = if (isMine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant,
                                style = MaterialTheme.typography.bodyMedium
                            )
                        }
                        Spacer(Modifier.height(2.dp))
                        val status = when {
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
                                    Surface(modifier = Modifier.size(36.dp), shape = CircleShape, color = MaterialTheme.colorScheme.primaryContainer) {
                                        Box(contentAlignment = Alignment.Center) {
                                            Text(p.name.takeLast(2), fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                                        }
                                    }
                                    Column(modifier = Modifier.weight(1f)) {
                                        Text(p.name, fontWeight = FontWeight.SemiBold)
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
