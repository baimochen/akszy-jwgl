package com.akszy.jwgl.viewmodel

import android.app.Application
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import androidx.lifecycle.AndroidViewModel
import java.io.File
import androidx.lifecycle.viewModelScope
import com.akszy.jwgl.core.SessionStorage
import com.akszy.jwgl.data.*
import com.akszy.jwgl.network.*
import com.akszy.jwgl.service.NotificationHelper
import com.akszy.jwgl.service.OAKeepAliveService
import kotlinx.coroutines.async
import kotlinx.coroutines.awaitAll
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.json.JSONArray
import org.json.JSONObject
import java.time.LocalDate
import java.time.temporal.ChronoUnit

enum class AuthPhase { BOOTING, LOGIN, READY }

data class AuthUiState(
    val phase: AuthPhase = AuthPhase.BOOTING,
    val username: String = "",
    val password: String = "",
    val captchaCode: String = "",
    val execution: String = "",
    val captchaBitmap: Bitmap? = null,
    val remember: Boolean = true,
    val busy: Boolean = false,
    val message: String = "",
    val activeUsername: String = "",
    val savedUsernames: List<String> = emptyList()
)

data class HomeUiState(
    val loading: Boolean = false,
    val realName: String = "",
    val termName: String = "",
    val week1: LocalDate? = null,
    val currentWeek: Int? = null,
    val table: KBTable = KBTable(),
    val notices: List<NoticeDisplayItem> = emptyList(),
    val noticeTitle: String = "教务公告",
    val rescheduleCount: Int = 0,
    val pendingReschedules: Int = 0,
    val error: String? = null
)

data class OAUiState(
    val loading: Boolean = false,
    val loaded: Boolean = false,
    val user: OAUserProfile = OAUserProfile(),
    val flowCounts: Map<String, Int> = emptyMap(),
    val msgCount: Int = 0,
    val msgGroups: List<OAMessageGroup> = emptyList(),
    val recentTodos: List<OATableRow> = emptyList(),
    val recentNews: List<OATableRow> = emptyList(),
    val error: String? = null
)

data class XGUiState(
    val loading: Boolean = false,
    val loaded: Boolean = false,
    val user: XGUserProfile = XGUserProfile(),
    val audit: XGAuditCounts = XGAuditCounts(),
    val collects: List<XGAppItem> = emptyList(),
    val recommends: List<XGAppItem> = emptyList(),
    val appCategories: List<XGAppCategory> = emptyList(),
    val colleges: List<XGCollegeContact> = emptyList(),
    val studentStats: XGStudentStats = XGStudentStats(),
    val msgBadgeCount: Int = 0,
    val notices: List<XGRecordItem> = emptyList(),
    val reminds: List<XGRecordItem> = emptyList(),
    val error: String? = null
)

class MainViewModel(application: Application) : AndroidViewModel(application) {
    private var casClient = CASClient()

    private val _auth = MutableStateFlow(AuthUiState())
    val auth: StateFlow<AuthUiState> = _auth.asStateFlow()

    private val _menuGroups = MutableStateFlow<List<MenuGroup>>(emptyList())
    val menuGroups: StateFlow<List<MenuGroup>> = _menuGroups.asStateFlow()

    private val _home = MutableStateFlow(HomeUiState())
    val home: StateFlow<HomeUiState> = _home.asStateFlow()

    private val _oa = MutableStateFlow(OAUiState())
    val oa: StateFlow<OAUiState> = _oa.asStateFlow()

    private val _xg = MutableStateFlow(XGUiState())
    val xg: StateFlow<XGUiState> = _xg.asStateFlow()

    private val _shortcuts = MutableStateFlow<List<QuickShortcutItem>>(QuickShortcutCatalog.defaults)
    val shortcuts: StateFlow<List<QuickShortcutItem>> = _shortcuts.asStateFlow()

    val chat: StateFlow<OAChatUiState> = OAIMClient.state

    private val _keepAliveEnabled = MutableStateFlow(true)
    val keepAliveEnabled: StateFlow<Boolean> = _keepAliveEnabled.asStateFlow()

    init {
        SessionStorage.init(application)
        NotificationHelper.ensureChannels(application)
        _keepAliveEnabled.value = SessionStorage.loadKeepAliveEnabled()
        OAIMClient.setSendReadReceipts(SessionStorage.loadSendReadReceipts())
        loadCustomShortcuts()
        boot()
    }

    fun setSendReadReceipts(enabled: Boolean) {
        SessionStorage.saveSendReadReceipts(enabled)
        OAIMClient.setSendReadReceipts(enabled)
    }

    fun enterIMConversation(conversation: OAChatConversation) {
        OAIMClient.enterConversation(conversation)
    }

    fun leaveIMConversation(peerId: String) {
        OAIMClient.leaveConversation(peerId)
    }

    fun setKeepAliveEnabled(enabled: Boolean) {
        _keepAliveEnabled.value = enabled
        SessionStorage.saveKeepAliveEnabled(enabled)
        if (enabled && _auth.value.phase == AuthPhase.READY) {
            runCatching { OAKeepAliveService.start(getApplication()) }
        } else {
            runCatching { OAKeepAliveService.stop(getApplication()) }
        }
    }

    fun ensureIMConnected() {
        viewModelScope.launch {
            OAIMClient.ensureConnectedAndRefresh(getApplication())
            if (_keepAliveEnabled.value && _auth.value.phase == AuthPhase.READY) {
                runCatching { OAKeepAliveService.start(getApplication()) }
            }
        }
    }

    fun handleIMForegroundResume() {
        viewModelScope.launch {
            OAIMClient.handleForegroundResume(getApplication())
        }
    }

    fun refreshIMConversations() {
        viewModelScope.launch {
            OAIMClient.ensureConnectedAndRefresh(getApplication())
        }
    }

    fun loadIMHistory(conversation: OAChatConversation) {
        viewModelScope.launch {
            OAIMClient.loadHistory(conversation)
        }
    }

    fun openOrCreateIMConversation(person: OAContactPerson): OAChatConversation =
        OAIMClient.openOrCreateConversation(person)

    fun sendIMText(conversation: OAChatConversation, text: String, replyToMsgId: String? = null) {
        viewModelScope.launch {
            OAIMClient.sendTextMessage(conversation, text, replyToMsgId)
        }
    }

    fun withdrawIMMessage(conversation: OAChatConversation, msg: OAChatMessage) {
        viewModelScope.launch {
            OAIMClient.withdrawMessage(msg, conversation)
        }
    }

