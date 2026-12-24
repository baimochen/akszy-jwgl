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
    TEACHER("教师", "教师姓名 / 工号"),
    CLASS("班级", "班级名称"),
    CLASSROOM("教室", "教室名称"),
    COURSE("课程", "课程名称")
}

// MARK: - 办公 OA 模型

enum class OADestination(val title: String) {
    CHAT("即时消息"),
    MESSAGES("待办与通知"),
    WORKBENCH("办公工作台"),
    TODO("待办事宜"),
    CONTACTS("单位通讯录"),
    MY_DEPARTMENT("我的部门"),
    ORG_TREE("组织结构")
}

enum class OAWorkflowScope(val title: String, val apiScope: String, val mobileHash: String) {
    DOING("待办事宜", "doing", "#/center/doing"),
    DONE("已办事宜", "done", "#/center/done"),
    MINE("我的请求", "mine", "#/center/mine"),
    COMPLETE("办结", "complete", "#/center/complete"),
    COPY("抄送", "copy", "#/center/copy"),
    SUPERVISE("流程督办", "supervise", "#/center/supervise"),
    PROXY("流程代理", "proxy", "#/center/proxy"),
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
    val secLevel: String = "",
    val avatarPath: String = ""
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
    val email: String,
    val avatarPath: String = "",
    val shortName: String = ""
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

enum class ShortcutTargetKind {
    TIMETABLE,
    LOOKUP,
    ACADEMIC_PATH,
    OA_DEST,
    OA_ENTRY,
    XG_DEST,
    XG_APP
}

data class QuickShortcutItem(
    val id: String,
    val title: String,
    val category: String,
    val kind: ShortcutTargetKind,
    val target: String,
    val tintHex: Long
) {
    fun toJson(): org.json.JSONObject = org.json.JSONObject().apply {
        put("id", id)
        put("title", title)
        put("category", category)
        put("kind", kind.name)
        put("target", target)
        put("tintHex", tintHex)
    }

    companion object {
        fun fromJson(o: org.json.JSONObject): QuickShortcutItem? {
            val id = o.optString("id")
            val title = o.optString("title")
            val kind = runCatching { ShortcutTargetKind.valueOf(o.optString("kind")) }.getOrNull() ?: return null
            if (id.isEmpty() || title.isEmpty()) return null
            return QuickShortcutItem(
                id = id,
                title = title,
                category = o.optString("category", "常用"),
                kind = kind,
                target = o.optString("target"),
                tintHex = o.optLong("tintHex", 0xFF1D4ED8)
            )
        }
    }
}

object QuickShortcutCatalog {
    val defaults: List<QuickShortcutItem> = listOf(
        QuickShortcutItem("jw:timetable", "我的课表", "教务", ShortcutTargetKind.TIMETABLE, "", 0xFF1D4ED8),
        QuickShortcutItem("oa:WORKBENCH", "办公 OA", "办公 OA", ShortcutTargetKind.OA_DEST, OADestination.WORKBENCH.name, 0xFF1D4ED8),
        QuickShortcutItem("oa:CONTACTS", "单位通讯录", "办公 OA", ShortcutTargetKind.OA_DEST, OADestination.CONTACTS.name, 0xFF00897B),
        QuickShortcutItem("xg:HOME", "移动学工", "移动学工", ShortcutTargetKind.XG_DEST, XGDestination.HOME.name, 0xFF4F46E5),
        QuickShortcutItem("jw:lookup_teacher", "查教师课表", "教务", ShortcutTargetKind.LOOKUP, LookupKind.TEACHER.name, 0xFF0F766E),
        QuickShortcutItem("jw:/jsxsd/kbxx/jstksqcx_sd", "个人调课", "教务", ShortcutTargetKind.ACADEMIC_PATH, "/jsxsd/kbxx/jstksqcx_sd", 0xFFF57C00),
        QuickShortcutItem("jw:/jsxsd/jxzl/jxzl_query", "教学周历", "教务", ShortcutTargetKind.ACADEMIC_PATH, "/jsxsd/jxzl/jxzl_query", 0xFF7C3AED),
        QuickShortcutItem("jw:/jsxsd/kqgl/kqglfind.do", "考勤管理", "教务", ShortcutTargetKind.ACADEMIC_PATH, "/jsxsd/kqgl/kqglfind.do", 0xFF43A047)
    )

