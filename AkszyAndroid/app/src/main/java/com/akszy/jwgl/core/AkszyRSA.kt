package com.akszy.jwgl.core

import android.os.Build
import java.math.BigInteger
import java.util.concurrent.ConcurrentHashMap

/**
 * 阿克苏职业技术学院 CAS 统一身份认证 1024-bit 裸模幂 RSA 加密与跨端模糊匹配工具
 */
object AkszyRSA {
    fun encryptPassword(password: String, modulusHex: String, exponentHex: String): String {
        val n = BigInteger(modulusHex.trim(), 16)
        val e = BigInteger(exponentHex.trim(), 16)
        if (n <= BigInteger.ZERO) return "0"
        val bytes = password.toByteArray(Charsets.UTF_8)
        if (bytes.isEmpty()) return "0"
        val m = BigInteger(1, bytes)
        var hex = m.modPow(e, n).toString(16).lowercase()
        val modTrimmed = modulusHex.trim()
        val targetLen = ((modTrimmed.length + 3) / 4) * 4
        if (targetLen > hex.length) {
            hex = "0".repeat(targetLen - hex.length) + hex
        }
        return hex
    }
}

/**
 * 全模块模糊搜索：支持多关键词、跳字序列以及（Android 10+）汉字拼音全拼/首字母匹配
 */
object FuzzySearch {
    private val pinyinCache = ConcurrentHashMap<String, Pair<String, String>>()

    fun matches(query: String, fields: List<String>): Boolean {
        val trimmed = query.trim().lowercase()
        if (trimmed.isEmpty()) return true
        val tokens = trimmed.split(Regex("\\s+")).filter { it.isNotEmpty() }
        if (tokens.isEmpty()) return true
        val joined = fields.joinToString(" ")
        return tokens.all { token ->
            fields.any { tokenMatches(token, it) } || tokenMatches(token, joined)
        }
    }

    private fun tokenMatches(token: String, rawField: String): Boolean {
        val t = token.replace(" ", "")
        if (t.isEmpty()) return true
        val lower = rawField.lowercase()
        if (lower.contains(t)) return true

        val compact = lower.replace(Regex("\\s+"), "")
        if (isSubsequence(t, compact)) return true

        if (t.all { it.code < 128 }) {
            val (fullPy, initials) = pinyin(rawField)
            if (fullPy.isNotEmpty()) {
                if (fullPy.contains(t) || initials.contains(t)) return true
                if (isSubsequence(t, initials) || isSubsequence(t, fullPy)) return true
            }
        }
        return false
    }

    private fun isSubsequence(needle: String, haystack: String): Boolean {
        if (needle.isEmpty()) return true
        if (needle.length > haystack.length) return false
        var i = 0
        for (ch in haystack) {
            if (ch == needle[i]) {
                i++
                if (i == needle.length) return true
            }
        }
        return false
    }

    private fun pinyin(text: String): Pair<String, String> {
        pinyinCache[text]?.let { return it }
        val result = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            try {
                val spaced = buildString {
                    for (ch in text) {
                        if (ch.code > 0x7F) append(' ').append(ch).append(' ') else append(ch)
                    }
                }
                val transliterator = android.icu.text.Transliterator.getInstance("Han-Latin; NFD; [:NonspacingMark:] Remove")
                val latin = transliterator.transliterate(spaced).lowercase()
                val parts = latin.split(Regex("[^a-z0-9]+")).filter { it.isNotEmpty() }
                val compact = parts.joinToString("")
                val initials = parts.mapNotNull { it.firstOrNull() }.joinToString("")
                compact to initials
            } catch (_: Throwable) {
                "" to ""
            }
        } else {
            "" to ""
        }
        pinyinCache[text] = result
        return result
    }
}
