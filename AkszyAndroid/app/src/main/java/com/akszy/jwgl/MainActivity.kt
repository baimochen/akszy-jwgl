package com.akszy.jwgl

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.*
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.lifecycle.viewmodel.compose.viewModel
import com.akszy.jwgl.data.LookupKind
import com.akszy.jwgl.data.OADestination
import com.akszy.jwgl.data.OAWorkbenchEntry
import com.akszy.jwgl.data.XGDestination
import com.akszy.jwgl.ui.academic.GenericAcademicScreen
import com.akszy.jwgl.ui.academic.SettingsScreen
import com.akszy.jwgl.ui.home.HomeScreen
import com.akszy.jwgl.ui.hub.ModulesHubScreen
import com.akszy.jwgl.ui.login.LoginScreen
import com.akszy.jwgl.ui.lookup.LookupScreen
import com.akszy.jwgl.ui.oa.OAHubScreen
import com.akszy.jwgl.ui.oa.OAModuleDetailScreen
import com.akszy.jwgl.ui.theme.AkszyTheme
import com.akszy.jwgl.ui.timetable.TimetableScreen
import com.akszy.jwgl.ui.xg.XGHubScreen
import com.akszy.jwgl.viewmodel.AuthPhase
import com.akszy.jwgl.viewmodel.MainViewModel

sealed interface AppOverlayRoute {
    data class Academic(val title: String, val path: String) : AppOverlayRoute
    data class OA(val dest: OADestination) : AppOverlayRoute
    data class OAEntry(val entry: OAWorkbenchEntry) : AppOverlayRoute
    data class XG(val dest: XGDestination) : AppOverlayRoute
    data class XGApp(val title: String, val route: String) : AppOverlayRoute
}

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        setContent {
            AkszyTheme {
                AkszyAppRoot()
            }
        }
    }
}

@Composable
fun AkszyAppRoot(vm: MainViewModel = viewModel()) {
    val auth by vm.auth.collectAsState()
    val menuGroups by vm.menuGroups.collectAsState()
    val home by vm.home.collectAsState()
    val oa by vm.oa.collectAsState()
    val xg by vm.xg.collectAsState()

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
            var lookupKind by remember { mutableStateOf(LookupKind.TEACHER) }
            var overlay by remember { mutableStateOf<AppOverlayRoute?>(null) }

            BackHandler(enabled = overlay != null) {
                overlay = null
            }

            if (overlay != null) {
                when (val r = overlay!!) {
                    is AppOverlayRoute.Academic -> GenericAcademicScreen(r.title, r.path) { overlay = null }
                    is AppOverlayRoute.OA -> OAHubScreen(r.dest, oa, vm) { overlay = null }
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
                            icon = { Icon(Icons.Rounded.CalendarMonth, null) },
                            label = { Text("课表") }
                        )
                        NavigationBarItem(
                            selected = currentTab == 2,
                            onClick = { currentTab = 2 },
                            icon = { Icon(Icons.Rounded.Search, null) },
                            label = { Text("查课表") }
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
                            xg = xg,
                            onRefresh = vm::loadDashboard,
                            onOpenTimetable = { currentTab = 1 },
                            onOpenLookup = { k ->
                                lookupKind = k
                                currentTab = 2
                            },
                            onOpenAcademicPath = { t, p -> overlay = AppOverlayRoute.Academic(t, p) },
                            onOpenOA = { d -> overlay = AppOverlayRoute.OA(d) },
                            onOpenXG = { d -> overlay = AppOverlayRoute.XG(d) }
                        )
                        1 -> TimetableScreen()
                        2 -> LookupScreen(lookupKind)
                        3 -> ModulesHubScreen(
                            menuGroups = menuGroups,
                            xgState = xg,
                            onRefreshMenus = vm::loadMenuNatively,
                            onOpenAcademicItem = { item ->
                                if (item.path.contains("jskb_list")) {
                                    currentTab = 1
                                } else {
                                    overlay = AppOverlayRoute.Academic(item.name, item.path)
                                }
                            },
                            onOpenOADest = { d -> overlay = AppOverlayRoute.OA(d) },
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
