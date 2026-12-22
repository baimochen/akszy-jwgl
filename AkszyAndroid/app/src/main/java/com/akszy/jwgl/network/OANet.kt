package com.akszy.jwgl.network

import com.akszy.jwgl.core.OACookieRecord
import com.akszy.jwgl.core.SessionStorage
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.URL
import java.net.URLDecoder
import javax.crypto.Cipher
import javax.crypto.spec.IvParameterSpec
import javax.crypto.spec.SecretKeySpec

object OAPortalAES {
    private val keyBytes = "1234567890ABCDEF1234567890ABCDEf".toByteArray(Charsets.UTF_8)
    private val ivBytes = "0123456789ABCDEF".toByteArray(Charsets.UTF_8)

    fun encryptHex(plaintext: String): String? = runCatching {
        val cipher = Cipher.getInstance("AES/CBC/PKCS5Padding")
        cipher.init(Cipher.ENCRYPT_MODE, SecretKeySpec(keyBytes, "AES"), IvParameterSpec(ivBytes))
        cipher.doFinal(plaintext.toByteArray(Charsets.UTF_8))
            .joinToString("") { "%02x".format(it) }
    }.getOrNull()
}

class OANetException(message: String) : Exception(message)

/**
 * 泛微 e-cology OA 网络引擎（复用教务 TGC → auth.akszy.com → Portal OAuth AES → oa.akszy.com）
 */
object OANet {
    const val AUTH_ENTRY = "http://auth.akszy.com/?type=default"
    const val PORTAL_BASE = "https://portal.akszy.com"
    const val OA_BASE = "http://oa.akszy.com"
    private const val PORTAL_BASIC_AUTH = "Basic cGMtc2VydmljZS1wb3J0YWwtdWk6MTIzNDU2"

    private val bootstrapMutex = Mutex()
    private var inflightBootstrap: CompletableDeferred<Unit>? = null
    @Volatile
    private var bootstrapGeneration: Int = 0

    val jar = DomainCookieJar(SessionStorage.loadOACookies())

    fun reloadForActiveAccount() {
        jar.reset(SessionStorage.loadOACookies())
    }

    private suspend fun rawRequest(
        url: URL,
        method: String = "GET",
        form: Map<String, String>? = null,
        multipart: Map<String, String>? = null,
        headers: Map<String, String> = emptyMap()
    ): HttpReply = withContext(Dispatchers.IO) {
        val reqHeaders = headers.toMutableMap()
        if (url.host == "portal.akszy.com" && !reqHeaders.containsKey("Authorization")) {
            val tok = jar.value("Authorization", "portal.akszy.com") ?: jar.value("Authorization")
            if (!tok.isNullOrEmpty()) reqHeaders["Authorization"] = tok
        }
        val reply = HttpHelper.request(
            url = url,
            method = method,
            cookieHeader = jar.headerFor(url),
            headers = reqHeaders,
            form = form,
            multipart = multipart
        )
        jar.absorb(reply.headers, reply.url)
        reply
    }

    private suspend fun follow(
        url: URL,
        method: String = "GET",
        form: Map<String, String>? = null,
        headers: Map<String, String> = emptyMap(),
        stopAtPortalCallback: Boolean = false
    ): HttpReply {
        var cur = rawRequest(url, method = method, form = form, headers = headers)
        var hops = 0
        while (cur.status in 300..399 && hops < 12) {
            val loc = cur.location() ?: break
            val next = URL(cur.url, loc)
            if (stopAtPortalCallback && next.host == "portal.akszy.com" && next.toString().contains("password=")) {
                return HttpReply(cur.status, next, cur.headers, cur.body)
            }
            cur = rawRequest(next)
            hops++
        }
        return cur
    }

    /**
     * 串行化 / 合并并发的 CAS -> Portal OAuth 换票，避免 auth.akszy.com 一次性的 password 票据被并发请求覆盖而返回 HTTP 400
     */
    suspend fun bootstrapFromCAS(forceRefreshPortal: Boolean = false, sinceGeneration: Int? = null) {
        while (true) {
            val existing: CompletableDeferred<Unit>?
            val mine: CompletableDeferred<Unit>?
            bootstrapMutex.withLock {
                val cur = inflightBootstrap
                if (cur != null) {
                    existing = cur
                    mine = null
                } else if (sinceGeneration != null && bootstrapGeneration > sinceGeneration) {
                    return
                } else {
                    val created = CompletableDeferred<Unit>()
                    inflightBootstrap = created
                    existing = null
                    mine = created
                }
            }
            if (existing != null) {
                existing.await()
                if (!forceRefreshPortal) return
                if (sinceGeneration != null && bootstrapGeneration > sinceGeneration) return
                continue
            }
            val deferred = mine!!
            try {
                performBootstrap(forceRefreshPortal)
                bootstrapMutex.withLock {
                    bootstrapGeneration += 1
                    inflightBootstrap = null
                }
                deferred.complete(Unit)
                return
            } catch (t: Throwable) {
                bootstrapMutex.withLock {
                    inflightBootstrap = null
                }
                deferred.completeExceptionally(t)
                throw t
            }
        }
    }

