package com.akszy.jwgl.core

/**
 * 写操作安全护栏：所有敏感写提交均在客户端强制拦截为只读参数预览，绝不静默向学校服务器发送真实写入。
 */
object SafetyLock {
    private val protectedNeedles = listOf(
        "jstksq_save", "jstksq_tj", "tksq", "jsjy_save", "jsjy_sq",
        "cjlr_save", "cjxg_save", "grsz_xgmm", "stkssq_save", "savePassword",
        "updatePwd", "pwd_save", "submit", "applySave"
    )

    fun isProtectedWriteAction(pathOrAction: String): Boolean {
        val lower = pathOrAction.lowercase()
        return protectedNeedles.any { lower.contains(it.lowercase()) }
    }

    data class ReadOnlyPreview(
        val actionTitle: String,
        val targetPath: String,
        val payloadPreview: Map<String, String>,
        val notice: String = "已启用安全只读保护：仅在本地预览即将提交的表单参数，不会向学校服务器发送真实修改请求。如需正式提交，请点击「浏览器打开」前往教务网页自行确认。"
    )
}
