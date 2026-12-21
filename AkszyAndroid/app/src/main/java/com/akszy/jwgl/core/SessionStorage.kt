package com.akszy.jwgl.core

import android.content.Context
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.io.File
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

data class OACookieRecord(
    val name: String,
    val value: String,
    val domain: String,
    val path: String
)

data class XGSavedSession(
    var cookies: List<OACookieRecord> = emptyList(),
    var userId: String = "",
    var tokenId: String = "",
    var orgId: String = "-1"
)

/**
 * 沙盒分账号会话与凭据加密存储（KeyStore AES-GCM 加密密码，沙盒私有目录存各域 Cookie）
 */
object SessionStorage {
    private const val PREF_NAME = "akszy_session_prefs"
    private const val KEY_ACTIVE_USER = "active_username"
    private const val KEY_USER_LIST = "saved_usernames"
    private const val KEY_EXPANDED_SECTIONS = "menu_expanded_v1"
    private const val KEY_CUSTOM_SHORTCUTS = "custom_quick_shortcuts_v1"
    private const val KEY_OA_KEEPALIVE = "oa_im_keepalive_v1"
    private const val KEY_OA_SEND_READ_RECEIPTS = "oa_im_send_read_receipts_v1"
    private const val KEYSTORE_ALIAS = "akszy_pwd_aes_key"

    private lateinit var appContext: Context

    fun init(context: Context) {
        appContext = context.applicationContext
        supportDir()
    }

