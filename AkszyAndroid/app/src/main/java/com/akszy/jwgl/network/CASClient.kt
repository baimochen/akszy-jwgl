package com.akszy.jwgl.network

import com.akszy.jwgl.core.AkszyRSA
import com.akszy.jwgl.core.OACookieRecord
import com.akszy.jwgl.core.SessionStorage
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.util.concurrent.ConcurrentHashMap

const val BROWSER_UA =
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36"

class NetSessionExpiredException : Exception("教务登录已过期，请重新登录")

data class HttpReply(
    val status: Int,
    val url: URL,
    val headers: Map<String, List<String>>,
    val body: ByteArray
) {
    fun text(): String = body.toString(Charsets.UTF_8)
    fun location(): String? = headers.entries.firstOrNull { it.key.equals("Location", true) }?.value?.firstOrNull()
}

class DomainCookieJar(initial: List<OACookieRecord> = emptyList()) {
    private val records = mutableListOf<OACookieRecord>().apply { addAll(initial) }

    @Synchronized
    fun snapshot(): List<OACookieRecord> = records.toList()

    @Synchronized
    fun reset(newRecords: List<OACookieRecord>) {
        records.clear()
        records.addAll(newRecords)
    }

    @Synchronized
    fun set(record: OACookieRecord) {
        records.removeAll { it.name == record.name && it.domain == record.domain && it.path == record.path }
        records.add(record)
    }

    @Synchronized
    fun value(name: String, domainHint: String? = null): String? {
        if (domainHint != null) {
            records.firstOrNull { it.name == name && domainMatches(it.domain, domainHint) }?.let { return it.value }
        }
        return records.firstOrNull { it.name == name }?.value
    }

    @Synchronized
    fun removeAll(predicate: (OACookieRecord) -> Boolean) {
        records.removeAll(predicate)
    }

    @Synchronized
    fun headerFor(url: URL): String? {
        val host = url.host?.lowercase() ?: return null
        val isSSO = (host == "sso.akszy.com")
        val savedTgc = if (isSSO) SessionStorage.loadJwglCookies()["TGC"] else null
        val seen = HashSet<String>()
        val pairs = mutableListOf<String>()
        for (r in records) {
            if (isSSO && r.name == "TGC" && !savedTgc.isNullOrEmpty()) {
                continue
            }
            if (domainMatches(r.domain, host) && r.value.isNotEmpty() && seen.add(r.name)) {
                pairs.add("${r.name}=${r.value}")
            }
        }
        if (isSSO && !seen.contains("TGC") && !savedTgc.isNullOrEmpty()) {
            pairs.add("TGC=$savedTgc")
        }
        return if (pairs.isEmpty()) null else pairs.joinToString("; ")
    }

    @Synchronized
    fun absorb(headers: Map<String, List<String>>, requestUrl: URL) {
        val host = requestUrl.host?.lowercase() ?: ""
        for ((k, list) in headers) {
            if (!k.equals("Set-Cookie", ignoreCase = true)) continue
            for (raw in list) {
                val chunks = raw.split(Regex(", (?=[A-Za-z0-9_.-]+=)"))
                for (chunk in chunks) {
                    val parts = chunk.split(";").map { it.trim() }
                    val first = parts.firstOrNull() ?: continue
                    val eq = first.indexOf('=')
                    if (eq <= 0) continue
                    val name = first.substring(0, eq).trim()
                    val value = first.substring(eq + 1).trim()
                    if (name.isEmpty()) continue
                    var domain = host
                    var path = "/"
                    for (attr in parts.drop(1)) {
                        val lower = attr.lowercase()
                        if (lower.startsWith("domain=")) domain = attr.substring(7).trim().lowercase()
                        else if (lower.startsWith("path=")) path = attr.substring(5).trim()
                    }
                    if (value.isEmpty() || value == "deleted") {
                        records.removeAll { it.name == name && it.domain == domain }
                    } else {
                        set(OACookieRecord(name, value, domain, path))
                    }
                }
            }
        }
    }

    private fun domainMatches(cookieDomain: String, host: String): Boolean {
        val cd = cookieDomain.lowercase().trim('.')
        val h = host.lowercase()
        return cd.isEmpty() || h == cd || h.endsWith(".$cd")
    }
}

