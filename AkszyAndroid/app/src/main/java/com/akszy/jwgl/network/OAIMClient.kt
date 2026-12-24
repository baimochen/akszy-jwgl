package com.akszy.jwgl.network

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaMetadataRetriever
import android.media.MediaPlayer
import android.net.Uri
import android.provider.OpenableColumns
import android.util.Base64
import android.webkit.MimeTypeMap
import com.akszy.jwgl.core.SessionStorage
import com.akszy.jwgl.data.OAContactPerson
import com.akszy.jwgl.service.NotificationHelper
import kotlinx.coroutines.*
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import org.json.JSONArray
import org.json.JSONObject
import org.xmlpull.v1.XmlPullParser
import org.xmlpull.v1.XmlPullParserFactory
import java.io.BufferedInputStream
import java.io.BufferedOutputStream
import java.io.ByteArrayOutputStream
import java.io.EOFException
import java.io.File
import java.io.StringReader
import java.net.HttpURLConnection
import java.net.InetSocketAddress
import java.net.Socket
import java.net.URL
import java.nio.ByteBuffer
import java.security.SecureRandom
import java.text.SimpleDateFormat
import java.util.*
import java.util.concurrent.ConcurrentHashMap
import javax.crypto.Mac
import javax.crypto.spec.SecretKeySpec
import javax.net.ssl.SSLSocketFactory

data class OAChatConversation(
    val id: String,
    val targetId: String,
    val targetType: Int = 0,
    val title: String,
    val lastContent: String,
    val lastTimeMs: Long,
    val lastSendId: String = "",
    val lastMsgId: String = "",
    val unreadCount: Int = 0,
    val position: String = "",
    val workStatus: String = ""
) {
    val isGroup: Boolean get() = targetType == 1
    val shortTitle: String
        get() {
            val s = title.trim()
            return if (s.length >= 2) s.takeLast(2) else s.ifEmpty { "聊" }
        }

    fun formattedTime(): String {
        if (lastTimeMs <= 0L) return ""
        val d = Date(lastTimeMs)
        val calNow = Calendar.getInstance()
        val calMsg = Calendar.getInstance().apply { time = d }
        val sameDay = calNow.get(Calendar.YEAR) == calMsg.get(Calendar.YEAR) &&
            calNow.get(Calendar.DAY_OF_YEAR) == calMsg.get(Calendar.DAY_OF_YEAR)
        val fmt = SimpleDateFormat(if (sameDay) "HH:mm" else "M/d", Locale.CHINA)
        return fmt.format(d)
    }
}

data class OAChatMessage(
    val id: String,
    val fromUserId: String,
    val targetId: String,
    val objectName: String,
    val content: String,
    val sendTimeMs: Long,
    val read: Boolean = false,
    val peerHasRead: Boolean = false,
    val isSending: Boolean = false,
    val sendError: String? = null,
    val imgUri: String = "",
    val thumbnailId: String = "",
    val imageBase64: String = "",
    val voiceBase64: String = "",
    val voiceDuration: Int = 0,
    val fileId: String = "",
    val fileName: String = "",
    val fileSize: Long = 0L,
    val fileType: String = "",
    val videoDuration: Int = 0,
    val pushType: String = "",
    val localFilePath: String = "",
    val replyMsgId: String = "",
    val notiType: String = "",
    val withdrawId: String = "",
    val withdrawUserId: String = "",
    val withdrawFromUserId: String = ""
) {
    val isImageMessage: Boolean get() = objectName == "RC:ImgMsg"
    val isVoiceMessage: Boolean get() = objectName == "RC:VcMsg"
    val isAttachmentMessage: Boolean get() = objectName == "FW:attachmentMsg"
    val isShakeMessage: Boolean get() =
        (objectName == "FW:CustomMsg" && pushType == "weaver_shakeMsg") || objectName == "weaver_shakeMsg"
    val isNoShakeHint: Boolean get() = objectName == "no-shake"
    val isWithdrawMessage: Boolean get() =
        objectName == ":withdraw:"
            || objectName.contains(":withdraw:")
            || objectName.equals("withdraw", ignoreCase = true)
            || (objectName == "RC:InfoNtf" && notiType == "noti_withdraw")
    val isDeletedMessage: Boolean get() = objectName == ":deleted:"
    val isSystemBannerMessage: Boolean get() =
        isShakeMessage || isNoShakeHint || isWithdrawMessage || isDeletedMessage

    val resolvedFileName: String
        get() = fileName.ifEmpty {
            content.removePrefix("[文件] ").removePrefix("[视频] ").ifEmpty { "未知文件" }
        }

    val resolvedFileExt: String
        get() {
            val ft = fileType.trim().lowercase(Locale.ROOT)
            if (ft.isNotEmpty() && ft != "application/octet-stream" && !ft.contains("/")) return ft
            val ext = resolvedFileName.substringAfterLast('.', "").lowercase(Locale.ROOT)
            if (ext.isNotEmpty()) return ext
            if (ft.contains("/")) return ft.substringAfterLast('/')
            return ""
        }

    val isVideoAttachment: Boolean
        get() = isAttachmentMessage && resolvedFileExt in VIDEO_EXTENSIONS

    fun formattedFileSize(): String {
        if (fileSize <= 0L) return ""
        return when {
            fileSize < 1024L -> "${fileSize} B"
            fileSize < 1024L * 1024L -> String.format(Locale.US, "%.1f KB", fileSize / 1024.0)
            fileSize < 1024L * 1024L * 1024L -> String.format(Locale.US, "%.1f MB", fileSize / (1024.0 * 1024.0))
            else -> String.format(Locale.US, "%.2f GB", fileSize / (1024.0 * 1024.0 * 1024.0))
        }
    }

    fun formattedTime(): String {
        if (sendTimeMs <= 0L) return ""
        val d = Date(sendTimeMs)
        val calNow = Calendar.getInstance()
        val calMsg = Calendar.getInstance().apply { time = d }
        val sameDay = calNow.get(Calendar.YEAR) == calMsg.get(Calendar.YEAR) &&
            calNow.get(Calendar.DAY_OF_YEAR) == calMsg.get(Calendar.DAY_OF_YEAR)
        val fmt = SimpleDateFormat(if (sameDay) "HH:mm" else "M/d HH:mm", Locale.CHINA)
        return fmt.format(d)
    }

    companion object {
        private val VIDEO_EXTENSIONS = setOf("mp4", "mov", "m4v", "webm", "3gp", "avi", "mkv")
    }
}

enum class OAOnlineState(val badgeText: String, val shortLabel: String) {
    OFFLINE("离线", ""),
    PC("电脑在线", "电脑"),
    MOBILE("手机在线", "手机"),
    BOTH("电脑+手机在线", "双端");

    val isOnline: Boolean get() = this != OFFLINE

    companion object {
        fun fromToken(raw: String): OAOnlineState = when (raw.trim().lowercase(Locale.ROOT)) {
            "pc", "web", "1" -> PC
            "mobile", "ios", "android" -> MOBILE
            "all", "2", "both" -> BOTH
            else -> OFFLINE
        }
    }
}

data class OAWorkCondPreset(
    val id: String,
    val text: String,
    val icon: String
)

data class OAEmpUserDetail(
    val userId: String = "",
    val name: String = "",
    val workCode: String = "",
    val department: String = "",
    val position: String = "",
    val gender: Int = 1,
    val mobile: String = "",
    val telephone: String = "",
    val otherphone: String = "",
    val email: String = "",
    val nickName: String = "",
    val avatarMediaId: String = "",
    val avatarShowName: String = "",
    val avatarShowColor: String = "#55B1F9",
    val workCondText: String = "",
    val workCondIcon: String = "",
    val tenantName: String = ""
)

data class OAChatUiState(
    val conversations: List<OAChatConversation> = emptyList(),
    val messagesByPeer: Map<String, List<OAChatMessage>> = emptyMap(),
    val isConnecting: Boolean = false,
    val isConnected: Boolean = false,
    val isLoadingConversations: Boolean = false,
    val loadingHistoryPeerId: String? = null,
    val errorMessage: String? = null,
    val transientNotice: String? = null,
    val currentUserId: String = "",
    val currentUserName: String = "",
    val sendReadReceipts: Boolean = true,
    val activePeerId: String? = null,
    val playingVoiceMsgId: String? = null,
    val shakeEventCount: Int = 0,
    val lastShakePeerId: String? = null,
    val onlineStatusByUser: Map<String, OAOnlineState> = emptyMap(),
    val myEmpProfile: OAEmpUserDetail? = null,
    val workCondPresets: List<OAWorkCondPreset> = emptyList(),
    val withdrawingMsgIds: Set<String> = emptySet(),
    val secretRecallUnlocked: Boolean = false,
    val autoWithdrawPeerId: String? = null
) {
    val totalUnreadCount: Int get() = conversations.sumOf { it.unreadCount.coerceAtLeast(0) }
    fun onlineState(userId: String): OAOnlineState = onlineStatusByUser[userId] ?: OAOnlineState.OFFLINE
}

private data class OAEmpIMSession(
    val empBaseUrl: String,
    val accessToken: String,
    val userId: String,
    val userName: String,
    val udid: String,
    val msgToken: String,
    val msgDomain: String,
    val wsHost: String,
    val wsPort: Int,
    val wsEncrypt: Boolean,
    val revokeLimitSec: Int? = null
) {
    val xmppNode: String get() = "$userId|${udid.lowercase(Locale.ROOT)}"
    val fullJID: String get() = "$xmppNode@$msgDomain/mobile"

    fun toJson(): String = JSONObject().apply {
        put("empBaseUrl", empBaseUrl)
        put("accessToken", accessToken)
        put("userId", userId)
        put("userName", userName)
        put("udid", udid)
        put("msgToken", msgToken)
        put("msgDomain", msgDomain)
        put("wsHost", wsHost)
        put("wsPort", wsPort)
        put("wsEncrypt", wsEncrypt)
        if (revokeLimitSec != null) put("revokeLimitSec", revokeLimitSec)
    }.toString()

    companion object {
        fun fromJson(raw: String): OAEmpIMSession? = runCatching {
            val o = JSONObject(raw)
            val base = o.optString("empBaseUrl")
            val tk = o.optString("accessToken")
            val uid = o.optString("userId")
            val msgTk = o.optString("msgToken")
            if (base.isEmpty() || tk.isEmpty() || uid.isEmpty() || msgTk.isEmpty()) return@runCatching null
            OAEmpIMSession(
                empBaseUrl = base,
                accessToken = tk,
                userId = uid,
                userName = o.optString("userName"),
                udid = o.optString("udid"),
                msgToken = msgTk,
                msgDomain = o.optString("msgDomain", "weaver"),
                wsHost = o.optString("wsHost", "oa.akszy.com"),
                wsPort = o.optInt("wsPort", 7070),
                wsEncrypt = o.optBoolean("wsEncrypt", false),
                revokeLimitSec = if (o.has("revokeLimitSec")) o.optInt("revokeLimitSec") else null
            )
        }.getOrNull()
    }
}

private data class ParsedStanza(
    val name: String,
    val attrs: Map<String, String>,
    val queryText: String,
    val bodyText: String,
    val rootText: String,
    val statusText: String = "",
    val deviceText: String = "",
    val hasConflict: Boolean = false,
    val errorText: String = ""
)

/**
 * E-Mobile 7 (/emp SSO) + Openfire RFC 7395 XMPP over WebSocket CRAM-MD5 实时聊天客户端
 */
object OAIMClient {
    private val _state = MutableStateFlow(OAChatUiState())
    val state: StateFlow<OAChatUiState> = _state.asStateFlow()

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private var appContext: Context? = null
    private var empSession: OAEmpIMSession? = null

    private var socket: Socket? = null
    private var input: BufferedInputStream? = null
    private var output: BufferedOutputStream? = null
    private val writeLock = Any()

    private var receiveJob: Job? = null
    private var heartbeatJob: Job? = null
    private var reconnectJob: Job? = null
    private var transientNoticeJob: Job? = null
    private val connectMutex = Mutex()

    private sealed class WithdrawServerOutcome {
        data object Acknowledged : WithdrawServerOutcome()
        data class Rejected(val reason: String) : WithdrawServerOutcome()
        data object Timeout : WithdrawServerOutcome()
    }

    private sealed class WithdrawVerifyResult {
        data class Confirmed(val withdrawUserId: String, val withdrawFromUserId: String) : WithdrawVerifyResult()
        data object StillActive : WithdrawVerifyResult()
        data object Unknown : WithdrawVerifyResult()
    }

    private var handshakeDeferred: CompletableDeferred<Unit>? = null
    private var handshakeStage = 0 // 0=idle,1=open1,2=feat1,3=chal,4=auth,5=open2,6=feat2,7=bind,8=sess,9=ready
    private val pendingIQs = ConcurrentHashMap<String, CompletableDeferred<ParsedStanza>>()
    private val pendingOutgoing = ConcurrentHashMap<String, Pair<String, Job>>()
    private val pendingWithdraws = ConcurrentHashMap<String, CompletableDeferred<WithdrawServerOutcome>>()
    @Volatile private var manualDisconnect = false
    @Volatile private var conflictDisconnect = false
    @Volatile private var reconnectAttempt = 0
    @Volatile private var pendingHeartbeatId: String? = null
    @Volatile private var lastPongMs = 0L
    private val lastShakeSentAt = ConcurrentHashMap<String, Long>()
    private val mediaDataCache = object : android.util.LruCache<String, ByteArray>(24 * 1024 * 1024) {
        override fun sizeOf(key: String, value: ByteArray): Int = value.size.coerceAtLeast(1)
    }
    private var mediaPlayer: MediaPlayer? = null

    fun setSendReadReceipts(enabled: Boolean) {
        _state.update { it.copy(sendReadReceipts = enabled) }
    }

    fun clearError() {
        _state.update { it.copy(errorMessage = null) }
    }

    fun showTransientNotice(message: String, durationMs: Long = 2600L) {
        val trimmed = message.trim()
        if (trimmed.isEmpty()) return
        transientNoticeJob?.cancel()
        _state.update { it.copy(transientNotice = trimmed) }
        transientNoticeJob = scope.launch {
            delay(durationMs)
            _state.update { cur -> if (cur.transientNotice == trimmed) cur.copy(transientNotice = null) else cur }
        }
    }

    fun verifyAndUnlockSecretRecall(input: String, candidateWorkCodes: List<String>): Boolean {
        val entered = input.trim()
        if (entered.isEmpty()) return false
        val matched = candidateWorkCodes
            .map { it.trim() }
            .filter { it.isNotEmpty() }
            .any { code -> code.reversed().equals(entered, ignoreCase = true) }
        if (matched) {
            _state.update { it.copy(secretRecallUnlocked = true) }
            com.akszy.jwgl.core.SafetyLock.setUnlocked(true)
        }
        return matched
    }

    fun lockSecretRecall() {
        _state.update { it.copy(secretRecallUnlocked = false, autoWithdrawPeerId = null) }
        com.akszy.jwgl.core.SafetyLock.setUnlocked(false)
    }

