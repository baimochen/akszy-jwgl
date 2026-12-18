package com.akszy.jwgl.ui.oa

import android.content.Intent
import android.net.Uri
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
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import com.akszy.jwgl.core.FuzzySearch
import com.akszy.jwgl.data.*
import com.akszy.jwgl.network.OAChatConversation
import com.akszy.jwgl.network.OANet
import com.akszy.jwgl.ui.components.WebFallbackScreen
import com.akszy.jwgl.viewmodel.MainViewModel
import com.akszy.jwgl.viewmodel.OAUiState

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
        mutableIntStateOf(
            when (initialDest) {
                OADestination.CONTACTS, OADestination.MY_DEPARTMENT, OADestination.ORG_TREE -> 1
                OADestination.MESSAGES -> 2
                else -> 0
            }
        )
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
                Tab(selected = selectedTab == 1, onClick = { selectedTab = 1 }, text = { Text("通讯录") })
                Tab(selected = selectedTab == 2, onClick = { selectedTab = 2 }, text = { Text("待办通知") })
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
                1 -> OAContactsTab(
                    vm = vm,
                    onOpenMyDept = { contactSubMode = 1 },
                    onOpenOrgTree = { contactSubMode = 2 },
                    onStartChat = { person -> onOpenChat(vm.openOrCreateIMConversation(person)) }
                )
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

