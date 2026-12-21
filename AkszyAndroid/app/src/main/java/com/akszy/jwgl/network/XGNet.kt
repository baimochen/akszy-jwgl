package com.akszy.jwgl.network

import com.akszy.jwgl.core.SessionStorage
import com.akszy.jwgl.core.XGSavedSession
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.URL
import java.security.MessageDigest

object XGSignature {
    private const val CSRF_KEY = "lianyi2019"

    fun makeCSRFParams(timestampMs: Long = System.currentTimeMillis()): Pair<String, String> {
        val ts = timestampMs.toString()
        val raw = "timestamp=$ts,key=$CSRF_KEY"
        val digest = MessageDigest.getInstance("MD5").digest(raw.toByteArray(Charsets.UTF_8))
        val hex = digest.joinToString("") { "%02x".format(it) }
        return ts to hex
    }
}

class XGNetException(message: String) : Exception(message)

/**
 * 联奕智慧学工网络引擎（复用教务 TGC → /ydxg/auth → shiro-cas → tryLoginUserInfo + MD5 CSRF）
 */
object XGNet {
    const val XG_BASE = "https://xg.akszy.com/ydxg"
    private const val XG_AUTH_ENTRY = "https://xg.akszy.com/ydxg/auth?service=https%3A%2F%2Fxg.akszy.com%2Fydxg%2F%23%2Findex"

    private var saved: XGSavedSession = SessionStorage.loadXGSession()
    val jar = DomainCookieJar(saved.cookies)
    private val bootstrapMutex = Mutex()

    var userId: String
        get() = saved.userId
        set(value) { saved.userId = value }
    var tokenId: String
        get() = saved.tokenId
        set(value) { saved.tokenId = value }
    var orgId: String
        get() = saved.orgId
        set(value) { saved.orgId = value }

    fun reloadForActiveAccount() {
        saved = SessionStorage.loadXGSession()
        jar.reset(saved.cookies)
    }

    private fun persist() {
        saved.cookies = jar.snapshot()
        SessionStorage.saveXGSession(saved, SessionStorage.activeUsername.takeIf { it.isNotEmpty() })
    }

    private suspend fun rawRequest(
        url: URL,
        method: String = "GET",
        jsonBody: JSONObject? = null
    ): HttpReply = withContext(Dispatchers.IO) {
        val headers = mutableMapOf<String, String>()
        if (url.host == "xg.akszy.com") {
            if (tokenId.isNotEmpty()) headers["Authorization"] = tokenId
            if (userId.isNotEmpty()) headers["loginuserid"] = userId
            if (orgId.isNotEmpty()) headers["loginuserorgid"] = orgId
        }
        val reply = HttpHelper.request(
            url = url,
            method = method,
            cookieHeader = jar.headerFor(url),
            headers = headers,
            jsonBody = jsonBody
        )
        jar.absorb(reply.headers, reply.url)
        reply
    }

    private suspend fun follow(url: URL, method: String = "GET", jsonBody: JSONObject? = null): HttpReply {
        var cur = rawRequest(url, method = method, jsonBody = jsonBody)
        var hops = 0
        while (cur.status in 300..399 && hops < 12) {
            val loc = cur.location() ?: break
            cur = rawRequest(URL(cur.url, loc))
            hops++
        }
        return cur
    }

    suspend fun bootstrapFromCAS(forceRefresh: Boolean = false): JSONObject = bootstrapMutex.withLock {
        if (!forceRefresh && tokenId.isNotEmpty() && userId.isNotEmpty()) {
            val probe = runCatching {
                rawRequest(URL("$XG_BASE/tryLoginUserInfo?priority=token"), method = "POST")
            }.getOrNull()
            if (probe != null && probe.status == 200) {
                val obj = runCatching { JSONObject(probe.text()) }.getOrNull()
                val data = obj?.optJSONObject("data")
                if (obj?.optInt("code") == 200 && data != null) {
                    val tok = data.optString("tokenId")
                    if (tok.isNotEmpty()) {
                        tokenId = tok
                        userId = data.optString("userId")
                        orgId = data.optString("orgId", "-1")
                        persist()
                        return@withLock data
                    }
                }
            }
        }

        val entryReply = follow(URL(XG_AUTH_ENTRY))
        val body = entryReply.text()
        if (entryReply.url.host?.equals("sso.akszy.com", ignoreCase = true) == true || body.contains("sso.akszy.com/cas/login")) {
            throw XGNetException("需要统一认证（CAS）票据才能单点进入学工，请退出后重新登录教务账号")
        }

        val loginReply = rawRequest(URL("$XG_BASE/tryLoginUserInfo?priority=token"), method = "POST")
        val loginObj = runCatching { JSONObject(loginReply.text()) }.getOrNull()
            ?: throw XGNetException("学工 tryLoginUserInfo 返回非 JSON")
        val data = loginObj.optJSONObject("data")
            ?: throw XGNetException(loginObj.optString("msg").ifEmpty { "学工单点登录失败" })
        val tok = data.optString("tokenId")
        val uid = data.optString("userId")
        if (tok.isEmpty() || uid.isEmpty()) {
            throw XGNetException("未能获取学工 tokenId 或 userId")
        }
        tokenId = tok
        userId = uid
        orgId = data.optString("orgId", "-1")
        persist()
        data
    }

    suspend fun getAPI(path: String): JSONObject = requestAPI(path, "GET", null)

    suspend fun postAPI(path: String, jsonBody: JSONObject = JSONObject()): JSONObject =
        requestAPI(path, "POST", jsonBody)

    private suspend fun requestAPI(
        path: String,
        method: String,
        jsonBody: JSONObject?,
        retried: Boolean = false
    ): JSONObject {
        if ((tokenId.isEmpty() || userId.isEmpty()) && !retried) {
            bootstrapFromCAS()
        }
        val (ts, sign) = XGSignature.makeCSRFParams()
        val sep = if (path.contains("?")) "&" else "?"
        val signedPath = "${if (path.startsWith("/")) path else "/$path"}${sep}csrfTimestamp=$ts&csrfToken=$sign"
        val reply = follow(URL("$XG_BASE$signedPath"), method = method, jsonBody = jsonBody)
        val obj = runCatching { JSONObject(reply.text()) }.getOrNull()
        if (obj == null) {
            if (!retried) {
                bootstrapFromCAS(forceRefresh = true)
                return requestAPI(path, method, jsonBody, retried = true)
            }
            throw XGNetException("学工接口返回非 JSON (HTTP ${reply.status})")
        }
        val code = obj.optInt("code", -1)
        val msg = obj.optString("msg")
        if (code == 401 || code == 403 || msg.contains("超时") || msg.contains("未登录") || msg.contains("无效")) {
            if (!retried) {
                bootstrapFromCAS(forceRefresh = true)
                return requestAPI(path, method, jsonBody, retried = true)
            }
            throw XGNetException("学工登录态过期，请重新登录")
        }
        return obj
    }
}