    private suspend fun performBootstrap(forceRefreshPortal: Boolean) {
        var force = forceRefreshPortal
        var lastError: Throwable? = null
        for (attempt in 0 until 3) {
            try {
                if (force || jar.value("Authorization") == null) {
                    // 每次重新换取 Portal 票据前都清理旧 auth.akszy.com 会话 Cookie，避免新设备/重登复用半残会话
                    jar.removeAll { rec ->
                        rec.domain.contains("auth.akszy.com") ||
                            (force && rec.domain.contains("portal.akszy.com") && rec.name == "Authorization")
                    }
                    val resp = follow(URL(AUTH_ENTRY), stopAtPortalCallback = true)
                    val body = resp.text()
                    if (resp.url.host == "portal.akszy.com") {
                        exchangePortalToken(resp.url)
                    } else if (resp.url.host?.equals("sso.akszy.com", ignoreCase = true) == true || body.contains("sso.akszy.com/cas/login")) {
                        throw OANetException("需要统一认证（CAS）票据才能单点进入 OA，请退出后重新登录教务账号")
                    } else if (jar.value("Authorization") == null) {
                        throw OANetException("未跳转到 Portal 换票地址 (${resp.url.host})")
                    }
                }
                if (jar.value("Authorization") == null) {
                    throw OANetException("需要统一认证（CAS）票据才能单点进入 OA，请退出后重新登录教务账号")
                }
                val tokResp = follow(URL("$PORTAL_BASE/api/portal/fanwei/getTokenPC?type=1"))
                if (tokResp.status == 401) {
                    throw OANetException("Portal Token 已过期 (HTTP 401)")
                }
                val tokObj = runCatching { JSONObject(tokResp.text()) }.getOrNull()
                val ssoUrlStr = tokObj?.optString("data")?.takeIf { it.startsWith("http") }
                if (tokResp.status != 200 || ssoUrlStr == null) {
                    throw OANetException("OA 单点换票失败，请重新登录教务账号")
                }
                follow(URL(ssoUrlStr))
                if (jar.value("ecology_JSessionid") == null && attempt < 2) {
                    jar.removeAll { it.domain.contains("oa.akszy.com") }
                    throw OANetException("OA 会话 Cookie 未就绪，正在重试")
                }
                SessionStorage.saveOACookies(jar.snapshot(), SessionStorage.activeUsername.takeIf { it.isNotEmpty() })
                return
            } catch (e: OANetException) {
                lastError = e
                // 若明确缺少 CAS TGC 票据（停留在 sso.akszy.com 登录页），无需无意义重试
                if (e.message?.contains("需要统一认证（CAS）票据") == true) {
                    throw e
                }
                if (attempt < 2) {
                    force = true
                    jar.removeAll { rec ->
                        rec.domain.contains("auth.akszy.com") ||
                            (rec.domain.contains("portal.akszy.com") && rec.name == "Authorization")
                    }
                    delay(350L * (attempt + 1))
                }
            } catch (e: Exception) {
                lastError = e
                if (attempt < 2) {
                    force = true
                    delay(350L * (attempt + 1))
                }
            }
        }
        throw (lastError ?: OANetException("OA 单点换票失败，请重新登录教务账号"))
    }

