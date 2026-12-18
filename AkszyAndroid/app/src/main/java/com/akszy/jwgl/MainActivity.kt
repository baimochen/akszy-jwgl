package com.akszy.jwgl

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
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
    data class Lookup(val kind: LookupKind) : AppOverlayRoute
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
            var chatInitialSegment by remember { mutableIntStateOf(0) }
            var overlay by remember { mutableStateOf<AppOverlayRoute?>(null) }

            val lifecycleOwner = LocalLifecycleOwner.current
            DisposableEffect(lifecycleOwner) {
                val obs = LifecycleEventObserver { _, event ->
                    if (event == Lifecycle.Event.ON_RESUME) {
                        vm.handleIMForegroundResume()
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
                    currentTab = 1
                    requestedChatPeerId?.let { pid ->
                        chat.conversations.firstOrNull { it.id == pid }?.let { conv ->
                            overlay = AppOverlayRoute.OAChat(conv)
                        }
                    }
                    onConsumedIntent()
                }
            }

            fun openShortcut(sc: QuickShortcutItem) {
                when (sc.kind) {
                    ShortcutTargetKind.TIMETABLE -> currentTab = 2
                    ShortcutTargetKind.LOOKUP -> {
                        val kind = runCatching { LookupKind.valueOf(sc.target) }.getOrDefault(LookupKind.TEACHER)
                        overlay = AppOverlayRoute.Lookup(kind)
                    }
                    ShortcutTargetKind.ACADEMIC_PATH -> {
                        if (sc.target.contains("jskb_list")) currentTab = 2
                        else overlay = AppOverlayRoute.Academic(sc.title, sc.target)
                    }
                    ShortcutTargetKind.OA_DEST -> {
                        val dest = runCatching { OADestination.valueOf(sc.target) }.getOrDefault(OADestination.WORKBENCH)
                        when (dest) {
                            OADestination.CHAT -> { chatInitialSegment = 0; currentTab = 1 }
                            OADestination.CONTACTS -> { chatInitialSegment = 1; currentTab = 1 }
                            else -> overlay = AppOverlayRoute.OA(dest)
                        }
                    }
                    ShortcutTargetKind.OA_ENTRY -> {
                        val entry = OAWorkbenchCatalog.allItems.firstOrNull { it.id == sc.target }
                            ?: OAWorkbenchCatalog.allItems.first()
                        overlay = AppOverlayRoute.OAEntry(entry)
                    }
                    ShortcutTargetKind.XG_DEST -> {
                        val dest = runCatching { XGDestination.valueOf(sc.target) }.getOrDefault(XGDestination.HOME)
                        overlay = AppOverlayRoute.XG(dest)
                    }
                    ShortcutTargetKind.XG_APP -> {
                        val parts = sc.target.split("|", limit = 2)
                        val title = parts.getOrNull(0)?.ifEmpty { sc.title } ?: sc.title
                        val route = parts.getOrNull(1) ?: "#/index"
                        overlay = AppOverlayRoute.XGApp(title, route)
                    }
                }
            }

            BackHandler(enabled = overlay != null) {
                overlay = null
            }

            if (overlay != null) {
                when (val r = overlay!!) {
                    is AppOverlayRoute.Academic -> GenericAcademicScreen(r.title, r.path) { overlay = null }
                    is AppOverlayRoute.Lookup -> LookupScreen(r.kind) { overlay = null }
                    is AppOverlayRoute.OAChat -> OAChatThreadScreen(r.conv, chat, vm) { overlay = null }
                    is AppOverlayRoute.OA -> OAHubScreen(
                        initialDest = r.dest,
                        oaState = oa,
                        vm = vm,
                        onOpenChat = { conv -> overlay = AppOverlayRoute.OAChat(conv) }
                    ) { overlay = null }
                    is AppOverlayRoute.OAEntry -> OAModuleDetailScreen(
                        entry = r.entry,
                        vm = vm,
                        onOpenWeb = { url -> overlay = AppOverlayRoute.Academic(r.entry.title, url) },
                        onBack = { overlay = null }
                    )
                    is AppOverlayRoute.XG -> XGHubScreen(initialDest = r.dest, xgState = xg, vm = vm) { overlay = null }
                    is AppOverlayRoute.XGApp -> XGHubScreen(
                        initialDest = XGDestination.HOME,
                        initialApp = r.title to r.route,
                        xgState = xg,
                        vm = vm
                    ) { overlay = null }
                }
                return
            }

            // 手机底栏顺序：工作台 · OA 消息 · 课表 · 教务 · 我的
            Scaffold(
                bottomBar = {
                    NavigationBar {
                        NavigationBarItem(
                            selected = currentTab == 0,
                            onClick = { currentTab = 0 },
                            icon = { Icon(Icons.Rounded.Home, null) },
                            label = { Text("工作台") }
                        )
                        NavigationBarItem(
                            selected = currentTab == 1,
                            onClick = { currentTab = 1 },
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
                            onClick = { currentTab = 2 },
                            icon = { Icon(Icons.Rounded.CalendarMonth, null) },
                            label = { Text("课表") }
                        )
                        NavigationBarItem(
                            selected = currentTab == 3,
                            onClick = { currentTab = 3 },
                            icon = { Icon(Icons.Rounded.GridView, null) },
                            label = { Text("教务") }
                        )
                        NavigationBarItem(
                            selected = currentTab == 4,
                            onClick = { currentTab = 4 },
                            icon = { Icon(Icons.Rounded.Person, null) },
                            label = { Text("我的") }
                        )
                    }
                }
            ) { padding ->
                Box(modifier = Modifier.fillMaxSize().padding(padding)) {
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
                            onOpenTimetable = { currentTab = 2 },
                            onOpenLookup = { k -> overlay = AppOverlayRoute.Lookup(k) },
                            onOpenAcademicPath = { t, p -> overlay = AppOverlayRoute.Academic(t, p) },
                            onOpenOA = { d ->
                                when (d) {
                                    OADestination.CHAT -> { chatInitialSegment = 0; currentTab = 1 }
                                    OADestination.CONTACTS -> { chatInitialSegment = 1; currentTab = 1 }
                                    else -> overlay = AppOverlayRoute.OA(d)
                                }
                            },
                            onOpenOAChat = { conv ->
                                if (conv != null) overlay = AppOverlayRoute.OAChat(conv) else currentTab = 1
                            },
                            onOpenXG = { d -> overlay = AppOverlayRoute.XG(d) },
                            onVerifySecretRecall = vm::verifyAndUnlockSecretRecall,
                            onLockSecretRecall = vm::lockSecretRecall
                        )
                        1 -> OAChatTabScreen(
                            chat = chat,
                            oaState = oa,
                            vm = vm,
                            initialSegment = chatInitialSegment,
                            onSegmentConsumed = { chatInitialSegment = 0 },
                            onOpenConversation = { conv -> overlay = AppOverlayRoute.OAChat(conv) }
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
                                if (item.path.contains("jskb_list")) {
                                    currentTab = 2
                                } else {
                                    overlay = AppOverlayRoute.Academic(item.name, item.path)
                                }
                            },
                            onOpenOADest = { d ->
                                when (d) {
                                    OADestination.CHAT -> { chatInitialSegment = 0; currentTab = 1 }
                                    OADestination.CONTACTS -> { chatInitialSegment = 1; currentTab = 1 }
                                    else -> overlay = AppOverlayRoute.OA(d)
                                }
                            },
                            onOpenOAEntry = { e -> overlay = AppOverlayRoute.OAEntry(e) },
                            onOpenXGDest = { d -> overlay = AppOverlayRoute.XG(d) },
                            onOpenXGApp = { title, route -> overlay = AppOverlayRoute.XGApp(title, route) }
                        )
                        else -> SettingsScreen(auth, vm)
                    }
                }
            }
        }
    }
}