    fun deleteIMMessage(conversation: OAChatConversation, msg: OAChatMessage) {
        viewModelScope.launch {
            OAIMClient.deleteMessage(msg, conversation)
        }
    }

    fun clearIMError() {
        OAIMClient.clearError()
    }

    fun verifyAndUnlockSecretRecall(input: String): Boolean {
        val candidates = listOf(
            _auth.value.activeUsername,
            _auth.value.username,
            _oa.value.user.loginId,
            chat.value.myEmpProfile?.workCode.orEmpty()
        ).filter { it.isNotBlank() && it != "网页登录" }
        return OAIMClient.verifyAndUnlockSecretRecall(input, candidates)
    }

    fun lockSecretRecall() {
        OAIMClient.lockSecretRecall()
    }

    fun toggleIMAutoWithdraw(peerId: String) {
        OAIMClient.toggleAutoWithdraw(peerId)
    }

    suspend fun fetchOAContactDetail(
        userId: String,
        fallbackTitle: String = "",
        fallbackPosition: String = ""
    ): OAContactPerson = OAIMClient.fetchContactDetail(userId, fallbackTitle, fallbackPosition)

    fun sendIMImage(conversation: OAChatConversation, uri: Uri) {
        viewModelScope.launch {
            OAIMClient.sendImageUri(getApplication(), conversation, uri)
        }
    }

    fun sendIMFile(conversation: OAChatConversation, uri: Uri) {
        viewModelScope.launch {
            OAIMClient.sendFileUri(getApplication(), conversation, uri)
        }
    }

    fun sendIMVoice(conversation: OAChatConversation, file: File, durationSec: Int) {
        viewModelScope.launch {
            OAIMClient.sendVoiceFile(conversation, file, durationSec)
        }
    }

    fun sendIMShake(conversation: OAChatConversation) {
        viewModelScope.launch {
            OAIMClient.sendShakeMessage(conversation)
        }
    }

    fun togglePlayIMVoice(msg: OAChatMessage, groupId: String? = null) {
        OAIMClient.togglePlayVoice(getApplication(), msg, groupId)
    }

    fun stopIMVoice() {
        OAIMClient.stopVoicePlayback()
    }

    suspend fun loadIMImageBytes(msg: OAChatMessage, fullResolution: Boolean, groupId: String? = null): ByteArray? =
        OAIMClient.loadImageBytes(getApplication(), msg, fullResolution, groupId)

    suspend fun downloadIMMedia(mediaId: String, groupId: String? = null, fileName: String? = null): File =
        OAIMClient.downloadMediaFile(getApplication(), mediaId, groupId, fileName)

    suspend fun fetchMyOAProfileDetail(): OAEmpUserDetail? =
        runCatching { OAIMClient.fetchMyProfileDetail() }.getOrNull()

    suspend fun fetchMyOAProfileDetailResult(): Result<OAEmpUserDetail> =
        runCatching { OAIMClient.fetchMyProfileDetail() }