object HttpHelper {
    fun request(
        url: URL,
        method: String = "GET",
        cookieHeader: String? = null,
        headers: Map<String, String> = emptyMap(),
        form: Map<String, String>? = null,
        multipart: Map<String, String>? = null,
        jsonBody: JSONObject? = null,
        timeoutMs: Int = 20000
    ): HttpReply {
        val conn = (url.openConnection() as HttpURLConnection).apply {
            requestMethod = method
            instanceFollowRedirects = false
            useCaches = false
            connectTimeout = timeoutMs
            readTimeout = timeoutMs
            setRequestProperty("User-Agent", BROWSER_UA)
            setRequestProperty("Accept-Language", "zh-CN,zh;q=0.9")
            setRequestProperty("Cache-Control", "no-cache")
            setRequestProperty("Pragma", "no-cache")
            if (!cookieHeader.isNullOrEmpty()) setRequestProperty("Cookie", cookieHeader)
            headers.forEach { (k, v) -> setRequestProperty(k, v) }
        }

        try {
            if (jsonBody != null) {
                val bytes = jsonBody.toString().toByteArray(Charsets.UTF_8)
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/json;charset=UTF-8")
                conn.outputStream.use { it.write(bytes) }
            } else if (multipart != null) {
                val boundary = "----AkszyAndroidBoundary${System.currentTimeMillis()}"
                val out = ByteArrayOutputStream()
                multipart.forEach { (k, v) ->
                    val safeKey = k.replace("\"", "").replace("\r", "").replace("\n", "")
                    out.write("--$boundary\r\n".toByteArray())
                    out.write("Content-Disposition: form-data; name=\"$safeKey\"\r\n\r\n".toByteArray())
                    out.write("$v\r\n".toByteArray())
                }
                out.write("--$boundary--\r\n".toByteArray())
                val bytes = out.toByteArray()
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "multipart/form-data; boundary=$boundary")
                conn.outputStream.use { it.write(bytes) }
            } else if (form != null) {
                val encoded = form.entries.joinToString("&") { (k, v) ->
                    "${URLEncoder.encode(k, "UTF-8")}=${URLEncoder.encode(v, "UTF-8")}"
                }
                val bytes = encoded.toByteArray(Charsets.UTF_8)
                conn.doOutput = true
                conn.setRequestProperty("Content-Type", "application/x-www-form-urlencoded; charset=utf-8")
                conn.outputStream.use { it.write(bytes) }
            }

            val status = conn.responseCode
            val stream = if (status in 200..399) conn.inputStream else (conn.errorStream ?: conn.inputStream)
            val body = stream?.use { it.readBytes() } ?: ByteArray(0)
            val respHeaders = conn.headerFields.filterKeys { it != null }
            val finalUrl = conn.url ?: url
            return HttpReply(status, finalUrl, respHeaders, body)
        } finally {
            conn.disconnect()
        }
    }
}

class CASClient(initialCookies: Map<String, String> = emptyMap()) {
    companion object {
        const val CAS_BASE = "https://sso.akszy.com/cas"
        const val JWGL_BASE = "https://jwgl.akszy.com"
        const val DEFAULT_SERVICE = "$JWGL_BASE/jsxsd/"
    }

    val cookies = ConcurrentHashMap<String, String>().apply { putAll(initialCookies) }
    var lastFailureHtml: String = ""
        private set
    var lastFailureStatus: Int = 0
        private set

    data class LoginPage(val execution: String, val captcha: ByteArray)
    data class LoginSuccess(val ticket: String?, val cookies: Map<String, String>)

    private fun cookieHeader(): String? =
        if (cookies.isEmpty()) null else cookies.entries.joinToString("; ") { "${it.key}=${it.value}" }

    private fun absorbCookies(reply: HttpReply) {
        for ((k, list) in reply.headers) {
            if (!k.equals("Set-Cookie", true)) continue
            for (raw in list) {
                for (part in raw.split(Regex(", (?=[A-Za-z0-9_.-]+=)"))) {
                    val first = part.split(";").firstOrNull() ?: continue
                    val eq = first.indexOf('=')
                    if (eq <= 0) continue
                    val name = first.substring(0, eq).trim()
                    val value = first.substring(eq + 1).trim()
                    if (name.isNotEmpty()) cookies[name] = value
                }
            }
        }
    }

