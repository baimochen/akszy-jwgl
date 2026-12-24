package com.akszy.jwgl

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.viewmodel.compose.viewModel
import com.akszy.jwgl.data.*
import com.akszy.jwgl.network.OAChatConversation
import com.akszy.jwgl.service.NotificationHelper
import com.akszy.jwgl.ui.academic.GenericAcademicScreen
import com.akszy.jwgl.ui.academic.SettingsScreen
import com.akszy.jwgl.ui.components.WebFallbackScreen
import com.akszy.jwgl.ui.home.HomeScreen
import com.akszy.jwgl.ui.hub.ModulesHubScreen
import com.akszy.jwgl.ui.login.LoginScreen
import com.akszy.jwgl.ui.lookup.LookupScreen
import com.akszy.jwgl.ui.oa.OAChatTabScreen
import com.akszy.jwgl.ui.oa.OAChatThreadScreen
import com.akszy.jwgl.ui.oa.OAHubScreen
import com.akszy.jwgl.ui.oa.OAModuleDetailScreen
import com.akszy.jwgl.ui.theme.AkszyTheme
import com.akszy.jwgl.ui.timetable.TimetableScreen
import com.akszy.jwgl.ui.xg.XGHubScreen
import com.akszy.jwgl.viewmodel.AuthPhase
import com.akszy.jwgl.viewmodel.MainViewModel

sealed interface AppOverlayRoute {
    data class Academic(val title: String, val path: String) : AppOverlayRoute
    data class WebPage(val title: String, val url: String) : AppOverlayRoute
    data class Lookup(val kind: LookupKind, val initialName: String = "", val autoQuery: Boolean = false) : AppOverlayRoute
    data class OAChat(val conv: OAChatConversation) : AppOverlayRoute
    data class OA(val dest: OADestination) : AppOverlayRoute
    data class OAEntry(val entry: OAWorkbenchEntry) : AppOverlayRoute
    data class XG(val dest: XGDestination) : AppOverlayRoute
    data class XGApp(val title: String, val route: String) : AppOverlayRoute
}

class MainActivity : ComponentActivity() {
    companion object {
        const val EXTRA_OPEN_TAB = "extra_open_tab"
        const val EXTRA_CHAT_PEER_ID = "extra_chat_peer_id"
    }