    private suspend fun exchangePortalToken(callbackUrl: URL) {
        val queryParts = buildList {
            callbackUrl.query?.takeIf { it.isNotEmpty() }?.let { add(it) }
            val ref = callbackUrl.ref.orEmpty()
            val qIdx = ref.indexOf('?')
            if (qIdx >= 0 && qIdx + 1 < ref.length) {
                add(ref.substring(qIdx + 1))
            }
        }
        val params = queryParts.flatMap { it.split("&") }.mapNotNull { pair ->
            val eq = pair.indexOf('=')
            if (eq <= 0) null
            else {
                val rawKey = pair.substring(0, eq).replace("+", "%2B")
                val rawVal = pair.substring(eq + 1).replace("+", "%2B")
                URLDecoder.decode(rawKey, "UTF-8") to URLDecoder.decode(rawVal, "UTF-8")
            }
        }.toMap()
        val uname = params["username"]
        val rawToken = params["password"]
        val encPwd = rawToken?.let { OAPortalAES.encryptHex(it) }
        if (uname.isNullOrEmpty() || encPwd.isNullOrEmpty()) {
            if (jar.value("Authorization") != null) return
            throw OANetException("Portal OAuth 参数缺失，请重新登录")
        }
        val resp = rawRequest(
            url = URL("$PORTAL_BASE/api/auth/oauth/token"),
            method = "POST",
            multipart = mapOf(
                "username" to uname,
                "password" to encPwd,
                "have_cas_login" to "1",
                "is_encrypt" to "1",
                "grant_type" to "password"
            ),
            headers = mapOf("Authorization" to PORTAL_BASIC_AUTH)
        )
        val obj = runCatching { JSONObject(resp.text()) }.getOrNull()
        val accessToken = obj?.optString("access_token")?.takeIf { it.isNotEmpty() }
        if (resp.status != 200 || accessToken.isNullOrEmpty()) {
            val detail = obj?.optString("message")?.trim().orEmpty()
                .ifEmpty { obj?.optString("error_description")?.trim().orEmpty() }
            val msg = if (detail.isNotEmpty()) {
                "Portal OAuth 换票失败 (HTTP ${resp.status}：$detail)"
            } else {
                "Portal OAuth 换票失败 (HTTP ${resp.status})"
            }
            throw OANetException(msg)
        }
        jar.set(OACookieRecord("Authorization", "Bearer $accessToken", "portal.akszy.com", "/"))
        SessionStorage.saveOACookies(jar.snapshot(), SessionStorage.activeUsername.takeIf { it.isNotEmpty() })
    }

    suspend fun getPortalJSON(path: String): JSONObject {
        if (jar.value("Authorization") == null) bootstrapFromCAS()
        val genBefore = bootstrapGeneration
        val url = URL(URL(PORTAL_BASE), path)
        val resp = follow(url)
        if (resp.status == 401) {
            bootstrapFromCAS(forceRefreshPortal = true, sinceGeneration = genBefore)
            val retry = follow(url)
            if (retry.status != 200) throw OANetException("Portal 认证失效")
            return runCatching { JSONObject(retry.text()) }.getOrNull() ?: throw OANetException("Portal 返回非 JSON")
        }
        return runCatching { JSONObject(resp.text()) }.getOrNull() ?: throw OANetException("Portal 返回非 JSON")
    }

    suspend fun getOAJSON(path: String): JSONObject = requestOAJSON(path, method = "GET", form = null)

    suspend fun getOABytes(pathOrUrl: String): ByteArray? = runCatching {
        val trimmed = pathOrUrl.trim()
        if (trimmed.isEmpty()) return null
        val url = if (trimmed.startsWith("http://") || trimmed.startsWith("https://")) {
            URL(trimmed)
        } else {
            URL(URL(OA_BASE), trimmed)
        }
        val resp = follow(url)
        if (resp.status == 200 && resp.body.isNotEmpty()) resp.body else null
    }.getOrNull()

    suspend fun postOAJSON(
        path: String,
        form: Map<String, String> = emptyMap(),
        allowRetryOnAuth: Boolean = true
    ): JSONObject = requestOAJSON(path, method = "POST", form = form, allowRetryOnAuth = allowRetryOnAuth)

    private suspend fun requestOAJSON(
        path: String,
        method: String,
        form: Map<String, String>?,
        retried: Boolean = false,
        allowRetryOnAuth: Boolean = true
    ): JSONObject {
        if (jar.value("ecology_JSessionid") == null && !retried) {
            bootstrapFromCAS()
        }
        val genBefore = bootstrapGeneration
        val resp = follow(URL(URL(OA_BASE), path), method = method, form = form)
        val obj = runCatching { JSONObject(resp.text()) }.getOrNull()
        if (obj == null) {
            if (!retried && allowRetryOnAuth) {
                bootstrapFromCAS(forceRefreshPortal = true, sinceGeneration = genBefore)
                return requestOAJSON(path, method, form, retried = true, allowRetryOnAuth = allowRetryOnAuth)
            }
            throw OANetException("OA 接口 $path 返回非 JSON")
        }
        val errCode = obj.optString("errorCode")
        val msg = obj.optString("msg")
        if (errCode == "002" || msg.contains("超时")) {
            if (!retried && allowRetryOnAuth) {
                bootstrapFromCAS(forceRefreshPortal = true, sinceGeneration = genBefore)
                return requestOAJSON(path, method, form, retried = true, allowRetryOnAuth = allowRetryOnAuth)
            }
            throw OANetException("OA 会话超时，请重新登录")
        }
        return obj
    }
}