    private fun rawRequest(
        url: URL,
        method: String = "GET",
        form: Map<String, String>? = null,
        headers: Map<String, String> = emptyMap()
    ): HttpReply {
        val reply = HttpHelper.request(url, method = method, cookieHeader = cookieHeader(), headers = headers, form = form)
        absorbCookies(reply)
        return reply
    }

    private fun follow(url: URL): HttpReply {
        var cur = rawRequest(url)
        var hops = 0
        while (cur.status in 300..399 && hops < 8) {
            val loc = cur.location() ?: break
            val next = URL(cur.url, loc)
            cur = rawRequest(next)
            hops++
        }
        return cur
    }

    suspend fun loadLoginPage(): LoginPage = withContext(Dispatchers.IO) {
        val loginUrl = URL("$CAS_BASE/login?service=${URLEncoder.encode(DEFAULT_SERVICE, "UTF-8")}")
        val page = follow(loginUrl)
        val html = page.text()
        val execution = Regex("""name="execution"\s+value="([^"]+)"""").find(html)?.groupValues?.getOrNull(1)
            ?: throw IllegalStateException("找不到 CAS 登录令牌 execution")
        val capUrl = URL("$CAS_BASE/captcha?timestamp=${System.currentTimeMillis()}")
        val cap = rawRequest(capUrl)
        if (cap.status != 200 || cap.body.size < 2 || cap.body[0] != 0xFF.toByte() || cap.body[1] != 0xD8.toByte()) {
            throw IllegalStateException("验证码响应异常 (HTTP ${cap.status})")
        }
        LoginPage(execution, cap.body)
    }

    suspend fun submit(username: String, password: String, captcha: String, execution: String): LoginSuccess =
        withContext(Dispatchers.IO) {
            val keyReply = rawRequest(URL("$CAS_BASE/getKey"))
            val keyJson = runCatching { JSONObject(keyReply.text()) }.getOrNull()
                ?: throw IllegalStateException("getKey 返回不是有效 JSON")
            val modulus = keyJson.optString("modulus")
            val exponent = keyJson.optString("exponent")
            val encPwd = AkszyRSA.encryptPassword(password, modulus, exponent)

            val loginUrl = URL("$CAS_BASE/login?service=${URLEncoder.encode(DEFAULT_SERVICE, "UTF-8")}")
            val form = mapOf(
                "execution" to execution,
                "_eventId" to "submit",
                "lm" to "usernameLogin",
                "geolocation" to "",
                "username" to username,
                "password" to encPwd,
                "captcha" to captcha,
                "rememberMe" to "on"
            )
            val postHeaders = mapOf(
                "Origin" to "https://sso.akszy.com",
                "Referer" to loginUrl.toString()
            )
            val resp = rawRequest(loginUrl, method = "POST", form = form, headers = postHeaders)
            lastFailureStatus = resp.status
            lastFailureHtml = resp.text()
            val loc = resp.location()
            if (resp.status !in 300..399 || loc == null || loc.contains("sso.akszy.com/cas/login")) {
                throw IllegalArgumentException(parseFailureMessage())
            }
            val ticket = Regex("""ticket=(ST-[^&]+)""").find(loc)?.groupValues?.getOrNull(1)
            val landing = URL(resp.url, loc)
            val finalReply = follow(landing)
            val finalHtml = finalReply.text()
            if (finalHtml.contains("sso.akszy.com/cas/login")) {
                lastFailureStatus = finalReply.status
                lastFailureHtml = finalHtml
                throw IllegalArgumentException(parseFailureMessage())
            }
            if (finalReply.status !in 200..399 && !cookies.containsKey("JSESSIONID")) {
                throw IllegalStateException("票据换取教务会话失败 (HTTP ${finalReply.status})")
            }
            if (!cookies.containsKey("JSESSIONID") && !cookies.containsKey("TGC")) {
                throw IllegalStateException("登录未获取到有效会话 Cookie，请核对后重试")
            }
            LoginSuccess(ticket, cookies.toMap())
        }

    enum class SessionStatus {
        VALID,
        EXPIRED,
        NETWORK_ERROR
    }

    suspend fun checkSessionStatus(path: String = "/jsxsd/framework/xsMain.jsp"): SessionStatus = withContext(Dispatchers.IO) {
        val reply = runCatching { rawRequest(URL("$JWGL_BASE$path")) }.getOrNull() ?: return@withContext SessionStatus.NETWORK_ERROR
        if (reply.status in 300..399) {
            val loc = reply.location().orEmpty()
            return@withContext if (loc.contains("sso.akszy.com")) SessionStatus.EXPIRED else SessionStatus.VALID
        }
        if (reply.status == 401 || reply.status == 403) return@withContext SessionStatus.EXPIRED
        if (reply.status != 200) return@withContext SessionStatus.NETWORK_ERROR
        if (reply.text().contains("sso.akszy.com/cas/login")) SessionStatus.EXPIRED else SessionStatus.VALID
    }

    suspend fun isLoggedIn(path: String = "/jsxsd/framework/xsMain.jsp"): Boolean =
        checkSessionStatus(path) == SessionStatus.VALID

    private fun parseFailureMessage(): String {
        val raw = lastFailureHtml
        val extracted = extractErrorText(raw)
        val combined = if (extracted.isEmpty()) raw else extracted
        return when {
            extracted.contains("验证码") || combined.contains("验证码错误") || combined.contains("验证码不正确") ->
                "验证码错误或已过期，已刷新验证码，请重新输入"
            extracted.contains("锁定") || extracted.contains("冻结") || combined.contains("尝试次数过多") ->
                "密码错误次数过多，账号已被临时锁定，请稍后再试"
            extracted.contains("密码") || extracted.contains("用户名") || combined.contains("Bad credentials") ->
                if (extracted.isNotEmpty()) "$extracted（请核对密码或历史账号）" else "账号或密码错误，请核对后重试"
            lastFailureStatus == 401 ->
                if (extracted.isNotEmpty()) "$extracted（请核对学号、密码与验证码）" else "账号或密码错误（或失败次数过多被临时锁定），请核对后重试"
            lastFailureStatus == 403 ->
                "账号已被禁用或当前无登录权限"
            extracted.isNotEmpty() ->
                "登录失败：${extracted.take(80)}"
            else ->
                "登录失败：账号、密码或验证码有误（已刷新验证码，请核对后重试）"
        }
    }

    private fun extractErrorText(raw: String): String {
        val trimmed = raw.trim()
        if (trimmed.startsWith("{")) {
            runCatching { JSONObject(trimmed) }.getOrNull()?.let { obj ->
                for (k in listOf("message", "msg", "error", "error_description")) {
                    val v = obj.optString(k).trim()
                    if (v.isNotEmpty()) return v
                }
            }
        }
        val patterns = listOf(
            """<[^>]*id=["'](?:errormsg|error|errors|errorTip|loginError)["'][^>]*>([\s\S]*?)</""",
            """<li[^>]*class=["'][^"']*tipLi[^"']*["'][^>]*>([\s\S]*?)</li>""",
            """<div[^>]*class=["'][^"']*(?:errors?|alert-danger|alert-error)[^"']*["'][^>]*>([\s\S]*?)</div>""",
            """(?:errorMsg|errormsg)\s*[:=]\s*["']([^"']+)["']"""
        )
        for (p in patterns) {
            val hit = Regex(p).find(raw)?.groupValues?.getOrNull(1) ?: continue
            val clean = hit.replace(Regex("<script[\\s\\S]*?</script>"), " ")
                .replace(Regex("<[^>]+>"), " ")
                .replace("&nbsp;", " ")
                .replace(Regex("\\s+"), " ")
                .trim()
            if (clean.isNotEmpty() && !clean.contains("\${")) return clean
        }
        return ""
    }
}

/**
 * 教务 HTTP 引擎（附带 TGC 静默续期）
 */
object AcademicNet {
    private val renewMutex = Mutex()
    @Volatile
    private var cachedCookies: Map<String, String> = emptyMap()