    fun toggleAutoWithdraw(peerId: String) {
        _state.update { cur ->
            if (!cur.secretRecallUnlocked) {
                cur.copy(autoWithdrawPeerId = null)
            } else {
                cur.copy(autoWithdrawPeerId = if (cur.autoWithdrawPeerId == peerId) null else peerId)
            }
        }
    }

    fun enterConversation(conversation: OAChatConversation) {
        val hadUnread = (_state.value.conversations.firstOrNull { it.id == conversation.id }?.unreadCount ?: 0) > 0
        _state.update { cur ->
            cur.copy(
                activePeerId = conversation.id,
                conversations = cur.conversations.map { c ->
                    if (c.id == conversation.id && c.unreadCount != 0) c.copy(unreadCount = 0) else c
                }
            )
        }
        if (!conversation.isGroup) {
            scope.launch { queryOnlineStatus(listOf(conversation.id)) }
        }
        if (hadUnread) {
            scope.launch { sendClearUnreadCount(conversation.id, conversation.isGroup) }
        }
        appContext?.let { NotificationHelper.cancelPeerNotification(it, conversation.id) }
    }

    fun leaveConversation(peerId: String) {
        _state.update { cur ->
            if (cur.activePeerId == peerId) cur.copy(activePeerId = null) else cur
        }
    }

    fun reset(clearPersistedEmp: Boolean = true) {
        disconnect()
        empSession = null
        mediaDataCache.evictAll()
        if (clearPersistedEmp) SessionStorage.clearEmpSession()
        com.akszy.jwgl.core.SafetyLock.setUnlocked(false)
        _state.update { OAChatUiState(sendReadReceipts = it.sendReadReceipts) }
    }

    fun disconnect() {
        manualDisconnect = true
        conflictDisconnect = false
        reconnectJob?.cancel()
        reconnectJob = null
        tearDownTransport()
        _state.update { it.copy(isConnecting = false, isConnected = false) }
    }

    private fun tearDownTransport() {
        heartbeatJob?.cancel()
        heartbeatJob = null
        pendingHeartbeatId = null
        receiveJob?.cancel()
        receiveJob = null
        runCatching { socket?.close() }
        socket = null
        input = null
        output = null
        handshakeStage = 0
        handshakeDeferred?.completeExceptionally(IllegalStateException("连接已断开"))
        handshakeDeferred = null
        pendingIQs.forEach { (_, d) -> d.completeExceptionally(IllegalStateException("连接已断开")) }
        pendingIQs.clear()
        val out = pendingOutgoing.toMap()
        pendingOutgoing.clear()
        out.forEach { (msgId, pair) ->
            pair.second.cancel()
            markMessageSent(pair.first, msgId, "连接断开，未确认送达")
        }
        val withdraws = pendingWithdraws.toMap()
        pendingWithdraws.clear()
        withdraws.forEach { (_, d) ->
            d.complete(WithdrawServerOutcome.Rejected("连接已断开"))
        }
        _state.update { it.copy(isConnected = false) }
    }

    suspend fun ensureConnectedAndRefresh(context: Context? = null) {
        if (context != null) appContext = context.applicationContext
        manualDisconnect = false
        conflictDisconnect = false
        reconnectJob?.cancel()
        reconnectJob = null
        try {
            connectIfNeeded()
            refreshConversations()
        } catch (e: Exception) {
            _state.update { it.copy(errorMessage = e.message ?: "OA 即时通讯连接失败") }
        }
    }

    suspend fun handleForegroundResume(context: Context? = null) {
        if (context != null) appContext = context.applicationContext
        if (manualDisconnect || conflictDisconnect) return
        if (empSession == null && _state.value.conversations.isEmpty()) return
        if (!_state.value.isConnected || socket == null || socket?.isClosed == true) {
            ensureConnectedAndRefresh(context)
        } else {
            val id = "hb_${UUID.randomUUID().toString().take(8)}"
            pendingHeartbeatId = id
            withContext(Dispatchers.IO) {
                runCatching {
                    wsSendText("<iq id='$id' xmlns='jabber:client' type='get'><ping xmlns='urn:xmpp:ping'/></iq>")
                }.onFailure {
                    handleTransportError(Exception(it))
                }
            }
        }
    }

    private suspend fun connectIfNeeded() = connectMutex.withLock {
        if (manualDisconnect) return@withLock
        if (_state.value.isConnected && socket != null && socket?.isClosed == false) return@withLock
        _state.update { it.copy(isConnecting = true, errorMessage = null) }
        try {
            val cached = empSession ?: SessionStorage.loadEmpSessionJson()?.let { OAEmpIMSession.fromJson(it) }
            if (cached != null) {
                try {
                    empSession = cached
                    _state.update { it.copy(currentUserId = cached.userId, currentUserName = cached.userName) }
                    openWebSocketAndAuth(cached)
                    _state.update { it.copy(isConnected = true) }
                    conflictDisconnect = false
                    reconnectAttempt = 0
                    lastPongMs = System.currentTimeMillis()
                    startHeartbeat()
                    return@withLock
                } catch (e: Throwable) {
                    // 仅在鉴权失败等明确非瞬时网络错误时清除缓存令牌，避免断网误删
                    if (e is java.io.IOException) throw e
                    SessionStorage.clearEmpSession()
                    empSession = null
                }
            }

            val session = authenticateEMPAndGetToken()
            empSession = session
            SessionStorage.saveEmpSessionJson(session.toJson())
            _state.update { it.copy(currentUserId = session.userId, currentUserName = session.userName) }
            openWebSocketAndAuth(session)
            _state.update { it.copy(isConnected = true) }
            conflictDisconnect = false
            reconnectAttempt = 0
            lastPongMs = System.currentTimeMillis()
            startHeartbeat()
        } finally {
            _state.update { it.copy(isConnecting = false) }
        }
    }

