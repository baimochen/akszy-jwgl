package com.akszy.jwgl.core

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow

/**
 * 写操作安全护栏：默认强制拦截所有敏感写提交为只读参数预览；
 * 仅在工作台连续 5 次点击并输入倒序工号解锁隐藏口令后，临时开放真实提交入口。
 */
object SafetyLock {
    private val protectedNeedles = listOf(
        "jstksq_save", "jstksq_tj", "tksq", "jsjy_save", "jsjy_sq",
        "cjlr_save", "cjxg_save", "grsz_xgmm", "stkssq_save", "savePassword",
        "updatePwd", "pwd_save", "submit", "applySave"
    )

    private val _unlockedFlow = MutableStateFlow(false)
    val unlockedFlow: StateFlow<Boolean> = _unlockedFlow.asStateFlow()

    val isUnlocked: Boolean get() = _unlockedFlow.value

    fun setUnlocked(value: Boolean) {
        _unlockedFlow.value = value
    }

    fun isProtectedWriteAction(pathOrAction: String): Boolean {
        val lower = pathOrAction.lowercase()
        return protectedNeedles.any { lower.contains(it.lowercase()) }
    }

    data class ReadOnlyPreview(
        val actionTitle: String,
        val targetPath: String,
        val payloadPreview: Map<String, String>,
        val notice: String = "已启用安全只读保护：仅在本地预览即将提交的表单参数，不会向学校服务器发送真实修改请求。如需正式提交，请点击「浏览器打开」前往教务网页，或在工作台解锁隐藏口令。"
    )
}
