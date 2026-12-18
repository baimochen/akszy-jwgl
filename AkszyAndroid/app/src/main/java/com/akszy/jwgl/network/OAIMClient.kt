package com.akszy.jwgl.network

import android.content.Context
import android.util.Base64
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
import java.io.EOFException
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
    val sendError: String? = null
) {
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
}

data class OAChatUiState(
    val conversations: List<OAChatConversation> = emptyList(),
    val messagesByPeer: Map<String, List<OAChatMessage>> = emptyMap(),
    val isConnecting: Boolean = false,
    val isConnected: Boolean = false,
    val isLoadingConversations: Boolean = false,
    val loadingHistoryPeerId: String? = null,
    val errorMessage: String? = null,
    val currentUserId: String = "",
    val currentUserName: String = "",
    val sendReadReceipts: Boolean = true,
    val activePeerId: String? = null
) {
    val totalUnreadCount: Int get() = conversations.sumOf { it.unreadCount.coerceAtLeast(0) }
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
    val wsEncrypt: Boolean
) {
    val xmppNode: String get() = "$userId|${udid.lowercase(Locale.ROOT)}"
    val fullJID: String get() = "$xmppNode@$msgDomain/mobile"
}

private data class ParsedStanza(
    val name: String,
    val attrs: Map<String, String>,
    val queryText: String,
    val bodyText: String,
    val rootText: String,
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
    private val connectMutex = Mutex()

    private var handshakeDeferred: CompletableDeferred<Unit>? = null
    private var handshakeStage = 0 // 0=idle,1=open1,2=feat1,3=chal,4=auth,5=open2,6=feat2,7=bind,8=sess,9=ready
    private val pendingIQs = ConcurrentHashMap<String, CompletableDeferred<ParsedStanza>>()
    private val pendingOutgoing = ConcurrentHashMap<String, Pair<String, Job>>()
    @Volatile private var manualDisconnect = false
    @Volatile private var conflictDisconnect = false
    @Volatile private var reconnectAttempt = 0
    @Volatile private var pendingHeartbeatId: String? = null
    @Volatile private var lastPongMs = 0L

    fun setSendReadReceipts(enabled: Boolean) {
        _state.update { it.copy(sendReadReceipts = enabled) }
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

    fun reset() {
        disconnect()
        empSession = null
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
        if (_state.value.isConnected && socket != null && socket?.isClosed == false) return@withLock
        _state.update { it.copy(isConnecting = true, errorMessage = null) }
        try {
            val session = authenticateEMPAndGetToken()
            empSession = session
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

                if (targetType == 0) singleIds.add(peerId)
                parsed.add(
                    OAChatConversation(
                        id = peerId,
                        targetId = targetId,
                        targetType = targetType,
                        title = title,
                        lastContent = formatPreview(rawContent, objName),
                        lastTimeMs = timeMs,
                        lastSendId = item.optString("sendId"),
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
                        c.copy(
                            unreadCount = 0,
                            lastContent = last?.content ?: c.lastContent,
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

    suspend fun sendTextMessage(conversation: OAChatConversation, text: String) {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return

        val msgId = UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val nowMs = System.currentTimeMillis()
        val myId = _state.value.currentUserId

        val pending = OAChatMessage(
            id = msgId,
            fromUserId = myId,
            targetId = conversation.id,
            objectName = "RC:TxtMsg",
            content = trimmed,
            sendTimeMs = nowMs,
            isSending = true
        )
        appendMessage(conversation.id, conversation.title, pending, incrementUnread = false)

        try {
            manualDisconnect = false
            conflictDisconnect = false
            connectIfNeeded()
            val session = empSession ?: throw IllegalStateException("未登录 OA IM")
            val extra = JSONObject()
                .put("senderid", session.userId)
                .put("msg_id", msgId)
                .put("countids", "")
                .put("receiverids", conversation.id)
                .put("bubblecolor", "")
                .put("issetted", "")
                .put("msg_at_userid", "")
            val body = JSONObject()
                .put("content", trimmed)
                .put("objectName", "RC:TxtMsg")
                .put("extra", extra.toString())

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

    // MARK: - EMP 认证与令牌获取

    private suspend fun authenticateEMPAndGetToken(): OAEmpIMSession = withContext(Dispatchers.IO) {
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

        OAEmpIMSession(empBase, accessToken, userId, userName, udid, msgToken, domain, host, port, encrypt)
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
            val ws = listOf(u.optString("work_cond_icon"), u.optString("work_cond_txt"))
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
            if (accessToken != null) setRequestProperty("emaccesstk", accessToken)
            if (body != null) {
                doOutput = true
                setRequestProperty("Content-Type", "application/json; charset=UTF-8")
            }
        }
        if (body != null) {
            conn.outputStream.use { it.write(body.toString().toByteArray(Charsets.UTF_8)) }
        }
        val stream = if (conn.responseCode in 200..399) conn.inputStream else (conn.errorStream ?: conn.inputStream)
        val txt = stream.bufferedReader(Charsets.UTF_8).use { it.readText() }
        return runCatching { JSONObject(txt) }.getOrDefault(JSONObject())
    }

    // MARK: - RFC 6455 WebSocket + XMPP CRAM-MD5

    private suspend fun openWebSocketAndAuth(session: OAEmpIMSession) = withContext(Dispatchers.IO) {
        tearDownTransport()

        val rawSock = if (session.wsEncrypt) {
            SSLSocketFactory.getDefault().createSocket()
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

            if (stanza.name == "message") {
                handleIncomingMessage(stanza, session)
            }
        }
    }

    private fun handleIncomingMessage(stanza: ParsedStanza, session: OAEmpIMSession) {
        val msgType = stanza.attrs["type"] ?: "chat"
        val xmppId = stanza.attrs["id"] ?: UUID.randomUUID().toString().lowercase(Locale.ROOT)
        val fromAttr = stanza.attrs["from"] ?: ""
        val toAttr = stanza.attrs["to"] ?: ""

        if (msgType == "headline") {
            pendingOutgoing.remove(xmppId)?.let { (peerId, timeoutJob) ->
                timeoutJob.cancel()
                markMessageSent(peerId, xmppId, null)
            }
            return
        }
        if (msgType == "error") {
            pendingOutgoing.remove(xmppId)?.let { (peerId, timeoutJob) ->
                timeoutJob.cancel()
                val err = stanza.errorText.trim().ifEmpty { "服务端拒绝发送" }
                markMessageSent(peerId, xmppId, err)
                _state.update { it.copy(errorMessage = "消息发送失败：$err") }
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
        if (objName == "FW:CMDMsg") return

        val isGroup = fromAttr.contains("@group.") || fromAttr.contains("@confirm.group.")
        val isConfirmCopy = fromAttr.contains("@confirm.") || fromAttr.contains("@confirm.group.")
        val extra = runCatching { JSONObject(body.optString("extra")) }.getOrNull() ?: JSONObject()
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

        val msgId = extra.optString("msg_id").ifEmpty { xmppId }
        pendingOutgoing.remove(msgId)?.let { (p, timeoutJob) ->
            timeoutJob.cancel()
            markMessageSent(p, msgId, null)
        }
        val content = formatPreview(body.optString("content"), objName)
        val nowMs = System.currentTimeMillis()
        val isViewing = (_state.value.activePeerId == peerId)
        val allowReceipts = _state.value.sendReadReceipts
        val msg = OAChatMessage(
            id = msgId,
            fromUserId = realSender,
            targetId = peerId,
            objectName = objName,
            content = content,
            sendTimeMs = nowMs,
            read = realSender == session.userId || (isViewing && allowReceipts)
        )

        val existingTitle = _state.value.conversations.firstOrNull { it.id == peerId }?.title
        appendMessage(
            peerId = peerId,
            title = existingTitle ?: "同事 $peerId",
            msg = msg,
            incrementUnread = realSender != session.userId && !isViewing,
            cascadeRead = !isGroup && realSender != session.userId,
            myUserId = session.userId
        )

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
        val objName = opBody.optString("objectName")
        val extra = runCatching { JSONObject(opBody.optString("extra")) }.getOrNull() ?: JSONObject()
        val msgId = opBody.optString("msgid").ifEmpty { extra.optString("msg_id") }.ifEmpty { UUID.randomUUID().toString() }
        val content = formatPreview(opBody.optString("content"), objName)
        val myId = _state.value.currentUserId
        return OAChatMessage(
            id = msgId,
            fromUserId = fromId,
            targetId = peerId,
            objectName = objName,
            content = content,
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

    private fun formatPreview(content: String, objName: String): String = when (objName) {
        "RC:ImgMsg" -> "[图片]"
        "RC:VcMsg" -> "[语音]"
        "FW:attachmentMsg" -> if (content.isEmpty()) "[文件]" else "[文件] $content"
        "RC:LBSMsg" -> "[位置]"
        ":withdraw:" -> "撤回了一条消息"
        else -> content.ifEmpty { "[消息]" }
    }

    private fun escapeText(s: String): String =
        s.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")

    private fun escapeAttr(s: String): String =
        escapeText(s).replace("'", "&apos;").replace("\"", "&quot;")
}