    private var intentLaunchTab by mutableIntStateOf(0)
    private var intentChatPeerId by mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        handleIntent(intent)
        enableEdgeToEdge()
        setContent {
            AkszyTheme {
                AkszyAppRoot(
                    requestedTab = intentLaunchTab,
                    requestedChatPeerId = intentChatPeerId,
                    onConsumedIntent = {
                        intentLaunchTab = 0
                        intentChatPeerId = null
                    }
                )
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handleIntent(intent)
    }

    private fun handleIntent(intent: Intent?) {
        if (intent == null) return
        val tab = intent.getIntExtra(EXTRA_OPEN_TAB, -1)
        if (tab >= 0) intentLaunchTab = tab
        intent.getStringExtra(EXTRA_CHAT_PEER_ID)?.let { intentChatPeerId = it }
    }
}

@Composable
fun AkszyAppRoot(
    requestedTab: Int = 0,
    requestedChatPeerId: String? = null,
    onConsumedIntent: () -> Unit = {},
    vm: MainViewModel = viewModel()
) {
    val context = LocalContext.current
    val auth by vm.auth.collectAsState()
    val menuGroups by vm.menuGroups.collectAsState()
    val home by vm.home.collectAsState()
    val oa by vm.oa.collectAsState()
    val chat by vm.chat.collectAsState()
    val xg by vm.xg.collectAsState()
    val shortcuts by vm.shortcuts.collectAsState()

    val notifLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {}

    when (auth.phase) {
        AuthPhase.BOOTING -> {
            Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                CircularProgressIndicator()
            }
        }
        AuthPhase.LOGIN -> {
            LoginScreen(
                state = auth,
                onUsernameChange = vm::updateUsername,
                onPasswordChange = vm::updatePassword,
                onCaptchaChange = vm::updateCaptchaCode,
                onRememberChange = vm::updateRemember,
                onRefreshCaptcha = vm::refreshCaptcha,
                onLogin = vm::login,
                onFillSaved = vm::fillSavedAccount,
                onForgetSaved = vm::forgetSavedAccount,
                onWebLoginSuccess = vm::adoptWebCookies
            )
        }
        AuthPhase.READY -> {
            var currentTab by remember { mutableIntStateOf(0) }
            var tabBackStack by remember { mutableStateOf<List<Int>>(emptyList()) }
            var chatInitialSegment by remember { mutableIntStateOf(0) }
            var overlayStack by remember { mutableStateOf<List<AppOverlayRoute>>(emptyList()) }
            var lastBackPressMs by remember { mutableLongStateOf(0L) }

            fun selectTab(nextTab: Int) {
                if (nextTab == currentTab) return
                tabBackStack = (tabBackStack.filterNot { it == currentTab } + currentTab).takeLast(6)
                currentTab = nextTab
            }

            fun pushOverlay(route: AppOverlayRoute) {
                overlayStack = overlayStack + route
            }

            fun popOverlay() {
                if (overlayStack.isNotEmpty()) {
                    overlayStack = overlayStack.dropLast(1)
                }
            }

            val lifecycleOwner = LocalLifecycleOwner.current
            DisposableEffect(lifecycleOwner) {
                val obs = LifecycleEventObserver { _, event ->
                    if (event == Lifecycle.Event.ON_RESUME) {
                        vm.handleIMForegroundResume()
                        vm.onForegroundResume()
                    }
                }
                lifecycleOwner.lifecycle.addObserver(obs)
                onDispose { lifecycleOwner.lifecycle.removeObserver(obs) }
            }

            LaunchedEffect(Unit) {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                    !NotificationHelper.hasPostPermission(context)
                ) {
                    notifLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
                }
                vm.ensureIMConnected()
            }

            LaunchedEffect(requestedTab, requestedChatPeerId, chat.conversations) {
                if (requestedTab > 0 || requestedChatPeerId != null) {
                    selectTab(1)
                    requestedChatPeerId?.let { pid ->
                        chat.conversations.firstOrNull { it.id == pid }?.let { conv ->
                            pushOverlay(AppOverlayRoute.OAChat(conv))
                        }
                    }
                    onConsumedIntent()
                }
            }

            fun openShortcut(sc: QuickShortcutItem) {
                when (sc.kind) {
                    ShortcutTargetKind.TIMETABLE -> selectTab(2)
                    ShortcutTargetKind.LOOKUP -> {
                        val kind = runCatching { LookupKind.valueOf(sc.target) }.getOrDefault(LookupKind.TEACHER)
                        pushOverlay(AppOverlayRoute.Lookup(kind))
                    }
                    ShortcutTargetKind.ACADEMIC_PATH -> {
                        if (sc.target.contains("jskb_list")) selectTab(2)
                        else pushOverlay(AppOverlayRoute.Academic(sc.title, sc.target))
                    }
                    ShortcutTargetKind.OA_DEST -> {
                        val dest = runCatching { OADestination.valueOf(sc.target) }.getOrDefault(OADestination.WORKBENCH)
                        when (dest) {
                            OADestination.CHAT -> { chatInitialSegment = 0; selectTab(1) }
                            OADestination.CONTACTS -> { chatInitialSegment = 1; selectTab(1) }
                            else -> pushOverlay(AppOverlayRoute.OA(dest))
                        }
                    }
                    ShortcutTargetKind.OA_ENTRY -> {
                        val entry = OAWorkbenchCatalog.allItems.firstOrNull { it.id == sc.target }
                            ?: OAWorkbenchCatalog.allItems.first()
                        pushOverlay(AppOverlayRoute.OAEntry(entry))
                    }
                    ShortcutTargetKind.XG_DEST -> {
                        val dest = runCatching { XGDestination.valueOf(sc.target) }.getOrDefault(XGDestination.HOME)
                        pushOverlay(AppOverlayRoute.XG(dest))
                    }
                    ShortcutTargetKind.XG_APP -> {
                        val parts = sc.target.split("|", limit = 2)
                        val title = parts.getOrNull(0)?.ifEmpty { sc.title } ?: sc.title
                        val route = parts.getOrNull(1) ?: "#/index"
                        pushOverlay(AppOverlayRoute.XGApp(title, route))
                    }
                }
            }

            BackHandler(enabled = true) {
                when {
                    overlayStack.isNotEmpty() -> popOverlay()
                    tabBackStack.isNotEmpty() -> {
                        val prev = tabBackStack.last()
                        tabBackStack = tabBackStack.dropLast(1)
                        currentTab = prev
                    }
                    currentTab != 0 -> currentTab = 0
                    else -> {
                        val now = System.currentTimeMillis()
                        if (now - lastBackPressMs < 2000L) {
                            (context as? Activity)?.finish()
                        } else {
                            lastBackPressMs = now
                            Toast.makeText(context, "再按一次退出应用", Toast.LENGTH_SHORT).show()
                        }
                    }
                }
            }

            val topOverlay = overlayStack.lastOrNull()
            if (topOverlay != null) {
                when (val r: AppOverlayRoute = topOverlay) {
                    is AppOverlayRoute.Academic -> GenericAcademicScreen(r.title, r.path) { popOverlay() }
                    is AppOverlayRoute.WebPage -> WebFallbackScreen(r.title, r.url) { popOverlay() }
                    is AppOverlayRoute.Lookup -> LookupScreen(r.kind, r.initialName, r.autoQuery) { popOverlay() }
                    is AppOverlayRoute.OAChat -> OAChatThreadScreen(
                        conversation = r.conv,
                        chat = chat,
                        vm = vm,
                        onOpenTeacherTimetable = { teacherName ->
                            pushOverlay(AppOverlayRoute.Lookup(LookupKind.TEACHER, teacherName, autoQuery = true))
                        },
                        onBack = { popOverlay() }
                    )
                    is AppOverlayRoute.OA -> OAHubScreen(
                        initialDest = r.dest,
                        oaState = oa,
                        vm = vm,
                        onOpenChat = { conv -> pushOverlay(AppOverlayRoute.OAChat(conv)) }
                    ) { popOverlay() }
                    is AppOverlayRoute.OAEntry -> OAModuleDetailScreen(
                        entry = r.entry,
                        vm = vm,
                        onOpenWeb = { url -> pushOverlay(AppOverlayRoute.WebPage(r.entry.title, url)) },
                        onBack = { popOverlay() }
                    )
                    is AppOverlayRoute.XG -> XGHubScreen(initialDest = r.dest, xgState = xg, vm = vm) { popOverlay() }
                    is AppOverlayRoute.XGApp -> XGHubScreen(
                        initialDest = XGDestination.HOME,
                        initialApp = r.title to r.route,
                        xgState = xg,
                        vm = vm
                    ) { popOverlay() }
                }
                return
            }

            // 手机底栏顺序：工作台 · 信息 · 课表 · 教务 · 我的
            // 外层 Scaffold 禁用 contentWindowInsets，避免与各 Tab 内层 TopAppBar 的状态栏 inset 叠加产生超大顶部留白
            Scaffold(
                contentWindowInsets = WindowInsets(0, 0, 0, 0),
                bottomBar = {
                    NavigationBar {
                        NavigationBarItem(
                            selected = currentTab == 0,
                            onClick = { selectTab(0) },
                            icon = { Icon(Icons.Rounded.Home, null) },
                            label = { Text("工作台") }
                        )
                        NavigationBarItem(
                            selected = currentTab == 1,
                            onClick = { selectTab(1) },
                            icon = {
                                BadgedBox(
                                    badge = {
                                        if (chat.totalUnreadCount > 0) Badge { Text("${chat.totalUnreadCount}") }
                                    }
                                ) {
                                    Icon(Icons.Rounded.Forum, null)
                                }
                            },
                            label = { Text("信息") }
                        )
                        NavigationBarItem(
                            selected = currentTab == 2,
                            onClick = { selectTab(2) },
                            icon = { Icon(Icons.Rounded.CalendarMonth, null) },
                            label = { Text("课表") }
                        )
                        NavigationBarItem(
                            selected = currentTab == 3,
                            onClick = { selectTab(3) },
                            icon = { Icon(Icons.Rounded.GridView, null) },
                            label = { Text("教务") }
                        )
                        NavigationBarItem(
                            selected = currentTab == 4,
                            onClick = { selectTab(4) },
                            icon = { Icon(Icons.Rounded.Person, null) },
                            label = { Text("我的") }
                        )
                    }
                }
            ) { padding ->
                Box(modifier = Modifier.fillMaxSize().padding(bottom = padding.calculateBottomPadding())) {
                    when (currentTab) {
                        0 -> HomeScreen(
                            username = auth.activeUsername,
                            home = home,
                            oa = oa,
                            chat = chat,
                            xg = xg,
                            menuGroups = menuGroups,
                            shortcuts = shortcuts,
                            onSaveShortcuts = vm::updateCustomShortcuts,
                            onResetShortcuts = vm::resetCustomShortcuts,
                            onOpenShortcut = ::openShortcut,
                            onRefresh = vm::loadDashboard,
                            onOpenTimetable = { selectTab(2) },
                            onOpenLookup = { k -> pushOverlay(AppOverlayRoute.Lookup(k)) },
                            onOpenAcademicPath = { t, p -> pushOverlay(AppOverlayRoute.Academic(t, p)) },
                            onOpenOA = { d ->
                                when (d) {
                                    OADestination.CHAT -> { chatInitialSegment = 0; selectTab(1) }
                                    OADestination.CONTACTS -> { chatInitialSegment = 1; selectTab(1) }
                                    else -> pushOverlay(AppOverlayRoute.OA(d))
                                }
                            },
                            onOpenOAChat = { conv ->
                                if (conv != null) pushOverlay(AppOverlayRoute.OAChat(conv)) else selectTab(1)
                            },
                            onOpenXG = { d -> pushOverlay(AppOverlayRoute.XG(d)) },
                            onVerifySecretRecall = vm::verifyAndUnlockSecretRecall,
                            onLockSecretRecall = vm::lockSecretRecall
                        )
                        1 -> OAChatTabScreen(
                            chat = chat,
                            oaState = oa,
                            vm = vm,
                            initialSegment = chatInitialSegment,
                            onSegmentConsumed = { chatInitialSegment = 0 },
                            onOpenConversation = { conv -> pushOverlay(AppOverlayRoute.OAChat(conv)) }
                        )
                        2 -> TimetableScreen()
                        3 -> ModulesHubScreen(
                            menuGroups = menuGroups,
                            shortcuts = shortcuts,
                            oaState = oa,
                            xgState = xg,
                            onRefreshMenus = vm::loadMenuNatively,
                            onSaveShortcuts = vm::updateCustomShortcuts,
                            onResetShortcuts = vm::resetCustomShortcuts,
                            onOpenShortcut = ::openShortcut,
                            onOpenAcademicItem = { item ->
                                when {
                                    item.path.contains("jskb_list") -> selectTab(2)
                                    item.path.contains("kbxx_teacher") -> pushOverlay(AppOverlayRoute.Lookup(LookupKind.TEACHER))
                                    item.path.contains("kbxx_xzb") -> pushOverlay(AppOverlayRoute.Lookup(LookupKind.CLASS))
                                    item.path.contains("kbxx_classroom") -> pushOverlay(AppOverlayRoute.Lookup(LookupKind.CLASSROOM))
                                    item.path.contains("kbxx_kc") -> pushOverlay(AppOverlayRoute.Lookup(LookupKind.COURSE))
                                    else -> pushOverlay(AppOverlayRoute.Academic(item.name, item.path))
                                }
                            },
                            onOpenOADest = { d ->
                                when (d) {
                                    OADestination.CHAT -> { chatInitialSegment = 0; selectTab(1) }
                                    OADestination.CONTACTS -> { chatInitialSegment = 1; selectTab(1) }
                                    else -> pushOverlay(AppOverlayRoute.OA(d))
                                }
                            },
                            onOpenOAEntry = { e -> pushOverlay(AppOverlayRoute.OAEntry(e)) },
                            onOpenXGDest = { d -> pushOverlay(AppOverlayRoute.XG(d)) },
                            onOpenXGApp = { title, route -> pushOverlay(AppOverlayRoute.XGApp(title, route)) }
                        )
                        else -> SettingsScreen(auth, vm)
                    }
                }
            }
        }
    }
}