    fun reloadForActiveAccount() {
        cachedCookies = SessionStorage.loadJwglCookies()
    }

    private fun activeCookies(): MutableMap<String, String> {
        if (cachedCookies.isEmpty()) cachedCookies = SessionStorage.loadJwglCookies()
        return cachedCookies.toMutableMap()
    }

    private fun absUrl(path: String): URL {
        if (path.startsWith("http://") || path.startsWith("https://")) return URL(path)
        val norm = if (path.startsWith("/")) path else "/$path"
        return URL("${CASClient.JWGL_BASE}$norm")
    }

    suspend fun get(path: String): String = requestWithRenew(path, method = "GET", form = null)

    suspend fun post(path: String, form: Map<String, String>): String =
        requestWithRenew(path, method = "POST", form = form)

    private suspend fun requestWithRenew(path: String, method: String, form: Map<String, String>?): String {
        val first = doRequest(absUrl(path), method, form)
        if (!needsCAS(first)) return first.text()

        val renewed = renewFromTGC()
        if (!renewed) throw NetSessionExpiredException()

        val retry = doRequest(absUrl(path), method, form)
        if (needsCAS(retry)) throw NetSessionExpiredException()
        return retry.text()
    }

    private suspend fun doRequest(url: URL, method: String, form: Map<String, String>?): HttpReply =
        withContext(Dispatchers.IO) {
            val jar = activeCookies()
            val header = if (jar.isEmpty()) null else jar.entries.joinToString("; ") { "${it.key}=${it.value}" }
            var cur = HttpHelper.request(url, method = method, cookieHeader = header, form = form)
            absorb(cur, jar)
            var hops = 0
            while (cur.status in 300..399 && hops < 6) {
                val loc = cur.location() ?: break
                val next = URL(cur.url, loc)
                if (next.host?.equals("sso.akszy.com", ignoreCase = true) == true) break
                val h = if (jar.isEmpty()) null else jar.entries.joinToString("; ") { "${it.key}=${it.value}" }
                cur = HttpHelper.request(next, method = "GET", cookieHeader = h)
                absorb(cur, jar)
                hops++
            }
            synchronized(this) { cachedCookies = jar }
            cur
        }

