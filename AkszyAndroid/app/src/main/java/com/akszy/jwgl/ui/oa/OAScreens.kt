package com.akszy.jwgl.ui.oa

import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.util.LruCache
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowBack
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
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.akszy.jwgl.core.FuzzySearch
import com.akszy.jwgl.data.*
import com.akszy.jwgl.network.OAChatConversation
import com.akszy.jwgl.network.OANet
import com.akszy.jwgl.ui.components.WebFallbackScreen
import com.akszy.jwgl.viewmodel.MainViewModel
import com.akszy.jwgl.viewmodel.OAUiState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Semaphore
import kotlinx.coroutines.sync.withPermit
import kotlinx.coroutines.withContext
import java.util.Collections

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OAHubScreen(
    initialDest: OADestination = OADestination.WORKBENCH,
    oaState: OAUiState,
    vm: MainViewModel,
    onOpenChat: (OAChatConversation) -> Unit = {},
    onBack: () -> Unit
) {
    var selectedTab by remember(initialDest) {
        mutableIntStateOf(if (initialDest == OADestination.MESSAGES) 1 else 0)
    }
    var detailEntry by remember(initialDest) {
        mutableStateOf(
            if (initialDest == OADestination.TODO) OAWorkbenchCatalog.allItems.first() else null
        )
    }
    var contactSubMode by remember(initialDest) {
        mutableStateOf(
            when (initialDest) {
                OADestination.MY_DEPARTMENT -> 1
                OADestination.ORG_TREE -> 2
                else -> 0
            }
        )
    }
    var webTarget by remember { mutableStateOf<Pair<String, String>?>(null) }

    LaunchedEffect(Unit) { vm.loadOAOverview() }

    BackHandler(enabled = webTarget != null || detailEntry != null || contactSubMode != 0) {
        when {
            webTarget != null -> webTarget = null
            detailEntry != null -> detailEntry = null
            contactSubMode != 0 -> contactSubMode = 0
        }
    }

    if (webTarget != null) {
        WebFallbackScreen(webTarget!!.first, webTarget!!.second) { webTarget = null }
        return
    }
    if (detailEntry != null) {
        OAModuleDetailScreen(
            entry = detailEntry!!,
            vm = vm,
            onOpenWeb = { url -> webTarget = detailEntry!!.title to url },
            onBack = { detailEntry = null }
        )
        return
    }
    if (contactSubMode == 1) {
        OAMyDepartmentScreen(oaState, vm, onOpenChat = onOpenChat) { contactSubMode = 0 }
        return
    }
    if (contactSubMode == 2) {
        OAOrgTreeScreen(vm, onOpenChat = onOpenChat) { contactSubMode = 0 }
        return
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("办公 OA", fontWeight = FontWeight.Bold) },
                navigationIcon = {
                    IconButton(onClick = onBack) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                    }
                },
                actions = {
                    IconButton(onClick = { vm.loadOAOverview(force = true) }) {
                        Icon(Icons.Rounded.Refresh, contentDescription = "刷新")
                    }
                }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            TabRow(selectedTabIndex = selectedTab) {
                Tab(selected = selectedTab == 0, onClick = { selectedTab = 0 }, text = { Text("工作台") })
                Tab(selected = selectedTab == 1, onClick = { selectedTab = 1 }, text = { Text("待办通知") })
            }

            if (oaState.error != null) {
                Surface(
                    color = MaterialTheme.colorScheme.errorContainer,
                    shape = RoundedCornerShape(12.dp),
                    modifier = Modifier.fillMaxWidth().padding(14.dp)
                ) {
                    Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(oaState.error, style = MaterialTheme.typography.bodySmall)
                        OutlinedButton(onClick = { vm.loadOAOverview(force = true) }) { Text("重试") }
                    }
                }
            }

            when (selectedTab) {
                0 -> {
                    Column(modifier = Modifier.fillMaxSize().padding(14.dp), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        OutlinedCard(shape = RoundedCornerShape(16.dp), modifier = Modifier.fillMaxWidth()) {
                            Row(
                                modifier = Modifier.padding(14.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(12.dp)
                            ) {
                                Surface(
                                    modifier = Modifier.size(44.dp),
                                    shape = CircleShape,
                                    color = MaterialTheme.colorScheme.primaryContainer
                                ) {
                                    Box(contentAlignment = Alignment.Center) {
                                        Icon(Icons.Rounded.Person, null, tint = MaterialTheme.colorScheme.primary)
                                    }
                                }
                                Column {
                                    Text(oaState.user.name.ifEmpty { "OA 工作台" }, fontWeight = FontWeight.Bold)
                                    val dept = listOf(oaState.user.subCompany, oaState.user.department).filter { it.isNotEmpty() }.joinToString(" · ")
                                    Text(dept.ifEmpty { "阿克苏职业技术学院" }, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }

                        LazyVerticalGrid(
                            columns = GridCells.Fixed(4),
                            verticalArrangement = Arrangement.spacedBy(10.dp),
                            horizontalArrangement = Arrangement.spacedBy(10.dp),
                            modifier = Modifier.fillMaxSize()
                        ) {
                            items(OAWorkbenchCatalog.allItems) { entry ->
                                val badge = entry.badgeKey?.let { oaState.flowCounts[it] } ?: 0
                                OutlinedCard(
                                    onClick = { detailEntry = entry },
                                    shape = RoundedCornerShape(14.dp)
                                ) {
                                    Column(
                                        modifier = Modifier.fillMaxWidth().padding(vertical = 12.dp, horizontal = 4.dp),
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.spacedBy(6.dp)
                                    ) {
                                        BadgedBox(
                                            badge = {
                                                if (badge > 0) Badge { Text("$badge") }
                                            }
                                        ) {
                                            Icon(oaEntryIcon(entry.id), null, tint = Color(entry.tintHex), modifier = Modifier.size(24.dp))
                                        }
                                        Text(entry.title, style = MaterialTheme.typography.labelSmall, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    }
                                }
                            }
                        }
                    }
                }
                else -> OAMessagesTab(oaState) {
                    detailEntry = OAWorkbenchCatalog.allItems.first()
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun OAModuleDetailScreen(
    entry: OAWorkbenchEntry,
    vm: MainViewModel,
    onOpenWeb: (String) -> Unit,
    onBack: () -> Unit
) {
    var loading by remember { mutableStateOf(true) }
    var rows by remember { mutableStateOf<List<OATableRow>>(emptyList()) }
    var error by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(entry.id) {
        loading = true
        error = null
        runCatching {
            when {
                entry.routeType.startsWith("workflow:") -> {
                    val scope = OAWorkflowScope.valueOf(entry.routeType.removePrefix("workflow:"))
                    vm.fetchOAWorkflows(scope)
                }
                entry.routeType == "news" -> vm.fetchOANews()
                entry.routeType == "docs" -> vm.fetchOADocs(false)
                entry.routeType == "allDocs" -> vm.fetchOADocs(true)
                entry.routeType == "cowork" -> vm.fetchOACowork()
                entry.routeType == "email" -> vm.fetchOAEmails().second
                entry.routeType == "schedule" -> vm.fetchOASchedule()
                entry.routeType == "meeting" -> vm.fetchOAMeetings()
                else -> emptyList()
            }
        }.onSuccess { rows = it }.onFailure { error = it.message }
        loading = false
    }

    val webUrl = if (entry.mobileUrlPath.startsWith("http")) entry.mobileUrlPath
    else "${OANet.OA_BASE}${entry.mobileUrlPath}"

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(entry.title, fontWeight = FontWeight.Bold) },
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
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            when {
                loading -> CircularProgressIndicator(modifier = Modifier.align(Alignment.Center))
                error != null -> Column(
                    modifier = Modifier.align(Alignment.Center).padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(error ?: "", color = MaterialTheme.colorScheme.error)
                    Button(onClick = { onOpenWeb(webUrl) }) { Text("打开 OA 网页视图") }
                }
                rows.isEmpty() -> Column(
                    modifier = Modifier.align(Alignment.Center).padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text("当前「${entry.title}」暂无记录", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    OutlinedButton(onClick = { onOpenWeb(webUrl) }) { Text("打开 OA 网页视图") }
                }
                else -> LazyColumn(
                    contentPadding = PaddingValues(14.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    items(rows) { row ->
                        val title = row.firstValue(listOf("requestname", "requestnamenew", "subject", "docsubject", "title", "name", "workflowname")).ifEmpty { "记录" }
                        val sub = listOf(
                            row.firstValue(listOf("creater", "creatername", "creator", "sender")),
                            row.firstValue(listOf("createdate", "doclastmoddate", "begindate", "senddate"))
                        ).filter { it.isNotEmpty() }.joinToString(" · ")
                        OutlinedCard(shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                            Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                                Text(title, fontWeight = FontWeight.SemiBold)
                                if (sub.isNotEmpty()) {
                                    Text(sub, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun OAContactsTab(
    vm: MainViewModel,
    onOpenMyDept: () -> Unit,
    onOpenOrgTree: () -> Unit,
    onStartChat: (OAContactPerson) -> Unit
) {
    val scope = rememberCoroutineScope()
    var query by remember { mutableStateOf("") }
    var recentPeople by remember { mutableStateOf<List<OAContactPerson>>(emptyList()) }
    var searchResults by remember { mutableStateOf<List<OAContactPerson>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var refreshing by remember { mutableStateOf(false) }
    var searching by remember { mutableStateOf(false) }
    var loadError by remember { mutableStateOf<String?>(null) }
    var selectedPerson by remember { mutableStateOf<OAContactPerson?>(null) }

    suspend fun loadRecent(isPullRefresh: Boolean = false) {
        if (isPullRefresh) refreshing = true else loading = true
        loadError = null
        runCatching {
            val newly = runCatching { vm.fetchOAContacts("newly") }.getOrDefault(emptyList())
            if (newly.isNotEmpty()) newly else vm.fetchOAContacts("underling").take(15)
        }.onSuccess {
            recentPeople = it
        }.onFailure { e ->
            loadError = e.message ?: "通讯录加载失败"
        }
        loading = false
        refreshing = false
    }

    suspend fun runServerSearch(q: String) {
        searching = true
        loadError = null
        runCatching { vm.fetchOAContacts("search", q) }
            .onSuccess { searchResults = it }
            .onFailure { e ->
                // 服务端搜索异常时回退本地模糊过滤
                searchResults = recentPeople.filter {
                    FuzzySearch.matches(q, listOf(it.name, it.department, it.mobile, it.jobTitle))
                }
                if (searchResults.isEmpty()) loadError = e.message ?: "搜索失败"
            }
        searching = false
    }

    LaunchedEffect(Unit) {
        loadRecent(isPullRefresh = false)
    }

    LaunchedEffect(query) {
        val q = query.trim()
        if (q.isEmpty()) {
            searchResults = emptyList()
            searching = false
            return@LaunchedEffect
        }
        delay(260L)
        runServerSearch(q)
    }

    val displayed = if (query.isBlank()) recentPeople else searchResults

    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(horizontal = 14.dp, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        // 固定搜索框（置于 PullToRefreshBox 外侧，下拉刷新时不随列表移动）
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            placeholder = { Text("搜索全校同事姓名 / 部门 / 手机号…", maxLines = 1, softWrap = false, overflow = TextOverflow.Ellipsis) },
            leadingIcon = { Icon(Icons.Rounded.Search, null) },
            trailingIcon = {
                if (query.isNotEmpty()) {
                    IconButton(onClick = { query = "" }) {
                        Icon(Icons.Rounded.Clear, contentDescription = "清空")
                    }
                }
            },
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(14.dp)
        )

        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = {
                scope.launch {
                    val q = query.trim()
                    if (q.isEmpty()) {
                        loadRecent(isPullRefresh = true)
                    } else {
                        refreshing = true
                        runServerSearch(q)
                        refreshing = false
                    }
                }
            },
            modifier = Modifier.weight(1f).fillMaxWidth()
        ) {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(bottom = 12.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                if (query.isBlank()) {
                    item(key = "quick_entries") {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(10.dp)
                        ) {
                            OutlinedCard(
                                onClick = onOpenMyDept,
                                shape = RoundedCornerShape(14.dp),
                                modifier = Modifier.weight(1f)
                            ) {
                                Row(
                                    modifier = Modifier.padding(14.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Icon(Icons.Rounded.Badge, null, tint = MaterialTheme.colorScheme.primary)
                                    Text("我的部门", fontWeight = FontWeight.Medium, maxLines = 1, softWrap = false)
                                }
                            }
                            OutlinedCard(
                                onClick = onOpenOrgTree,
                                shape = RoundedCornerShape(14.dp),
                                modifier = Modifier.weight(1f)
                            ) {
                                Row(
                                    modifier = Modifier.padding(14.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                                ) {
                                    Icon(Icons.Rounded.AccountTree, null, tint = Color(0xFF00897B))
                                    Text("组织结构", fontWeight = FontWeight.Medium, maxLines = 1, softWrap = false)
                                }
                            }
                        }
                    }
                }

                if (loadError != null) {
                    item(key = "error") {
                        Surface(
                            color = MaterialTheme.colorScheme.errorContainer,
                            shape = RoundedCornerShape(12.dp),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            Row(
                                modifier = Modifier.padding(horizontal = 12.dp, vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp)
                            ) {
                                Icon(Icons.Rounded.Warning, null, tint = MaterialTheme.colorScheme.onErrorContainer, modifier = Modifier.size(18.dp))
                                Text(
                                    loadError ?: "",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onErrorContainer,
                                    modifier = Modifier.weight(1f)
                                )
                                TextButton(onClick = { scope.launch { loadRecent(isPullRefresh = false) } }) {
                                    Text("重试")
                                }
                            }
                        }
                    }
                }

                when {
                    loading || searching -> {
                        item(key = "loading") {
                            Box(
                                modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                CircularProgressIndicator()
                            }
                        }
                    }
                    displayed.isEmpty() -> {
                        item(key = "empty") {
                            Box(
                                modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp),
                                contentAlignment = Alignment.Center
                            ) {
                                Text(
                                    if (query.isBlank()) "暂无常用联系人，可下拉刷新或进入「我的部门 / 组织结构」查看" else "未找到匹配的同事",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                    }
                    else -> {
                        items(displayed, key = { it.id.ifEmpty { "${it.name}_${it.mobile}" } }) { p ->
                            PersonRow(p) { selectedPerson = p }
                        }
                    }
                }
            }
        }
    }

    if (selectedPerson != null) {
        PersonDetailDialog(
            p = selectedPerson!!,
            onStartChat = {
                val p = selectedPerson!!
                selectedPerson = null
                onStartChat(p)
            },
            onDismiss = { selectedPerson = null }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun OAMyDepartmentScreen(
    oaState: OAUiState,
    vm: MainViewModel,
    onOpenChat: (OAChatConversation) -> Unit = {},
    onBack: () -> Unit
) {
    BackHandler(onBack = onBack)
    val scope = rememberCoroutineScope()
    var members by remember { mutableStateOf<List<OAContactPerson>>(emptyList()) }
    var query by remember { mutableStateOf("") }
    var loading by remember { mutableStateOf(true) }
    var refreshing by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }
    var selected by remember { mutableStateOf<OAContactPerson?>(null) }

    suspend fun loadMembers(pull: Boolean = false) {
        if (pull) refreshing = true else loading = true
        errorMsg = null
        if (oaState.user.department.isEmpty() || pull) {
            vm.loadOAOverview(force = pull)
        }
        runCatching { vm.fetchOAContacts("underling") }
            .onSuccess { members = it }
            .onFailure { errorMsg = it.message ?: "获取部门成员失败" }
        loading = false
        refreshing = false
    }

    LaunchedEffect(Unit) { loadMembers(false) }

    val filtered = remember(query, members) {
        val q = query.trim()
        if (q.isEmpty()) members
        else members.filter { FuzzySearch.matches(q, listOf(it.name, it.jobTitle, it.mobile, it.workcode)) }
    }

    Scaffold(
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        topBar = {
            TopAppBar(
                expandedHeight = 50.dp,
                title = {
                    Text(
                        "${oaState.user.department.ifEmpty { "我的部门" }} (${members.size})",
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回") } }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text("筛选部门同事…", maxLines = 1, softWrap = false) },
                leadingIcon = { Icon(Icons.Rounded.Search, null) },
                singleLine = true,
                shape = RoundedCornerShape(14.dp),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp)
            )
            PullToRefreshBox(
                isRefreshing = refreshing,
                onRefresh = { scope.launch { loadMembers(true) } },
                modifier = Modifier.weight(1f).fillMaxWidth()
            ) {
                when {
                    loading -> Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
                    errorMsg != null && members.isEmpty() -> Column(
                        modifier = Modifier.fillMaxSize().padding(20.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center
                    ) {
                        Text(errorMsg ?: "", color = MaterialTheme.colorScheme.error)
                        Spacer(Modifier.height(10.dp))
                        Button(onClick = { scope.launch { loadMembers(false) } }) { Text("重试") }
                    }
                    filtered.isEmpty() -> Column(
                        modifier = Modifier.fillMaxSize().padding(20.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.Center
                    ) {
                        Text(
                            if (query.isBlank()) "暂无部门成员数据" else "未匹配到「${query.trim()}」",
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        if (query.isBlank()) {
                            Spacer(Modifier.height(10.dp))
                            OutlinedButton(onClick = { scope.launch { loadMembers(true) } }) { Text("重新加载") }
                        }
                    }
                    else -> LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(horizontal = 14.dp, vertical = 8.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        items(filtered, key = { it.id.ifEmpty { "${it.name}_${it.mobile}" } }) { p ->
                            PersonRow(p) { selected = p }
                        }
                    }
                }
            }
        }
    }
    if (selected != null) {
        PersonDetailDialog(
            p = selected!!,
            onStartChat = {
                val p = selected!!
                selected = null
                onOpenChat(vm.openOrCreateIMConversation(p))
            },
            onDismiss = { selected = null }
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun OAOrgTreeScreen(
    vm: MainViewModel,
    onOpenChat: (OAChatConversation) -> Unit = {},
    onBack: () -> Unit
) {
    val scope = rememberCoroutineScope()
    var levelStack by remember { mutableStateOf<List<Pair<String, List<OAOrgNode>>>>(emptyList()) }
    var members by remember { mutableStateOf<List<OAContactPerson>?>(null) }
    var selectedDeptName by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(true) }
    var refreshing by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }
    var selectedPerson by remember { mutableStateOf<OAContactPerson?>(null) }
    var activeDeptId by remember { mutableStateOf<String?>(null) }

    fun handleBack() {
        when {
            members != null -> {
                members = null
                selectedDeptName = null
                activeDeptId = null
            }
            levelStack.size > 1 -> {
                levelStack = levelStack.dropLast(1)
            }
            else -> onBack()
        }
    }

    BackHandler(onBack = ::handleBack)

    suspend fun loadRoot(pull: Boolean = false) {
        if (pull) refreshing = true else loading = true
        errorMsg = null
        runCatching { vm.fetchOAOrgRoot() }
            .onSuccess { (name, _, list) ->
                levelStack = listOf(name to list)
                members = null
                selectedDeptName = null
                activeDeptId = null
            }
            .onFailure { errorMsg = it.message ?: "加载组织结构失败" }
        loading = false
        refreshing = false
    }

    LaunchedEffect(Unit) { loadRoot(false) }

    val currentTitle = selectedDeptName ?: levelStack.lastOrNull()?.first ?: "组织结构"
    val currentNodes = levelStack.lastOrNull()?.second ?: emptyList()

    Scaffold(
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        topBar = {
            TopAppBar(
                title = { Text(currentTitle, maxLines = 1, overflow = TextOverflow.Ellipsis) },
                navigationIcon = {
                    IconButton(onClick = ::handleBack) {
                        Icon(Icons.AutoMirrored.Rounded.ArrowBack, contentDescription = "返回")
                    }
                }
            )
        }
    ) { padding ->
        PullToRefreshBox(
            isRefreshing = refreshing,
            onRefresh = {
                scope.launch {
                    val deptId = activeDeptId
                    if (members != null && deptId != null) {
                        refreshing = true
                        runCatching { vm.fetchOADeptMembers(deptId) }
                            .onSuccess { members = it }
                            .onFailure { errorMsg = it.message }
                        refreshing = false
                    } else {
                        loadRoot(true)
                    }
                }
            },
            modifier = Modifier.fillMaxSize().padding(padding)
        ) {
            when {
                loading -> Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
                errorMsg != null && currentNodes.isEmpty() && members == null -> Column(
                    modifier = Modifier.fillMaxSize().padding(20.dp),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center
                ) {
                    Text(errorMsg ?: "", color = MaterialTheme.colorScheme.error)
                    Spacer(Modifier.height(10.dp))
                    Button(onClick = { scope.launch { loadRoot(false) } }) { Text("重试") }
                }
                members != null -> {
                    val list = members!!
                    if (list.isEmpty()) {
                        LazyColumn(modifier = Modifier.fillMaxSize()) {
                            item {
                                Box(
                                    modifier = Modifier.fillMaxWidth().padding(vertical = 48.dp),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Text("该部门暂无成员", color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                            }
                        }
                    } else {
                        LazyColumn(
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(14.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            items(list, key = { it.id.ifEmpty { "${it.name}_${it.mobile}" } }) { p ->
                                PersonRow(p) { selectedPerson = p }
                            }
                        }
                    }
                }
                else -> {
                    LazyColumn(
                        modifier = Modifier.fillMaxSize(),
                        contentPadding = PaddingValues(14.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp)
                    ) {
                        items(currentNodes, key = { "${it.isDepartment}_${it.id}" }) { node ->
                            OutlinedCard(
                                onClick = {
                                    scope.launch {
                                        loading = true
                                        errorMsg = null
                                        runCatching {
                                            if (node.isDepartment) {
                                                val list = vm.fetchOADeptMembers(node.id)
                                                members = list
                                                selectedDeptName = "${node.name} (${list.size})"
                                                activeDeptId = node.id
                                            } else {
                                                val sub = vm.fetchOASubCompanyDepts(node.id)
                                                if (sub.isNotEmpty()) {
                                                    levelStack = levelStack + (node.name to sub)
                                                } else {
                                                    val list = vm.fetchOADeptMembers(node.id)
                                                    members = list
                                                    selectedDeptName = "${node.name} (${list.size})"
                                                    activeDeptId = node.id
                                                }
                                            }
                                        }.onFailure { e ->
                                            errorMsg = e.message ?: "加载部门失败"
                                        }
                                        loading = false
                                    }
                                },
                                shape = RoundedCornerShape(14.dp),
                                modifier = Modifier.fillMaxWidth()
                            ) {
                                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                                    Icon(
                                        if (node.isDepartment) Icons.Rounded.Groups else Icons.Rounded.FolderOpen,
                                        null,
                                        tint = MaterialTheme.colorScheme.primary
                                    )
                                    Spacer(Modifier.width(10.dp))
                                    Text(node.name, modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                                    Icon(Icons.Rounded.ChevronRight, null)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    if (selectedPerson != null) {
        PersonDetailDialog(
            p = selectedPerson!!,
            onStartChat = {
                val p = selectedPerson!!
                selectedPerson = null
                onOpenChat(vm.openOrCreateIMConversation(p))
            },
            onDismiss = { selectedPerson = null }
        )
    }
}

@Composable
private fun OAMessagesTab(oaState: OAUiState, onOpenTodo: () -> Unit) {
    LazyColumn(contentPadding = PaddingValues(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        item {
            OutlinedCard(onClick = onOpenTodo, shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.PendingActions, null, tint = Color(0xFFF57C00))
                    Spacer(Modifier.width(10.dp))
                    Text("待办事宜 (${oaState.flowCounts["1"] ?: 0})", fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Icon(Icons.Rounded.ChevronRight, null)
                }
            }
        }
        items(oaState.msgGroups) { grp ->
            OutlinedCard(shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                    Icon(Icons.Rounded.MailOutline, null, tint = MaterialTheme.colorScheme.primary)
                    Spacer(Modifier.width(10.dp))
                    Text(grp.title, modifier = Modifier.weight(1f))
                    if (grp.count > 0) Badge { Text("${grp.count}") }
                }
            }
        }
    }
}

private object OAContactAvatarLoader {
    private val cache = LruCache<String, Bitmap>(180)
    private val failed = Collections.synchronizedSet(mutableSetOf<String>())
    private val semaphore = Semaphore(6)

    private fun normalize(rawPath: String): String? {
        val trimmed = rawPath.trim()
        if (trimmed.isEmpty() || trimmed.contains("icon_m_wev8") || trimmed.contains("icon_w_wev8")) {
            return null
        }
        return trimmed
    }

    fun cached(rawPath: String): Bitmap? {
        val key = normalize(rawPath) ?: return null
        return cache.get(key)
    }

    suspend fun load(rawPath: String): Bitmap? {
        val key = normalize(rawPath) ?: return null
        cache.get(key)?.let { return it }
        if (failed.contains(key)) return null
        return withContext(Dispatchers.IO) {
            semaphore.withPermit {
                cache.get(key)?.let { return@withPermit it }
                if (failed.contains(key)) return@withPermit null
                val bytes = OANet.getOABytes(key)
                if (bytes == null || bytes.isEmpty()) {
                    failed.add(key)
                    return@withPermit null
                }
                val bmp = runCatching {
                    val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                    BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                    if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return@runCatching null
                    var sample = 1
                    while (bounds.outWidth / sample > 240 || bounds.outHeight / sample > 240) {
                        sample *= 2
                    }
                    BitmapFactory.decodeByteArray(
                        bytes,
                        0,
                        bytes.size,
                        BitmapFactory.Options().apply { inSampleSize = sample }
                    )
                }.getOrNull()
                if (bmp != null) {
                    cache.put(key, bmp)
                } else {
                    failed.add(key)
                }
                bmp
            }
        }
    }
}

@Composable
private fun OAContactAvatar(person: OAContactPerson, size: Dp = 42.dp) {
    val path = person.avatarPath
    var bitmap by remember(path) { mutableStateOf(OAContactAvatarLoader.cached(path)) }
    LaunchedEffect(path) {
        if (bitmap == null && path.isNotBlank()) {
            bitmap = OAContactAvatarLoader.load(path)
        }
    }
    Surface(
        modifier = Modifier.size(size),
        shape = CircleShape,
        color = MaterialTheme.colorScheme.primaryContainer
    ) {
        val bmp = bitmap
        if (bmp != null) {
            Image(
                bitmap = bmp.asImageBitmap(),
                contentDescription = person.name,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().clip(CircleShape)
            )
        } else {
            Box(contentAlignment = Alignment.Center) {
                val initials = person.shortName.ifEmpty { person.name.takeLast(2) }.ifEmpty { "人" }
                Text(
                    initials,
                    style = MaterialTheme.typography.labelLarge,
                    fontWeight = FontWeight.Bold,
                    color = MaterialTheme.colorScheme.primary,
                    maxLines = 1
                )
            }
        }
    }
}

@Composable
private fun PersonRow(p: OAContactPerson, onClick: () -> Unit) {
    OutlinedCard(onClick = onClick, shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier.padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            OAContactAvatar(person = p, size = 42.dp)
            Column(modifier = Modifier.weight(1f)) {
                Text(p.name, fontWeight = FontWeight.SemiBold, maxLines = 1, overflow = TextOverflow.Ellipsis)
                val meta = listOf(p.department, p.jobTitle).filter { it.isNotEmpty() }.joinToString(" · ")
                if (meta.isNotEmpty()) {
                    Text(meta, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
            if (p.mobile.isNotEmpty()) {
                Text(p.mobile, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary, maxLines = 1, softWrap = false)
            }
        }
    }
}

@Composable
internal fun PersonDetailDialog(
    p: OAContactPerson,
    onStartChat: () -> Unit = {},
    showChatButton: Boolean = true,
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(12.dp)
            ) {
                OAContactAvatar(person = p, size = 46.dp)
                Text(p.name, fontWeight = FontWeight.Bold, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        },
        text = {
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (p.subCompany.isNotEmpty()) Text("分部：${p.subCompany}")
                if (p.department.isNotEmpty()) Text("部门：${p.department}")
                if (p.jobTitle.isNotEmpty()) Text("岗位：${p.jobTitle}")
                if (p.workcode.isNotEmpty()) Text("工号：${p.workcode}")
                if (p.mobile.isNotEmpty()) Text("手机：${p.mobile}")
                if (p.email.isNotEmpty()) Text("邮箱：${p.email}")
            }
        },
        confirmButton = {
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                if (showChatButton) {
                    TextButton(onClick = onStartChat) { Text("OA 私信") }
                }
                if (p.mobile.isNotEmpty()) {
                    TextButton(onClick = {
                        runCatching {
                            context.startActivity(Intent(Intent.ACTION_DIAL, Uri.parse("tel:${p.mobile}")))
                        }
                    }) { Text("拨号") }
                }
            }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("关闭") } }
    )
}

private fun oaEntryIcon(id: String): ImageVector = when (id) {
    "doing" -> Icons.Rounded.PendingActions
    "done" -> Icons.Rounded.Verified
    "mine" -> Icons.Rounded.PersonPin
    "complete" -> Icons.Rounded.CheckCircle
    "copy" -> Icons.Rounded.ForwardToInbox
    "createWf" -> Icons.Rounded.AddCircle
    "proxy" -> Icons.Rounded.AltRoute
    "supervise" -> Icons.Rounded.NotificationImportant
    "wfCenter" -> Icons.Rounded.AccountTree
    "news" -> Icons.Rounded.Newspaper
    "docs" -> Icons.Rounded.Description
    "drive" -> Icons.Rounded.Cloud
    "createDoc" -> Icons.Rounded.NoteAdd
    "sysDoc" -> Icons.Rounded.Folder
    "cowork" -> Icons.Rounded.Forum
    "email" -> Icons.Rounded.Email
    "schedule" -> Icons.Rounded.CalendarToday
    else -> Icons.Rounded.Groups
}
