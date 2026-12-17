package com.akszy.jwgl.data

import androidx.compose.ui.graphics.Color

data class MenuItem(
    val name: String,
    val path: String
)

data class MenuGroup(
    val name: String,
    val items: List<MenuItem>
)

data class LookupSuggestion(
    val id: String,
    val label: String
)

enum class LookupKind(val title: String, val hint: String) {
    TEACHER("教师", "教师姓名或工号，如 张老师"),
    CLASS("班级", "班级名称，如 网络26301"),
    CLASSROOM("教室", "教室名称，如 博远楼102"),
    COURSE("课程", "课程名称，如 Windows")
}

// MARK: - 办公 OA 模型

enum class OADestination(val title: String) {
    WORKBENCH("办公工作台"),
    TODO("待办事宜"),
    CONTACTS("单位通讯录"),
    MY_DEPARTMENT("我的部门"),
    ORG_TREE("组织结构"),
    MESSAGES("OA 消息")
}

enum class OAWorkflowScope(val title: String, val apiScope: String, val mobileHash: String) {
    DOING("待办事宜", "doing", "#/center/doing"),
    DONE("已办事宜", "done", "#/center/done"),
    MINE("我的请求", "mine", "#/center/mine"),
    COMPLETE("办结", "complete", "#/center/complete"),
    COPY("抄送", "doing", "#/center"),
    SUPERVISE("流程督办", "doing", "#/center"),
    PROXY("流程代理", "doing", "#/center"),
    CENTER("流程中心", "doing", "#/center")
}

data class OAWorkbenchEntry(
    val id: String,
    val title: String,
    val routeType: String, // "workflow:DOING", "createWorkflow", "news", "docs", "allDocs", "drive", "cowork", "email", "schedule", "meeting"
    val mobileUrlPath: String,
    val badgeKey: String? = null,
    val tintHex: Long
)

object OAWorkbenchCatalog {
    val allItems = listOf(
        OAWorkbenchEntry("doing", "待办事宜", "workflow:DOING", "/spa/workflow/static4mobile/index.html#/center/doing", "1", 0xFFF57C00),
        OAWorkbenchEntry("done", "已办事宜", "workflow:DONE", "/spa/workflow/static4mobile/index.html#/center/done", "2", 0xFF00897B),
        OAWorkbenchEntry("mine", "我的请求", "workflow:MINE", "/spa/workflow/static4mobile/index.html#/center/mine", "3", 0xFF1E88E5),
        OAWorkbenchEntry("complete", "办结", "workflow:COMPLETE", "/spa/workflow/static4mobile/index.html#/center/complete", null, 0xFF43A047),
        OAWorkbenchEntry("copy", "抄送", "workflow:COPY", "/spa/workflow/static4mobile/index.html#/center", null, 0xFFD81B60),
        OAWorkbenchEntry("createWf", "新建流程", "createWorkflow", "/spa/workflow/static4mobile/index.html#/add?moduleid=10", null, 0xFF3949AB),
        OAWorkbenchEntry("proxy", "流程代理", "workflow:PROXY", "/spa/workflow/static4mobile/index.html#/center", "5", 0xFF00ACC1),
        OAWorkbenchEntry("supervise", "流程督办", "workflow:SUPERVISE", "/spa/workflow/static4mobile/index.html#/center", null, 0xFFE53935),
        OAWorkbenchEntry("wfCenter", "流程中心", "workflow:CENTER", "/spa/workflow/static4mobile/index.html#/center", null, 0xFF1E88E5),
        OAWorkbenchEntry("news", "新闻", "news", "/wui/index.html#/main/document/news", null, 0xFF8E24AA),
        OAWorkbenchEntry("docs", "文档", "docs", "/wui/index.html#/main/document/search", null, 0xFF3949AB),
        OAWorkbenchEntry("drive", "云盘", "drive", "https://share.akszy.com/sso", null, 0xFF00ACC1),
        OAWorkbenchEntry("createDoc", "新建文档", "docs", "/wui/index.html#/main/document/search", null, 0xFF00897B),
        OAWorkbenchEntry("sysDoc", "系统文档", "allDocs", "/wui/index.html#/main/document/search", null, 0xFF26A69A),
        OAWorkbenchEntry("cowork", "协作", "cowork", "/spa/cowork/static4mobile/index.html#/communication", null, 0xFF1E88E5),
        OAWorkbenchEntry("email", "邮件", "email", "/spa/email/static4mobile/index.html#/inbox", null, 0xFFF57C00),
        OAWorkbenchEntry("schedule", "日程", "schedule", "/spa/workplan/static4mobile/index.html#/calendar/myCalendar", null, 0xFFE53935),
        OAWorkbenchEntry("meeting", "会议", "meeting", "/spa/meeting/static4mobile/index.html#/calendar/allMeeting", null, 0xFF43A047)
    )
}

data class OAUserProfile(
    val userId: String = "",
    val loginId: String = "",
    val name: String = "",
    val department: String = "",
    val subCompany: String = "",
    val secLevel: String = ""
)

data class OATableRow(
    val id: String,
    val fields: Map<String, String>
) {
    fun firstValue(keys: List<String>): String {
        for (k in keys) {
            val v = fields[k]?.trim()
            if (!v.isNullOrEmpty()) return v
        }
        return ""
    }
}

data class OAContactPerson(
    val id: String,
    val name: String,
    val workcode: String,
    val department: String,
    val subCompany: String,
    val jobTitle: String,
    val mobile: String,
    val email: String
)

