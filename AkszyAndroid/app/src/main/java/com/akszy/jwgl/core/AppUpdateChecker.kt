package com.akszy.jwgl.core

import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

data class AppReleaseCheckResult(
    val currentVersion: String,
    val latestVersion: String,
    val tagName: String,
    val hasUpdate: Boolean,
    val notes: String,
    val downloadUrl: String,
    val pageUrl: String
)

object AppUpdateChecker {
    private const val LATEST_API = "https://api.github.com/repos/baimochen/akszy-jwgl/releases/latest"
    private const val DEFAULT_RELEASE_PAGE = "https://github.com/baimochen/akszy-jwgl/releases/latest"

    suspend fun check(currentVersion: String): Result<AppReleaseCheckResult> = withContext(Dispatchers.IO) {
        runCatching {
            val conn = (URL(LATEST_API).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = 12_000
                readTimeout = 15_000
                setRequestProperty("Accept", "application/vnd.github+json")
                setRequestProperty("User-Agent", "AkszyJW-Android/$currentVersion")
            }
            try {
                val code = conn.responseCode
                if (code != 200) {
                    throw IllegalStateException("查询失败（HTTP $code）")
                }
                val body = conn.inputStream.bufferedReader().use { it.readText() }
                val json = JSONObject(body)
                val tag = json.optString("tag_name").trim()
                if (tag.isEmpty()) throw IllegalStateException("响应格式异常")
                val latestVer = tag.removePrefix("v").removePrefix("V")
                val notes = json.optString("body").trim()
                val rawPage = json.optString("html_url").ifEmpty { DEFAULT_RELEASE_PAGE }
                val pageUrl = if (rawPage.startsWith("https://", ignoreCase = true)) rawPage else DEFAULT_RELEASE_PAGE

                var apkUrl = ""
                val assets = json.optJSONArray("assets")
                if (assets != null) {
                    for (i in 0 until assets.length()) {
                        val a = assets.optJSONObject(i) ?: continue
                        val name = a.optString("name").lowercase()
                        if (name.endsWith(".apk")) {
                            val candidate = a.optString("browser_download_url")
                            if (candidate.startsWith("https://", ignoreCase = true)) {
                                apkUrl = candidate
                                break
                            }
                        }
                    }
                }
                AppReleaseCheckResult(
                    currentVersion = currentVersion,
                    latestVersion = latestVer,
                    tagName = tag,
                    hasUpdate = isNewer(latestVer, currentVersion),
                    notes = notes,
                    downloadUrl = apkUrl.ifEmpty { pageUrl },
                    pageUrl = pageUrl
                )
            } finally {
                conn.disconnect()
            }
        }
    }

    fun isNewer(remote: String, local: String): Boolean {
        val r = remote.split(".").map { it.toIntOrNull() ?: 0 }
        val l = local.split(".").map { it.toIntOrNull() ?: 0 }
        val maxLen = maxOf(r.size, l.size)
        for (i in 0 until maxLen) {
            val rv = r.getOrElse(i) { 0 }
            val lv = l.getOrElse(i) { 0 }
            if (rv != lv) return rv > lv
        }
        return false
    }
}