    private fun absorb(reply: HttpReply, jar: MutableMap<String, String>) {
        for ((k, list) in reply.headers) {
            if (!k.equals("Set-Cookie", true)) continue
            for (raw in list) {
                for (part in raw.split(Regex(", (?=[A-Za-z0-9_.-]+=)"))) {
                    val first = part.split(";").firstOrNull() ?: continue
                    val eq = first.indexOf('=')
                    if (eq <= 0) continue
                    val name = first.substring(0, eq).trim()
                    val value = first.substring(eq + 1).trim()
                    if (name.isNotEmpty()) jar[name] = value
                }
            }
        }
    }

    private fun needsCAS(reply: HttpReply): Boolean {
        if (reply.status in 300..399 && reply.location()?.contains("sso.akszy.com/cas/login") == true) return true
        val txt = reply.text()
        return txt.contains("sso.akszy.com/cas/login") || reply.url.host?.equals("sso.akszy.com", ignoreCase = true) == true
    }

    suspend fun renewFromTGC(): Boolean = renewMutex.withLock { renewFromTGCInternal() }

    private suspend fun renewFromTGCInternal(): Boolean = withContext(Dispatchers.IO) {
        val jar = activeCookies()
        val tgc = jar["TGC"] ?: return@withContext false
        val encoded = URLEncoder.encode(CASClient.DEFAULT_SERVICE, "UTF-8")
        var cur = HttpHelper.request(URL("${CASClient.CAS_BASE}/login?service=$encoded"), cookieHeader = "TGC=$tgc")
        var hops = 0
        while (cur.status in 300..399 && hops < 8) {
            val loc = cur.location() ?: break
            val next = URL(cur.url, loc)
            val h = jar.entries.joinToString("; ") { "${it.key}=${it.value}" }
            cur = HttpHelper.request(next, cookieHeader = h)
            absorb(cur, jar)
            hops++
        }
        val ok = cur.status == 200 && !cur.text().contains("sso.akszy.com/cas/login")
        if (ok) {
            cachedCookies = jar
            SessionStorage.saveJwglCookies(jar, SessionStorage.activeUsername.takeIf { it.isNotEmpty() })
        }
        ok
    }
}