    fun allCandidates(menuGroups: List<MenuGroup>, xgCategories: List<XGAppCategory>): List<QuickShortcutItem> {
        val out = mutableListOf<QuickShortcutItem>()
        val seen = HashSet<String>()
        fun add(item: QuickShortcutItem) {
            if (seen.add(item.id)) out.add(item)
        }
        defaults.forEach(::add)
        add(QuickShortcutItem("jw:lookup_class", "查班级课表", "教务", ShortcutTargetKind.LOOKUP, LookupKind.CLASS.name, 0xFF00897B))
        add(QuickShortcutItem("jw:lookup_room", "查教室课表", "教务", ShortcutTargetKind.LOOKUP, LookupKind.CLASSROOM.name, 0xFF00ACC1))
        add(QuickShortcutItem("jw:lookup_course", "查课程课表", "教务", ShortcutTargetKind.LOOKUP, LookupKind.COURSE.name, 0xFF3949AB))
        add(QuickShortcutItem("jw:/jsxsd/kbxx/cjdfccx", "成绩登分册", "教务", ShortcutTargetKind.ACADEMIC_PATH, "/jsxsd/kbxx/cjdfccx", 0xFFD81B60))
        add(QuickShortcutItem("jw:/jsxsd/grsz/grsz_xggrxx.do", "个人信息", "教务", ShortcutTargetKind.ACADEMIC_PATH, "/jsxsd/grsz/grsz_xggrxx.do", 0xFF546E7A))
        add(QuickShortcutItem("jw:/jsxsd/jsjy/jsjy_query", "教室借用", "教务", ShortcutTargetKind.ACADEMIC_PATH, "/jsxsd/jsjy/jsjy_query", 0xFF43A047))
        add(QuickShortcutItem("jw:/jsxsd/ggly/ysgg_query", "教务公告", "教务", ShortcutTargetKind.ACADEMIC_PATH, "/jsxsd/ggly/ysgg_query", 0xFF0F766E))

        OADestination.entries.forEach { d ->
            add(QuickShortcutItem("oa:${d.name}", d.title, "办公 OA", ShortcutTargetKind.OA_DEST, d.name, 0xFF1D4ED8))
        }
        OAWorkbenchCatalog.allItems.forEach { e ->
            add(QuickShortcutItem("oa_entry:${e.id}", e.title, "办公 OA", ShortcutTargetKind.OA_ENTRY, e.id, e.tintHex))
        }

        XGDestination.entries.forEach { d ->
            add(QuickShortcutItem("xg:${d.name}", d.title, "移动学工", ShortcutTargetKind.XG_DEST, d.name, 0xFF4F46E5))
        }
        listOf(
            "请假统计" to "#/sm-holiday/teacher/index",
            "学生信息采集" to "#/studentInfoCollect/record",
            "公寓管理" to "#/apartment",
            "通知公告" to "notices"
        ).forEach { (name, route) ->
            add(QuickShortcutItem("xg_app:$route", name, "移动学工", ShortcutTargetKind.XG_APP, "$name|$route", 0xFF4F46E5))
        }
        xgCategories.flatMap { it.items }.forEach { app ->
            add(QuickShortcutItem("xg_app:${app.name}", app.name, "移动学工", ShortcutTargetKind.XG_APP, "${app.name}|${app.route}", 0xFF4F46E5))
        }

        menuGroups.forEach { grp ->
            grp.items.forEach { item ->
                val fullPath = if (item.path.startsWith("http") || item.path.startsWith("/jsxsd")) item.path else "/jsxsd${item.path}"
                add(QuickShortcutItem("jw:$fullPath", item.name, grp.name, ShortcutTargetKind.ACADEMIC_PATH, fullPath, 0xFF1D4ED8))
            }
        }
        return out
    }
}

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