    suspend fun saveMyOAProfileAndStatus(
        name: String? = null,
        gender: Int? = null,
        email: String? = null,
        mobile: String? = null,
        telephone: String? = null,
        otherphone: String? = null,
        nickName: String? = null,
        workStatusText: String = "",
        workStatusIcon: String = "",
        newAvatarUri: Uri? = null,
        saveProfile: Boolean = false,
        saveStatus: Boolean = false
    ): Result<Unit> = kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.IO) {
        val errors = mutableListOf<String>()
        var anySaved = false

        if (saveProfile) {
            if (name != null && name.isBlank()) {
                errors.add("姓名不能为空")
            } else {
                val avatarResult = runCatching {
                    newAvatarUri?.let { uri ->
                        val raw = getApplication<Application>().contentResolver.openInputStream(uri)?.use { it.readBytes() }
                        if (raw != null && raw.isNotEmpty()) {
                            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                            BitmapFactory.decodeByteArray(raw, 0, raw.size, bounds)
                            var sample = 1
                            while (bounds.outWidth / sample > 800 || bounds.outHeight / sample > 800) sample *= 2
                            val bmp = BitmapFactory.decodeByteArray(raw, 0, raw.size, BitmapFactory.Options().apply { inSampleSize = sample })
                            if (bmp != null) {
                                val scale = minOf(1.0f, 400f / maxOf(bmp.width, bmp.height).toFloat())
                                val tw = maxOf(1, (bmp.width * scale).toInt())
                                val th = maxOf(1, (bmp.height * scale).toInt())
                                val scaled = if (tw != bmp.width || th != bmp.height) Bitmap.createScaledBitmap(bmp, tw, th, true) else bmp
                                val baos = java.io.ByteArrayOutputStream()
                                scaled.compress(Bitmap.CompressFormat.JPEG, 80, baos)
                                if (scaled !== bmp) scaled.recycle()
                                bmp.recycle()
                                baos.toByteArray()
                            } else raw
                        } else null
                    }
                }
                runCatching {
                    val bytes = avatarResult.getOrThrow()
                    OAIMClient.updateMyProfile(name, gender, email, mobile, telephone, otherphone, nickName, bytes)
                    anySaved = true
                }.onFailure { err ->
                    errors.add("资料保存失败：${err.message ?: "未知错误"}")
                }
            }
        }
        if (saveStatus) {
            runCatching {
                OAIMClient.updateMyWorkStatus(workStatusText, workStatusIcon)
                anySaved = true
            }.onFailure { err ->
                errors.add("状态保存失败：${err.message ?: "未知错误"}")
            }
        }
        if (errors.isEmpty()) {
            Result.success(Unit)
        } else {
            val prefix = if (anySaved) "部分保存成功；" else ""
            Result.failure(IllegalStateException(prefix + errors.joinToString("；")))
        }
    }

    suspend fun loadEMPMediaBytes(mediaId: String): ByteArray? =
        OAIMClient.loadEMPMediaBytes(getApplication(), mediaId)

    private fun loadCustomShortcuts() {
        val raw = SessionStorage.loadCustomShortcutsJson()
        if (raw == null) {
            _shortcuts.value = QuickShortcutCatalog.defaults
            return
        }
        val arr = runCatching { JSONArray(raw) }.getOrNull() ?: return
        val parsed = (0 until arr.length()).mapNotNull { i ->
            arr.optJSONObject(i)?.let { QuickShortcutItem.fromJson(it) }
        }
        _shortcuts.value = parsed
    }

    fun updateCustomShortcuts(list: List<QuickShortcutItem>) {
        _shortcuts.value = list
        val arr = JSONArray()
        list.forEach { arr.put(it.toJson()) }
        SessionStorage.saveCustomShortcutsJson(arr.toString())
    }

    fun resetCustomShortcuts() {
        _shortcuts.value = QuickShortcutCatalog.defaults
        SessionStorage.saveCustomShortcutsJson(null)
    }

    @Volatile
    private var lastKeepAliveMs: Long = 0L

    private fun enterReady(active: String, savedUsers: List<String>, client: CASClient) {
        casClient = client
        activateUser(active)
        lastKeepAliveMs = System.currentTimeMillis()
        _auth.update {
            it.copy(
                phase = AuthPhase.READY,
                username = active,
                activeUsername = active,
                savedUsernames = savedUsers
            )
        }
        loadDashboard()
        loadMenuNatively()
    }

    private fun boot() {
        viewModelScope.launch {
            val savedUsers = SessionStorage.savedUsernames()
            val active = SessionStorage.activeUsername.ifEmpty { savedUsers.firstOrNull() ?: "" }
            val cached = SessionStorage.loadJwglCookies(active.takeIf { it.isNotEmpty() })
            if (cached.isNotEmpty()) {
                val client = CASClient(cached)
                when (client.checkSessionStatus()) {
                    CASClient.SessionStatus.VALID -> {
                        enterReady(active, savedUsers, client)
                        return@launch
                    }
                    CASClient.SessionStatus.EXPIRED -> {
                        if (active.isNotEmpty()) SessionStorage.activeUsername = active
                        AcademicNet.reloadForActiveAccount()
                        if (AcademicNet.renewFromTGC()) {
                            val refreshed = SessionStorage.loadJwglCookies(active.takeIf { it.isNotEmpty() })
                            enterReady(active, savedUsers, CASClient(refreshed))
                            return@launch
                        }
                    }
                    CASClient.SessionStatus.NETWORK_ERROR -> {
                        // 断网/弱网/临时超时不踢回登录页，先离线进入保留上下文
                        enterReady(active, savedUsers, client)
                        return@launch
                    }
                }
            }
            _auth.update {
                it.copy(
                    phase = AuthPhase.LOGIN,
                    username = active,
                    savedUsernames = savedUsers
                )
            }
            refreshCaptcha()
        }
    }

    /** 前台滑动保活：距上次校验超过 10 分钟时静默检测并在失效时用 TGC 续期 */
    fun onForegroundResume() {
        if (_auth.value.phase != AuthPhase.READY) return
        val now = System.currentTimeMillis()
        if (now - lastKeepAliveMs < 10 * 60 * 1000L) return
        lastKeepAliveMs = now
        viewModelScope.launch {
            val active = _auth.value.activeUsername
            val cached = SessionStorage.loadJwglCookies(active.takeIf { it.isNotEmpty() })
            if (cached.isEmpty()) return@launch
            val status = CASClient(cached).checkSessionStatus()
            if (status == CASClient.SessionStatus.EXPIRED) {
                AcademicNet.reloadForActiveAccount()
                if (AcademicNet.renewFromTGC()) {
                    val refreshed = SessionStorage.loadJwglCookies(active.takeIf { it.isNotEmpty() })
                    casClient = CASClient(refreshed)
                }
            }
        }
    }

    fun updateUsername(v: String) = _auth.update { it.copy(username = v) }
    fun updatePassword(v: String) = _auth.update { it.copy(password = v) }
    fun updateCaptchaCode(v: String) = _auth.update { it.copy(captchaCode = v) }
    fun updateRemember(v: Boolean) = _auth.update { it.copy(remember = v) }

    fun refreshCaptcha(clearMessage: Boolean = true) {
        viewModelScope.launch {
            casClient = CASClient()
            _auth.update {
                it.copy(
                    captchaBitmap = null,
                    captchaCode = "",
                    message = if (clearMessage) "" else it.message
                )
            }
            runCatching { casClient.loadLoginPage() }
                .onSuccess { page ->
                    val bmp = BitmapFactory.decodeByteArray(page.captcha, 0, page.captcha.size)
                    _auth.update { it.copy(execution = page.execution, captchaBitmap = bmp) }
                }
                .onFailure { e ->
                    _auth.update { it.copy(message = "验证码加载失败：${e.message}") }
                }
        }
    }

    fun login() {
        val state = _auth.value
        if (state.busy) return
        val u = state.username.trim()
        val p = state.password.trim('\r', '\n')
        val c = state.captchaCode.trim()
        if (u.isEmpty() || p.isEmpty() || c.isEmpty()) {
            _auth.update { it.copy(message = "学号、密码、验证码都要填") }
            return
        }
        viewModelScope.launch {
            _auth.update { it.copy(busy = true, message = "正在登录…") }
            runCatching {
                casClient.submit(u, p, c, state.execution)
            }.onSuccess { res ->
                SessionStorage.saveJwglCookies(res.cookies, u)
                SessionStorage.rememberUsername(u)
                if (state.remember) SessionStorage.savePassword(p, u) else SessionStorage.deletePassword(u)
                activateUser(u)
                _auth.update {
                    it.copy(
                        phase = AuthPhase.READY,
                        busy = false,
                        message = "",
                        captchaCode = "",
                        activeUsername = u,
                        savedUsernames = SessionStorage.savedUsernames()
                    )
                }
                loadDashboard()
                loadMenuNatively()
            }.onFailure { err ->
                val cleanMsg = err.message?.takeIf { it.isNotBlank() }
                    ?: "登录失败：账号、密码或验证码有误，请核对后重试"
                _auth.update {
                    it.copy(
                        busy = false,
                        captchaCode = "",
                        message = cleanMsg
                    )
                }
                refreshCaptcha(clearMessage = false)
            }
        }
    }

    fun adoptWebCookies(cookies: Map<String, String>) {
        val u = _auth.value.username.trim().ifEmpty { "网页登录" }
        SessionStorage.saveJwglCookies(cookies, u)
        SessionStorage.rememberUsername(u)
        casClient = CASClient(cookies)
        activateUser(u)
        _auth.update {
            it.copy(
                phase = AuthPhase.READY,
                message = "",
                activeUsername = u,
                savedUsernames = SessionStorage.savedUsernames()
            )
        }
        loadDashboard()
        loadMenuNatively()
    }

    fun fillSavedAccount(username: String) {
        val pwd = SessionStorage.loadPassword(username) ?: ""
        _auth.update {
            it.copy(
                username = username,
                password = pwd,
                message = if (pwd.isNotEmpty()) "已填充 $username 的账号密码，请输入验证码" else "已填入账号，请填写密码"
            )
        }
    }

    fun forgetSavedAccount(username: String) {
        SessionStorage.forgetUsername(username)
        _auth.update { it.copy(savedUsernames = SessionStorage.savedUsernames()) }
    }

    fun switchAccount(target: String, onNeedsLogin: () -> Unit = {}) {
        viewModelScope.launch {
            val cached = SessionStorage.loadJwglCookies(target)
            if (cached.isNotEmpty()) {
                val c = CASClient(cached)
                val status = c.checkSessionStatus()
                if (status == CASClient.SessionStatus.NETWORK_ERROR) {
                    _auth.update { it.copy(message = "网络暂不可用，无法验证目标账号") }
                    return@launch
                }
                var finalCookies: Map<String, String>? = if (status == CASClient.SessionStatus.VALID) cached else null
                if (status == CASClient.SessionStatus.EXPIRED) {
                    // 先使用目标账号的独立 Cookie 判断是否可用，再切换活跃账号
                    val oldActive = SessionStorage.activeUsername
                    val oldCookies = SessionStorage.loadJwglCookies(oldActive.takeIf { it.isNotEmpty() })
                    SessionStorage.saveJwglCookies(cached, target)
                    SessionStorage.activeUsername = target
                    AcademicNet.reloadForActiveAccount()
                    if (AcademicNet.renewFromTGC()) {
                        finalCookies = SessionStorage.loadJwglCookies(target)
                    } else {
                        SessionStorage.activeUsername = oldActive
                        if (oldCookies.isNotEmpty()) SessionStorage.saveJwglCookies(oldCookies, oldActive.takeIf { it.isNotEmpty() })
                        AcademicNet.reloadForActiveAccount()
                    }
                }
                if (finalCookies != null) {
                    casClient = CASClient(finalCookies)
                    SessionStorage.saveJwglCookies(finalCookies, target)
                    OAIMClient.reset(clearPersistedEmp = false)
                    com.akszy.jwgl.core.SafetyLock.setUnlocked(false)
                    runCatching { com.akszy.jwgl.ui.components.clearWebViewCookies() }
                    activateUser(target)
                    lastKeepAliveMs = System.currentTimeMillis()
                    _auth.update { it.copy(username = target, activeUsername = target) }
                    loadDashboard()
                    loadMenuNatively()
                    return@launch
                }
            }
            logout(keepAccountCookies = true)
            _auth.update { it.copy(username = target) }
            onNeedsLogin()
        }
    }

    fun logout(keepAccountCookies: Boolean = false) {
        val active = _auth.value.activeUsername
        SessionStorage.clearActiveSessionOnly()
        if (!keepAccountCookies && active.isNotEmpty()) {
            SessionStorage.clearAllAccountFiles(active)
        }
        casClient = CASClient()
        OAIMClient.reset(clearPersistedEmp = !keepAccountCookies)
        com.akszy.jwgl.core.SafetyLock.setUnlocked(false)
        runCatching { com.akszy.jwgl.ui.components.clearWebViewCookies() }
        runCatching { OAKeepAliveService.stop(getApplication()) }
        activateUser("")
        _menuGroups.value = emptyList()
        _home.value = HomeUiState()
        _auth.update {
            it.copy(
                phase = AuthPhase.LOGIN,
                password = "",
                captchaCode = "",
                captchaBitmap = null,
                execution = "",
                message = "",
                activeUsername = ""
            )
        }
        refreshCaptcha()
    }

    private fun activateUser(username: String) {
        SessionStorage.activeUsername = username
        AcademicNet.reloadForActiveAccount()
        OANet.reloadForActiveAccount()
        XGNet.reloadForActiveAccount()
        _oa.value = OAUiState()
        _xg.value = XGUiState()
    }

    fun loadMenuNatively() {
        viewModelScope.launch {
            runCatching {
                val html = AcademicNet.get("/jsxsd/")
                AcademicMenuReorganizer.parseMenu(html)
            }.onSuccess { groups ->
                if (groups.isNotEmpty()) _menuGroups.value = groups
            }
        }
    }

    fun loadDashboard() {
        viewModelScope.launch {
            _home.update { it.copy(loading = true, error = null) }
            launch { loadOAOverview(force = false) }
            launch {
                kotlinx.coroutines.delay(400L)
                loadXGOverview(force = false)
            }
            runCatching {
                coroutineScope {
                    val kbJob = async { AcademicNet.get("/jsxsd/jskb/jskb_list.do") }
                    val zlJob = async { runCatching { AcademicNet.get("/jsxsd/jxzl/jxzl_query") }.getOrNull() }
                    val pfJob = async { runCatching { AcademicNet.get("/jsxsd/grsz/grsz_xggrxx.do") }.getOrNull() }
                    val xxJob = async { runCatching { AcademicNet.get("/jsxsd/ggly/xxtz_query") }.getOrNull() }
                    val ggJob = async { runCatching { AcademicNet.get("/jsxsd/ggly/ysgg_query") }.getOrNull() }

                    val kbHtml = kbJob.await()
                    val table = TimetableParser.parse(kbHtml)
                    val zlHtml = zlJob.await()
                    val w1 = zlHtml?.let { TimetableParser.week1(it) }
                    val curWeek = w1?.let {
                        val days = ChronoUnit.DAYS.between(it, LocalDate.now()).toInt()
                        maxOf(1, days / 7 + 1)
                    }
                    var term = ""
                    if (zlHtml != null) {
                        val flat = zlHtml.replace("&nbsp;", " ")
                        Regex("(\\d{4}-\\d{4})\\s*学年\\s*第\\s*(\\d)\\s*学期").find(flat)?.let { m ->
                            term = "${m.groupValues[1]} 学年第 ${m.groupValues[2]} 学期"
                        }
                    }

                    var realName = ""
                    pfJob.await()?.let { pf ->
                        Regex("<input[^>]*name=[\"']realName[\"'][^>]*value=[\"']([^\"']*)[\"']").find(pf)
                            ?.groupValues?.getOrNull(1)
                            ?.takeIf { it.isNotEmpty() }
                            ?.let { realName = HTMLHelper.decodeEntities(it) }
                    }

                    val xxHtml = xxJob.await()
                    val ggHtml = ggJob.await()
                    val (nTitle, notices) = run {
                        val xt = xxHtml?.let { HTMLHelper.parseFirstTable(it) }
                        if (xt != null && xt.rows.isNotEmpty()) {
                            "消息通知" to mapNotices(xt, "/jsxsd/ggly/xxtz_query")
                        } else {
                            val gt = ggHtml?.let { HTMLHelper.parseFirstTable(it) }
                            if (gt != null && gt.rows.isNotEmpty()) {
                                "已收公告" to mapNotices(gt, "/jsxsd/ggly/ysgg_query")
                            } else {
                                "教务公告" to emptyList()
                            }
                        }
                    }

                    var tkTotal = 0
                    var tkPending = 0
                    runCatching { AcademicNet.get("/jsxsd/kbxx/jstksqcx_sd") }.getOrNull()?.let { tkHome ->
                        val sems = TimetableParser.semesters(tkHome, "xnxqid")
                        val modes = TimetableParser.semesters(tkHome, "kbjcmsid")
                        val sem = Regex("<option[^>]*value=\"([^\"]+)\"[^>]*selected").find(tkHome)
                            ?.groupValues?.getOrNull(1) ?: sems.firstOrNull()?.first ?: ""
                        val modeId = modes.firstOrNull()?.first ?: ""
                        val listHtml = AcademicNet.post("/jsxsd/kbxx/jstksqxx_sd", mapOf("xnxqid" to sem, "kbjcmsid" to modeId))
                        Regex("<table[\\s\\S]*?</table>").findAll(listHtml)
                            .map { it.value }
                            .firstOrNull { it.contains("id=\"lstkxx\"") || it.contains("调前周次") }
                            ?.let { recTable ->
                                val rows = Regex("<tr[^>]*>([\\s\\S]*?)</tr>").findAll(recTable)
                                    .map { it.groupValues[1] }
                                    .filter { it.contains("<td") }
                                    .toList()
                                tkTotal = rows.size
                                tkPending = rows.count { !it.contains("通过") }
                            }
                    }

                    HomeUiState(
                        loading = false,
                        realName = realName,
                        termName = term,
                        week1 = w1,
                        currentWeek = curWeek,
                        table = table,
                        notices = notices,
                        noticeTitle = nTitle,
                        rescheduleCount = tkTotal,
                        pendingReschedules = tkPending
                    )
                }
            }.onSuccess { next ->
                _home.value = next
            }.onFailure { e ->
                _home.update { it.copy(loading = false, error = e.message) }
            }
        }
    }

    private fun mapNotices(tb: com.akszy.jwgl.data.ParsedHTMLTable, fallbackPath: String): List<NoticeDisplayItem> {
        return tb.rows.take(4).mapIndexedNotNull { idx, r ->
            val title = r.firstOrNull { it.length > 4 } ?: r.firstOrNull() ?: return@mapIndexedNotNull null
            val date = r.lastOrNull { it.contains("-") || it.contains("202") } ?: ""
            val link = tb.cellLinks.getOrNull(idx)?.firstOrNull { !it.isNullOrEmpty() } ?: fallbackPath
            NoticeDisplayItem(title, date, link)
        }
    }

    // MARK: - 泛微 OA

    fun loadOAOverview(force: Boolean = false) {
        if (_oa.value.loaded && !force) return
        viewModelScope.launch {
            _oa.update { it.copy(loading = true, error = null) }
            try {
                val sync = OANet.getOAJSON("/api/ecode/sync")
                val u = sync.optJSONObject("_data")?.optJSONObject("_user")
                val profile = if (u != null) {
                    OAUserProfile(
                        userId = u.optString("id").ifEmpty { u.optString("resourceId") },
                        loginId = u.optString("loginId"),
                        name = u.optString("lastName"),
                        department = u.optString("departmentName"),
                        subCompany = u.optString("subCompanyName"),
                        secLevel = u.optString("secLevel")
                    )
                } else OAUserProfile()
                _oa.update { it.copy(loaded = true, user = profile) }
                refreshOACountsAndMessages()
            } catch (e: Exception) {
                _oa.update { it.copy(error = e.message) }
            } finally {
                _oa.update { it.copy(loading = false) }
            }
        }
    }

    suspend fun refreshOACountsAndMessages() = coroutineScope {
        val flowJob = async {
            val obj = runCatching { OANet.getPortalJSON("/api/portal/fanwei/getFolwConut") }.getOrNull()
            val arr = obj?.optJSONArray("data") ?: return@async emptyMap<String, Int>()
            val map = linkedMapOf<String, Int>()
            for (i in 0 until arr.length()) {
                val it = arr.optJSONObject(i) ?: continue
                val key = it.optString("systemURl")
                if (key.isNotEmpty()) map[key] = it.optInt("messageCount")
            }
            map
        }
        val msgCntJob = async {
            runCatching { OANet.getOAJSON("/api/msgcenter/homepage/getMsgCount").optInt("count") }.getOrDefault(0)
        }
        val msgGrpJob = async {
            val obj = runCatching { OANet.getOAJSON("/api/msgcenter/homepage/getMsgTypeNumberList?groupid=&keyword=") }.getOrNull()
            val arr = obj?.optJSONArray("item") ?: return@async emptyList<OAMessageGroup>()
            (0 until arr.length()).mapNotNull { i ->
                val it = arr.optJSONObject(i) ?: return@mapNotNull null
                OAMessageGroup(
                    id = it.optString("id").ifEmpty { "$i" },
                    title = it.optString("typename").ifEmpty { it.optString("title").ifEmpty { "通知消息" } },
                    count = it.optInt("count", it.optInt("num", 0))
                )
            }
        }
        val todosJob = async { runCatching { fetchOAWorkflows(OAWorkflowScope.DOING) }.getOrNull() }
        val newsJob = async { runCatching { fetchOANews() }.getOrNull() }
        val imJob = async { runCatching { OAIMClient.ensureConnectedAndRefresh(getApplication()) } }

        val flows = flowJob.await()
        val msgCnt = msgCntJob.await()
        val msgGrps = msgGrpJob.await()
        val todos = todosJob.await()?.take(5)
        val news = newsJob.await()?.take(5)
        imJob.await()

        _oa.update { cur ->
            cur.copy(
                flowCounts = flows,
                msgCount = msgCnt,
                msgGroups = msgGrps,
                recentTodos = todos ?: cur.recentTodos,
                recentNews = news ?: cur.recentNews
            )
        }
    }

    suspend fun fetchOAWorkflows(scope: OAWorkflowScope): List<OATableRow> {
        val res = OANet.getOAJSON(
            "/api/workflow/mobile/getListResult?moduleid=10&menuid=10&viewType=1&mobileTabId=-1&ismobile=1&viewScope=${scope.apiScope}"
        )
        val key = res.optString("datas").ifEmpty { res.optString("sessionkey") }
        if (key.isEmpty()) return emptyList()
        return fetchEcTable(key)
    }

    suspend fun fetchOANews(): List<OATableRow> {
        val res = OANet.getOAJSON("/api/doc/news/list?id=1")
        return jsonArrayToRows(res.optJSONArray("list"), "news")
    }

    suspend fun fetchOADocs(allDocs: Boolean): List<OATableRow> {
        val viewCond = if (allDocs) "0" else "2"
        val res = OANet.getOAJSON("/api/doc/searchlist/list?viewcondition=$viewCond&menuIds=2,760")
        val key = res.optString("sessionkey").ifEmpty { res.optString("datas") }
        if (key.isEmpty()) return emptyList()
        return fetchEcTable(key)
    }

    suspend fun fetchOACowork(): List<OATableRow> {
        val res = OANet.getOAJSON(
            "/api/cowork/base/getCoworkList?type=all&labelid=allTab&orderType=important&layout=1&pagesize=30&pageNum=1"
        )
        return jsonArrayToRows(res.optJSONArray("datas") ?: res.optJSONArray("list"), "cowork")
    }

    suspend fun fetchOAEmails(): Pair<Int, List<OATableRow>> {
        val unread = runCatching { OANet.getOAJSON("/api/portal/emailmenu/unreadCount").optInt("inboxUnreadCount") }.getOrDefault(0)
        val res = OANet.getOAJSON("/api/email/list/allList?folderid=0&menu_folderid=0&current=1&pageSize=20")
        val arr = res.optJSONObject("tableBean")?.optJSONArray("datas") ?: res.optJSONArray("datas")
        return unread to jsonArrayToRows(arr, "mail")
    }

    suspend fun fetchOASchedule(): List<OATableRow> {
        val res = OANet.postOAJSON("/api/workplan/calendar/MyCalendar")
        return jsonArrayToRows(res.optJSONArray("mobileEvents") ?: res.optJSONArray("events"), "wp")
    }

    suspend fun fetchOAMeetings(): List<OATableRow> {
        val res = OANet.postOAJSON("/api/meeting/calendar/getData")
        return jsonArrayToRows(res.optJSONArray("mobileEvents") ?: res.optJSONArray("events"), "mt")
    }

    suspend fun fetchOAContacts(cmd: String, keyword: String = ""): List<OAContactPerson> {
        val q = keyword.trim()
        var path = "/api/public/browser/data/1?cmd=$cmd&virtualtype=1&status=8&isNoAccount=1&ismobile=1&min=1&max=300"
        if (cmd == "branch") path += "&alllevel=1"
        if (q.isNotEmpty()) {
            val enc = java.net.URLEncoder.encode(q, "UTF-8")
            path += "&lastname=$enc&keyword=$enc"
        }
        val res = OANet.getOAJSON(path)
        val arr = extractResourceArray(res.opt("datas"))
        val parsed = arr.map { parseOAPerson(it) }.filter { it.name.isNotEmpty() }
        if (parsed.isNotEmpty() || cmd == "branch" || cmd == "newly") {
            return parsed
        }
        // 兜底：与 Apple 端一致，调用 HRM 通讯录检索接口
        val form = linkedMapOf(
            "tabkey" to if (cmd == "underling") "default_1" else "default_3",
            "showAllLevel" to "1"
        )
        if (q.isNotEmpty()) form["resourcename"] = q
        val searchRes = OANet.postOAJSON("/api/hrm/search/getHrmSearchResult", form)
        val key = searchRes.optString("sessionkey")
        if (key.isEmpty()) return emptyList()
        val rows = fetchEcTable(key, pageSize = 200)
        return rows.map { row ->
            OAContactPerson(
                id = row.id,
                name = row.firstValue(listOf("lastname", "lastnameSpan", "name")),
                workcode = row.firstValue(listOf("workcode")),
                department = row.firstValue(listOf("departmentid", "departmentidspan", "departmentname")),
                subCompany = row.firstValue(listOf("subcompanyid1", "subcompanyid1span", "subcompanyname")),
                jobTitle = row.firstValue(listOf("jobtitle", "jobtitlespan", "jobtitlename")),
                mobile = row.firstValue(listOf("mobile")),
                email = row.firstValue(listOf("email"))
            )
        }.filter { it.name.isNotEmpty() }
    }

    suspend fun fetchOAOrgRoot(): Triple<String, Int?, List<OAOrgNode>> {
        val res = OANet.getOAJSON("/api/public/browser/data/1?cmd=v2resourcetree&virtualtype=1&status=8&isNoAccount=1&ismobile=1")
        val datas = res.optJSONObject("datas") ?: JSONObject()
        val rootName = datas.optString("lastname").ifEmpty { "阿克苏职业技术学院" }
        val children = datas.optJSONArray("children") ?: JSONArray()
        val nodes = (0 until children.length()).mapNotNull { idx ->
            val o = children.optJSONObject(idx) ?: return@mapNotNull null
            val id = o.optString("id")
            val name = o.optString("lastname").ifEmpty { o.optString("name") }
            if (id.isEmpty() || name.isEmpty()) null
            else OAOrgNode(id, name, isDepartment = o.optString("type") == "dept")
        }
        return Triple(rootName, null, nodes)
    }

    suspend fun fetchOASubCompanyDepts(subComId: String): List<OAOrgNode> {
        val res = OANet.getOAJSON(
            "/api/public/browser/data/1?cmd=v2resourcetree&type=subcom&id=$subComId&virtualtype=1&status=8&isNoAccount=1&ismobile=1"
        )
        val arr = res.optJSONArray("datas") ?: return emptyList()
        return (0 until arr.length()).mapNotNull { idx ->
            val o = arr.optJSONObject(idx) ?: return@mapNotNull null
            val id = o.optString("id")
            val name = o.optString("lastname").ifEmpty { o.optString("name") }
            if (id.isEmpty() || name.isEmpty()) null
            else OAOrgNode(id, name, isDepartment = o.optString("type") != "subcom")
        }
    }

    suspend fun fetchOADeptMembers(deptId: String): List<OAContactPerson> {
        val res = OANet.getOAJSON(
            "/api/public/browser/data/1?cmd=v2resourcetree&type=dept&id=$deptId&virtualtype=1&status=8&isNoAccount=1&ismobile=1"
        )
        return extractResourceArray(res.opt("datas")).map { parseOAPerson(it) }
    }

    private suspend fun fetchEcTable(sessionKey: String, pageSize: Int = 30): List<OATableRow> {
        val res = OANet.postOAJSON(
            "/api/ec/dev/table/datas",
            mapOf("dataKey" to sessionKey, "current" to "1", "pageSize" to pageSize.toString())
        )
        return jsonArrayToRows(res.optJSONArray("datas"), sessionKey)
    }

    private fun extractResourceArray(any: Any?): List<JSONObject> {
        if (any is JSONArray) {
            return (0 until any.length()).mapNotNull { idx ->
                val obj = any.optJSONObject(idx) ?: return@mapNotNull null
                val t = obj.optString("type")
                if (t.isEmpty() || t == "resource") obj else null
            }
        }
        if (any is JSONObject) {
            for (k in listOf("children", "users", "resources", "list", "datas")) {
                val sub = any.opt(k)
                if (sub != null) {
                    val found = extractResourceArray(sub)
                    if (found.isNotEmpty()) return found
                }
            }
        }
        return emptyList()
    }

    private fun parseOAPerson(o: JSONObject): OAContactPerson {
        fun clean(k: String) = HTMLHelper.strip(o.optString(k))
        val name = clean("lastname").ifEmpty { clean("lastnamespan") }.ifEmpty { clean("name") }
        var shortName = name.takeLast(2)
        var avatarPath = o.optString("icon")
            .ifEmpty { o.optString("messagerurl") }
            .ifEmpty { o.optString("img") }
        val reqParamsStr = o.optString("requestParams")
        if (reqParamsStr.isNotEmpty()) {
            runCatching { JSONObject(reqParamsStr) }.getOrNull()?.let { rp ->
                val rpShort = rp.optString("shortname").trim()
                if (rpShort.isNotEmpty()) shortName = rpShort
                val rpPic = rp.optString("messagerurl").trim()
                if (rpPic.isNotEmpty()) avatarPath = rpPic
            }
        }
        return OAContactPerson(
            id = o.optString("id").ifEmpty { o.optString("userid") },
            name = name,
            workcode = o.optString("workcode"),
            department = clean("departmentname").ifEmpty { clean("departmentidspan") },
            subCompany = clean("subcompanyname").ifEmpty { clean("subcompanyid1span") },
            jobTitle = clean("jobtitlename").ifEmpty { clean("jobtitlespan") }.ifEmpty { clean("jobtitle") },
            mobile = o.optString("mobile"),
            email = o.optString("email"),
            avatarPath = avatarPath.trim(),
            shortName = shortName.ifEmpty { "人" }
        )
    }

    private fun jsonArrayToRows(arr: JSONArray?, prefix: String): List<OATableRow> {
        if (arr == null) return emptyList()
        return (0 until arr.length()).map { idx ->
            val raw = arr.optJSONObject(idx) ?: JSONObject()
            val map = linkedMapOf<String, String>()
            for (k in raw.keys()) {
                val v = raw.opt(k)
                val s = when (v) {
                    is JSONObject -> v.optString("label")
                    else -> raw.optString(k)
                }
                val clean = HTMLHelper.strip(s)
                if (clean.isNotEmpty() && clean != "null") map[k] = clean
            }
            val id = map["requestid"] ?: map["id"] ?: map["docid"] ?: "$prefix-$idx"
            OATableRow(id, map)
        }
    }

    // MARK: - 移动学工（联奕）

    fun loadXGOverview(force: Boolean = false) {
        if (_xg.value.loaded && !force) return
        viewModelScope.launch {
            _xg.update { it.copy(loading = true, error = null) }
            try {
                val uData = XGNet.bootstrapFromCAS(forceRefresh = force)
                val profile = XGUserProfile(
                    userId = uData.optString("userId"),
                    userName = uData.optString("userName"),
                    departmentName = uData.optString("departmentName")
                )
                _xg.update { it.copy(loaded = true, user = profile) }
                refreshXGDashboard()
            } catch (e: Exception) {
                _xg.update { it.copy(error = e.message) }
            } finally {
                _xg.update { it.copy(loading = false) }
            }
        }
    }

    suspend fun refreshXGDashboard() = coroutineScope {
        val auditJob = async {
            val obj = runCatching { XGNet.getAPI("/api/sm-bpm-expansion/process/Audit/auditTabinfo/get") }.getOrNull()
            val d = obj?.optJSONObject("data") ?: return@async XGAuditCounts()
            XGAuditCounts(
                todoCount = d.optInt("todoCount"),
                applyCount = d.optInt("applyCount"),
                participatedCount = d.optInt("participatedCount"),
                waitReadCount = d.optInt("waitReadCount"),
                businessCount = d.optInt("businessCount"),
                draftCount = d.optInt("draftCount")
            )
        }
        val appsJob = async {
            val colObj = runCatching { XGNet.getAPI("/api/zhxg-fwgl/CollectAppManagement/getCollectAppInfo?czd=mobile") }.getOrNull()
            val colArr = colObj?.optJSONArray("data")
            val collects = if (colArr != null) {
                (0 until colArr.length()).mapNotNull { i ->
                    val it = colArr.optJSONObject(i) ?: return@mapNotNull null
                    val n = it.optString("YYMC").trim()
                    if (n.isEmpty()) null else XGAppItem(it.optString("YYID").ifEmpty { n }, n, it.optString("YYLJ"), "收藏")
                }
            } else emptyList()

            val recObj = runCatching { XGNet.getAPI("/api/zhxg-fwgl/appRecommomend/queryAppRecommend?roleCode=tea&czd=mobile") }.getOrNull()
            val recArr = recObj?.optJSONArray("data")
            val recommends = if (recArr != null) {
                (0 until recArr.length()).mapNotNull { i ->
                    val it = recArr.optJSONObject(i) ?: return@mapNotNull null
                    val n = it.optString("YYMC").trim()
                    if (n.isEmpty()) null else XGAppItem(it.optString("PKID").ifEmpty { n }, n, it.optString("YYLJ"), it.optString("FWFLMC"))
                }
            } else emptyList()

            val allObj = runCatching { XGNet.postAPI("/api/zhxg-fwgl/appManagement/getAllAppInfo") }.getOrNull()
            val listArr = allObj?.optJSONObject("data")?.optJSONArray("appList")
            val cats = if (listArr != null) {
                (0 until listArr.length()).mapNotNull { cIdx ->
                    val cat = listArr.optJSONObject(cIdx) ?: return@mapNotNull null
                    val catName = cat.optString("name").trim()
                    val catId = cat.optString("pkid").ifEmpty { catName }
                    val subArr = cat.optJSONArray("list") ?: JSONArray()
                    val items = (0 until subArr.length()).mapNotNull { i ->
                        val it = subArr.optJSONObject(i) ?: return@mapNotNull null
                        val n = it.optString("name").trim()
                        if (n.isEmpty()) null else XGAppItem(
                            id = it.optString("pkid").ifEmpty { "$catId-$n" },
                            name = n,
                            route = it.optString("yylj"),
                            category = catName,
                            hot = it.optBoolean("hot", false)
                        )
                    }
                    if (items.isEmpty()) null else XGAppCategory(catId, catName, items)
                }
            } else emptyList()
            Triple(collects, recommends, cats)
        }
        val msgJob = async {
            val tzObj = runCatching {
                XGNet.getAPI("/api/zhxg-fwgl/zhxgTzggGgb/getTzggListByPageNum?pageNum=1&pageSize=15&userId=${XGNet.userId}")
            }.getOrNull()
            val tzArr = tzObj?.optJSONObject("data")?.optJSONArray("list")
            val notices = mapXGRecords(tzArr, "tz")

            val msgObj = runCatching { XGNet.postAPI("/api/zhxg-fwgl/xxzxpt/queryInnerMsgList") }.getOrNull()
            val msgArr = msgObj?.optJSONArray("data")
            val reminds = mapXGRecords(msgArr, "msg")

            // 仅依据真实未读站内提醒计数（不误用 getCountOfYypz 配置总数）
            val unreadCount = reminds.count { item ->
                val flag = listOf("sfyd", "ydzt", "isRead", "readFlag", "sfyyd", "ydbz")
                    .firstNotNullOfOrNull { item.rawFields[it]?.takeIf { v -> v.isNotEmpty() } } ?: ""
                flag.isEmpty() || flag == "0" || flag.equals("false", true) || flag == "N" || flag == "未读"
            }
            Triple(notices, reminds, if (reminds.isEmpty()) 0 else unreadCount)
        }
        val statsJob = async {
            val obj = runCatching { XGNet.getAPI("/api/sm-student/openapi/queryStudentCount") }.getOrNull()
            val d = obj?.optJSONObject("data") ?: return@async XGStudentStats()
            XGStudentStats(d.optInt("STUDENTCOUNT"), d.optInt("GIRLCOUNT"), d.optInt("BOYCOUNT"))
        }
        val collegeJob = async {
            val obj = runCatching { XGNet.getAPI("/api/sm-student/openapi/mailListForTea") }.getOrNull()
            val arr = obj?.optJSONArray("data") ?: return@async emptyList<XGCollegeContact>()
            (0 until arr.length()).mapNotNull { i ->
                val it = arr.optJSONObject(i) ?: return@mapNotNull null
                val name = it.optString("bmmc").trim()
                if (name.isEmpty()) null else {
                    val bjArr = it.optJSONArray("bjList") ?: JSONArray()
                    val classes = (0 until bjArr.length()).mapNotNull { j ->
                        bjArr.optJSONObject(j)?.let { bj ->
                            bj.optString("bjmc").ifEmpty { bj.optString("name") }.takeIf { s -> s.isNotEmpty() }
                        }
                    }
                    XGCollegeContact(it.optString("bmid").ifEmpty { name }, name, it.optInt("bmnums"), classes)
                }
            }
        }

        val audit = auditJob.await()
        val (collects, recommends, cats) = appsJob.await()
        val (notices, reminds, unread) = msgJob.await()
        val stats = statsJob.await()
        val colleges = collegeJob.await()

        _xg.update {
            it.copy(
                audit = audit,
                collects = collects,
                recommends = recommends,
                appCategories = cats,
                notices = notices,
                reminds = reminds,
                msgBadgeCount = unread,
                studentStats = stats,
                colleges = colleges
            )
        }
    }

    suspend fun fetchXGProcessList(waiting: Boolean): List<XGRecordItem> {
        val path = if (waiting) {
            "/api/sm-mobile/processCenter/queryBpmwaitingProcess?pageNum=1&pageSize=20&keyword=&lcids="
        } else {
            "/api/sm-mobile/processCenter/queryBpmApplyedProcess?pageNum=1&pageSize=20&keyword="
        }
        val obj = XGNet.getAPI(path)
        return mapXGRecords(obj.optJSONObject("data")?.optJSONArray("list"), if (waiting) "wait" else "apply")
    }

    suspend fun fetchXGHolidayRecords(waitingOnly: Boolean): List<XGRecordItem> {
        val path = if (waitingOnly) {
            "/api/sm-holiday/openapi/queryBpmWaitingProcess?pageNum=1&pageSize=20&xmxh=&lclx=0&qjqx=-1&qjsclx=0"
        } else {
            "/api/sm-holiday/openapi/getUserHolidayInfoListTea?qjztm=0&isxj=8&pageSize=20&pageNum=1&xmxh=&qjqx=-1&qjsclx=0"
        }
        val obj = XGNet.getAPI(path)
        val arr = obj.optJSONObject("data")?.optJSONArray("list") ?: obj.optJSONArray("data")
        return mapXGRecords(arr, "holiday")
    }

    suspend fun fetchXGCollectTasks(): List<XGRecordItem> {
        val obj = XGNet.postAPI("/api/sm-student/openapi/studentInfoCollect/getValidTask/${XGNet.userId}")
        val arr = obj.optJSONArray("data") ?: obj.optJSONObject("data")?.optJSONArray("list")
        return mapXGRecords(arr, "collect")
    }

    private fun mapXGRecords(arr: JSONArray?, prefix: String): List<XGRecordItem> {
        if (arr == null) return emptyList()
        return (0 until arr.length()).map { idx ->
            val raw = arr.optJSONObject(idx) ?: JSONObject()
            val flat = linkedMapOf<String, String>()
            for (k in raw.keys()) {
                val v = raw.optString(k).trim()
                if (v.isNotEmpty() && v != "null") flat[k] = v
            }
            val title = listOf("bt", "title", "lcmc", "rwmc", "xm", "name", "processName", "ggbt")
                .firstNotNullOfOrNull { flat[it] } ?: "记录 #${idx + 1}"
            val sub = listOf(
                listOf("xh", "fqr", "fqrmc", "departmentName", "bmmc").firstNotNullOfOrNull { flat[it] },
                listOf("qjlxmc", "qjztmc", "hjmc", "ztmc", "nodeName").firstNotNullOfOrNull { flat[it] },
                listOf("cjsj", "fbsj", "kssj", "createTime", "sqsj").firstNotNullOfOrNull { flat[it] }
            ).filterNotNull().filter { it.isNotEmpty() }.joinToString(" · ")
            val badge = listOf("ztmc", "qjztmc", "statusName", "hjmc").firstNotNullOfOrNull { flat[it] } ?: ""
            val id = listOf("pkid", "id", "lcid", "taskId").firstNotNullOfOrNull { flat[it] } ?: "$prefix-$idx"
            XGRecordItem(id, title, sub, badge, flat)
        }
    }
}
