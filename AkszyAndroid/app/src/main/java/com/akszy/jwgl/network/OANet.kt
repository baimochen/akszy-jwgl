package com.akszy.jwgl.network

import com.akszy.jwgl.core.OACookieRecord
import com.akszy.jwgl.core.SessionStorage
import kotlinx.coroutines.Dispatchers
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
        headers: Map<String, String> = emptyMap()
    ): HttpReply {
        var cur = rawRequest(url, method = method, form = form, headers = headers)
        var hops = 0
        while (cur.status in 300..399 && hops < 12) {
            val loc = cur.location() ?: break
            val next = URL(cur.url, loc)
            cur = rawRequest(next)
            hops++
        }
        return cur
    }

    suspend fun bootstrapFromCAS(forceRefreshPortal: Boolean = false) {
        if (forceRefreshPortal || jar.value("Authorization") == null) {
            val resp = follow(URL(AUTH_ENTRY))
            val body = resp.text()
            if (resp.url.host == "portal.akszy.com") {
                exchangePortalToken(resp.url)
            } else if (resp.url.host?.contains("sso.akszy.com") == true || body.contains("sso.akszy.com/cas/login")) {
                throw OANetException("需要统一认证（CAS）票据才能单点进入 OA，请退出后重新登录教务账号")
            }
        }
        if (jar.value("Authorization") == null) {
            throw OANetException("需要统一认证（CAS）票据才能单点进入 OA，请退出后重新登录教务账号")
        }
        val tokResp = follow(URL("$PORTAL_BASE/api/portal/fanwei/getTokenPC?type=1"))
        if (tokResp.status == 401 && !forceRefreshPortal) {
            bootstrapFromCAS(forceRefreshPortal = true)
            return
        }
        val tokObj = runCatching { JSONObject(tokResp.text()) }.getOrNull()
        val ssoUrlStr = tokObj?.optString("data")?.takeIf { it.startsWith("http") }
        if (tokResp.status != 200 || ssoUrlStr == null) {
            if (!forceRefreshPortal) {
                bootstrapFromCAS(forceRefreshPortal = true)
                return
            }
            throw OANetException("OA 单点换票失败，请重新登录教务账号")
        }
        follow(URL(ssoUrlStr))
        SessionStorage.saveOACookies(jar.snapshot(), SessionStorage.activeUsername.takeIf { it.isNotEmpty() })
    }

    private suspend fun exchangePortalToken(callbackUrl: URL) {
        val query = callbackUrl.query ?: ""
        val params = query.split("&").mapNotNull { pair ->
            val eq = pair.indexOf('=')
            if (eq <= 0) null
            else URLDecoder.decode(pair.substring(0, eq), "UTF-8") to URLDecoder.decode(pair.substring(eq + 1), "UTF-8")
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
            ?: throw OANetException("Portal OAuth 换票失败 (HTTP ${resp.status})")
        jar.set(OACookieRecord("Authorization", "Bearer $accessToken", "portal.akszy.com", "/"))
        SessionStorage.saveOACookies(jar.snapshot(), SessionStorage.activeUsername.takeIf { it.isNotEmpty() })
    }

    suspend fun getPortalJSON(path: String): JSONObject {
        if (jar.value("Authorization") == null) bootstrapFromCAS()
        val url = URL(URL(PORTAL_BASE), path)
        val resp = follow(url)
        if (resp.status == 401) {
            bootstrapFromCAS(forceRefreshPortal = true)
            val retry = follow(url)
            if (retry.status != 200) throw OANetException("Portal 认证失效")
            return runCatching { JSONObject(retry.text()) }.getOrNull() ?: throw OANetException("Portal 返回非 JSON")
        }
        return runCatching { JSONObject(resp.text()) }.getOrNull() ?: throw OANetException("Portal 返回非 JSON")
    }

    suspend fun getOAJSON(path: String): JSONObject = requestOAJSON(path, method = "GET", form = null)

    suspend fun postOAJSON(path: String, form: Map<String, String> = emptyMap()): JSONObject =
        requestOAJSON(path, method = "POST", form = form)

    private suspend fun requestOAJSON(
        path: String,
        method: String,
        form: Map<String, String>?,
        retried: Boolean = false
    ): JSONObject {
        if (jar.value("ecology_JSessionid") == null && !retried) {
            bootstrapFromCAS()
        }
        val resp = follow(URL(URL(OA_BASE), path), method = method, form = form)
        val obj = runCatching { JSONObject(resp.text()) }.getOrNull()
        if (obj == null) {
            if (!retried) {
                bootstrapFromCAS(forceRefreshPortal = true)
                return requestOAJSON(path, method, form, retried = true)
            }
            throw OANetException("OA 接口 $path 返回非 JSON")
        }
        val errCode = obj.optString("errorCode")
        val msg = obj.optString("msg")
        if (errCode == "002" || msg.contains("超时")) {
            if (!retried) {
                bootstrapFromCAS(forceRefreshPortal = true)
                return requestOAJSON(path, method, form, retried = true)
            }
            throw OANetException("OA 会话超时，请重新登录")
        }
        return obj
    }
}