data class OAOrgNode(
    val id: String,
    val name: String,
    val isDepartment: Boolean,
    val count: Int? = null
)

data class OAMessageGroup(
    val id: String,
    val title: String,
    val count: Int
)

// MARK: - 移动学工模型

enum class XGDestination(val title: String) {
    HOME("学工首页"),
    AFFAIRS("学工应用"),
    PROCESS_CENTER("事务中心"),
    HOLIDAY("请假管理"),
    STUDENT_STATS("学生统计"),
    CONTACTS("学院通讯录")
}

data class XGUserProfile(
    val userId: String = "",
    val userName: String = "",
    val departmentName: String = ""
) {
    val displayName: String get() = userName.ifEmpty { userId }
}

data class XGAuditCounts(
    val todoCount: Int = 0,
    val applyCount: Int = 0,
    val participatedCount: Int = 0,
    val waitReadCount: Int = 0,
    val businessCount: Int = 0,
    val draftCount: Int = 0
)

data class XGAppItem(
    val id: String,
    val name: String,
    val route: String,
    val category: String,
    val hot: Boolean = false
)

data class XGAppCategory(
    val id: String,
    val name: String,
    val items: List<XGAppItem>
)

data class XGCollegeContact(
    val id: String,
    val name: String,
    val count: Int,
    val classes: List<String>
)

data class XGRecordItem(
    val id: String,
    val title: String,
    val subtitle: String,
    val badge: String,
    val rawFields: Map<String, String> = emptyMap()
)

data class XGStudentStats(
    val total: Int = 0,
    val girls: Int = 0,
    val boys: Int = 0
)

data class NoticeDisplayItem(
    val title: String,
    val subtitle: String,
    val path: String
)

object AcademicMenuReorganizer {
    fun parseMenu(html: String): List<MenuGroup> {
        val startIdx = html.indexOf("sidebar-menu")
        val seg = if (startIdx >= 0) html.substring(startIdx) else html
        val liRe = Regex("<li\\s+class=\"treeview[^\"]*\"[^>]*>")
        val starts = liRe.findAll(seg).map { it.range.first }.toList()
        if (starts.isEmpty()) return emptyList()

        val rawGroups = mutableListOf<MenuGroup>()
        for (i in starts.indices) {
            val end = starts.getOrNull(i + 1) ?: seg.length
            val chunk = seg.substring(starts[i], end)
            val groupName = Regex("<span>([^<]+)</span>").find(chunk)?.groupValues?.getOrNull(1)
                ?.let { HTMLHelper.strip(it) }?.ifEmpty { "其它" } ?: "其它"
            val items = Regex("data-url=\"([^\"]+)\"[^>]*>([\\s\\S]*?)</a>").findAll(chunk)
                .mapNotNull { m ->
                    val path = HTMLHelper.decodeEntities(m.groupValues[1]).trim()
                    val name = HTMLHelper.strip(m.groupValues[2])
                    if (name.isNotEmpty() && path.isNotEmpty()) MenuItem(name, path) else null
                }
                .toList()
            if (items.isNotEmpty()) rawGroups.add(MenuGroup(groupName, items))
        }
        return reorganize(rawGroups)
    }

    fun reorganize(rawGroups: List<MenuGroup>): List<MenuGroup> {
        val all = rawGroups.flatMap { it.items }
        if (all.isEmpty()) return emptyList()
        val categories = listOf<Pair<String, (MenuItem) -> Boolean>>(
            "授课与课务" to { i ->
                val p = i.path
                p.contains("jskb_list") || p.contains("jstksqcx") || p.contains("kqgl") ||
                    p.contains("skjhcx") || p.contains("grjxrw") || p.contains("xkxszj") ||
                    p.contains("xstksh") || p.contains("jsjy") || p.contains("Meeting")
            },
            "课表与周历查询" to { i ->
                val p = i.path
                p.contains("jxzl") || p.contains("/kbcx/") || p.contains("jxapcx") || p.contains("llsykb")
            },
            "学生成绩" to { i ->
                val p = i.path
                p.contains("/cjgl/") || p.contains("cjdfccx") || p.contains("cjqr")
            },
            "考试与考务" to { i -> i.path.contains("/jskw/") },
            "培养方案与开课" to { i ->
                val p = i.path
                p.contains("/jspyfa/") || p.contains("tskk") || p.contains("zysq")
            },
            "评价、教材与科研" to { i ->
                val p = i.path
                p.contains("/jspj/") || p.contains("jsgzl") || p.contains("jcsm") ||
                    p.contains("njsjc") || p.contains("/xmjl/") || p.contains("/sxsxgl/")
            },
            "毕业设计" to { i -> i.path.contains("/bysj/") },
            "消息与个人设置" to { i ->
                val p = i.path
                p.contains("/ggly/") || p.contains("/grsz/") || p.contains("/zxwd/") || p.contains("/jsxx/")
            }
        )
        val buckets = List(categories.size) { mutableListOf<MenuItem>() }
        val used = HashSet<String>()
        for (item in all) {
            val idx = categories.indexOfFirst { it.second(item) }
            if (idx >= 0) {
                buckets[idx].add(item)
                used.add(item.path)
            }
        }
        val result = mutableListOf<MenuGroup>()
        categories.forEachIndexed { idx, cat ->
            if (buckets[idx].isNotEmpty()) result.add(MenuGroup(cat.first, buckets[idx]))
        }
        for (raw in rawGroups) {
            val extra = raw.items.filterNot { used.contains(it.path) }
            if (extra.isNotEmpty()) result.add(MenuGroup(raw.name, extra))
        }
        return result
    }
}