    private fun prefs() = appContext.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)

    private fun supportDir(): File {
        val dir = File(appContext.filesDir, "akszy")
        if (!dir.exists()) dir.mkdirs()
        return dir
    }

    private fun sanitize(username: String?): String =
        (username ?: "").replace(Regex("[^a-zA-Z0-9_.-]"), "_")

    var activeUsername: String
        get() = prefs().getString(KEY_ACTIVE_USER, "") ?: ""
        set(value) {
            prefs().edit().putString(KEY_ACTIVE_USER, value).apply()
        }

    fun savedUsernames(): List<String> {
        val raw = prefs().getString(KEY_USER_LIST, "[]") ?: "[]"
        val arr = runCatching { JSONArray(raw) }.getOrNull() ?: return emptyList()
        return (0 until arr.length()).mapNotNull { arr.optString(it).takeIf { s -> s.isNotEmpty() } }
    }

    fun rememberUsername(username: String) {
        val u = username.trim()
        if (u.isEmpty()) return
        val list = savedUsernames().toMutableList().apply {
            remove(u)
            add(0, u)
        }
        prefs().edit().putString(KEY_USER_LIST, JSONArray(list).toString()).apply()
    }

    fun forgetUsername(username: String) {
        val list = savedUsernames().filterNot { it == username }
        prefs().edit().putString(KEY_USER_LIST, JSONArray(list).toString()).apply()
        deletePassword(username)
        clearAllAccountFiles(username)
    }

    fun loadExpandedSections(): Set<String> {
        return prefs().getStringSet(KEY_EXPANDED_SECTIONS, emptySet())?.toSet() ?: emptySet()
    }

    fun saveExpandedSections(sections: Set<String>) {
        prefs().edit().putStringSet(KEY_EXPANDED_SECTIONS, sections.toSet()).apply()
    }

    fun loadCustomShortcutsJson(): String? = prefs().getString(KEY_CUSTOM_SHORTCUTS, null)

    fun saveCustomShortcutsJson(json: String?) {
        if (json == null) {
            prefs().edit().remove(KEY_CUSTOM_SHORTCUTS).apply()
        } else {
            prefs().edit().putString(KEY_CUSTOM_SHORTCUTS, json).apply()
        }
    }

    // MARK: - Android KeyStore AES-GCM 密码保护

    private fun getOrCreateAesKey(): SecretKey {
        val ks = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (ks.getKey(KEYSTORE_ALIAS, null) as? SecretKey)?.let { return it }
        val gen = KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore")
        val spec = KeyGenParameterSpec.Builder(
            KEYSTORE_ALIAS,
            KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT
        )
            .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
            .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
            .setKeySize(256)
            .build()
        gen.init(spec)
        return gen.generateKey()
    }

    fun savePassword(password: String, username: String) {
        if (username.isEmpty() || password.isEmpty()) return
        runCatching {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, getOrCreateAesKey())
            val encrypted = cipher.doFinal(password.toByteArray(Charsets.UTF_8))
            val payload = JSONObject().apply {
                put("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
                put("data", Base64.encodeToString(encrypted, Base64.NO_WRAP))
            }.toString()
            prefs().edit().putString("pwd_${sanitize(username)}", payload).apply()
        }
    }

    fun loadPassword(username: String): String? {
        if (username.isEmpty()) return null
        val raw = prefs().getString("pwd_${sanitize(username)}", null) ?: return null
        return runCatching {
            val obj = JSONObject(raw)
            val iv = Base64.decode(obj.getString("iv"), Base64.NO_WRAP)
            val enc = Base64.decode(obj.getString("data"), Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateAesKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(enc), Charsets.UTF_8)
        }.getOrNull()
    }

    fun deletePassword(username: String) {
        prefs().edit().remove("pwd_${sanitize(username)}").apply()
    }

    // MARK: - 加密持久化 EMP IM 会话令牌（复用 Android Keystore AES/GCM）

    fun saveEmpSessionJson(json: String, username: String? = null) {
        val u = (username ?: activeUsername).ifEmpty { "default" }
        if (json.isEmpty()) return
        runCatching {
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.ENCRYPT_MODE, getOrCreateAesKey())
            val encrypted = cipher.doFinal(json.toByteArray(Charsets.UTF_8))
            val payload = JSONObject().apply {
                put("iv", Base64.encodeToString(cipher.iv, Base64.NO_WRAP))
                put("data", Base64.encodeToString(encrypted, Base64.NO_WRAP))
            }.toString()
            prefs().edit().putString("emp_sess_${sanitize(u)}", payload).apply()
        }
    }

    fun loadEmpSessionJson(username: String? = null): String? {
        val u = (username ?: activeUsername).ifEmpty { "default" }
        val raw = prefs().getString("emp_sess_${sanitize(u)}", null) ?: return null
        return runCatching {
            val obj = JSONObject(raw)
            val iv = Base64.decode(obj.getString("iv"), Base64.NO_WRAP)
            val enc = Base64.decode(obj.getString("data"), Base64.NO_WRAP)
            val cipher = Cipher.getInstance("AES/GCM/NoPadding")
            cipher.init(Cipher.DECRYPT_MODE, getOrCreateAesKey(), GCMParameterSpec(128, iv))
            String(cipher.doFinal(enc), Charsets.UTF_8)
        }.getOrNull()
    }

    fun clearEmpSession(username: String? = null) {
        val u = (username ?: activeUsername).ifEmpty { "default" }
        prefs().edit().remove("emp_sess_${sanitize(u)}").apply()
    }

    // MARK: - 教务 CAS Cookie 存储

    private fun jwglFile(username: String? = null): File {
        val safe = sanitize(username ?: activeUsername)
        val name = if (safe.isEmpty()) "cookies.json" else "cookies_$safe.json"
        return File(supportDir(), name)
    }

    fun loadJwglCookies(username: String? = null): Map<String, String> {
        val file = jwglFile(username)
        if (!file.exists()) return emptyMap()
        val obj = runCatching { JSONObject(file.readText(Charsets.UTF_8)) }.getOrNull() ?: return emptyMap()
        val out = linkedMapOf<String, String>()
        for (k in obj.keys()) {
            val v = obj.optString(k)
            if (v.isNotEmpty()) out[k] = v
        }
        return out
    }

    fun saveJwglCookies(map: Map<String, String>, username: String? = null) {
        val obj = JSONObject()
        map.forEach { (k, v) -> obj.put(k, v) }
        jwglFile(username).writeText(obj.toString(), Charsets.UTF_8)
        if (!username.isNullOrEmpty()) {
            File(supportDir(), "cookies.json").writeText(obj.toString(), Charsets.UTF_8)
        }
    }

    fun hasCachedJwglCookies(username: String): Boolean = loadJwglCookies(username).isNotEmpty()

    // MARK: - OA Cookie 存储

    private fun oaFile(username: String? = null): File {
        val safe = sanitize(username ?: activeUsername)
        val name = if (safe.isEmpty()) "oa_cookies.json" else "oa_cookies_$safe.json"
        return File(supportDir(), name)
    }

    fun loadOACookies(username: String? = null): List<OACookieRecord> {
        val file = oaFile(username)
        if (!file.exists()) return emptyList()
        val arr = runCatching { JSONArray(file.readText(Charsets.UTF_8)) }.getOrNull() ?: return emptyList()
        return (0 until arr.length()).mapNotNull { idx ->
            val o = arr.optJSONObject(idx) ?: return@mapNotNull null
            OACookieRecord(
                name = o.optString("name"),
                value = o.optString("value"),
                domain = o.optString("domain"),
                path = o.optString("path", "/")
            ).takeIf { it.name.isNotEmpty() && it.value.isNotEmpty() }
        }
    }

    fun saveOACookies(records: List<OACookieRecord>, username: String? = null) {
        val arr = JSONArray()
        records.forEach { r ->
            arr.put(JSONObject().apply {
                put("name", r.name)
                put("value", r.value)
                put("domain", r.domain)
                put("path", r.path)
            })
        }
        oaFile(username).writeText(arr.toString(), Charsets.UTF_8)
    }

    // MARK: - 学工 Session 存储

    private fun xgFile(username: String? = null): File {
        val safe = sanitize(username ?: activeUsername)
        val name = if (safe.isEmpty()) "xg_session.json" else "xg_session_$safe.json"
        return File(supportDir(), name)
    }

    fun loadXGSession(username: String? = null): XGSavedSession {
        val file = xgFile(username)
        if (!file.exists()) return XGSavedSession()
        val o = runCatching { JSONObject(file.readText(Charsets.UTF_8)) }.getOrNull() ?: return XGSavedSession()
        val arr = o.optJSONArray("cookies") ?: JSONArray()
        val cookies = (0 until arr.length()).mapNotNull { idx ->
            val c = arr.optJSONObject(idx) ?: return@mapNotNull null
            OACookieRecord(
                name = c.optString("name"),
                value = c.optString("value"),
                domain = c.optString("domain"),
                path = c.optString("path", "/")
            ).takeIf { it.name.isNotEmpty() }
        }
        return XGSavedSession(
            cookies = cookies,
            userId = o.optString("userId"),
            tokenId = o.optString("tokenId"),
            orgId = o.optString("orgId", "-1")
        )
    }

    fun saveXGSession(session: XGSavedSession, username: String? = null) {
        val arr = JSONArray()
        session.cookies.forEach { c ->
            arr.put(JSONObject().apply {
                put("name", c.name)
                put("value", c.value)
                put("domain", c.domain)
                put("path", c.path)
            })
        }
        val obj = JSONObject().apply {
            put("cookies", arr)
            put("userId", session.userId)
            put("tokenId", session.tokenId)
            put("orgId", session.orgId)
        }
        xgFile(username).writeText(obj.toString(), Charsets.UTF_8)
    }

    fun loadKeepAliveEnabled(): Boolean = prefs().getBoolean(KEY_OA_KEEPALIVE, true)

    fun saveKeepAliveEnabled(enabled: Boolean) {
        prefs().edit().putBoolean(KEY_OA_KEEPALIVE, enabled).apply()
    }

    fun loadSendReadReceipts(): Boolean = prefs().getBoolean(KEY_OA_SEND_READ_RECEIPTS, true)

    fun saveSendReadReceipts(enabled: Boolean) {
        prefs().edit().putBoolean(KEY_OA_SEND_READ_RECEIPTS, enabled).apply()
    }

    fun clearActiveSessionOnly() {
        File(supportDir(), "cookies.json").delete()
    }

    fun clearAllAccountFiles(username: String) {
        jwglFile(username).delete()
        oaFile(username).delete()
        xgFile(username).delete()
        clearEmpSession(username)
    }
}