@Composable
private fun OAContactsTab(
    vm: MainViewModel,
    onOpenMyDept: () -> Unit,
    onOpenOrgTree: () -> Unit,
    onStartChat: (OAContactPerson) -> Unit
) {
    var query by remember { mutableStateOf("") }
    var people by remember { mutableStateOf<List<OAContactPerson>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var selectedPerson by remember { mutableStateOf<OAContactPerson?>(null) }

    LaunchedEffect(Unit) {
        loading = true
        runCatching { vm.fetchOAContacts("newly") }.onSuccess { people = it }
        loading = false
    }

    val filtered = remember(query, people) {
        if (query.isBlank()) people
        else people.filter { FuzzySearch.matches(query, listOf(it.name, it.department, it.mobile, it.jobTitle)) }
    }

    Column(modifier = Modifier.fillMaxSize().padding(14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            placeholder = { Text("搜索联系人…", maxLines = 1, softWrap = false) },
            leadingIcon = { Icon(Icons.Rounded.Search, null) },
            singleLine = true,
            modifier = Modifier.fillMaxWidth(),
            shape = RoundedCornerShape(14.dp)
        )

        Row(modifier = Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            OutlinedCard(onClick = onOpenMyDept, shape = RoundedCornerShape(14.dp), modifier = Modifier.weight(1f)) {
                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Rounded.Badge, null, tint = MaterialTheme.colorScheme.primary)
                    Text("我的部门", fontWeight = FontWeight.Medium)
                }
            }
            OutlinedCard(onClick = onOpenOrgTree, shape = RoundedCornerShape(14.dp), modifier = Modifier.weight(1f)) {
                Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Icon(Icons.Rounded.AccountTree, null, tint = Color(0xFF00897B))
                    Text("组织结构", fontWeight = FontWeight.Medium)
                }
            }
        }

        if (loading) {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
        } else {
            LazyColumn(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                items(filtered) { p ->
                    PersonRow(p) { selectedPerson = p }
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
private fun OAMyDepartmentScreen(
    oaState: OAUiState,
    vm: MainViewModel,
    onOpenChat: (OAChatConversation) -> Unit = {},
    onBack: () -> Unit
) {
    var members by remember { mutableStateOf<List<OAContactPerson>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }
    var selected by remember { mutableStateOf<OAContactPerson?>(null) }

    LaunchedEffect(Unit) {
        loading = true
        runCatching { vm.fetchOAContacts("branch") }.onSuccess { members = it }
        loading = false
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("${oaState.user.department.ifEmpty { "我的部门" }} (${members.size})") },
                navigationIcon = { IconButton(onClick = onBack) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, null) } }
            )
        }
    ) { padding ->
        if (loading) {
            Box(modifier = Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(padding),
                contentPadding = PaddingValues(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(members) { p -> PersonRow(p) { selected = p } }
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
private fun OAOrgTreeScreen(
    vm: MainViewModel,
    onOpenChat: (OAChatConversation) -> Unit = {},
    onBack: () -> Unit
) {
    var rootName by remember { mutableStateOf("组织结构") }
    var nodes by remember { mutableStateOf<List<OAOrgNode>>(emptyList()) }
    var members by remember { mutableStateOf<List<OAContactPerson>?>(null) }
    var selectedDeptName by remember { mutableStateOf<String?>(null) }
    var loading by remember { mutableStateOf(true) }
    var selectedPerson by remember { mutableStateOf<OAContactPerson?>(null) }

    LaunchedEffect(Unit) {
        loading = true
        runCatching { vm.fetchOAOrgRoot() }.onSuccess { (name, _, list) ->
            rootName = name
            nodes = list
        }
        loading = false
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text(selectedDeptName ?: rootName) },
                navigationIcon = {
                    IconButton(onClick = {
                        if (members != null) {
                            members = null
                            selectedDeptName = null
                        } else {
                            onBack()
                        }
                    }) { Icon(Icons.AutoMirrored.Rounded.ArrowBack, null) }
                }
            )
        }
    ) { padding ->
        if (loading) {
            Box(modifier = Modifier.fillMaxSize().padding(padding), contentAlignment = Alignment.Center) { CircularProgressIndicator() }
        } else if (members != null) {
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(padding),
                contentPadding = PaddingValues(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(members!!) { p -> PersonRow(p) { selectedPerson = p } }
            }
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize().padding(padding),
                contentPadding = PaddingValues(14.dp),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(nodes) { node ->
                    OutlinedCard(
                        onClick = {
                            loading = true
                            selectedDeptName = node.name
                        },
                        shape = RoundedCornerShape(14.dp),
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Row(modifier = Modifier.padding(14.dp), verticalAlignment = Alignment.CenterVertically) {
                            Icon(Icons.Rounded.FolderOpen, null, tint = MaterialTheme.colorScheme.primary)
                            Spacer(Modifier.width(10.dp))
                            Text(node.name, modifier = Modifier.weight(1f), fontWeight = FontWeight.Medium)
                            Icon(Icons.Rounded.ChevronRight, null)
                        }
                    }
                    if (loading && selectedDeptName == node.name) {
                        LaunchedEffect(node.id) {
                            runCatching {
                                if (node.isDepartment) {
                                    members = vm.fetchOADeptMembers(node.id)
                                } else {
                                    val sub = vm.fetchOASubCompanyDepts(node.id)
                                    if (sub.isNotEmpty()) nodes = sub else members = emptyList()
                                }
                            }
                            loading = false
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

@Composable
private fun PersonRow(p: OAContactPerson, onClick: () -> Unit) {
    OutlinedCard(onClick = onClick, shape = RoundedCornerShape(14.dp), modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier.padding(12.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Surface(modifier = Modifier.size(40.dp), shape = CircleShape, color = MaterialTheme.colorScheme.primaryContainer) {
                Box(contentAlignment = Alignment.Center) {
                    Text(p.name.takeLast(2), fontWeight = FontWeight.Bold, color = MaterialTheme.colorScheme.primary)
                }
            }
            Column(modifier = Modifier.weight(1f)) {
                Text(p.name, fontWeight = FontWeight.SemiBold)
                val meta = listOf(p.department, p.jobTitle).filter { it.isNotEmpty() }.joinToString(" · ")
                if (meta.isNotEmpty()) {
                    Text(meta, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            if (p.mobile.isNotEmpty()) {
                Text(p.mobile, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.primary)
            }
        }
    }
}

@Composable
private fun PersonDetailDialog(
    p: OAContactPerson,
    onStartChat: () -> Unit = {},
    onDismiss: () -> Unit
) {
    val context = LocalContext.current
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(p.name, fontWeight = FontWeight.Bold) },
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
                TextButton(onClick = onStartChat) { Text("OA 私信") }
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