    suspend fun refreshConversations() {
        _state.update { it.copy(isLoadingConversations = true) }
        try {
            connectIfNeeded()
            val session = empSession ?: return
            val iq = sendIQ("http://weaver.com.cn/getConversation", "get", "{}")
            val obj = runCatching { JSONObject(iq.queryText.ifBlank { "{}" }) }.getOrNull() ?: return
            val arr = obj.optJSONArray("conversations") ?: JSONArray()

            val myId = session.userId
            val parsed = mutableListOf<OAChatConversation>()
            val singleIds = mutableListOf<String>()

            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                val targetId = item.optString("targetid")
                val targetType = item.optString("targettype").toIntOrNull() ?: 0
                if (targetType == 8 || targetId.contains("private_")) continue

                val parts = targetId.split(",").filter { it.isNotEmpty() }
                val peerId = when {
                    targetType == 1 -> targetId
                    parts.size >= 2 -> if (parts[0] == myId) parts[1] else parts[0]
                    else -> targetId
                }
                if (peerId.isEmpty()) continue

                val objName = item.optString("objectName")
                val rawContent = item.optString("msgcontent").ifEmpty { item.optString("content") }
                val title = item.optString("targetname").ifEmpty { "同事 $peerId" }
                val timeMs = item.optString("lasttime").toLongOrNull() ?: 0L
                val unread = item.optString("unreadcount").toIntOrNull() ?: 0
                val sendId = item.optString("sendId")
                val displayContent = if (
                    objName.contains(":withdraw:")
                    || objName.equals("withdraw", ignoreCase = true)
                    || (objName.isEmpty() && rawContent.trim().equals("withdraw", ignoreCase = true))
                ) {
                    formatWithdrawText(
                        fromUserId = sendId,
                        withdrawUserId = "",
                        withdrawFromUserId = "",
                        myUserId = myId,
                        peerTitle = title
                    )
                } else {
                    formatPreview(rawContent, objName)
                }

                if (targetType == 0) singleIds.add(peerId)
                parsed.add(
                    OAChatConversation(
                        id = peerId,
                        targetId = targetId,
                        targetType = targetType,
                        title = title,
                        lastContent = displayContent,
                        lastTimeMs = timeMs,
                        lastSendId = sendId,
                        lastMsgId = item.optString("msgid"),
                        unreadCount = unread
                    )
                )
            }

            if (singleIds.isNotEmpty()) {
                val profs = fetchSimpleProfiles(singleIds, session)
                for (idx in parsed.indices) {
                    val p = profs[parsed[idx].id] ?: continue
                    parsed[idx] = parsed[idx].copy(
                        title = p.first.ifEmpty { parsed[idx].title },
                        position = p.second,
                        workStatus = p.third
                    )
                }
            }

            val remoteIds = parsed.map { it.id }.toSet()
            val curByPeer = _state.value.messagesByPeer
            for (existing in _state.value.conversations) {
                if (!remoteIds.contains(existing.id) && !curByPeer[existing.id].isNullOrEmpty()) {
                    parsed.add(existing)
                }
            }

            val activeId = _state.value.activePeerId
            if (activeId != null) {
                for (idx in parsed.indices) {
                    if (parsed[idx].id == activeId) {
                        parsed[idx] = parsed[idx].copy(unreadCount = 0)
                    }
                }
            }

            parsed.sortByDescending { it.lastTimeMs }
            _state.update { it.copy(conversations = parsed) }
            if (singleIds.isNotEmpty()) {
                scope.launch { queryOnlineStatus(singleIds) }
            }
        } catch (e: Exception) {
            _state.update { it.copy(errorMessage = e.message) }
        } finally {
            _state.update { it.copy(isLoadingConversations = false) }
        }
    }

    suspend fun loadHistory(conversation: OAChatConversation) {
        val hadUnread = (_state.value.conversations.firstOrNull { it.id == conversation.id }?.unreadCount ?: 0) > 0
        _state.update { cur ->
            cur.copy(
                activePeerId = conversation.id,
                loadingHistoryPeerId = conversation.id,
                conversations = cur.conversations.map { c ->
                    if (c.id == conversation.id && c.unreadCount != 0) c.copy(unreadCount = 0) else c
                }
            )
        }
        try {
            connectIfNeeded()
            val session = empSession ?: return
            if (hadUnread) {
                sendClearUnreadCount(conversation.id, conversation.isGroup)
            }
            val query = JSONObject()
                .put("targetId", conversation.id)
                .put("targetType", conversation.targetType)
                .put("fromUserId", session.userId)
                .put("lastTime", System.currentTimeMillis() * 2L)
                .put("pageSize", 40)
                .put("isEM7", true)
            val iq = sendIQ("http://weaver.com.cn/history", "get", query.toString())
            val obj = runCatching { JSONObject(iq.queryText.ifBlank { "{}" }) }.getOrNull() ?: return
            val arr = obj.optJSONArray("history") ?: JSONArray()

            val rawList = mutableListOf<OAChatMessage>()
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                parseHistoryItem(item, conversation.id)?.let { rawList.add(it) }
            }
            rawList.sortBy { it.sendTimeMs }
            val list = if (!conversation.isGroup) applyReadCascade(rawList, session.userId) else rawList

            _state.update { cur ->
                val nextMap = cur.messagesByPeer.toMutableMap()
                nextMap[conversation.id] = list
                val nextConvs = cur.conversations.map { c ->
                    if (c.id == conversation.id) {
                        val last = list.lastOrNull()
                        val lastText = when {
                            last == null -> c.lastContent
                            last.isWithdrawMessage -> formatWithdrawText(
                                fromUserId = last.fromUserId,
                                withdrawUserId = last.withdrawUserId,
                                withdrawFromUserId = last.withdrawFromUserId,
                                myUserId = session.userId,
                                peerTitle = c.title
                            )
                            else -> last.content
                        }
                        c.copy(
                            unreadCount = 0,
                            lastContent = lastText,
                            lastTimeMs = maxOf(c.lastTimeMs, last?.sendTimeMs ?: 0L)
                        )
                    } else c
                }
                cur.copy(messagesByPeer = nextMap, conversations = nextConvs)
            }

            if (_state.value.sendReadReceipts && !conversation.isGroup) {
                val unreadIncoming = list.filter { it.fromUserId != session.userId && !it.read }
                if (unreadIncoming.isNotEmpty()) {
                    val ids = unreadIncoming.map { it.id }
                    sendBatchHasRead(ids, conversation.id)
                    val idSet = ids.toSet()
                    _state.update { cur ->
                        val curList = cur.messagesByPeer[conversation.id] ?: return@update cur
                        val nextMap = cur.messagesByPeer.toMutableMap()
                        nextMap[conversation.id] = curList.map { m -> if (idSet.contains(m.id)) m.copy(read = true) else m }
                        cur.copy(messagesByPeer = nextMap)
                    }
                    sendClearUnreadCount(conversation.id, false)
                }
            }

            if (!conversation.isGroup) {
                val myMsgIds = list.filter { it.fromUserId == session.userId && !it.peerHasRead }.takeLast(30).map { it.id }
                if (myMsgIds.isNotEmpty()) {
                    fetchMsgReadInfo(myMsgIds, conversation.id)
                }
            }
        } catch (e: Exception) {
            _state.update { it.copy(errorMessage = e.message) }
        } finally {
            _state.update { cur ->
                if (cur.loadingHistoryPeerId == conversation.id) cur.copy(loadingHistoryPeerId = null) else cur
            }
        }
    }

    fun openOrCreateConversation(person: OAContactPerson): OAChatConversation {
        val existing = _state.value.conversations.firstOrNull { it.id == person.id }
        if (existing != null) return existing

        val myId = _state.value.currentUserId
        val conv = OAChatConversation(
            id = person.id,
            targetId = if (myId.isEmpty()) person.id else "${person.id},$myId",
            targetType = 0,
            title = person.name,
            lastContent = "点击开始 OA 消息对话",
            lastTimeMs = System.currentTimeMillis(),
            position = person.jobTitle
        )
        _state.update { cur ->
            cur.copy(conversations = listOf(conv) + cur.conversations)
        }
        return conv
    }

    suspend fun sendTextMessage(conversation: OAChatConversation, text: String, replyToMsgId: String? = null) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return

        val msgId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val nowMs = System.currentTimeMillis()
        val myId = _state.value.currentUserId
        val safeReplyId = replyToMsgId?.trim().orEmpty()

        val pending = OAChatMessage(
            id = msgId,
            fromUserId = myId,
            targetId = conversation.id,
            objectName = "RC:TxtMsg",
            content = trimmed,
            sendTimeMs = nowMs,
            isSending = true,
            replyMsgId = safeReplyId
        )
        sendPreparedMessage(conversation, pending) { session ->
            val extra = buildExtra(session, msgId, conversation.id)
            if (safeReplyId.isNotEmpty()) {
                extra.put("reply_msg_id", safeReplyId)
            }
            JSONObject()
                .put("content", trimmed)
                .put("objectName", "RC:TxtMsg")
                .put("extra", extra.toString())
        }
    }

    /**
     * 撤回消息（先发服务端并等待真实回执与历史库二次验证，确认成功后再改为已撤回，绝不假撤回）
     */
    suspend fun withdrawMessage(msg: OAChatMessage, conversation: OAChatConversation) {
        if (msg.isWithdrawMessage || msg.isDeletedMessage) return
        if (_state.value.withdrawingMsgIds.contains(msg.id)) return
        if (msg.isSending || msg.sendError != null) {
            showTransientNotice("撤回失败：该消息尚未成功送达")
            return
        }
        _state.update { it.copy(withdrawingMsgIds = it.withdrawingMsgIds + msg.id) }
        try {
            manualDisconnect = false
            conflictDisconnect = false
            connectIfNeeded()
            val session = empSession ?: throw IllegalStateException("未登录 OA IM")
            val isFromMe = msg.fromUserId == session.userId
            if (!isFromMe && !_state.value.secretRecallUnlocked) {
                return
            }
            val extraObj = JSONObject()
                .put("msg_id", msg.id)
                .put("withdrawId", msg.id)
                .put("notiType", "noti_withdraw")
                .put("msgFrom", "mobile")
            if (!isFromMe) {
                extraObj.put("withdrawUserId", session.userId)
                extraObj.put("withdrawFromUserId", msg.fromUserId)
            }
            val body = JSONObject()
                .put("objectName", "RC:InfoNtf")
                .put("content", "")
                .put("extra", extraObj.toString())

            val toJID = if (conversation.isGroup) {
                "${conversation.id}@group.${session.msgDomain}"
            } else {
                "${conversation.id}|${session.udid.lowercase(Locale.ROOT)}@${session.msgDomain}"
            }
            val stanza = "<message id='${escapeAttr(msg.id)}' to='${escapeAttr(toJID)}' from='${escapeAttr(session.fullJID)}' type='chat' xmlns='jabber:client'><body>${escapeText(body.toString())}</body></message>"

            val def = CompletableDeferred<WithdrawServerOutcome>()
            pendingWithdraws[msg.id] = def
            try {
                withContext(Dispatchers.IO) { wsSendText(stanza) }
            } catch (e: Exception) {
                pendingWithdraws.remove(msg.id)
                throw e
            }

            val outcome = withTimeoutOrNull(8_000L) { def.await() } ?: run {
                pendingWithdraws.remove(msg.id)
                WithdrawServerOutcome.Timeout
            }

            when (outcome) {
                is WithdrawServerOutcome.Rejected -> {
                    val reason = outcome.reason.trim()
                    showTransientNotice(if (reason.isEmpty()) "撤回失败" else "撤回失败：$reason")
                    return
                }
                WithdrawServerOutcome.Timeout -> {
                    showTransientNotice("撤回失败：服务端未响应")
                    return
                }
                WithdrawServerOutcome.Acknowledged -> Unit
            }

            // 收到回执后再做轻量历史库校验，防止服务端静默拒绝导致刷新恢复
            delay(250L)
            when (val verified = verifyMessageWithdrawnOnServer(msg, conversation, session)) {
                is WithdrawVerifyResult.Confirmed -> {
                    applyLocalWithdraw(
                        peerId = conversation.id,
                        targetMsgId = msg.id,
                        withdrawUserId = verified.withdrawUserId.ifEmpty { session.userId },
                        withdrawFromUserId = verified.withdrawFromUserId.ifEmpty { msg.fromUserId }
                    )
                }
                WithdrawVerifyResult.StillActive -> {
                    val limit = session.revokeLimitSec
                    val errMsg = when {
                        !isFromMe -> "撤回失败：服务端不允许撤回对方消息"
                        limit != null && limit > 0 && msg.sendTimeMs > 0L &&
                            ((System.currentTimeMillis() - msg.sendTimeMs) / 1000L) >= limit ->
                            "撤回失败：已超过可撤回时限（${formatDurationLimit(limit)}）"
                        else -> "撤回失败"
                    }
                    showTransientNotice(errMsg)
                }
                WithdrawVerifyResult.Unknown -> {
                    showTransientNotice("撤回失败")
                }
            }
        } catch (e: Exception) {
            val m = e.message?.trim().orEmpty()
            showTransientNotice(if (m.isEmpty()) "撤回失败" else "撤回失败：$m")
        } finally {
            _state.update { it.copy(withdrawingMsgIds = it.withdrawingMsgIds - msg.id) }
        }
    }

    private suspend fun verifyMessageWithdrawnOnServer(
        msg: OAChatMessage,
        conversation: OAChatConversation,
        session: OAEmpIMSession
    ): WithdrawVerifyResult {
        suspend fun probe(lastTime: Long, pageSize: Int): WithdrawVerifyResult? {
            val q = JSONObject()
                .put("targetId", conversation.id)
                .put("targetType", conversation.targetType)
                .put("fromUserId", session.userId)
                .put("lastTime", lastTime)
                .put("pageSize", pageSize)
                .put("isEM7", true)
            val iq = sendIQ("http://weaver.com.cn/history", "get", q.toString())
            val obj = runCatching { JSONObject(iq.queryText.ifBlank { "{}" }) }.getOrNull() ?: return WithdrawVerifyResult.Unknown
            val arr = obj.optJSONArray("history") ?: return WithdrawVerifyResult.Unknown
            for (i in 0 until arr.length()) {
                val item = arr.optJSONObject(i) ?: continue
                val parsed = parseHistoryItem(item, conversation.id) ?: continue
                if (parsed.id == msg.id) {
                    return if (parsed.isWithdrawMessage) {
                        WithdrawVerifyResult.Confirmed(parsed.withdrawUserId, parsed.withdrawFromUserId)
                    } else {
                        WithdrawVerifyResult.StillActive
                    }
                }
            }
            return null
        }

        return runCatching {
            val nowMs = System.currentTimeMillis()
            val upper = if (msg.sendTimeMs > 0L) maxOf(msg.sendTimeMs + 60_000L, nowMs + 10_000L) else nowMs * 2L
            probe(upper, 25)?.let { return@runCatching it }
            if (msg.sendTimeMs > 0L) {
                probe(msg.sendTimeMs + 5_000L, 10)?.let { return@runCatching it }
            }
            WithdrawVerifyResult.Unknown
        }.getOrDefault(WithdrawVerifyResult.Unknown)
    }

    private fun formatDurationLimit(seconds: Int): String =
        if (seconds >= 60 && seconds % 60 == 0) "${seconds / 60} 分钟" else "$seconds 秒"

    fun formatWithdrawText(
        fromUserId: String,
        withdrawUserId: String,
        withdrawFromUserId: String,
        myUserId: String,
        peerTitle: String
    ): String {
        val safePeer = peerTitle.trim().ifEmpty { "对方" }
        val actor = withdrawUserId.ifEmpty { fromUserId }
        val originalOwner = withdrawFromUserId.ifEmpty { fromUserId }
        if (actor.isEmpty()) return "撤回了一条消息"
        return if (actor == myUserId) {
            if (originalOwner.isNotEmpty() && originalOwner != myUserId) {
                "你撤回了 $safePeer 的一条消息"
            } else {
                "你撤回了一条消息"
            }
        } else {
            if (originalOwner == myUserId) {
                "$safePeer 撤回了你的一条消息"
            } else {
                "$safePeer 撤回了一条消息"
            }
        }
    }

    /**
     * 删除消息（对齐官方泛微 E-Mobile FW:Conop optype=delmsg 协议，同时同步多端）
     */
    suspend fun deleteMessage(msg: OAChatMessage, conversation: OAChatConversation) {
        applyLocalDelete(peerId = conversation.id, targetMsgId = msg.id)
        runCatching {
            connectIfNeeded()
            val session = empSession ?: return
            val u = if (conversation.isGroup) conversation.id else "${conversation.id}|${session.udid.lowercase(Locale.ROOT)}"
            val extraObj = JSONObject()
                .put("targetid", u)
                .put("optype", "delmsg")
                .put("opvalue", msg.id)
            val body = JSONObject()
                .put("objectName", "FW:Conop")
                .put("content", u)
                .put("extra", extraObj)
            val conopId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
            val myBare = "${session.xmppNode}@${session.msgDomain}"
            val stanza = "<message id='$conopId' to='${escapeAttr(myBare)}' from='${escapeAttr(session.fullJID)}' type='chat' xmlns='jabber:client'><body>${escapeText(body.toString())}</body></message>"
            withContext(Dispatchers.IO) { wsSendText(stanza) }
        }
    }

    private fun applyLocalWithdraw(
        peerId: String,
        targetMsgId: String,
        withdrawUserId: String,
        withdrawFromUserId: String
    ) {
        if (targetMsgId.isEmpty()) return
        _state.update { cur ->
            val list = cur.messagesByPeer[peerId]
            val nextMap = cur.messagesByPeer.toMutableMap()
            if (list != null) {
                nextMap[peerId] = list.map { m ->
                    if (m.id == targetMsgId) {
                        m.copy(
                            objectName = ":withdraw:",
                            content = "撤回了一条消息",
                            isSending = false,
                            sendError = null,
                            notiType = "noti_withdraw",
                            withdrawId = targetMsgId,
                            withdrawUserId = withdrawUserId,
                            withdrawFromUserId = withdrawFromUserId.ifEmpty { m.fromUserId }
                        )
                    } else m
                }
            }
            val nextConvs = cur.conversations.map { c ->
                if (c.id == peerId && (c.lastMsgId == targetMsgId || nextMap[peerId]?.lastOrNull()?.id == targetMsgId)) {
                    val lastM = nextMap[peerId]?.lastOrNull()
                    c.copy(
                        lastContent = formatWithdrawText(
                            fromUserId = lastM?.fromUserId ?: withdrawFromUserId,
                            withdrawUserId = withdrawUserId,
                            withdrawFromUserId = withdrawFromUserId,
                            myUserId = cur.currentUserId,
                            peerTitle = c.title
                        )
                    )
                } else c
            }
            cur.copy(messagesByPeer = nextMap, conversations = nextConvs)
        }
    }

    private fun applyLocalDelete(peerId: String, targetMsgId: String) {
        if (targetMsgId.isEmpty()) return
        _state.update { cur ->
            val nextMap = cur.messagesByPeer.toMutableMap()
            var targetPeer = peerId
            if (targetPeer.isEmpty() || nextMap[targetPeer]?.none { it.id == targetMsgId } == true) {
                targetPeer = cur.messagesByPeer.entries.firstOrNull { (_, v) -> v.any { it.id == targetMsgId } }?.key ?: targetPeer
            }
            val existing = nextMap[targetPeer] ?: return@update cur
            val filtered = existing.filterNot { it.id == targetMsgId }
            nextMap[targetPeer] = filtered
            val last = filtered.lastOrNull()
            val nextConvs = cur.conversations.map { c ->
                if (c.id == targetPeer && c.lastMsgId == targetMsgId) {
                    c.copy(
                        lastContent = last?.content ?: "",
                        lastMsgId = last?.id ?: ""
                    )
                } else c
            }
            cur.copy(messagesByPeer = nextMap, conversations = nextConvs)
        }
    }

    suspend fun sendImageUri(context: Context, conversation: OAChatConversation, uri: Uri) {
        val bytes = withContext(Dispatchers.IO) {
            context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
        }
        if (bytes == null || bytes.isEmpty()) {
            _state.update { it.copy(errorMessage = "无法读取所选图片") }
            return
        }
        val name = queryFileName(context, uri).ifEmpty { "photo_${System.currentTimeMillis()}.jpg" }
        val thumb = makeImageThumbnail(bytes, 220, 55)
        val msgId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val nowMs = System.currentTimeMillis()
        val localFile = saveMediaCacheFile(context, "${msgId}_$name", bytes)

        val pending = OAChatMessage(
            id = msgId,
            fromUserId = _state.value.currentUserId,
            targetId = conversation.id,
            objectName = "RC:ImgMsg",
            content = "[图片]",
            sendTimeMs = nowMs,
            isSending = true,
            imageBase64 = thumb?.second ?: "",
            localFilePath = localFile.absolutePath
        )

        sendPreparedMessage(conversation, pending) { session ->
            val mime = if (name.lowercase(Locale.ROOT).endsWith(".png")) "image/png" else "image/jpeg"
            val mediaId = uploadMedia(bytes, name, mime, "image", "image", conversation, session)
            var thumbId = ""
            if (thumb != null) {
                thumbId = runCatching {
                    uploadMedia(thumb.first, "thumb.jpg", "image/jpeg", "image", "image", conversation, session)
                }.getOrDefault("")
            }
            val sizeStr = if (thumb != null) "${thumb.third.first},${thumb.third.second}" else ""
            val extra = buildExtra(session, msgId, conversation.id)
                .put("thumbnailId", thumbId)
                .put("imgUrl", mediaId)
                .put("imgUri", mediaId)
                .put("size", sizeStr)
            updateMessageFields(conversation.id, msgId) {
                it.copy(imgUri = mediaId, thumbnailId = thumbId)
            }
            JSONObject()
                .put("objectName", "RC:ImgMsg")
                .put("imgUri", mediaId)
                .put("content", thumb?.second ?: "")
                .put("extra", extra.toString())
        }
    }

    suspend fun sendFileUri(context: Context, conversation: OAChatConversation, uri: Uri) {
        val bytes = withContext(Dispatchers.IO) {
            context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
        }
        if (bytes == null || bytes.isEmpty()) {
            _state.update { it.copy(errorMessage = "无法读取所选文件") }
            return
        }
        val name = queryFileName(context, uri).ifEmpty { "file_${System.currentTimeMillis()}.bin" }
        val ext = name.substringAfterLast('.', "").lowercase(Locale.ROOT)
        val isVideo = ext in setOf("mp4", "mov", "m4v", "webm", "3gp", "avi", "mkv")
        val msgId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val nowMs = System.currentTimeMillis()
        val localFile = saveMediaCacheFile(context, "${msgId}_$name", bytes)

        var videoDur = 0
        var thumb: Triple<ByteArray, String, Pair<Int, Int>>? = null
        if (isVideo) {
            val meta = extractVideoThumbnail(localFile)
            videoDur = meta.first
            thumb = meta.second
        }

        val pending = OAChatMessage(
            id = msgId,
            fromUserId = _state.value.currentUserId,
            targetId = conversation.id,
            objectName = "FW:attachmentMsg",
            content = if (isVideo) "[视频] $name" else "[文件] $name",
            sendTimeMs = nowMs,
            isSending = true,
            imageBase64 = thumb?.second ?: "",
            fileName = name,
            fileSize = bytes.size.toLong(),
            fileType = ext,
            videoDuration = videoDur,
            localFilePath = localFile.absolutePath
        )

        sendPreparedMessage(conversation, pending) { session ->
            var thumbId = ""
            if (thumb != null) {
                thumbId = runCatching {
                    uploadMedia(thumb.first, "thumb.jpg", "image/jpeg", "image", "image", conversation, session)
                }.getOrDefault("")
            }
            val mime = MimeTypeMap.getSingleton().getMimeTypeFromExtension(ext) ?: "application/octet-stream"
            val mediaId = uploadMedia(bytes, name, mime, "file", "file", conversation, session)
            val extra = buildExtra(session, msgId, conversation.id)
                .put("fileid", mediaId)
                .put("fileSize", bytes.size)
                .put("file_name", name)
                .put("file_type", ext.ifEmpty { "application/octet-stream" })
            if (isVideo && thumbId.isNotEmpty()) {
                extra.put("thumbnail", "1")
                    .put("thumbnailId", thumbId)
                    .put("duration", videoDur.toString())
                if (thumb != null) {
                    extra.put("thumbnailSize", "${thumb.third.first},${thumb.third.second}")
                }
            }
            updateMessageFields(conversation.id, msgId) {
                it.copy(fileId = mediaId, thumbnailId = thumbId)
            }
            JSONObject()
                .put("objectName", "FW:attachmentMsg")
                .put("content", name)
                .put("extra", extra.toString())
        }
    }

    suspend fun sendVoiceFile(conversation: OAChatConversation, file: File, durationSec: Int) {
        val bytes = withContext(Dispatchers.IO) { runCatching { file.readBytes() }.getOrNull() }
        if (bytes == null || bytes.isEmpty()) {
            _state.update { it.copy(errorMessage = "读取录音文件失败") }
            return
        }
        val b64 = Base64.encodeToString(bytes, Base64.NO_WRAP)
        val safeDur = maxOf(1, durationSec)
        val msgId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val nowMs = System.currentTimeMillis()
        val pending = OAChatMessage(
            id = msgId,
            fromUserId = _state.value.currentUserId,
            targetId = conversation.id,
            objectName = "RC:VcMsg",
            content = "[语音] $safeDur\"",
            sendTimeMs = nowMs,
            isSending = true,
            voiceBase64 = b64,
            voiceDuration = safeDur,
            localFilePath = file.absolutePath
        )
        sendPreparedMessage(conversation, pending) { session ->
            val extra = buildExtra(session, msgId, conversation.id)
            JSONObject()
                .put("objectName", "RC:VcMsg")
                .put("duration", safeDur)
                .put("content", b64)
                .put("extra", extra.toString())
        }
    }

    suspend fun sendShakeMessage(conversation: OAChatConversation) {
        val nowMs = System.currentTimeMillis()
        val last = lastShakeSentAt[conversation.id] ?: 0L
        if (nowMs - last < 60_000L) {
            val hint = OAChatMessage(
                id = UUID.randomUUID().toString().lowercase(Locale.ROOT),
                fromUserId = _state.value.currentUserId,
                targetId = conversation.id,
                objectName = "no-shake",
                content = "您发送窗口抖动过于频繁，请稍后再发。",
                sendTimeMs = nowMs,
                read = true
            )
            _state.update { cur ->
                val nextMap = cur.messagesByPeer.toMutableMap()
                val list = (nextMap[conversation.id] ?: emptyList()) + hint
                nextMap[conversation.id] = list
                cur.copy(messagesByPeer = nextMap)
            }
            return
        }
        lastShakeSentAt[conversation.id] = nowMs
        _state.update {
            it.copy(lastShakePeerId = conversation.id, shakeEventCount = it.shakeEventCount + 1)
        }
        val msgId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val pending = OAChatMessage(
            id = msgId,
            fromUserId = _state.value.currentUserId,
            targetId = conversation.id,
            objectName = "FW:CustomMsg",
            content = "[抖一抖]",
            sendTimeMs = nowMs,
            isSending = true,
            pushType = "weaver_shakeMsg"
        )
        sendPreparedMessage(conversation, pending) { session ->
            val extra = buildExtra(session, msgId, conversation.id)
                .put("pushType", "weaver_shakeMsg")
            JSONObject()
                .put("objectName", "FW:CustomMsg")
                .put("content", "抖一抖")
                .put("extra", extra.toString())
        }
    }

    private suspend fun sendPreparedMessage(
        conversation: OAChatConversation,
        pending: OAChatMessage,
        buildBody: suspend (OAEmpIMSession) -> JSONObject
    ) {
        val msgId = pending.id
        appendMessage(conversation.id, conversation.title, pending, incrementUnread = false)

        try {
            manualDisconnect = false
            conflictDisconnect = false
            connectIfNeeded()
            val session = empSession ?: throw IllegalStateException("未登录 OA IM")
            val body = buildBody(session)

            val toJID = if (conversation.isGroup) {
                "${conversation.id}@group.${session.msgDomain}"
            } else {
                "${conversation.id}|${session.udid.lowercase(Locale.ROOT)}@${session.msgDomain}"
            }
            val stanza = "<message id='$msgId' to='${escapeAttr(toJID)}' from='${escapeAttr(session.fullJID)}' type='chat' xmlns='jabber:client'><body>${escapeText(body.toString())}</body></message>"

            val timeoutJob = scope.launch {
                delay(15_000)
                if (pendingOutgoing.remove(msgId) != null) {
                    markMessageSent(conversation.id, msgId, "发送超时，未收到服务器回执")
                    _state.update { it.copy(errorMessage = "消息未确认送达，请检查连接后重试") }
                }
            }
            pendingOutgoing[msgId] = conversation.id to timeoutJob

            withContext(Dispatchers.IO) {
                wsSendText(stanza)
            }
        } catch (e: Exception) {
            pendingOutgoing.remove(msgId)?.second?.cancel()
            markMessageSent(conversation.id, msgId, e.message ?: "发送失败")
            _state.update { it.copy(errorMessage = "发送失败：${e.message}") }
        }
    }

    private fun buildExtra(session: OAEmpIMSession, msgId: String, receiverId: String): JSONObject =
        JSONObject()
            .put("senderid", session.userId)
            .put("msg_id", msgId)
            .put("countids", "")
            .put("receiverids", receiverId)
            .put("bubblecolor", "")
            .put("issetted", "")
            .put("msg_at_userid", "")

    private fun updateMessageFields(peerId: String, msgId: String, transform: (OAChatMessage) -> OAChatMessage) {
        _state.update { cur ->
            val list = cur.messagesByPeer[peerId] ?: return@update cur
            val nextMap = cur.messagesByPeer.toMutableMap()
            nextMap[peerId] = list.map { if (it.id == msgId) transform(it) else it }
            cur.copy(messagesByPeer = nextMap)
        }
    }

    suspend fun loadImageBytes(context: Context, msg: OAChatMessage, fullResolution: Boolean, groupId: String? = null): ByteArray? =
        withContext(Dispatchers.IO) {
            if (msg.localFilePath.isNotEmpty()) {
                val f = File(msg.localFilePath)
                if (f.exists() && f.length() > 0) return@withContext runCatching { f.readBytes() }.getOrNull()
            }
            if (!fullResolution && msg.imageBase64.isNotEmpty()) {
                decodeBase64Payload(msg.imageBase64)?.let { if (it.isNotEmpty()) return@withContext it }
            }
            val targetId = if (fullResolution) {
                msg.imgUri.ifEmpty { msg.thumbnailId }
            } else {
                msg.thumbnailId.ifEmpty { msg.imgUri }
            }
            if (targetId.isEmpty()) return@withContext decodeBase64Payload(msg.imageBase64)
            mediaDataCache.get(targetId)?.let { return@withContext it }
            val file = runCatching { downloadMediaFile(context, targetId, groupId, "$targetId.jpg") }.getOrNull()
            val bytes = file?.let { runCatching { it.readBytes() }.getOrNull() }
            if (bytes != null && bytes.isNotEmpty()) {
                mediaDataCache.put(targetId, bytes)
                return@withContext bytes
            }
            decodeBase64Payload(msg.imageBase64)
        }

    suspend fun downloadMediaFile(context: Context, mediaId: String, groupId: String? = null, fileName: String? = null): File =
        withContext(Dispatchers.IO) {
            require(mediaId.isNotEmpty()) { "缺少媒体标识 media_id" }
            connectIfNeeded()
            val session = empSession ?: throw IllegalStateException("未登录 OA IM")
            val safe = (fileName ?: "$mediaId.bin").replace(Regex("[/:\\\\]"), "_")
            val dir = File(context.cacheDir, "exports").apply { mkdirs() }
            val dest = File(dir, "${mediaId}_$safe")
            if (dest.exists() && dest.length() > 0) return@withContext dest

            val sb = StringBuilder("${session.empBaseUrl}/emp/api/media/get?media_id=${java.net.URLEncoder.encode(mediaId, "UTF-8")}&emaccesstk=${java.net.URLEncoder.encode(session.accessToken, "UTF-8")}")
            if (!groupId.isNullOrEmpty()) sb.append("&groupid=${java.net.URLEncoder.encode(groupId, "UTF-8")}")
            val conn = (URL(sb.toString()).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 20_000
                readTimeout = 60_000
                setRequestProperty("emaccesstk", session.accessToken)
            }
            try {
                val code = conn.responseCode
                val data = (if (code in 200..299) conn.inputStream else conn.errorStream)?.use { it.readBytes() } ?: ByteArray(0)
                if (code != 200 || data.isEmpty()) {
                    throw OANetException("下载媒体失败 (HTTP $code)")
                }
                dest.writeBytes(data)
                dest
            } finally {
                conn.disconnect()
            }
        }

    fun togglePlayVoice(context: Context, msg: OAChatMessage, groupId: String? = null) {
        if (_state.value.playingVoiceMsgId == msg.id) {
            stopVoicePlayback()
            return
        }
        stopVoicePlayback()
        scope.launch {
            try {
                val file = when {
                    msg.localFilePath.isNotEmpty() && File(msg.localFilePath).exists() -> File(msg.localFilePath)
                    msg.voiceBase64.isNotEmpty() -> {
                        val bytes = decodeBase64Payload(msg.voiceBase64) ?: throw IllegalStateException("语音编码无效")
                        val ext = detectAudioExt(bytes)
                        val dir = File(context.cacheDir, "oa_voice").apply { mkdirs() }
                        File(dir, "${msg.id}.$ext").apply { if (!exists()) writeBytes(bytes) }
                    }
                    msg.fileId.isNotEmpty() -> downloadMediaFile(context, msg.fileId, groupId, "${msg.fileId}.amr")
                    else -> throw IllegalStateException("语音内容为空")
                }
                val mp = MediaPlayer()
                mp.setDataSource(file.absolutePath)
                mp.prepare()
                mp.setOnCompletionListener {
                    runCatching { it.release() }
                    if (mediaPlayer === it) mediaPlayer = null
                    _state.update { s -> if (s.playingVoiceMsgId == msg.id) s.copy(playingVoiceMsgId = null) else s }
                }
                mp.start()
                mediaPlayer = mp
                _state.update { it.copy(playingVoiceMsgId = msg.id) }
            } catch (e: Exception) {
                _state.update { it.copy(playingVoiceMsgId = null, errorMessage = "语音播放失败：${e.message}") }
            }
        }
    }

    fun stopVoicePlayback() {
        runCatching { mediaPlayer?.stop() }
        runCatching { mediaPlayer?.release() }
        mediaPlayer = null
        _state.update { it.copy(playingVoiceMsgId = null) }
    }

    private fun uploadMedia(
        data: ByteArray,
        filename: String,
        mimeType: String,
        mediaType: String,
        from: String,
        conversation: OAChatConversation,
        session: OAEmpIMSession
    ): String {
        val boundary = "----AkszyMedia${UUID.randomUUID().toString().replace("-", "")}"
        val conn = (URL("${session.empBaseUrl}/emp/api/media/upload").openConnection() as HttpURLConnection).apply {
            requestMethod = "POST"
            doOutput = true
            connectTimeout = 20_000
            readTimeout = 120_000
            setRequestProperty("emaccesstk", session.accessToken)
            setRequestProperty("access_token", session.accessToken)
            setRequestProperty("Content-Type", "multipart/form-data; boundary=$boundary")
        }
        val fields = listOf(
            "type" to mediaType,
            "from" to from,
            "targetid" to conversation.id,
            "touserids" to if (conversation.isGroup) "" else conversation.id,
            "togroupids" to if (conversation.isGroup) conversation.id else ""
        )
        try {
            conn.outputStream.use { out ->
                for ((k, v) in fields) {
                    out.write("--$boundary\r\nContent-Disposition: form-data; name=\"$k\"\r\n\r\n$v\r\n".toByteArray(Charsets.UTF_8))
                }
                out.write("--$boundary\r\nContent-Disposition: form-data; name=\"media\"; filename=\"$filename\"\r\nContent-Type: $mimeType\r\n\r\n".toByteArray(Charsets.UTF_8))
                out.write(data)
                out.write("\r\n--$boundary--\r\n".toByteArray(Charsets.UTF_8))
                out.flush()
            }
            val code = conn.responseCode
            val raw = (if (code in 200..299) conn.inputStream else conn.errorStream)?.bufferedReader(Charsets.UTF_8)?.readText().orEmpty()
            val json = runCatching { JSONObject(raw) }.getOrNull()
            val mediaId = json?.optString("media_id").orEmpty()
            if (code != 200 || json?.optInt("errcode", -1) != 0 || mediaId.isEmpty()) {
                val msg = json?.optString("errmsg").orEmpty().ifEmpty { "HTTP $code" }
                throw OANetException("上传失败：$msg")
            }
            return mediaId
        } finally {
            conn.disconnect()
        }
    }

    // MARK: - EMP 认证与令牌获取

    private suspend fun authenticateEMPAndGetToken(): OAEmpIMSession = withContext(Dispatchers.IO) {
        var lastError: Throwable? = null
        for (attempt in 0 until 2) {
            try {
                if (attempt > 0) {
                    OANet.bootstrapFromCAS(forceRefreshPortal = true)
                }
                val appTest = OANet.getOAJSON("/api/ec/dev/app/test")
                val ssoObj = OANet.getOAJSON("/api/ec/dev/app/getSSOCode")

                val ecId = appTest.optString("ec_id")
                val keycode = ssoObj.optString("keycode")
                val empBase = appTest.optString("em_url_open").ifEmpty { "http://oa.akszy.com:8999" }.trimEnd('/')
                if (ecId.isEmpty() || keycode.isEmpty()) {
                    throw OANetException("无法获取 OA 单点凭据（ec_id/keycode 为空）")
                }

                val loginBody = JSONObject()
                    .put("ec_auth_code", keycode)
                    .put("ec_id", ecId)
                    .put("login_type", 1)
                    .put("client_type", 5)
                    .put("lang_type", "zh")
                    .put("os_version", "android")
                    .put("user_agent", "Mozilla/5.0 (Linux; Android)")
                    .put("client_model", "mobile")
                    .put("client_version", "20240822sp2")
                    .put("account_type", 0)
                val loginRes = httpJson("POST", "$empBase/emp/passport/eclogin", loginBody, null)
                val accessToken = loginRes.optString("access_token")
                if (loginRes.optInt("errcode", -1) != 0 || accessToken.isEmpty()) {
                    throw OANetException(loginRes.optString("errmsg").ifEmpty { "E-Mobile 单点登录失败" })
                }

                val tokenRes = httpJson("GET", "$empBase/emp/api/msg/gettoken", null, accessToken)
                val msgToken = tokenRes.optString("msg_token")
                if (tokenRes.optInt("errcode", -1) != 0 || msgToken.isEmpty()) {
                    throw OANetException(tokenRes.optString("errmsg").ifEmpty { "获取 IM 令牌失败" })
                }

                val host = tokenRes.optString("pc_api_ip").ifEmpty { tokenRes.optString("api_ip") }.ifEmpty { "oa.akszy.com" }
                val port = tokenRes.optString("pc_port").ifEmpty { "7070" }.toIntOrNull() ?: 7070
                val domain = tokenRes.optString("msg_domain").ifEmpty { "weaver" }
                val userId = tokenRes.optString("msg_user_id").ifEmpty { loginRes.optString("base_user_id") }
                val userName = loginRes.optString("base_user_name")
                val udid = tokenRes.optString("msg_udid")
                val encrypt = tokenRes.optInt("pc_encrypt", 0) == 1
                val revokeLimit = if (tokenRes.has("revoke_limit")) {
                    tokenRes.optString("revoke_limit").toIntOrNull()
                } else null

                return@withContext OAEmpIMSession(empBase, accessToken, userId, userName, udid, msgToken, domain, host, port, encrypt, revokeLimit)
            } catch (e: Throwable) {
                lastError = e
                if (attempt == 0 && e.message?.contains("需要统一认证（CAS）票据") != true) {
                    delay(350L)
                } else {
                    throw e
                }
            }
        }
        throw (lastError ?: OANetException("E-Mobile 单点登录失败"))
    }

    private fun fetchSimpleProfiles(ids: List<String>, session: OAEmpIMSession): Map<String, Triple<String, String, String>> {
        val body = JSONObject()
            .put("userlist", JSONArray(ids.distinct()))
            .put("grouplist", JSONArray())
            .put("agentlist", JSONArray())
            .put("tenantlist", JSONArray())
        val res = runCatching {
            httpJson("POST", "${session.empBaseUrl}/emp/api/msg/userinfo/simplelist", body, session.accessToken)
        }.getOrNull() ?: return emptyMap()
        val arr = res.optJSONArray("userlist") ?: return emptyMap()
        val out = mutableMapOf<String, Triple<String, String, String>>()
        for (i in 0 until arr.length()) {
            val u = arr.optJSONObject(i) ?: continue
            val id = u.optString("base_user_id").ifEmpty { u.optString("id") }
            if (id.isEmpty()) continue
            val name = u.optString("base_user_name").ifEmpty { u.optString("name") }
            val pos = u.optString("position")
            val wsIconRaw = u.optString("work_cond_icon")
            val wsIconClean = if (wsIconRaw.contains("/") || wsIconRaw.contains(".")) "" else wsIconRaw
            val ws = listOf(wsIconClean, u.optString("work_cond_txt"))
                .filter { it.isNotEmpty() }.joinToString(" ")
            out[id] = Triple(name, pos, ws)
        }
        return out
    }

    private fun httpJson(method: String, urlStr: String, body: JSONObject?, accessToken: String?): JSONObject {
        val conn = (URL(urlStr).openConnection() as HttpURLConnection).apply {
            requestMethod = method
            connectTimeout = 15000
            readTimeout = 15000
            setRequestProperty("Accept", "application/json")
            if (accessToken != null) {
                setRequestProperty("emaccesstk", accessToken)
                setRequestProperty("access_token", accessToken)
            }
            if (body != null) {
                doOutput = true
                setRequestProperty("Content-Type", "application/json; charset=UTF-8")
            }
        }
        try {
            if (body != null) {
                conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
            }
            val code = conn.responseCode
            val stream = if (code in 200..399) conn.inputStream else (conn.errorStream ?: conn.inputStream)
            val txt = stream?.bufferedReader(Charsets.UTF_8)?.use { it.readText() }.orEmpty()
            if (code !in 200..299) {
                val errObj = runCatching { JSONObject(txt) }.getOrNull()
                val errMsg = errObj?.optString("errmsg").orEmpty()
                val errCode = errObj?.optInt("errcode", 0) ?: 0
                val msg = when {
                    errMsg.isNotEmpty() -> "$errMsg (HTTP $code)"
                    errCode != 0 -> "EMP 请求失败 (errcode $errCode, HTTP $code)"
                    else -> "EMP 请求失败 (HTTP $code)"
                }
                throw OAEmpApiException(code, errCode, msg)
            }
            return runCatching { JSONObject(txt) }.getOrElse {
                throw OANetException("EMP 接口返回非 JSON")
            }
        } finally {
            conn.disconnect()
        }
    }

    // MARK: - RFC 6455 WebSocket + XMPP CRAM-MD5

    private suspend fun openWebSocketAndAuth(session: OAEmpIMSession) = withContext(Dispatchers.IO) {
        tearDownTransport()

        val rawSock = if (session.wsEncrypt) {
            (SSLSocketFactory.getDefault().createSocket() as javax.net.ssl.SSLSocket).apply {
                sslParameters = sslParameters.apply {
                    endpointIdentificationAlgorithm = "HTTPS"
                }
            }
        } else {
            Socket()
        }
        rawSock.connect(InetSocketAddress(session.wsHost, session.wsPort), 12000)
        rawSock.soTimeout = 0

        val bis = BufferedInputStream(rawSock.getInputStream())
        val bos = BufferedOutputStream(rawSock.getOutputStream())

        val keyBytes = ByteArray(16).also { SecureRandom().nextBytes(it) }
        val wsKey = Base64.encodeToString(keyBytes, Base64.NO_WRAP)
        val handshakeReq = buildString {
            append("GET /ws/ HTTP/1.1\r\n")
            append("Host: ${session.wsHost}:${session.wsPort}\r\n")
            append("Upgrade: websocket\r\n")
            append("Connection: Upgrade\r\n")
            append("Sec-WebSocket-Key: $wsKey\r\n")
            append("Sec-WebSocket-Version: 13\r\n")
            append("Sec-WebSocket-Protocol: xmpp\r\n\r\n")
        }
        bos.write(handshakeReq.toByteArray(Charsets.UTF_8))
        bos.flush()

        val headerBuf = StringBuilder()
        while (true) {
            val line = readHttpLine(bis) ?: throw EOFException("WebSocket 握手关闭")
            if (line.isEmpty()) break
            headerBuf.append(line).append('\n')
        }
        if (!headerBuf.toString().contains("101")) {
            rawSock.close()
            throw OANetException("WebSocket 升级失败")
        }

        socket = rawSock
        input = bis
        output = bos

        val def = CompletableDeferred<Unit>()
        handshakeDeferred = def
        handshakeStage = 1

        receiveJob = scope.launch {
            try {
                while (isActive) {
                    val text = wsReadTextFrame(bis) ?: break
                    handleFrame(text, session)
                }
            } catch (e: Exception) {
                if (isActive) {
                    handleTransportError(e)
                }
            }
        }

        wsSendText("<open to='${escapeAttr(session.msgDomain)}' xmlns='urn:ietf:params:xml:ns:xmpp-framing' version='1.0'/>")
        withTimeout(15000) { def.await() }
    }

    private fun handleTransportError(e: Exception) {
        val wasConnected = _state.value.isConnected
        heartbeatJob?.cancel()
        heartbeatJob = null
        pendingHeartbeatId = null
        runCatching { socket?.close() }
        socket = null
        input = null
        output = null
        _state.update { it.copy(isConnected = false) }
        handshakeDeferred?.completeExceptionally(e)
        handshakeDeferred = null
        pendingIQs.forEach { (_, d) -> d.completeExceptionally(e) }
        pendingIQs.clear()
        val out = pendingOutgoing.toMap()
        pendingOutgoing.clear()
        out.forEach { (msgId, pair) ->
            pair.second.cancel()
            markMessageSent(pair.first, msgId, "连接断开，未确认送达")
        }
        val withdraws = pendingWithdraws.toMap()
        pendingWithdraws.clear()
        withdraws.forEach { (_, d) ->
            d.complete(WithdrawServerOutcome.Rejected("连接已断开"))
        }
        if (conflictDisconnect) {
            _state.update { it.copy(errorMessage = "当前账号已在其他手机端登录，点击重连可重新上线") }
            return
        }
        if (wasConnected) {
            _state.update { it.copy(errorMessage = "聊天连接已断开，正在自动重连…") }
        }
        scheduleReconnect()
    }

    private fun scheduleReconnect() {
        if (manualDisconnect || conflictDisconnect) return
        reconnectJob?.cancel()
        reconnectAttempt += 1
        val delayMs = (2000L * (1 shl minOf(reconnectAttempt - 1, 3))).coerceAtMost(20_000L)
        reconnectJob = scope.launch {
            delay(delayMs)
            if (manualDisconnect || conflictDisconnect || _state.value.isConnected) return@launch
            ensureConnectedAndRefresh(appContext)
        }
    }

    private fun startHeartbeat() {
        heartbeatJob?.cancel()
        lastPongMs = System.currentTimeMillis()
        pendingHeartbeatId = null
        heartbeatJob = scope.launch {
            while (isActive) {
                delay(20_000)
                if (!_state.value.isConnected) break
                val now = System.currentTimeMillis()
                if (pendingHeartbeatId != null && now - lastPongMs > 25_000) {
                    handleTransportError(IllegalStateException("心跳超时"))
                    break
                }
                val id = "hb_${UUID.randomUUID().toString().take(8)}"
                pendingHeartbeatId = id
                try {
                    wsSendText("<iq id='$id' xmlns='jabber:client' type='get'><ping xmlns='urn:xmpp:ping'/></iq>")
                } catch (e: Exception) {
                    if (isActive) handleTransportError(e)
                    break
                }
            }
        }
    }

    private suspend fun sendIQ(xmlns: String, type: String, jsonBody: String): ParsedStanza {
        if (!_state.value.isConnected) throw IllegalStateException("聊天未连接")
        val session = empSession ?: throw IllegalStateException("无 IM 会话")
        val iqId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val def = CompletableDeferred<ParsedStanza>()
        pendingIQs[iqId] = def
        val xml = "<iq id='$iqId' xmlns='${escapeAttr(xmlns)}' type='$type' to='${escapeAttr(session.msgDomain)}'><query>${escapeText(jsonBody)}</query></iq>"
        withContext(Dispatchers.IO) { wsSendText(xml) }
        return try {
            withTimeout(15000) { def.await() }
        } finally {
            pendingIQs.remove(iqId)
        }
    }

    private fun handleFrame(xml: String, session: OAEmpIMSession) {
        if (xml.contains("<conflict")) {
            conflictDisconnect = true
            _state.update { it.copy(errorMessage = "当前账号已在其他手机端登录，点击重连可重新上线") }
        }
        if (xml.contains("<close ") && xml.contains("xmpp-framing")) {
            handleTransportError(IllegalStateException("服务端关闭连接"))
            return
        }
        val stanzas = parseStanzas(xml)
        if (stanzas.isEmpty()) return

        for (stanza in stanzas) {
            if (stanza.hasConflict || stanza.name == "error" || stanza.name == "stream:error") {
                if (stanza.hasConflict) {
                    conflictDisconnect = true
                    _state.update { it.copy(errorMessage = "当前账号已在其他手机端登录，点击重连可重新上线") }
                    handleTransportError(IllegalStateException("同端冲突下线"))
                    return
                }
                continue
            }

            when (handshakeStage) {
                1 -> { if (stanza.name == "open") handshakeStage = 2; continue }
                2 -> {
                    handshakeStage = 3
                    wsSendText("<auth xmlns='urn:ietf:params:xml:ns:xmpp-sasl' mechanism='CRAM-MD5'/>")
                    continue
                }
                3 -> {
                    if (stanza.name == "challenge") {
                        val chalRaw = Base64.decode(stanza.rootText.trim(), Base64.DEFAULT)
                        val hex = hmacMd5Hex(session.msgToken, chalRaw)
                        val plain = "${session.xmppNode} $hex"
                        val respB64 = Base64.encodeToString(plain.toByteArray(Charsets.UTF_8), Base64.NO_WRAP)
                        handshakeStage = 4
                        wsSendText("<response xmlns='urn:ietf:params:xml:ns:xmpp-sasl'>$respB64</response>")
                    } else {
                        handshakeDeferred?.completeExceptionally(OANetException("未收到 XMPP SASL 质询"))
                    }
                    continue
                }
                4 -> {
                    if (stanza.name == "success") {
                        handshakeStage = 5
                        wsSendText("<open to='${escapeAttr(session.msgDomain)}' xmlns='urn:ietf:params:xml:ns:xmpp-framing' version='1.0'/>")
                    } else {
                        handshakeDeferred?.completeExceptionally(OANetException("XMPP CRAM-MD5 认证失败"))
                    }
                    continue
                }
                5 -> { if (stanza.name == "open") handshakeStage = 6; continue }
                6 -> {
                    handshakeStage = 7
                    wsSendText("<iq type='set' id='bind_1' xmlns='jabber:client'><bind xmlns='urn:ietf:params:xml:ns:xmpp-bind'><resource>mobile</resource></bind></iq>")
                    continue
                }
                7 -> {
                    handshakeStage = 8
                    wsSendText("<iq type='set' id='sess_1' xmlns='jabber:client'><session xmlns='urn:ietf:params:xml:ns:xmpp-session'/></iq>")
                    continue
                }
                8 -> {
                    handshakeStage = 9
                    val presId = "${UUID.randomUUID().toString().lowercase(Locale.ROOT)}:sendPresence"
                    wsSendText("<presence xmlns='jabber:client' id='$presId'><device>mobile</device><priority>1</priority></presence>")
                    handshakeDeferred?.complete(Unit)
                    handshakeDeferred = null
                    continue
                }
            }

            if (stanza.name == "iq") {
                val id = stanza.attrs["id"]
                if (!id.isNullOrEmpty()) {
                    if (id.startsWith("hb_")) {
                        lastPongMs = System.currentTimeMillis()
                        if (pendingHeartbeatId == id) pendingHeartbeatId = null
                        continue
                    }
                    pendingIQs.remove(id)?.complete(stanza)
                }
                continue
            }

            if (stanza.name == "presence") {
                handlePresenceStanza(stanza)
                continue
            }

            if (stanza.name == "message") {
                handleIncomingMessage(stanza, session)
            }
        }
    }

    suspend fun queryOnlineStatus(userIds: List<String>) {
        val unique = userIds.map { it.trim() }.filter { it.isNotEmpty() }.distinct()
        if (unique.isEmpty()) return
        runCatching {
            connectIfNeeded()
            val arr = JSONArray(unique)
            val iq = sendIQ("http://weaver.com.cn/statuswithoutsub", "get", arr.toString())
            val raw = iq.queryText.trim().ifEmpty { "[]" }
            val entries = mutableListOf<JSONObject>()
            when {
                raw.startsWith("[") -> {
                    val jArr = JSONArray(raw)
                    for (i in 0 until jArr.length()) jArr.optJSONObject(i)?.let { entries.add(it) }
                }
                raw.startsWith("{") -> {
                    val obj = JSONObject(raw)
                    val cArr = obj.optJSONArray("content")
                    if (cArr != null) {
                        for (i in 0 until cArr.length()) cArr.optJSONObject(i)?.let { entries.add(it) }
                    } else {
                        entries.add(obj)
                    }
                }
            }
            if (entries.isEmpty()) return
            _state.update { cur ->
                val map = cur.onlineStatusByUser.toMutableMap()
                for (entry in entries) {
                    val allSet = mutableSetOf<String>()
                    val allArr = entry.optJSONArray("allOnlineUsers")
                    if (allArr != null) {
                        for (i in 0 until allArr.length()) {
                            val uid = allArr.optString(i)
                            if (uid.isNotEmpty()) {
                                allSet.add(uid)
                                map[uid] = OAOnlineState.BOTH
                            }
                        }
                    }
                    val onArr = entry.optJSONArray("onlineUsers")
                    if (onArr != null) {
                        for (i in 0 until onArr.length()) {
                            val token = onArr.optString(i)
                            if (token.isEmpty()) continue
                            val uid = token.substringBefore("/")
                            if (uid.isNotEmpty() && !allSet.contains(uid)) {
                                val dev = if (token.contains("/")) token.substringAfter("/") else "pc"
                                map[uid] = OAOnlineState.fromToken(dev)
                            }
                        }
                    }
                    val offArr = entry.optJSONArray("offlineUsers")
                    if (offArr != null) {
                        for (i in 0 until offArr.length()) {
                            val uid = offArr.optString(i)
                            if (uid.isNotEmpty()) map[uid] = OAOnlineState.OFFLINE
                        }
                    }
                }
                cur.copy(onlineStatusByUser = map)
            }
        }
    }

    private fun handlePresenceStanza(stanza: ParsedStanza) {
        val rawStatus = stanza.statusText
            .replace("&quot;", "\"")
            .replace("&apos;", "'")
            .replace("&amp;", "&")
            .trim()
        if (rawStatus.startsWith("[")) {
            val arr = runCatching { JSONArray(rawStatus) }.getOrNull() ?: return
            _state.update { cur ->
                val map = cur.onlineStatusByUser.toMutableMap()
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    val keys = obj.keys()
                    while (keys.hasNext()) {
                        val uid = keys.next()
                        map[uid] = OAOnlineState.fromToken(obj.optString(uid))
                    }
                }
                cur.copy(onlineStatusByUser = map)
            }
            return
        }
        val fromAttr = stanza.attrs["from"].orEmpty()
        if (fromAttr.isNotEmpty()) {
            val uid = fromAttr.substringBefore("@").substringBefore("|")
            if (uid.isEmpty()) return
            val pType = stanza.attrs["type"].orEmpty().lowercase(Locale.ROOT)
            val next = if (pType == "unavailable") OAOnlineState.OFFLINE else OAOnlineState.fromToken(stanza.deviceText.ifEmpty { "pc" })
            _state.update { cur ->
                val map = cur.onlineStatusByUser.toMutableMap()
                map[uid] = next
                cur.copy(onlineStatusByUser = map)
            }
        }
    }

    suspend fun fetchContactDetail(
        userId: String,
        fallbackTitle: String = "",
        fallbackPosition: String = ""
    ): OAContactPerson = withContext(Dispatchers.IO) {
        runCatching {
            val session = ensureEmpSession()
            val infoJSON = httpJson(
                "GET",
                "${session.empBaseUrl}/emp/api/baseuser/get?id=${java.net.URLEncoder.encode(userId, "UTF-8")}",
                null,
                session.accessToken
            )
            val arr = infoJSON.optJSONArray("userlist")
            val u = if (arr != null && arr.length() > 0) arr.optJSONObject(0) ?: infoJSON else infoJSON
            val deptsArr = u.optJSONArray("deptlist")
            val pathArr = if (deptsArr != null && deptsArr.length() > 0) deptsArr.optJSONObject(0)?.optJSONArray("path") else null
            val deptNames = mutableListOf<String>()
            if (pathArr != null) {
                for (i in 0 until pathArr.length()) {
                    pathArr.optString(i).takeIf { it.isNotEmpty() }?.let { deptNames.add(it) }
                }
            }
            val subCom = u.optString("tenant_name").ifEmpty { deptNames.firstOrNull().orEmpty() }
            val dept = if (deptNames.size > 1) deptNames.drop(1).joinToString(" · ") else deptNames.joinToString(" · ")
            OAContactPerson(
                id = userId,
                name = u.optString("name").ifEmpty { infoJSON.optString("base_user_name") }.ifEmpty { fallbackTitle.ifEmpty { "同事 $userId" } },
                workcode = u.optString("workcode"),
                department = dept,
                subCompany = subCom,
                jobTitle = u.optString("position").ifEmpty { fallbackPosition },
                mobile = u.optString("mobile").ifEmpty { u.optString("telephone") },
                email = u.optString("email")
            )
        }.getOrElse {
            OAContactPerson(
                id = userId,
                name = fallbackTitle.ifEmpty { "同事 $userId" },
                workcode = "",
                department = "",
                subCompany = "",
                jobTitle = fallbackPosition,
                mobile = "",
                email = ""
            )
        }
    }

    private class OAEmpApiException(
        val httpStatus: Int,
        val errCode: Int,
        message: String
    ) : Exception(message)

    /** 对齐官方 E-Mobile 7 src/common/error.js 的全部无效 token 错误码 */
    private val empAuthExpiredErrCodes = setOf(42001, 41025, 41001, 40001, 125, -3)

    private fun checkEmpError(res: JSONObject, fallback: String) {
        val code = res.optInt("errcode", 0)
        if (code != 0) {
            throw OAEmpApiException(200, code, res.optString("errmsg").ifEmpty { "$fallback (errcode $code)" })
        }
    }

    private fun isEmpAuthFailure(t: Throwable): Boolean =
        t is OAEmpApiException && (t.httpStatus == 401 || t.httpStatus == 403 || t.errCode in empAuthExpiredErrCodes)

    /** 仅限只读查询使用：按 HTTP 401/403 或明确 errcode 自动续签并重试一次 */
    private suspend fun <T> withFreshEmpSession(work: suspend (OAEmpIMSession) -> T): Pair<OAEmpIMSession, T> {
        val first = ensureEmpSession()
        return try {
            first to work(first)
        } catch (t: Throwable) {
            if (!isEmpAuthFailure(t)) throw t
            SessionStorage.clearEmpSession()
            empSession = null
            val refreshed = authenticateEMPAndGetToken()
            empSession = refreshed
            SessionStorage.saveEmpSessionJson(refreshed.toJson())
            _state.update { it.copy(currentUserId = refreshed.userId, currentUserName = refreshed.userName) }
            refreshed to work(refreshed)
        }
    }

    suspend fun fetchMyProfileDetail(): OAEmpUserDetail = withContext(Dispatchers.IO) {
        val (session, infoJSON) = withFreshEmpSession { s ->
            val json = httpJson(
                "GET",
                "${s.empBaseUrl}/emp/api/baseuser/get?id=${java.net.URLEncoder.encode(s.userId, "UTF-8")}",
                null,
                s.accessToken
            )
            checkEmpError(json, "读取 OA 个人资料失败")
            json
        }
        val arr = infoJSON.optJSONArray("userlist")
        val u = if (arr != null && arr.length() > 0) arr.optJSONObject(0) ?: infoJSON else infoJSON
        val deptsArr = u.optJSONArray("deptlist")
        val pathArr = if (deptsArr != null && deptsArr.length() > 0) deptsArr.optJSONObject(0)?.optJSONArray("path") else null
        val deptNames = mutableListOf<String>()
        if (pathArr != null) {
            for (i in 0 until pathArr.length()) {
                pathArr.optString(i).takeIf { it.isNotEmpty() }?.let { deptNames.add(it) }
            }
        }
        val avatarObj = u.optJSONObject("avatar") ?: JSONObject()
        val rawWCText = u.optString("work_cond_txt").trim()
        val rawWCIcon = u.optString("work_cond_icon").trim()
        var cleanWCIcon = if (rawWCIcon.contains("/") || rawWCIcon.contains(".")) "" else rawWCIcon
        var cleanWCText = rawWCText
        // 某些 E-Mobile 版本 baseuser/get 不返回实时 work_cond_*，兜底从 simplelist 读取（与聊天列表同源）
        if (cleanWCText.isEmpty()) {
            val simpleBody = JSONObject()
                .put("userlist", JSONArray(listOf(session.userId)))
                .put("grouplist", JSONArray())
                .put("agentlist", JSONArray())
                .put("tenantlist", JSONArray())
            val simpleRes = runCatching {
                httpJson("POST", "${session.empBaseUrl}/emp/api/msg/userinfo/simplelist", simpleBody, session.accessToken)
            }.getOrNull()
            val su = simpleRes?.optJSONArray("userlist")?.optJSONObject(0)
            if (su != null) {
                val st = su.optString("work_cond_txt").trim()
                val si = su.optString("work_cond_icon").trim()
                val siClean = if (si.contains("/") || si.contains(".")) "" else si
                if (st.isNotEmpty()) cleanWCText = st
                if (cleanWCIcon.isEmpty() && siClean.isNotEmpty()) cleanWCIcon = siClean
            }
        }
        val detail = OAEmpUserDetail(
            userId = session.userId,
            name = u.optString("name").ifEmpty { infoJSON.optString("base_user_name") },
            workCode = listOf(
                u.optString("workcode"),
                u.optString("work_code"),
                u.optString("workCode"),
                u.optString("loginid"),
                u.optString("login_id"),
                u.optString("emp_no")
            ).firstOrNull { it.isNotBlank() }.orEmpty(),
            department = deptNames.joinToString(" · "),
            position = u.optString("position"),
            gender = u.optInt("gender", 1),
            mobile = u.optString("mobile"),
            telephone = u.optString("telephone"),
            otherphone = u.optString("otherphone"),
            email = u.optString("email"),
            nickName = u.optString("nick_name"),
            avatarMediaId = avatarObj.optString("media_id"),
            avatarShowName = avatarObj.optString("show_name"),
            avatarShowColor = avatarObj.optString("show_color").ifEmpty { "#55B1F9" },
            workCondText = cleanWCText,
            workCondIcon = cleanWCIcon,
            tenantName = u.optString("tenant_name")
        )
        var presets = _state.value.workCondPresets
        if (presets.isEmpty()) {
            val wcJSON = runCatching { httpJson("GET", "${session.empBaseUrl}/emp/api/baseuser/workcond/list", null, session.accessToken) }.getOrNull()
            if (wcJSON != null) {
                val list = mutableListOf<OAWorkCondPreset>()
                val seenTexts = mutableSetOf<String>()
                for (key in listOf("syslist", "commonlist")) {
                    val jArr = wcJSON.optJSONArray(key) ?: continue
                    for (i in 0 until jArr.length()) {
                        val it = jArr.optJSONObject(i) ?: continue
                        val txt = it.optString("work_cond_txt").trim()
                        if (txt.isNotEmpty() && seenTexts.add(txt)) {
                            list.add(OAWorkCondPreset(it.optString("id").ifEmpty { "${key}_$i" }, txt, it.optString("work_cond_icon")))
                        }
                    }
                }
                presets = list
            }
        }
        _state.update { it.copy(myEmpProfile = detail, workCondPresets = presets) }
        detail
    }

    suspend fun updateMyProfile(
        name: String? = null,
        gender: Int? = null,
        email: String? = null,
        mobile: String? = null,
        telephone: String? = null,
        otherphone: String? = null,
        nickName: String? = null,
        newAvatarBytes: ByteArray? = null
    ) = withContext(Dispatchers.IO) {
        val payload = JSONObject()
        if (name != null) payload.put("base_user_name", name.trim())
        if (gender != null) payload.put("gender", gender)
        if (email != null) payload.put("email", email.trim())
        if (mobile != null) payload.put("mobile", mobile.trim())
        if (telephone != null) payload.put("telephone", telephone.trim())
        if (otherphone != null) payload.put("otherphone", otherphone.trim())
        if (nickName != null) payload.put("nick_name", nickName.trim())
        val hasAvatar = newAvatarBytes != null && newAvatarBytes.isNotEmpty()
        if (payload.length() == 0 && !hasAvatar) return@withContext

        // 写操作（含头像上传与资料更新）禁止自动重放，避免重复上传或重复提交
        val session = ensureEmpSession()
        try {
            if (hasAvatar) {
                val dummyName = name?.trim()?.ifEmpty { null }
                    ?: _state.value.myEmpProfile?.name?.ifEmpty { null }
                    ?: session.userName
                val dummyConv = OAChatConversation(session.userId, session.userId, 0, dummyName, "", 0L)
                val uploadedMediaId = uploadMedia(newAvatarBytes!!, "avatar.jpg", "image/jpeg", "image", "user", dummyConv, session)
                payload.put("avatar", uploadedMediaId)
            }
            val res = httpJson("POST", "${session.empBaseUrl}/emp/api/baseuser/update", payload, session.accessToken)
            checkEmpError(res, "保存个人资料失败")
        } catch (t: Throwable) {
            if (isEmpAuthFailure(t)) {
                SessionStorage.clearEmpSession()
                empSession = null
                throw OANetException("OA 会话已过期，已清理本地凭证，请重试保存")
            }
            throw t
        }
        runCatching { fetchMyProfileDetail() }
    }

    suspend fun updateMyWorkStatus(text: String, icon: String = "") = withContext(Dispatchers.IO) {
        val trimmed = text.trim()
        // 支持自定义任意 emoji 图标或留空（不再强行塞入 😀）；清空状态时 text 与 icon 同时为空
        val rawIcon = icon.trim()
        val effectiveIcon = if (trimmed.isEmpty() || rawIcon.contains("/") || rawIcon.contains(".")) "" else rawIcon
        // 写操作禁止自动重放，会话失效时仅清理缓存并提示用户重试
        val session = ensureEmpSession()
        try {
            val t = java.net.URLEncoder.encode(trimmed, "UTF-8")
            val ic = java.net.URLEncoder.encode(effectiveIcon, "UTF-8")
            val res = httpJson("GET", "${session.empBaseUrl}/emp/api/baseuser/workcond/set?work_cond_txt=$t&work_cond_icon=$ic", null, session.accessToken)
            checkEmpError(res, "设置工作状态失败")
        } catch (e: Throwable) {
            if (isEmpAuthFailure(e)) {
                SessionStorage.clearEmpSession()
                empSession = null
                throw OANetException("OA 会话已过期，已清理本地凭证，请重试保存")
            }
            throw e
        }
        _state.update { cur ->
            cur.copy(myEmpProfile = cur.myEmpProfile?.copy(workCondText = trimmed, workCondIcon = effectiveIcon))
        }
    }

    suspend fun loadEMPMediaBytes(context: Context, mediaId: String): ByteArray? = withContext(Dispatchers.IO) {
        if (mediaId.isEmpty()) return@withContext null
        mediaDataCache.get(mediaId)?.let { return@withContext it }
        val file = runCatching { downloadMediaFile(context, mediaId, null, "$mediaId.jpg") }.getOrNull() ?: return@withContext null
        val bytes = runCatching { file.readBytes() }.getOrNull() ?: return@withContext null
        if (bytes.isNotEmpty()) mediaDataCache.put(mediaId, bytes)
        bytes
    }

    private suspend fun ensureEmpSession(): OAEmpIMSession {
        empSession?.let { return it }
        SessionStorage.loadEmpSessionJson()?.let { OAEmpIMSession.fromJson(it) }?.let { cached ->
            empSession = cached
            _state.update { it.copy(currentUserId = cached.userId, currentUserName = cached.userName) }
            return cached
        }
        val s = authenticateEMPAndGetToken()
        empSession = s
        SessionStorage.saveEmpSessionJson(s.toJson())
        _state.update { it.copy(currentUserId = s.userId, currentUserName = s.userName) }
        return s
    }

    private fun handleIncomingMessage(stanza: ParsedStanza, session: OAEmpIMSession) {
        val msgType = stanza.attrs["type"] ?: "chat"
        val xmppId = stanza.attrs["id"] ?: UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val fromAttr = stanza.attrs["from"] ?: ""
        val toAttr = stanza.attrs["to"] ?: ""

        if (msgType == "headline") {
            pendingWithdraws.remove(xmppId)?.let { def ->
                def.complete(WithdrawServerOutcome.Acknowledged)
                return
            }
            pendingOutgoing.remove(xmppId)?.let { (peerId, timeoutJob) ->
                timeoutJob.cancel()
                markMessageSent(peerId, xmppId, null)
            }
            return
        }
        if (msgType == "error") {
            val bodyErr = stanza.bodyText.trim()
            val xmlErr = stanza.errorText.trim()
            val err = if (bodyErr.isNotEmpty()) bodyErr else xmlErr
            pendingWithdraws.remove(xmppId)?.let { def ->
                def.complete(WithdrawServerOutcome.Rejected(err))
                return
            }
            pendingOutgoing.remove(xmppId)?.let { (peerId, timeoutJob) ->
                timeoutJob.cancel()
                val displayErr = err.ifEmpty { "服务端拒绝发送" }
                markMessageSent(peerId, xmppId, displayErr)
                _state.update { it.copy(errorMessage = "消息发送失败：$displayErr") }
            }
            return
        }
        val body = runCatching { JSONObject(stanza.bodyText) }.getOrNull() ?: return
        val objName = body.optString("objectName")
        val senderId = fromAttr.substringBefore("@").substringBefore("|")
        if (objName == "FW:ClearUnreadCount") {
            val raw = body.optString("content")
            val clearedPeer = raw.substringBefore("|")
            if (clearedPeer.isNotEmpty() && raw != "update") {
                _state.update { cur ->
                    val nextConvs = if (raw == "clearAll") {
                        cur.conversations.map { it.copy(unreadCount = 0) }
                    } else {
                        cur.conversations.map { c -> if (c.id == clearedPeer) c.copy(unreadCount = 0) else c }
                    }
                    cur.copy(conversations = nextConvs)
                }
            }
            return
        }
        if (objName == "FW:CountMsg") {
            val rawIds = body.optString("content").split(",").filter { it.isNotEmpty() }.toSet()
            if (rawIds.isNotEmpty()) {
                markPeerRead(rawIds, senderId, session.userId)
            }
            return
        }
        if (objName == "FW:Conop") {
            val conopExtra = when (val raw = body.opt("extra")) {
                is JSONObject -> raw
                is String -> runCatching { JSONObject(raw) }.getOrNull() ?: JSONObject()
                else -> JSONObject()
            }
            val opType = conopExtra.optString("optype")
            if (opType == "delmsg") {
                val targetMsgId = conopExtra.optString("opvalue")
                val targetRaw = conopExtra.optString("targetid").ifEmpty { body.optString("content") }
                val peer = targetRaw.substringBefore("|")
                applyLocalDelete(peerId = peer, targetMsgId = targetMsgId)
            }
            return
        }
        if (objName == "FW:CMDMsg") return

        val isGroup = fromAttr.contains("@group.") || fromAttr.contains("@confirm.group.")
        val isConfirmCopy = fromAttr.contains("@confirm.") || fromAttr.contains("@confirm.group.")
        val extra = when (val raw = body.opt("extra")) {
            is JSONObject -> raw
            is String -> runCatching { JSONObject(raw) }.getOrNull() ?: JSONObject()
            else -> JSONObject()
        }
        val realSender = extra.optString("senderid").ifEmpty { senderId }

        val peerId = when {
            isGroup -> senderId
            isConfirmCopy && fromAttr.contains("/") -> {
                fromAttr.substringAfterLast("/").substringBefore("@").substringBefore("|")
                    .ifEmpty { toAttr.substringBefore("@").substringBefore("|") }
            }
            realSender == session.userId -> {
                extra.optString("receiverids").ifEmpty { toAttr.substringBefore("@").substringBefore("|") }
            }
            else -> realSender
        }
        if (peerId.isEmpty()) return

        if (fromAttr.isNotEmpty() && !isConfirmCopy && realSender != session.userId) {
            val confirmNode = fromAttr.substringBefore("@")
            val fromVal = toAttr.ifEmpty { session.fullJID }
            runCatching {
                wsSendText("<message id='${escapeAttr(xmppId)}' to='${escapeAttr(confirmNode)}@confirm.${escapeAttr(session.msgDomain)}' from='${escapeAttr(fromVal)}' type='headline'/>")
            }
        }

        if (objName == "RC:InfoNtf" && extra.optString("notiType") == "noti_withdraw") {
            val wId = extra.optString("withdrawId").ifEmpty { extra.optString("msg_id") }.ifEmpty { xmppId }
            val wUser = extra.optString("withdrawUserId").ifEmpty { realSender }
            val wFrom = extra.optString("withdrawFromUserId").ifEmpty { realSender }
            applyLocalWithdraw(peerId = peerId, targetMsgId = wId, withdrawUserId = wUser, withdrawFromUserId = wFrom)
            return
        }

        val msgId = extra.optString("msg_id").ifEmpty { xmppId }
        pendingOutgoing.remove(msgId)?.let { (p, timeoutJob) ->
            timeoutJob.cancel()
            markMessageSent(p, msgId, null)
        }
        val nowMs = System.currentTimeMillis()
        val isViewing = (_state.value.activePeerId == peerId)
        val allowReceipts = _state.value.sendReadReceipts
        val msg = buildChatMessage(
            id = msgId,
            fromUserId = realSender,
            targetId = peerId,
            body = body,
            sendTimeMs = nowMs,
            read = realSender == session.userId || (isViewing && allowReceipts),
            peerHasRead = false
        )
        val content = msg.content

        val existingTitle = _state.value.conversations.firstOrNull { it.id == peerId }?.title
        appendMessage(
            peerId = peerId,
            title = existingTitle ?: "同事 $peerId",
            msg = msg,
            incrementUnread = realSender != session.userId && !isViewing,
            cascadeRead = !isGroup && realSender != session.userId,
            myUserId = session.userId
        )

        if (msg.isShakeMessage && !isConfirmCopy && realSender != session.userId) {
            _state.update { it.copy(lastShakePeerId = peerId, shakeEventCount = it.shakeEventCount + 1) }
        }

        if (existingTitle == null && !isGroup) {
            val profs = fetchSimpleProfiles(listOf(peerId), session)
            profs[peerId]?.let { (name, pos, ws) ->
                _state.update { cur ->
                    cur.copy(conversations = cur.conversations.map { c ->
                        if (c.id == peerId) c.copy(title = name.ifEmpty { c.title }, position = pos, workStatus = ws) else c
                    })
                }
            }
        }

        if (realSender != session.userId) {
            if (isViewing) {
                scope.launch {
                    sendClearUnreadCount(peerId, isGroup)
                    if (allowReceipts && !isGroup) {
                        sendBatchHasRead(listOf(msgId), peerId)
                    }
                }
            } else {
                appContext?.let { ctx ->
                    val title = _state.value.conversations.firstOrNull { it.id == peerId }?.title ?: "同事 $peerId"
                    NotificationHelper.showIncomingMessageNotification(
                        ctx,
                        title,
                        content,
                        peerId,
                        _state.value.totalUnreadCount
                    )
                }
            }
            val curState = _state.value
            if (!isGroup &&
                !isConfirmCopy &&
                !msg.isSystemBannerMessage &&
                curState.secretRecallUnlocked &&
                curState.autoWithdrawPeerId == peerId
            ) {
                val targetConv = curState.conversations.firstOrNull { it.id == peerId }
                if (targetConv != null) {
                    scope.launch {
                        delay(120L)
                        withdrawMessage(msg, targetConv)
                    }
                }
            }
        }
    }

    private suspend fun sendClearUnreadCount(peerId: String, isGroup: Boolean) {
        val session = empSession ?: return
        if (!_state.value.isConnected) return
        val msgId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val clearTarget = if (isGroup) peerId else "$peerId|${session.udid.lowercase(Locale.ROOT)}"
        val body = JSONObject()
            .put("objectName", "FW:ClearUnreadCount")
            .put("extra", "{}")
            .put("content", clearTarget)
        val myBare = "${session.xmppNode}@${session.msgDomain}"
        val xml = "<message id='$msgId' to='${escapeAttr(myBare)}' from='${escapeAttr(session.fullJID)}' type='chat' xmlns='jabber:client'><body>${escapeText(body.toString())}</body></message>"
        withContext(Dispatchers.IO) { runCatching { wsSendText(xml) } }
    }

    private suspend fun sendBatchHasRead(msgIds: List<String>, peerId: String) {
        val session = empSession ?: return
        if (!_state.value.isConnected || msgIds.isEmpty()) return
        val msgId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val body = JSONObject()
            .put("content", msgIds.joinToString(","))
            .put("objectName", "FW:CountMsg")
        val toJID = "$peerId|${session.udid.lowercase(Locale.ROOT)}@${session.msgDomain}"
        val xml = "<message id='$msgId' to='${escapeAttr(toJID)}' from='${escapeAttr(session.fullJID)}' type='chat' xmlns='jabber:client'><body>${escapeText(body.toString())}</body></message>"
        withContext(Dispatchers.IO) { runCatching { wsSendText(xml) } }
    }

    private suspend fun fetchMsgReadInfo(msgIds: List<String>, peerId: String) {
        val session = empSession ?: return
        if (msgIds.isEmpty()) return
        val q = JSONObject().put("msgids", msgIds.joinToString(","))
        val iq = runCatching { sendIQ("http://weaver.com.cn/getMsgReadInfo", "get", q.toString()) }.getOrNull() ?: return
        val map = runCatching { JSONObject(iq.queryText.ifBlank { "{}" }) }.getOrNull() ?: return
        val readIds = mutableSetOf<String>()
        for (mid in map.keys()) {
            val info = map.optJSONObject(mid) ?: continue
            val arr = info.optJSONArray("read") ?: continue
            for (i in 0 until arr.length()) {
                if (arr.optString(i) == peerId) {
                    readIds.add(mid)
                    break
                }
            }
        }
        if (readIds.isNotEmpty()) {
            markPeerRead(readIds, peerId, session.userId)
        }
    }

    private fun markPeerRead(msgIds: Set<String>, hintPeerId: String, myUserId: String) {
        _state.update { cur ->
            val nextMap = cur.messagesByPeer.toMutableMap()
            var changed = false
            for ((peerId, rawList) in cur.messagesByPeer) {
                if (hintPeerId.isNotEmpty() && peerId != hintPeerId && rawList.none { msgIds.contains(it.id) }) {
                    continue
                }
                var touched = false
                val updated = rawList.map { m ->
                    if (msgIds.contains(m.id) && !m.peerHasRead) {
                        touched = true
                        m.copy(peerHasRead = true)
                    } else m
                }
                if (touched) {
                    changed = true
                    val isGroup = cur.conversations.firstOrNull { it.id == peerId }?.isGroup == true
                    nextMap[peerId] = if (!isGroup) applyReadCascade(updated, myUserId) else updated
                }
            }
            if (changed) cur.copy(messagesByPeer = nextMap) else cur
        }
    }

    private fun applyReadCascade(messages: List<OAChatMessage>, myUserId: String): List<OAChatMessage> {
        if (messages.isEmpty()) return messages
        val mutable = messages.toMutableList()
        var seenPeerReadOrReply = false
        for (i in mutable.indices.reversed()) {
            val m = mutable[i]
            if (m.fromUserId == myUserId) {
                if (seenPeerReadOrReply && !m.peerHasRead) {
                    mutable[i] = m.copy(peerHasRead = true)
                } else if (m.peerHasRead) {
                    seenPeerReadOrReply = true
                }
            } else if (m.fromUserId.isNotEmpty()) {
                seenPeerReadOrReply = true
            }
        }
        return mutable
    }

    private fun parseHistoryItem(item: JSONObject, peerId: String): OAChatMessage? {
        val fromId = item.optString("fromUserId")
        val timeMs = item.optString("sendTime").toLongOrNull() ?: 0L
        val read = item.optInt("read", 0) == 1
        val opBody = runCatching { JSONObject(item.optString("opBody")) }.getOrNull() ?: return null
        val extra = runCatching { JSONObject(opBody.optString("extra")) }.getOrNull() ?: JSONObject()
        val msgId = opBody.optString("msgid").ifEmpty { extra.optString("msg_id") }.ifEmpty { UUID.randomUUID().toString() }
        val myId = _state.value.currentUserId
        return buildChatMessage(
            id = msgId,
            fromUserId = fromId,
            targetId = peerId,
            body = opBody,
            sendTimeMs = timeMs,
            read = read,
            peerHasRead = (fromId == myId) && read
        )
    }

    private fun appendMessage(
        peerId: String,
        title: String,
        msg: OAChatMessage,
        incrementUnread: Boolean,
        cascadeRead: Boolean = false,
        myUserId: String = _state.value.currentUserId
    ) {
        _state.update { cur ->
            val nextMap = cur.messagesByPeer.toMutableMap()
            val list = (nextMap[peerId] ?: emptyList()).toMutableList()
            if (list.none { it.id == msg.id }) {
                list.add(msg)
                nextMap[peerId] = if (cascadeRead) applyReadCascade(list, myUserId) else list
            }
            val convs = cur.conversations.toMutableList()
            val idx = convs.indexOfFirst { it.id == peerId }
            if (idx >= 0) {
                val c = convs[idx]
                convs[idx] = c.copy(
                    lastContent = msg.content,
                    lastTimeMs = maxOf(c.lastTimeMs, msg.sendTimeMs),
                    lastSendId = msg.fromUserId,
                    lastMsgId = msg.id,
                    unreadCount = if (incrementUnread) c.unreadCount + 1 else c.unreadCount
                )
            } else {
                convs.add(
                    0,
                    OAChatConversation(
                        id = peerId,
                        targetId = if (cur.currentUserId.isEmpty()) peerId else "$peerId,${cur.currentUserId}",
                        title = title,
                        lastContent = msg.content,
                        lastTimeMs = msg.sendTimeMs,
                        lastSendId = msg.fromUserId,
                        lastMsgId = msg.id,
                        unreadCount = if (incrementUnread) 1 else 0
                    )
                )
            }
            convs.sortByDescending { it.lastTimeMs }
            cur.copy(messagesByPeer = nextMap, conversations = convs)
        }
    }

    private fun markMessageSent(peerId: String, msgId: String, error: String?) {
        _state.update { cur ->
            val list = cur.messagesByPeer[peerId] ?: return@update cur
            val nextMap = cur.messagesByPeer.toMutableMap()
            nextMap[peerId] = list.map { if (it.id == msgId) it.copy(isSending = false, sendError = error) else it }
            cur.copy(messagesByPeer = nextMap)
        }
    }

    private fun wsSendText(text: String) {
        val bos = output ?: throw IllegalStateException("WebSocket 输出流不可用")
        val data = text.toByteArray(Charsets.UTF_8)
        val mask = ByteArray(4).also { SecureRandom().nextBytes(it) }
        val len = data.size
        val header = when {
            len < 126 -> byteArrayOf(0x81.toByte(), (0x80 or len).toByte())
            len < 65536 -> byteArrayOf(
                0x81.toByte(), (0x80 or 126).toByte(),
                ((len shr 8) and 0xFF).toByte(), (len and 0xFF).toByte()
            )
            else -> ByteBuffer.allocate(10).put(0x81.toByte()).put((0x80 or 127).toByte()).putLong(len.toLong()).array()
        }
        val masked = ByteArray(len) { i -> (data[i].toInt() xor mask[i % 4].toInt()).toByte() }
        synchronized(writeLock) {
            bos.write(header)
            bos.write(mask)
            bos.write(masked)
            bos.flush()
        }
    }

    private fun wsReadTextFrame(bis: BufferedInputStream): String? {
        while (true) {
            val b1 = bis.read()
            if (b1 < 0) return null
            val b2 = bis.read()
            if (b2 < 0) return null
            val opcode = b1 and 0x0F
            var length = (b2 and 0x7F).toLong()
            if (length == 126L) {
                val h = bis.read(); val l = bis.read()
                if (h < 0 || l < 0) return null
                length = ((h shl 8) or l).toLong()
            } else if (length == 127L) {
                val buf = readExact(bis, 8) ?: return null
                length = ByteBuffer.wrap(buf).long
            }
            val mask = if ((b2 and 0x80) != 0) readExact(bis, 4) ?: return null else null
            val payload = readExact(bis, length.toInt()) ?: return null
            if (mask != null) {
                for (i in payload.indices) payload[i] = (payload[i].toInt() xor mask[i % 4].toInt()).toByte()
            }
            when (opcode) {
                0x8 -> return null
                0x9 -> continue // ping
                0xA -> continue // pong
                else -> return String(payload, Charsets.UTF_8)
            }
        }
    }

    private fun readExact(bis: BufferedInputStream, len: Int): ByteArray? {
        val out = ByteArray(len)
        var off = 0
        while (off < len) {
            val n = bis.read(out, off, len - off)
            if (n < 0) return null
            off += n
        }
        return out
    }

    private fun readHttpLine(bis: BufferedInputStream): String? {
        val sb = StringBuilder()
        while (true) {
            val b = bis.read()
            if (b < 0) return if (sb.isEmpty()) null else sb.toString()
            if (b == '\n'.code) {
                if (sb.isNotEmpty() && sb.last() == '\r') sb.deleteCharAt(sb.length - 1)
                return sb.toString()
            }
            sb.append(b.toChar())
        }
    }

    private fun parseStanzas(xml: String): List<ParsedStanza> = runCatching {
        val cleaned = buildString(xml.length) {
            for (ch in xml) {
                val c = ch.code
                if (c == 0x09 || c == 0x0A || c == 0x0D || (c >= 0x20 && c != 0x7F && c !in 0x80..0x9F)) {
                    append(ch)
                }
            }
        }
        val factory = XmlPullParserFactory.newInstance()
        val parser = factory.newPullParser()
        parser.setInput(StringReader("<wrapper>$cleaned</wrapper>"))

        val list = mutableListOf<ParsedStanza>()
        var depth = 0
        var stanzaName = ""
        val attrs = mutableMapOf<String, String>()
        var queryText = ""
        var bodyText = ""
        var rootText = ""
        var statusText = ""
        var deviceText = ""
        var errorText = ""
        var hasConflict = false
        var curTag = ""

        var event = parser.eventType
        while (event != XmlPullParser.END_DOCUMENT) {
            when (event) {
                XmlPullParser.START_TAG -> {
                    val tag = parser.name
                    if (depth == 1) {
                        stanzaName = tag
                        attrs.clear()
                        for (i in 0 until parser.attributeCount) {
                            attrs[parser.getAttributeName(i)] = parser.getAttributeValue(i)
                        }
                        queryText = ""
                        bodyText = ""
                        rootText = ""
                        statusText = ""
                        deviceText = ""
                        errorText = ""
                        hasConflict = false
                    } else if (depth >= 2 && (tag == "conflict" || tag.endsWith(":conflict"))) {
                        hasConflict = true
                    }
                    curTag = tag
                    depth += 1
                }
                XmlPullParser.TEXT -> {
                    val t = parser.text ?: ""
                    if (depth >= 2) {
                        when (curTag) {
                            "query" -> queryText += t
                            "body" -> bodyText += t
                            "status" -> statusText += t
                            "device" -> deviceText += t
                            "text" -> errorText += t
                            stanzaName -> rootText += t
                        }
                    }
                }
                XmlPullParser.END_TAG -> {
                    depth -= 1
                    if (depth == 1 && stanzaName.isNotEmpty()) {
                        list.add(
                            ParsedStanza(
                                name = stanzaName,
                                attrs = attrs.toMap(),
                                queryText = queryText,
                                bodyText = bodyText,
                                rootText = rootText,
                                statusText = statusText,
                                deviceText = deviceText,
                                hasConflict = hasConflict,
                                errorText = errorText
                            )
                        )
                        stanzaName = ""
                    }
                    curTag = ""
                }
            }
            event = parser.next()
        }
        list
    }.getOrDefault(emptyList())

    private fun hmacMd5Hex(key: String, data: ByteArray): String {
        val mac = Mac.getInstance("HmacMD5")
        mac.init(SecretKeySpec(key.toByteArray(Charsets.UTF_8), "HmacMD5"))
        return mac.doFinal(data).joinToString("") { "%02x".format(it) }
    }

    private fun buildChatMessage(
        id: String,
        fromUserId: String,
        targetId: String,
        body: JSONObject,
        sendTimeMs: Long,
        read: Boolean,
        peerHasRead: Boolean
    ): OAChatMessage {
        val rawObjName = body.optString("objectName")
        val extra = when (val raw = body.opt("extra")) {
            is JSONObject -> raw
            is String -> runCatching { JSONObject(raw) }.getOrNull() ?: JSONObject()
            else -> JSONObject()
        }
        val rawContent = body.optString("content")
        val pushType = extra.optString("pushType")
        val replyMsgId = extra.optString("reply_msg_id")
        val notiType = extra.optString("notiType")
        val objName = if (
            rawObjName.contains(":withdraw:")
            || rawObjName.equals("withdraw", ignoreCase = true)
            || (rawObjName == "RC:InfoNtf" && notiType == "noti_withdraw")
        ) ":withdraw:" else rawObjName
        val withdrawId = extra.optString("withdrawId")
        val withdrawUserId = extra.optString("withdrawUserId")
        val withdrawFromUserId = extra.optString("withdrawFromUserId")
        val imgUri = body.optString("imgUri").ifEmpty { extra.optString("imgUrl").ifEmpty { extra.optString("imgUri") } }
        val thumbId = extra.optString("thumbnailId")
        val fileId = extra.optString("fileid").ifEmpty { extra.optString("fileId") }
        val fName = extra.optString("file_name").ifEmpty { extra.optString("fileName").ifEmpty { rawContent } }
        val fSize = extra.optLong("fileSize", 0L)
        val fType = extra.optString("file_type").ifEmpty { extra.optString("fileType") }
        val dur = body.optInt("duration", extra.optString("duration").toIntOrNull() ?: 0)
        val display = formatPreview(rawContent, objName, extra, dur)
        return OAChatMessage(
            id = id,
            fromUserId = fromUserId,
            targetId = targetId,
            objectName = objName,
            content = display,
            sendTimeMs = sendTimeMs,
            read = read,
            peerHasRead = peerHasRead,
            imgUri = imgUri,
            thumbnailId = thumbId,
            imageBase64 = if (objName == "RC:ImgMsg" && rawContent != "{}") rawContent else "",
            voiceBase64 = if (objName == "RC:VcMsg") rawContent else "",
            voiceDuration = if (objName == "RC:VcMsg") dur else 0,
            fileId = fileId,
            fileName = if (objName == "FW:attachmentMsg") fName else "",
            fileSize = fSize,
            fileType = fType,
            videoDuration = if (objName == "FW:attachmentMsg") dur else 0,
            pushType = pushType,
            replyMsgId = replyMsgId,
            notiType = notiType,
            withdrawId = withdrawId,
            withdrawUserId = withdrawUserId,
            withdrawFromUserId = withdrawFromUserId
        )
    }

    private fun formatPreview(content: String, objName: String, extra: JSONObject = JSONObject(), duration: Int = 0): String {
        if (objName.contains(":withdraw:")
            || objName.equals("withdraw", ignoreCase = true)
            || (objName == "RC:InfoNtf" && extra.optString("notiType") == "noti_withdraw")
        ) {
            return "撤回了一条消息"
        }
        return when (objName) {
            "RC:ImgMsg" -> "[图片]"
            "RC:VcMsg" -> if (duration > 0) "[语音] $duration\"" else "[语音]"
            "FW:attachmentMsg" -> {
                val name = extra.optString("file_name").ifEmpty { extra.optString("fileName").ifEmpty { content } }
                val ext = extra.optString("file_type").ifEmpty { name.substringAfterLast('.', "") }.lowercase(Locale.ROOT)
                val tag = if (ext in setOf("mp4", "mov", "m4v", "webm", "3gp", "avi", "mkv")) "[视频]" else "[文件]"
                if (name.isEmpty()) tag else "$tag $name"
            }
            "FW:CustomMsg" -> if (extra.optString("pushType") == "weaver_shakeMsg") "[抖一抖]" else content.ifEmpty { "[自定义消息]" }
            "weaver_shakeMsg" -> "[抖一抖]"
            "RC:LBSMsg" -> "[位置]"
            "FW:LinkMsg" -> content.ifEmpty { "[链接]" }
            ":withdraw:" -> "撤回了一条消息"
            "RC:InfoNtf" -> if (extra.optString("notiType") == "noti_withdraw") "撤回了一条消息" else content.ifEmpty { "[通知]" }
            else -> content.ifEmpty { "[消息]" }
        }
    }

    private fun queryFileName(context: Context, uri: Uri): String {
        runCatching {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                if (c.moveToFirst()) {
                    val idx = c.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    if (idx >= 0) return c.getString(idx).orEmpty()
                }
            }
        }
        return uri.lastPathSegment?.substringAfterLast('/')?.ifEmpty { "" }.orEmpty()
    }

    private fun saveMediaCacheFile(context: Context, name: String, data: ByteArray): File {
        val dir = File(context.cacheDir, "exports").apply { mkdirs() }
        val safe = name.replace(Regex("[/:\\\\]"), "_")
        return File(dir, safe).apply { writeBytes(data) }
    }

    private fun decodeBase64Payload(raw: String): ByteArray? {
        val trimmed = raw.trim()
        if (trimmed.isEmpty() || trimmed == "{}") return null
        val pure = if (trimmed.contains(";base64,")) trimmed.substringAfter(";base64,") else trimmed
        return runCatching { Base64.decode(pure, Base64.DEFAULT) }.getOrNull()
    }

    private fun detectAudioExt(bytes: ByteArray): String {
        if (bytes.size >= 5 && String(bytes.copyOfRange(0, 5), Charsets.US_ASCII) == "#!AMR") return "amr"
        if (bytes.size >= 8 && String(bytes.copyOfRange(4, 8), Charsets.US_ASCII) == "ftyp") return "m4a"
        if (bytes.size >= 4 && String(bytes.copyOfRange(0, 4), Charsets.US_ASCII) == "RIFF") return "wav"
        return "amr"
    }

    private fun makeImageThumbnail(bytes: ByteArray, maxDim: Int, quality: Int): Triple<ByteArray, String, Pair<Int, Int>>? {
        val bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size) ?: return null
        val scale = minOf(1.0f, maxDim.toFloat() / maxOf(bmp.width, bmp.height).toFloat())
        val tw = maxOf(1, (bmp.width * scale).toInt())
        val th = maxOf(1, (bmp.height * scale).toInt())
        val scaled = if (tw != bmp.width || th != bmp.height) Bitmap.createScaledBitmap(bmp, tw, th, true) else bmp
        val baos = ByteArrayOutputStream()
        scaled.compress(Bitmap.CompressFormat.JPEG, quality, baos)
        val out = baos.toByteArray()
        return Triple(out, Base64.encodeToString(out, Base64.NO_WRAP), tw to th)
    }

    private fun extractVideoThumbnail(file: File): Pair<Int, Triple<ByteArray, String, Pair<Int, Int>>?> {
        val mmr = MediaMetadataRetriever()
        return try {
            mmr.setDataSource(file.absolutePath)
            val durMs = mmr.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: 0L
            val durSec = maxOf(0, (durMs / 1000L).toInt())
            val frame = mmr.getFrameAtTime(0, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)
            if (frame == null) {
                durSec to null
            } else {
                val scale = minOf(1.0f, 240f / maxOf(frame.width, frame.height).toFloat())
                val tw = maxOf(1, (frame.width * scale).toInt())
                val th = maxOf(1, (frame.height * scale).toInt())
                val scaled = if (tw != frame.width || th != frame.height) Bitmap.createScaledBitmap(frame, tw, th, true) else frame
                val baos = ByteArrayOutputStream()
                scaled.compress(Bitmap.CompressFormat.JPEG, 60, baos)
                val out = baos.toByteArray()
                durSec to Triple(out, Base64.encodeToString(out, Base64.NO_WRAP), tw to th)
            }
        } catch (_: Throwable) {
            0 to null
        } finally {
            runCatching { mmr.release() }
        }
    }

    private fun escapeText(s: String): String =
        s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

    private fun escapeAttr(s: String): String =
        escapeText(s).replace("'", "&apos;").replace("\"", "&quot;")
}
