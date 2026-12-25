#if os(macOS)
import Foundation

/// 原生 MCP (Model Context Protocol) JSON-RPC 2.0 stdio 服务端。
/// 通过 `AkszyJW --mcp` 启动，与桌面 App 共用 ~/Library/Application Support/AkszyJW/cookies.json。
/// - 默认暴露全部 **47 个只读查询工具 + 5 个资源**（覆盖教务 63 路由、OA 18 工作台/组织/HRM、学工、钉钉 `dws`）。
/// - 通过环境变量 `AKSZY_MCP_ALLOW_WRITE=1`（或在 App 内解锁 `AppSafetyUnlock`）可额外启用 **8 个写操作工具**，且每次写调用必须显式传入 `confirm: true`。
enum MCPServer {
    static let protocolVersion = "2024-11-05"
    static let serverName = "akszy-jwgl-mcp"
    static let serverVersion = "2.0.0"

    static var envWriteEnabled: Bool {
        let env = ProcessInfo.processInfo.environment["AKSZY_MCP_ALLOW_WRITE"]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return env == "1" || env.lowercased() == "true"
    }

    static func isWriteEnabled() async -> Bool {
        if envWriteEnabled { return true }
        return await MainActor.run { AppSafetyUnlock.shared.isUnlocked }
    }

    static func runBlocking() -> Never {
        Task.detached(priority: .userInitiated) {
            await runLoop()
            exit(0)
        }
        dispatchMain()
    }

    private static func runLoop() async {
        let lines = AsyncStream<String> { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                while let line = readLine(strippingNewline: true) {
                    continuation.yield(line)
                }
                continuation.finish()
            }
        }

        for await raw in lines {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            guard let data = trimmed.data(using: .utf8),
                  let req = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                writeJSON([
                    "jsonrpc": "2.0",
                    "id": NSNull(),
                    "error": ["code": -32700, "message": "Parse error"],
                ])
                continue
            }

            if let response = await handle(req) {
                writeJSON(response)
            }
        }
    }

    private static func writeJSON(_ obj: [String: Any]) {
        guard let data = try? JSONSerialization.data(withJSONObject: obj, options: [.withoutEscapingSlashes]) else {
            return
        }
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
        try? FileHandle.standardOutput.synchronize()
    }

    private static func handle(_ req: [String: Any]) async -> [String: Any]? {
        let method = req["method"] as? String ?? ""
        let id = req["id"]
        if id == nil { return nil }
        let reqID: Any = id!

        switch method {
        case "initialize":
            let writes = await isWriteEnabled()
            return ok(reqID, [
                "protocolVersion": protocolVersion,
                "capabilities": [
                    "tools": ["listChanged": false],
                    "resources": ["subscribe": false, "listChanged": false],
                ],
                "serverInfo": [
                    "name": serverName,
                    "version": serverVersion,
                    "writeEnabled": writes,
                ],
            ])

        case "ping":
            return ok(reqID, [:])

        case "tools/list":
            let writes = await isWriteEnabled()
            return ok(reqID, ["tools": toolSchemas(includeWrites: writes)])

        case "tools/call":
            let params = req["params"] as? [String: Any] ?? [:]
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            return await callTool(id: reqID, name: name, args: args)

        case "resources/list":
            return ok(reqID, [
                "resources": [
                    ["uri": "akszy://timetable/current", "name": "当前教师个人课表", "mimeType": "application/json"],
                    ["uri": "akszy://weeks/current", "name": "当前学期教学周历", "mimeType": "application/json"],
                    ["uri": "akszy://routes/academic", "name": "教务全部 63 条原生路由目录", "mimeType": "application/json"],
                    ["uri": "akszy://oa/overview", "name": "办公 OA 实时概览", "mimeType": "application/json"],
                    ["uri": "akszy://xg/overview", "name": "智慧学工实时概览", "mimeType": "application/json"],
                ],
            ])

        case "resources/read":
            let params = req["params"] as? [String: Any] ?? [:]
            let uri = params["uri"] as? String ?? ""
            return await readResource(id: reqID, uri: uri)

        default:
            return err(reqID, code: -32601, message: "Method not found: \(method)")
        }
    }

    // MARK: - OpenAI / DeepSeek Function Calling 适配

    static func openAIToolDefinitions(includeWrites: Bool? = nil) -> [[String: Any]] {
        let allowWrites = includeWrites ?? envWriteEnabled
        return toolSchemas(includeWrites: allowWrites).map { schema in
            [
                "type": "function",
                "function": [
                    "name": schema["name"] as? String ?? "",
                    "description": schema["description"] as? String ?? "",
                    "parameters": schema["inputSchema"] as? [String: Any] ?? ["type": "object", "properties": [:]],
                ],
            ]
        }
    }

    static func executeToolJSON(name: String, args: [String: Any]) async -> String {
        let res = await callTool(id: 0, name: name, args: args)
        if let result = res["result"] as? [String: Any],
           let content = result["content"] as? [[String: Any]],
           let text = content.first?["text"] as? String {
            return text
        }
        if let error = res["error"] as? [String: Any],
           let msg = error["message"] as? String {
            return "Error: \(msg)"
        }
        return "{}"
    }

    // MARK: - 63 项教务路由目录（供 academic_list_routes / academic_fetch_route / academic_query_route 复用）

    private struct AcademicRouteInfo {
        let key: String
        let category: String
        let title: String
        let entryPath: String
        let queryPath: String?
    }

    private static let academicCatalog: [AcademicRouteInfo] = [
        // 核心 13 项
        .init(key: "timetable", category: "课务", title: "我的课表", entryPath: "/jsxsd/jskb/jskb_list.do", queryPath: nil),
        .init(key: "weeks", category: "课务", title: "教学周历", entryPath: "/jsxsd/jxzl/jxzl_query", queryPath: nil),
        .init(key: "lookup_teacher", category: "查课表", title: "查教师课表", entryPath: "/jsxsd/kbcx/kbxx_teacher", queryPath: "/jsxsd/kbcx/kbxx_teacher_ifr"),
        .init(key: "lookup_class", category: "查课表", title: "查班级课表", entryPath: "/jsxsd/kbcx/kbxx_xzb", queryPath: "/jsxsd/kbcx/kbxx_xzb_ifr"),
        .init(key: "lookup_classroom", category: "查课表", title: "查教室课表", entryPath: "/jsxsd/kbcx/kbxx_classroom", queryPath: "/jsxsd/kbcx/kbxx_classroom_ifr"),
        .init(key: "lookup_course", category: "查课表", title: "查课程课表", entryPath: "/jsxsd/kbcx/kbxx_kc", queryPath: "/jsxsd/kbcx/kbxx_kc_ifr"),
        .init(key: "attendance", category: "考勤", title: "考勤管理", entryPath: "/jsxsd/kqgl/kqglfind.do", queryPath: "/jsxsd/kqgl/cxKqjl.do"),
        .init(key: "profile_account", category: "个人", title: "个人信息", entryPath: "/jsxsd/grsz/grsz_xggrxx.do", queryPath: nil),
        .init(key: "profile_dossier", category: "个人", title: "教师信息档案", entryPath: "/jsxsd/jsxx/queryjsxxjb.do", queryPath: nil),
        .init(key: "reschedule", category: "课务", title: "个人调课", entryPath: "/jsxsd/kbxx/jstksqcx_sd", queryPath: nil),
        .init(key: "score_book", category: "成绩", title: "成绩登分册", entryPath: "/jsxsd/kbxx/cjdfccx", queryPath: "/jsxsd/kbxx/cjdfcxx"),
        .init(key: "borrow_records", category: "教室", title: "教室借用记录", entryPath: "/jsxsd/kbxx/jsjyjl_query", queryPath: "/jsxsd/kbxx/jsjyjl_list"),
        .init(key: "borrow_apply", category: "教室", title: "可用教室查询", entryPath: "/jsxsd/kbxx/jsjy_query", queryPath: "/jsxsd/kbxx/jsjy_query2"),
        // 授课与课务拓展 (8)
        .init(key: "course_selection_add", category: "课务", title: "选课学生增加", entryPath: "/jsxsd/kbxx/xkxszj_list", queryPath: "/jsxsd/kbxx/xkxszj_list"),
        .init(key: "drop_audit", category: "课务", title: "学生退课审核", entryPath: "/jsxsd/kbxx/xstksh_list", queryPath: nil),
        .init(key: "teaching_progress", category: "课务", title: "教学进度管理", entryPath: "/jsxsd/kbxx/skjhcx", queryPath: "/jsxsd/kbxx/skjhxx"),
        .init(key: "teaching_arrangement", category: "课务", title: "教学安排查询", entryPath: "/jsxsd/kbxx/jxapcx", queryPath: "/jsxsd/kbxx/jxapxx"),
        .init(key: "personal_tasks", category: "课务", title: "个人教学任务", entryPath: "/jsxsd/kbxx/grjxrw", queryPath: nil),
        .init(key: "lab_theory_schedule", category: "课务", title: "理论实验课表", entryPath: "/jsxsd/kbxx/llsykb", queryPath: "/jsxsd/kbxx/llsykb"),
        .init(key: "dept_meeting", category: "会议", title: "院系会议", entryPath: "/jsxsd/meeting/isYxMeeting", queryPath: nil),
        .init(key: "create_meeting", category: "会议", title: "创建会议", entryPath: "/jsxsd/meeting/creatMeeting", queryPath: nil),
        // 考试事务 (5)
        .init(key: "exam_apply", category: "考试", title: "随堂考试申请", entryPath: "/jsxsd/jskw/stkssqxx", queryPath: nil),
        .init(key: "exam_invigilation", category: "考试", title: "考务安排查询", entryPath: "/jsxsd/jskw/jskwap_query", queryPath: "/jsxsd/jskw/jskwap_list"),
        .init(key: "exam_course", category: "考试", title: "课程考试安排查询", entryPath: "/jsxsd/jskw/jskckwap_query", queryPath: "/jsxsd/jskw/jskckwap_list"),
        .init(key: "exam_info", category: "考试", title: "考试信息查询", entryPath: "/jsxsd/jskw/jsxxap_query", queryPath: "/jsxsd/jskw/jsxxap_list"),
        .init(key: "exam_classroom", category: "考试", title: "随堂考试查询", entryPath: "/jsxsd/jskw/stk_query", queryPath: "/jsxsd/jskw/stk_list"),
        // 学生成绩 (5)
        .init(key: "grade_entry", category: "成绩", title: "学生成绩录入", entryPath: "/jsxsd/cjgl/cjlrcx", queryPath: "/jsxsd/cjgl/cjlr_list.do"),
        .init(key: "grade_modify", category: "成绩", title: "成绩修改管理", entryPath: "/jsxsd/cjgl/cjxggl_query", queryPath: "/jsxsd/cjgl/cjxggl_list"),
        .init(key: "grade_class", category: "成绩", title: "班级成绩查看", entryPath: "/jsxsd/cjgl/bjcjck_query", queryPath: "/jsxsd/cjgl/bjcjck_list"),
        .init(key: "grade_confirm", category: "成绩", title: "成绩确认初审", entryPath: "/jsxsd/jsjx/js_cjqr_query", queryPath: "/jsxsd/jsjx/js_cjqr_list"),
        .init(key: "grade_process", category: "成绩", title: "过程成绩管理", entryPath: "/jsxsd/cjgl/pscjlr_list.do", queryPath: nil),
        // 培养方案与开课/专业申请 (7)
        .init(key: "tp_versions", category: "培养方案", title: "培养方案版本", entryPath: "/jsxsd/jspyfa/pyfadg_query", queryPath: nil),
        .init(key: "tp_major_plan", category: "培养方案", title: "专业培养方案", entryPath: "/jsxsd/jspyfa/pyfa_find", queryPath: "/jsxsd/jspyfa/zypyfa_query"),
        .init(key: "tp_major_progress", category: "培养方案", title: "专业教学进程", entryPath: "/jsxsd/jspyfa/zyjxjc_query", queryPath: "/jsxsd/jspyfa/zyjxjc_list"),
        .init(key: "tp_teaching_plan", category: "培养方案", title: "教学计划", entryPath: "/jsxsd/jspyfa/jxjh_query", queryPath: "/jsxsd/jspyfa/jxjh_list"),
        .init(key: "tp_elective_apply", category: "培养方案", title: "通选开课申请", entryPath: "/jsxsd/jspyfa/szkksq_query", queryPath: nil),
        .init(key: "tp_special_course", category: "培养方案", title: "课程开课申请", entryPath: "/jsxsd/view/tskk/tskk_list.jsp", queryPath: "/jsxsd/view/tskk/tskk_list.jsp"),
        .init(key: "tp_major_apply", category: "培养方案", title: "专业申请", entryPath: "/jsxsd/view/zysq/zysq_list.jsp", queryPath: "/jsxsd/view/zysq/zysq_list.jsp"),
        // 评价、工作量、教材、项目、实习 (9)
        .init(key: "eval_tasks", category: "评价教材", title: "教师教学评价", entryPath: "/jsxsd/jspj/jspj_find.do", queryPath: nil),
        .init(key: "eval_results", category: "评价教材", title: "评价结果查询", entryPath: "/jsxsd/jspj/pjjg_list.do", queryPath: "/jsxsd/jspj/pjjg_list.do"),
        .init(key: "workload", category: "评价教材", title: "工作量查询", entryPath: "/jsxsd/jxgzl/jsgzl_find", queryPath: "/jsxsd/jxgzl/jsgzl_list"),
        .init(key: "textbook_catalog", category: "评价教材", title: "教材书目增加", entryPath: "/jsxsd/view/njcgl/jcsm_sq.jsp", queryPath: nil),
        .init(key: "textbook_teacher", category: "评价教材", title: "教师教材选用", entryPath: "/jsxsd/njsjc/njsjcxy.do", queryPath: nil),
        .init(key: "textbook_order", category: "评价教材", title: "征订教材选用", entryPath: "/jsxsd/njsjc/njcxy.do", queryPath: "/jsxsd/njsjc/njcxy.do"),
        .init(key: "project_declare", category: "科研项目", title: "项目申报管理", entryPath: "/jsxsd/xmjl/xmsbsq_list", queryPath: nil),
        .init(key: "project_award", category: "科研项目", title: "项目奖励申请", entryPath: "/jsxsd/xmjl/xmjlsq_list", queryPath: nil),
        .init(key: "internship_base", category: "实习", title: "实习基地申请", entryPath: "/jsxsd/sxsxgl/sxjdcxjs.do", queryPath: "/jsxsd/sxsxgl/sxjd.do"),
        // 毕业设计 (11)
        .init(key: "grad_topics", category: "毕业设计", title: "课题申报管理", entryPath: "/jsxsd/bysj/jskt.do", queryPath: nil),
        .init(key: "grad_selection", category: "毕业设计", title: "学生选题处理", entryPath: "/jsxsd/view/bysj/xsxt_find.jsp", queryPath: "/jsxsd/bysj/xsxtcl.do"),
        .init(key: "grad_task", category: "毕业设计", title: "任务书填报", entryPath: "/jsxsd/view/bysj/rws_find.jsp", queryPath: "/jsxsd/bysj/findrws.do"),
        .init(key: "grad_opening", category: "毕业设计", title: "开题报告查看", entryPath: "/jsxsd/view/bysj/ktbg_find.jsp", queryPath: "/jsxsd/bysj/findktbg.do"),
        .init(key: "grad_guidance", category: "毕业设计", title: "过程指导情况", entryPath: "/jsxsd/view/bysj/sjzd_find.jsp", queryPath: "/jsxsd/bysj/toFindGczd.do"),
        .init(key: "grad_midterm", category: "毕业设计", title: "中期报告填报", entryPath: "/jsxsd/view/bysj/zqbg_find.jsp", queryPath: "/jsxsd/bysj/fingzqbg.do"),
        .init(key: "grad_open_audit", category: "毕业设计", title: "明评论文审核", entryPath: "/jsxsd/view/bysj/sjpy_find.jsp", queryPath: "/jsxsd/bysj/toFindBysj.do"),
        .init(key: "grad_blind_audit", category: "毕业设计", title: "盲评论文审核", entryPath: "/jsxsd/view/bysj/sjmpzd_find.jsp", queryPath: "/jsxsd/bysj/toFindBysjmpzd.do"),
        .init(key: "grad_open_eval", category: "毕业设计", title: "明评论文评阅", entryPath: "/jsxsd/view/bysj/gkpy_query.jsp", queryPath: "/jsxsd/bysj/toFindBysjpy.do"),
        .init(key: "grad_blind_eval", category: "毕业设计", title: "盲评论文评阅", entryPath: "/jsxsd/view/bysj/mppy_query.jsp", queryPath: "/jsxsd/bysj/toFindBysjmp.do"),
        .init(key: "grad_grade", category: "毕业设计", title: "毕业设计成绩录入", entryPath: "/jsxsd/view/bysj/bysjcjlr_find.jsp", queryPath: "/jsxsd/bysj/toFindCjlr.do"),
        // 消息公告与安全 (5)
        .init(key: "notices", category: "消息安全", title: "已收公告", entryPath: "/jsxsd/ggly/ysgg_query", queryPath: nil),
        .init(key: "messages", category: "消息安全", title: "已收留言", entryPath: "/jsxsd/ggly/ysly_query", queryPath: nil),
        .init(key: "notifications", category: "消息安全", title: "消息通知", entryPath: "/jsxsd/ggly/xxtz_query", queryPath: nil),
        .init(key: "online_qa", category: "消息安全", title: "在线问答", entryPath: "/jsxsd/zxwd/zxwd_opt", queryPath: nil),
        .init(key: "change_password", category: "消息安全", title: "修改密码", entryPath: "/jsxsd/grsz/grsz_xgmm", queryPath: nil),
    ]

    // MARK: - Tool Schemas（47 只读 + 8 可选写入）

    private static func readToolSchemas() -> [[String: Any]] {
        [
            // === 教务（17）===
            tool("get_session_status", "检查当前教务登录态是否有效及当前账号", [:]),
            tool("get_my_timetable", "获取当前教师个人课表（可按周次与学期筛选）", [
                "week": ["type": "integer", "description": "可选：只筛选第几周"],
                "semester": ["type": "string", "description": "可选：学年学期，如 2026-2027-1"],
            ]),
            tool("get_teaching_weeks", "获取教学周历、当前学期名称及当前教学周次", [
                "semester": ["type": "string", "description": "可选：学年学期，如 2026-2027-1"],
            ]),
            tool("lookup_schedule", "查询全校课表（教师/班级/教室/课程四合一）", [
                "kind": ["type": "string", "enum": ["teacher", "class", "classroom", "course"], "description": "查询类型"],
                "query": ["type": "string", "description": "姓名、班级名、教室名或课程名"],
                "semester": ["type": "string", "description": "可选：学年学期，如 2026-2027-1"],
            ], required: ["kind", "query"]),
            tool("get_attendance", "获取指定学期和周次的学生考勤记录及出勤率统计", [
                "semester": ["type": "string", "description": "学年学期，如 2026-2027-1"],
                "week": ["type": "integer", "description": "教学周次（1-25）"],
                "weekday": ["type": "string", "description": "可选：星期（1-7）"],
                "course": ["type": "string", "description": "可选：课程名关键字"],
                "student": ["type": "string", "description": "可选：学号或姓名"],
            ], required: ["semester", "week"]),
            tool("get_reschedule_records", "获取个人调课申请页面的授课列表与调课申请记录", [
                "semester": ["type": "string", "description": "可选：学年学期，如 2026-2027-1"],
            ]),
            tool("get_score_roster", "获取成绩登分册课程列表；传 class_id (jx0404id) 则下钻返回全列学生名单", [
                "semester": ["type": "string", "description": "学年学期，如 2026-2027-1"],
                "class_id": ["type": "string", "description": "可选：开课编号 jx0404id"],
                "keyword": ["type": "string", "description": "可选：课程/班级关键字"],
            ], required: ["semester"]),
            tool("get_notices", "获取教务系统已收公告与消息通知", [:]),
            tool("get_profile", "获取当前账号基本信息或教师基础档案（dossier=true）", [
                "dossier": ["type": "boolean", "description": "可选：true 返回教师基础档案"],
            ]),
            tool("academic_list_routes", "列出全部 63 条教务专属路由的 key、分类、名称与入口/查询路径", [
                "category": ["type": "string", "description": "可选：按分类过滤（如 考试/成绩/培养方案/毕业设计/评价教材/课务）"],
            ]),
            tool("academic_fetch_route", "读取任意教务路由页面，返回解析后的数据表、操作链接与表单字段定义", [
                "route": ["type": "string", "description": "路由 key（见 academic_list_routes）或 /jsxsd/... 路径"],
                "max_rows": ["type": "integer", "description": "可选：每张表返回行数上限（默认 50，最大 200）"],
            ], required: ["route"]),
            tool("academic_query_route", "向任意教务只读查询路由发起筛选 POST，返回解析后的表格结果", [
                "route": ["type": "string", "description": "路由 key 或 /jsxsd/... 查询路径"],
                "form": ["type": "object", "description": "表单筛选字段键值对（先用 academic_fetch_route 查看可用字段）"],
                "max_rows": ["type": "integer", "description": "可选：返回行数上限（默认 50，最大 200）"],
            ], required: ["route", "form"]),
            tool("get_exam_schedule", "查询考试事务（监考安排/课程考试/考试信息/随堂考/随堂考申请）", [
                "kind": ["type": "string", "enum": ["invigilation", "course", "info", "classroom", "apply"], "description": "考试子模块"],
                "semester": ["type": "string", "description": "可选：学年学期"],
            ], required: ["kind"]),
            tool("get_grades_summary", "查询学生成绩模块（录入批次/成绩修改/班级成绩/确认初审/过程成绩）", [
                "kind": ["type": "string", "enum": ["entry", "modify", "class", "confirm", "process"], "description": "成绩子模块"],
                "semester": ["type": "string", "description": "可选：学年学期"],
                "form": ["type": "object", "description": "可选：附加筛选字段（如班级成绩 xsbj/xzbh）"],
            ], required: ["kind"]),
            tool("get_workload", "查询教学工作量页面筛选条件与结果", [
                "semester": ["type": "string", "description": "可选：学年学期"],
                "scope": ["type": "string", "description": "可选：计算范围代码 jsfwdm"],
            ]),
            tool("get_classroom_borrow", "查询教室借用记录或可用空闲教室列表", [
                "tab": ["type": "string", "enum": ["records", "apply"], "description": "records=借用记录, apply=可用教室"],
                "semester": ["type": "string", "description": "可选：学年学期"],
                "campus": ["type": "string", "description": "可选：校区 ID"],
                "room_type": ["type": "string", "description": "可选：教室类型 ID"],
            ]),
            tool("get_graduation_status", "查询毕业设计 11 阶段任意阶段列表数据", [
                "stage": [
                    "type": "string",
                    "enum": ["topics", "selection", "task", "opening", "guidance", "midterm", "open_audit", "blind_audit", "open_eval", "blind_eval", "grade"],
                    "description": "毕设阶段",
                ],
            ], required: ["stage"]),

            // === 办公 OA（14）===
            tool("oa_get_overview", "获取办公 OA 概览：当前用户信息、流程待办计数、消息与邮件未读数", [:]),
            tool("oa_list_workflows", "获取办公 OA 流程列表（全部 8 种视图）", [
                "scope": ["type": "string", "enum": ["doing", "done", "mine", "complete", "copy", "cc", "proxy", "supervise", "center"], "description": "流程范围，默认 doing"],
                "limit": ["type": "integer", "description": "可选：返回上限（默认 20，最大 50）"],
            ]),
            tool("oa_list_create_workflows", "获取 OA「新建流程」全部分组与可发起流程模板", [:]),
            tool("oa_get_news", "获取 OA 最新新闻公告列表", ["limit": ["type": "integer", "description": "默认 15，最大 50"]]),
            tool("oa_get_docs", "获取 OA 文档列表（我的文档 / 全部文档）", [
                "all": ["type": "boolean", "description": "true=全部文档，false=我的文档（默认）"],
                "limit": ["type": "integer", "description": "默认 20，最大 50"],
            ]),
            tool("oa_get_cowork", "获取 OA 协作交流主题列表", ["limit": ["type": "integer", "description": "默认 20，最大 50"]]),
            tool("oa_get_messages", "获取 OA 消息中心总未读数与各分类计数", [:]),
            tool("oa_get_emails", "获取 OA 收件箱未读数与最近邮件列表", ["limit": ["type": "integer", "description": "默认 15，最大 50"]]),
            tool("oa_get_schedule", "获取 OA 个人日程列表", [:]),
            tool("oa_get_meetings", "获取 OA 会议日程列表", [:]),
            tool("oa_search_contacts", "按姓名或关键词搜索 OA 单位通讯录同事", [
                "keyword": ["type": "string", "description": "同事姓名或关键词"],
            ], required: ["keyword"]),
            tool("oa_get_org_tree", "浏览 OA 组织架构（不传参返回根分部；传 sub_company_id 返回下级部门；传 department_id 返回部门成员）", [
                "sub_company_id": ["type": "string", "description": "可选：分部 ID"],
                "department_id": ["type": "string", "description": "可选：部门 ID"],
            ]),
            tool("oa_get_my_hrm_profile", "获取当前登录用户在 OA 中的人事档案标题与基础信息", [:]),
            tool("oa_get_row_detail", "获取 OA 单条流程/邮件/新闻/文档/协作/日程/会议详情正文", [
                "item_id": ["type": "string", "enum": ["doing", "done", "mine", "complete", "copy", "proxy", "supervise", "wfCenter", "email", "news", "docs", "sysDoc", "cowork", "schedule", "meeting"], "description": "模块类型"],
                "record_id": ["type": "string", "description": "记录 ID（requestid/mailid/docid/id）"],
            ], required: ["item_id", "record_id"]),

            // === 智慧学工 XG（7）===
            tool("xg_get_overview", "获取移动学工概览：当前用户信息、审批待办计数、学生总数与男女统计", [:]),
            tool("xg_list_todos", "获取智慧学工事务中心流程列表（支持 tab 0-5 或 waiting 布尔）", [
                "waiting": ["type": "boolean", "description": "兼容旧参数：true=待办(0)，false=我发起的(1)"],
                "tab": ["type": "integer", "description": "可选：0待办/1申请/2待阅/3参与/4已办/5草稿"],
                "keyword": ["type": "string", "description": "可选：搜索关键字"],
            ]),
            tool("xg_list_notices", "获取智慧学工通知公告与站内提醒列表", [:]),
            tool("xg_list_leaves", "获取智慧学工请假管理待办或请假记录，并附带状态/类型统计汇总", [
                "waiting_only": ["type": "boolean", "description": "true=仅待审批（默认），false=全部记录"],
            ]),
            tool("xg_get_colleges", "获取学工二级学院通讯录、班级与学生分布人数", [:]),
            tool("xg_list_collect_tasks", "获取智慧学工当前有效的学生信息采集任务列表", [:]),
            tool("xg_list_apps", "获取智慧学工全部移动应用入口与路由", [:]),

            // === 钉钉 dws CLI（9 只读/查询）===
            tool("dws_status", "检测本机内置钉钉 dws CLI 安装状态、版本与登录授权状态", [:]),
            tool("dws_help", "查看钉钉 dws CLI 帮助信息", [
                "topic": ["type": "string", "description": "可选：子命令，如 chat/calendar/todo/contact"],
            ]),
            tool("dws_run_readonly", "只读执行本机钉钉 dws CLI 查询命令（硬性拦截写操作动词）", [
                "args": ["type": "array", "items": ["type": "string"], "description": "传给 dws 的参数数组"],
            ], required: ["args"]),
            tool("dws_list_conversations", "列出钉钉最近单聊、群聊与未读会话列表", [:]),
            tool("dws_get_messages", "拉取指定钉钉会话的消息记录", [
                "conversation_id": ["type": "string", "description": "会话 openConversationId"],
                "limit": ["type": "integer", "description": "可选：默认 30，最大 100"],
                "cursor": ["type": "string", "description": "可选：分页游标"],
            ], required: ["conversation_id"]),
            tool("dws_search_messages", "在指定钉钉群/会话内搜索消息关键词", [
                "conversation_id": ["type": "string", "description": "会话 openConversationId"],
                "keyword": ["type": "string", "description": "搜索关键词"],
                "limit": ["type": "integer", "description": "可选：默认 30，最大 100"],
            ], required: ["conversation_id", "keyword"]),
            tool("dws_group_members", "获取指定钉钉群的成员与机器人列表", [
                "conversation_id": ["type": "string", "description": "群 openConversationId"],
            ], required: ["conversation_id"]),
            tool("dws_search_users", "按姓名或关键词搜索钉钉通讯录同事", [
                "query": ["type": "string", "description": "姓名或关键词"],
            ], required: ["query"]),
            tool("dws_read_status", "查询指定钉钉消息的已读/未读人数与名单", [
                "conversation_id": ["type": "string", "description": "会话 openConversationId"],
                "message_id": ["type": "string", "description": "消息 openMessageId"],
            ], required: ["conversation_id", "message_id"]),
        ]
    }

    private static func writeToolSchemas() -> [[String: Any]] {
        [
            tool("academic_submit_form", "[写操作·需开启 AKSZY_MCP_ALLOW_WRITE=1 或口令解锁，并传 confirm:true] 向教务接口 POST 提交表单", [
                "path": ["type": "string", "description": "目标 /jsxsd/... 接口路径"],
                "form": ["type": "object", "description": "表单字段键值对"],
                "confirm": ["type": "boolean", "description": "必须为 true 才会真正发送"],
            ], required: ["path", "form", "confirm"]),
            tool("oa_workflow_action", "[写操作·需解锁并传 confirm:true] 执行 OA 流程操作（同意/退回/删除）", [
                "request_id": ["type": "string", "description": "流程 requestid"],
                "action": ["type": "string", "enum": ["approve", "reject", "delete"], "description": "操作类型"],
                "comment": ["type": "string", "description": "可选：审批意见"],
                "confirm": ["type": "boolean", "description": "必须为 true 才会真正发送"],
            ], required: ["request_id", "action", "confirm"]),
            tool("oa_email_action", "[写操作·需解锁并传 confirm:true] 标记 OA 邮件已读或删除", [
                "mail_id": ["type": "string", "description": "邮件 ID"],
                "action": ["type": "string", "enum": ["mark_read", "delete"], "description": "操作类型"],
                "confirm": ["type": "boolean", "description": "必须为 true 才会真正发送"],
            ], required: ["mail_id", "action", "confirm"]),
            tool("xg_approval_action", "[写操作·需解锁并传 confirm:true] 向智慧学工接口发送审批/业务 POST 请求", [
                "path": ["type": "string", "description": "学工 API 路径"],
                "body": ["type": "object", "description": "JSON 请求体"],
                "confirm": ["type": "boolean", "description": "必须为 true 才会真正发送"],
            ], required: ["path", "body", "confirm"]),
            tool("dws_send_message", "[写操作·需解锁并传 confirm:true] 发送钉钉群聊或单聊文本消息", [
                "conversation_id": ["type": "string", "description": "群聊或已有会话 openConversationId（与 user_id 二选一）"],
                "user_id": ["type": "string", "description": "单聊目标 userId"],
                "open_dingtalk_id": ["type": "string", "description": "单聊目标 openDingTalkId"],
                "text": ["type": "string", "description": "消息文本"],
                "confirm": ["type": "boolean", "description": "必须为 true 才会真正发送"],
            ], required: ["text", "confirm"]),
            tool("dws_reply_message", "[写操作·需解锁并传 confirm:true] 引用回复指定钉钉消息", [
                "conversation_id": ["type": "string", "description": "会话 ID"],
                "message_id": ["type": "string", "description": "被引用的消息 ID"],
                "sender_open_dingtalk_id": ["type": "string", "description": "可选：被引用消息发送者 openDingTalkId"],
                "text": ["type": "string", "description": "回复内容"],
                "confirm": ["type": "boolean", "description": "必须为 true 才会真正发送"],
            ], required: ["conversation_id", "message_id", "text", "confirm"]),
            tool("dws_recall_message", "[写操作·需解锁并传 confirm:true] 撤回自己发送的钉钉消息", [
                "conversation_id": ["type": "string", "description": "会话 ID"],
                "message_id": ["type": "string", "description": "消息 ID"],
                "confirm": ["type": "boolean", "description": "必须为 true 才会真正发送"],
            ], required: ["conversation_id", "message_id", "confirm"]),
            tool("dws_run_command", "[写操作·需解锁并传 confirm:true] 执行完整钉钉 dws CLI 命令（包含待办/日程/审批/文档创建与更新）", [
                "args": ["type": "array", "items": ["type": "string"], "description": "传给 dws 的参数数组"],
                "confirm": ["type": "boolean", "description": "必须为 true 才会真正执行"],
            ], required: ["args", "confirm"]),
        ]
    }

    private static func toolSchemas(includeWrites: Bool) -> [[String: Any]] {
        includeWrites ? (readToolSchemas() + writeToolSchemas()) : readToolSchemas()
    }

    private static func tool(_ name: String, _ desc: String, _ props: [String: Any], required: [String] = []) -> [String: Any] {
        var schema: [String: Any] = ["type": "object", "properties": props]
        if !required.isEmpty { schema["required"] = required }
        return ["name": name, "description": desc, "inputSchema": schema]
    }

    // MARK: - Tool Execution

    private static func callTool(id: Any, name: String, args: [String: Any]) async -> [String: Any] {
        do {
            let payload: Any

            switch name {
            // === 教务只读 ===
            case "get_session_status":
                let cookies = CookieFile.load()
                if cookies.isEmpty {
                    payload = ["loggedIn": false, "account": "", "message": "未找到本地登录态"]
                } else {
                    let c = AkszyCASClient(cookies: cookies)
                    let valid = (await c.checkSessionStatus()) == .valid
                    let active = UserDefaults.standard.string(forKey: "active_username") ?? ""
                    payload = ["loggedIn": valid, "account": active, "cookieCount": cookies.count]
                }

            case "get_my_timetable":
                let sem = (args["semester"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let html = try await Net.get("/jsxsd/jskb/jskb_list.do", query: sem.isEmpty ? nil : ["xnxq01id": sem])
                let table = TimetableParse.parse(html)
                let weekFilter = args["week"] as? Int
                let courses = table.courses.filter { c in
                    guard let w = weekFilter, w > 0 else { return true }
                    return c.weekSet.contains(w)
                }
                payload = [
                    "semester": sem.isEmpty ? "current" : sem,
                    "weekFilter": weekFilter as Any,
                    "count": courses.count,
                    "courses": courses.map { c in
                        [
                            "name": c.name, "day": c.day, "period": c.period,
                            "time": table.periods.indices.contains(c.period) ? table.periods[c.period] : "",
                            "weeks": c.weeks, "room": c.room, "classes": c.shortClasses, "extra": c.extra,
                        ] as [String: Any]
                    },
                ]

            case "get_teaching_weeks":
                let sem = (args["semester"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let html = try await Net.get("/jsxsd/jxzl/jxzl_query", query: sem.isEmpty ? nil : ["xnxqh": sem])
                let weeks = TimetableParse.parseWeeks(html)
                let cal = Calendar.current
                let today = Date()
                let fmt = DateFormatter()
                fmt.locale = Locale(identifier: "en_US_POSIX")
                fmt.dateFormat = "yyyy-MM-dd"
                let currentWeek = weeks.first { _, dates, _ in
                    dates.contains { d in d.map { cal.isDate($0, inSameDayAs: today) } ?? false }
                }?.0
                payload = [
                    "totalWeeks": weeks.count,
                    "currentWeek": currentWeek as Any,
                    "weeks": weeks.map { w, dates, note in
                        ["week": w, "start": dates.compactMap { $0 }.first.map { fmt.string(from: $0) } ?? "",
                         "end": dates.compactMap { $0 }.last.map { fmt.string(from: $0) } ?? "", "note": note] as [String: Any]
                    },
                ]

            case "lookup_schedule":
                let kindStr = (args["kind"] as? String ?? "teacher").lowercased()
                let query = (args["query"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let sem = (args["semester"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let (entry, postPath, fieldKey): (String, String, String) = {
                    switch kindStr {
                    case "class": return ("/jsxsd/kbcx/kbxx_xzb", "/jsxsd/kbcx/kbxx_xzb_ifr", "bj")
                    case "classroom": return ("/jsxsd/kbcx/kbxx_classroom", "/jsxsd/kbcx/kbxx_classroom_ifr", "jsmc")
                    case "course": return ("/jsxsd/kbcx/kbxx_kc", "/jsxsd/kbcx/kbxx_kc_ifr", "kcmc")
                    default: return ("/jsxsd/kbcx/kbxx_teacher", "/jsxsd/kbcx/kbxx_teacher_ifr", "xm")
                    }
                }()
                var activeSem = sem
                if activeSem.isEmpty, let initHTML = try? await Net.get(entry) {
                    activeSem = TimetableParse.semesters(initHTML, selectName: "xnxqh").first?.0 ?? ""
                }
                let html = try await Net.post(postPath, form: ["xnxqh": activeSem, fieldKey: query])
                let table = TimetableParse.parse(html)
                payload = [
                    "kind": kindStr, "query": query, "semester": activeSem, "count": table.courses.count,
                    "courses": table.courses.prefix(80).map { c in
                        ["name": c.name, "day": c.day, "period": c.period, "weeks": c.weeks, "room": c.room, "classes": c.shortClasses, "extra": c.extra] as [String: Any]
                    },
                ]

            case "get_attendance":
                let sem = args["semester"] as? String ?? ""
                let week = mcpInt(args["week"])
                let wd = args["weekday"] as? String ?? ""
                let course = args["course"] as? String ?? ""
                let student = args["student"] as? String ?? ""
                let raw = try await Net.post("/jsxsd/kqgl/cxKqjl.do", form: [
                    "xnxq": sem, "zc": "\(week)", "xq": wd, "kcmc": course, "xmxh": student,
                ])
                if let data = raw.data(using: .utf8),
                   let arr = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] {
                    payload = ["semester": sem, "week": week, "count": arr.count, "records": arr.prefix(120).map { mcpCompactDict($0) }]
                } else {
                    payload = ["semester": sem, "week": week, "count": 0, "records": []]
                }

            case "get_reschedule_records":
                let sem = (args["semester"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let html = try await Net.get("/jsxsd/kbxx/jstksqcx_sd", query: sem.isEmpty ? nil : ["xnxqh": sem])
                let tables = HTMLTable.parseAll(html)
                payload = [
                    "tables": tables.map { tableToDict($0, maxRows: 50) },
                ]

            case "get_score_roster":
                let sem = args["semester"] as? String ?? ""
                let cid = (args["class_id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let kw = (args["keyword"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if cid.isEmpty {
                    let html = try await Net.post("/jsxsd/kbxx/cjdfcxx", form: ["xnxqid": sem, "key": kw])
                    payload = tableToDict(HTMLTable.parse(html) ?? HTMLTable(), maxRows: 80)
                } else {
                    let html = try await Net.post("/jsxsd/kbxx/printQdb", form: ["xnxqid": sem, "jx0404id": cid, "dyfs": "1"])
                    var students: [[String: String]] = []
                    for tr in HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", html) where tr.count > 1 {
                        let tds = HTMLTable.groupMatches("<td[^>]*>([\\s\\S]*?)</td>", tr[1]).map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                        if tds.count >= 3, Int(tds[0]) != nil, tds[1].count >= 6 {
                            var row: [String: String] = ["seq": tds[0], "studentId": tds[1], "name": tds[2]]
                            if tds.count > 3 && !tds[3].isEmpty { row["extra"] = tds[3...].joined(separator: " ") }
                            students.append(row)
                        }
                    }
                    payload = ["semester": sem, "classId": cid, "count": students.count, "students": students]
                }

            case "get_notices":
                let gg = try? await Net.get("/jsxsd/ggly/ysgg_query")
                let xx = try? await Net.get("/jsxsd/ggly/xxtz_query")
                payload = [
                    "notices": tableToDict(HTMLTable.parse(gg ?? "") ?? HTMLTable(), maxRows: 25),
                    "notifications": tableToDict(HTMLTable.parse(xx ?? "") ?? HTMLTable(), maxRows: 25),
                ]

            case "get_profile":
                let wantDossier = (args["dossier"] as? Bool) ?? false
                let path = wantDossier ? "/jsxsd/jsxx/queryjsxxjb.do" : "/jsxsd/grsz/grsz_xggrxx.do"
                let html = try await Net.get(path)
                var info: [String: String] = [:]
                for m in HTMLTable.groupMatches("<input[^>]*name=[\"']([^\"']+)[\"'][^>]*value=[\"']([^\"']*)[\"']", html) where m.count >= 3 {
                    let k = m[1], v = HTMLTable.decodeEntities(m[2]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !v.isEmpty, k != "pageSize" { info[k] = v }
                }
                if wantDossier {
                    let pairs = HTMLTable.parseAll(html).flatMap { $0.rows }
                    payload = ["dossier": true, "fields": info, "rows": Array(pairs.prefix(40))]
                } else {
                    payload = info
                }

            case "academic_list_routes":
                let cat = (args["category"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let list = academicCatalog.filter { cat.isEmpty || $0.category.contains(cat) }
                payload = [
                    "count": list.count,
                    "routes": list.map { r in
                        [
                            "key": r.key, "category": r.category, "title": r.title,
                            "entryPath": r.entryPath, "queryPath": r.queryPath ?? "",
                        ]
                    },
                ]

            case "academic_fetch_route":
                let routeArg = (args["route"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let maxRows = min(200, max(1, (args["max_rows"] as? Int) ?? 50))
                let info = resolveAcademicRoute(routeArg)
                let path = info?.entryPath ?? normalizeAcademicPath(routeArg)
                let html = try await Net.get(path)
                let tables = HTMLTable.parseAll(html)
                let forms = HTMLFormParser.parseForms(html).map { f in
                    [
                        "action": f.jsTarget.isEmpty ? f.action : f.jsTarget,
                        "isReadOnlyQuery": f.isReadOnlyQuery,
                        "fields": f.fields.map { ["name": $0.name, "label": $0.displayLabel, "type": $0.type, "value": $0.value] },
                    ] as [String: Any]
                }
                payload = [
                    "path": path,
                    "title": info?.title ?? routeArg,
                    "tables": tables.map { tableToDict($0, maxRows: maxRows) },
                    "forms": forms,
                ]

            case "academic_query_route":
                let routeArg = (args["route"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let formDict = (args["form"] as? [String: Any] ?? [:]).mapValues { "\($0)" }
                let maxRows = min(200, max(1, (args["max_rows"] as? Int) ?? 50))
                let info = resolveAcademicRoute(routeArg)
                let targetPath = info?.queryPath ?? info?.entryPath ?? normalizeAcademicPath(routeArg)
                let html = try await Net.post(targetPath, form: formDict)
                let tables = HTMLTable.parseAll(html)
                payload = [
                    "path": targetPath,
                    "tables": tables.map { tableToDict($0, maxRows: maxRows) },
                ]

            case "get_exam_schedule":
                let kind = (args["kind"] as? String ?? "invigilation").lowercased()
                let map = ["invigilation": "exam_invigilation", "course": "exam_course", "info": "exam_info", "classroom": "exam_classroom", "apply": "exam_apply"]
                let key = map[kind] ?? "exam_invigilation"
                guard let info = resolveAcademicRoute(key) else { throw NSError(domain: "MCP", code: -1, userInfo: [NSLocalizedDescriptionKey: "未知考试类型"]) }
                let sem = (args["semester"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let target = (!sem.isEmpty ? (info.queryPath ?? info.entryPath) : info.entryPath)
                let html = (!sem.isEmpty && info.queryPath != nil)
                    ? try await Net.post(target, form: ["xnxqid": sem])
                    : try await Net.get(info.entryPath)
                payload = ["kind": kind, "path": target, "tables": HTMLTable.parseAll(html).map { tableToDict($0, maxRows: 60) }]

            case "get_grades_summary":
                let kind = (args["kind"] as? String ?? "modify").lowercased()
                let map = ["entry": "grade_entry", "modify": "grade_modify", "class": "grade_class", "confirm": "grade_confirm", "process": "grade_process"]
                let key = map[kind] ?? "grade_modify"
                guard let info = resolveAcademicRoute(key) else { throw NSError(domain: "MCP", code: -1, userInfo: [NSLocalizedDescriptionKey: "未知成绩类型"]) }
                var form = (args["form"] as? [String: Any] ?? [:]).mapValues { "\($0)" }
                if let sem = args["semester"] as? String, !sem.isEmpty { form["xnxqid"] = sem }
                let html = (!form.isEmpty && info.queryPath != nil)
                    ? try await Net.post(info.queryPath!, form: form)
                    : try await Net.get(info.entryPath)
                payload = ["kind": kind, "path": info.entryPath, "tables": HTMLTable.parseAll(html).map { tableToDict($0, maxRows: 80) }]

            case "get_workload":
                let sem = (args["semester"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let scope = (args["scope"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let html: String
                if !sem.isEmpty && !scope.isEmpty {
                    html = try await Net.post("/jsxsd/jxgzl/jsgzl_list", form: ["xnxq01id": sem, "jsfwdm": scope])
                } else {
                    html = try await Net.get("/jsxsd/jxgzl/jsgzl_find")
                }
                payload = ["semester": sem, "scope": scope, "tables": HTMLTable.parseAll(html).map { tableToDict($0, maxRows: 60) }]

            case "get_classroom_borrow":
                let tab = (args["tab"] as? String ?? "records").lowercased()
                let sem = (args["semester"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let campus = (args["campus"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let roomType = (args["room_type"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let html: String
                if tab == "apply" {
                    html = try await Net.post("/jsxsd/kbxx/jsjy_query2", form: ["xnxqh": sem, "xqid": campus, "jslx": roomType])
                } else {
                    html = try await Net.post("/jsxsd/kbxx/jsjyjl_list", form: ["xnxqh": sem])
                }
                payload = ["tab": tab, "table": tableToDict(HTMLTable.parse(html) ?? HTMLTable(), maxRows: 80)]

            case "get_graduation_status":
                let stage = (args["stage"] as? String ?? "topics").lowercased()
                let map = [
                    "topics": "grad_topics", "selection": "grad_selection", "task": "grad_task",
                    "opening": "grad_opening", "guidance": "grad_guidance", "midterm": "grad_midterm",
                    "open_audit": "grad_open_audit", "blind_audit": "grad_blind_audit",
                    "open_eval": "grad_open_eval", "blind_eval": "grad_blind_eval", "grade": "grad_grade",
                ]
                let key = map[stage] ?? "grad_topics"
                guard let info = resolveAcademicRoute(key) else { throw NSError(domain: "MCP", code: -1, userInfo: [NSLocalizedDescriptionKey: "未知毕设阶段"]) }
                let html = try await Net.get(info.entryPath)
                payload = ["stage": stage, "title": info.title, "tables": HTMLTable.parseAll(html).map { tableToDict($0, maxRows: 60) }]

            // === 办公 OA 只读 ===
            case "oa_get_overview":
                let sync = try await OANet.getOAJSON("/api/ecode/sync")
                let u = ((sync["_data"] as? [String: Any])?["_user"] as? [String: Any]) ?? [:]
                let flowObj = try? await OANet.getPortalJSON("/api/portal/fanwei/getFolwConut")
                let msgCntObj = try? await OANet.getOAJSON("/api/msgcenter/homepage/getMsgCount")
                let mailUnreadObj = try? await OANet.getOAJSON("/api/portal/emailmenu/unreadCount")
                payload = [
                    "user": [
                        "userId": mcpStr(u["id"] ?? u["resourceId"]),
                        "loginId": mcpStr(u["loginId"]),
                        "name": mcpStr(u["lastName"]),
                        "department": mcpStr(u["departmentName"]),
                        "subCompany": mcpStr(u["subCompanyName"]),
                    ],
                    "flowCounts": flowObj?["data"] ?? [],
                    "msgUnreadCount": mcpInt(msgCntObj?["count"]),
                    "mailUnreadCount": mcpInt(mailUnreadObj?["inboxUnreadCount"]),
                ]

            case "oa_list_workflows":
                let raw = (args["scope"] as? String ?? "doing").lowercased()
                let scope: String = (raw == "cc") ? "copy" : raw
                let limit = min(50, max(1, (args["limit"] as? Int) ?? 20))
                let res = try await OANet.getOAJSON("/api/workflow/mobile/getListResult?moduleid=10&menuid=10&viewType=1&mobileTabId=-1&ismobile=1&viewScope=\(scope)")
                let key = mcpStr(res["datas"] ?? res["sessionkey"])
                guard !key.isEmpty else { payload = ["scope": scope, "count": 0, "items": []]; break }
                let table = try await OANet.postOAJSON("/api/ec/dev/table/datas", form: ["dataKey": key, "current": "1", "pageSize": "\(limit)"])
                let rows = (table["datas"] as? [[String: Any]] ?? []).map { mcpCompactDict($0) }
                payload = ["scope": scope, "count": rows.count, "items": rows]

            case "oa_list_create_workflows":
                let res = try await OANet.getOAJSON("/api/workflow/createreq/wfinfo?needall=1&tabkey=1&menuid=10&ismobile=1")
                payload = ["data": res["datas"] ?? res["data"] ?? res]

            case "oa_get_news":
                let limit = min(50, max(1, (args["limit"] as? Int) ?? 15))
                let res = try await OANet.getOAJSON("/api/doc/news/list?id=1")
                let list = Array((res["list"] as? [[String: Any]] ?? []).prefix(limit)).map { mcpCompactDict($0) }
                payload = ["count": list.count, "items": list]

            case "oa_get_docs":
                let all = (args["all"] as? Bool) ?? false
                let limit = min(50, max(1, (args["limit"] as? Int) ?? 20))
                let res = try await OANet.getOAJSON("/api/doc/searchlist/list?viewcondition=\(all ? 0 : 1)&menuIds=2,760")
                let key = mcpStr(res["datas"] ?? res["sessionkey"])
                guard !key.isEmpty else { payload = ["count": 0, "items": []]; break }
                let table = try await OANet.postOAJSON("/api/ec/dev/table/datas", form: ["dataKey": key, "current": "1", "pageSize": "\(limit)"])
                let rows = (table["datas"] as? [[String: Any]] ?? []).map { mcpCompactDict($0) }
                payload = ["all": all, "count": rows.count, "items": rows]

            case "oa_get_cowork":
                let limit = min(50, max(1, (args["limit"] as? Int) ?? 20))
                let res = try await OANet.getOAJSON("/api/cowork/base/getCoworkItemList?type=all&current=1&pageSize=\(limit)")
                let key = mcpStr(res["datas"] ?? res["sessionkey"])
                if !key.isEmpty {
                    let table = try await OANet.postOAJSON("/api/ec/dev/table/datas", form: ["dataKey": key, "current": "1", "pageSize": "\(limit)"])
                    let rows = (table["datas"] as? [[String: Any]] ?? []).map { mcpCompactDict($0) }
                    payload = ["count": rows.count, "items": rows]
                } else {
                    let list = ((res["datas"] as? [[String: Any]]) ?? (res["data"] as? [[String: Any]]) ?? []).prefix(limit).map { mcpCompactDict($0) }
                    payload = ["count": list.count, "items": Array(list)]
                }

            case "oa_get_messages":
                let cntObj = try await OANet.getOAJSON("/api/msgcenter/homepage/getMsgCount")
                let listObj = try? await OANet.getOAJSON("/api/msgcenter/homepage/getMsgTypeNumberList?groupid=&keyword=")
                let groups = (listObj?["item"] as? [[String: Any]] ?? []).map { it in
                    ["id": mcpStr(it["id"]), "title": mcpStr(it["typename"] ?? it["title"] ?? it["name"]), "count": mcpInt(it["count"] ?? it["num"])] as [String: Any]
                }
                payload = ["totalCount": mcpInt(cntObj["count"]), "groups": groups]

            case "oa_get_emails":
                let limit = min(50, max(1, (args["limit"] as? Int) ?? 15))
                let uObj = try? await OANet.getOAJSON("/api/portal/emailmenu/unreadCount")
                let res = try await OANet.getOAJSON("/api/email/list/allList?folderid=0&menu_folderid=0&current=1&pageSize=\(limit)")
                let bean = res["tableBean"] as? [String: Any]
                let list = ((bean?["datas"] as? [[String: Any]]) ?? (res["datas"] as? [[String: Any]]) ?? []).prefix(limit).map { mcpCompactDict($0) }
                payload = ["unreadCount": mcpInt(uObj?["inboxUnreadCount"]), "count": list.count, "items": Array(list)]

            case "oa_get_schedule":
                let res = try await OANet.postOAJSON("/api/workplan/calendar/MyCalendar", form: [:])
                payload = ["data": res["data"] ?? res["events"] ?? res]

            case "oa_get_meetings":
                let res = try await OANet.postOAJSON("/api/meeting/calendar/getData", form: [:])
                payload = ["data": res["data"] ?? res["events"] ?? res]

            case "oa_search_contacts":
                let kw = (args["keyword"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !kw.isEmpty else { payload = ["count": 0, "contacts": []]; break }
                let searchRes = try await OANet.postOAJSON("/api/hrm/search/getHrmSearchResult", form: [
                    "tabkey": "default_3", "showAllLevel": "1", "resourcename": kw,
                ])
                let key = mcpStr(searchRes["sessionkey"])
                guard !key.isEmpty else { payload = ["keyword": kw, "count": 0, "contacts": []]; break }
                let table = try await OANet.postOAJSON("/api/ec/dev/table/datas", form: ["dataKey": key, "current": "1", "pageSize": "30"])
                let contacts = (table["datas"] as? [[String: Any]] ?? []).map { mcpCompactDict($0) }
                payload = ["keyword": kw, "count": contacts.count, "contacts": contacts]

            case "oa_get_org_tree":
                let subId = (args["sub_company_id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let deptId = (args["department_id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !deptId.isEmpty {
                    let res = try await OANet.postOAJSON("/api/hrm/search/getHrmSearchResult", form: ["tabkey": "default_3", "department": deptId])
                    let key = mcpStr(res["sessionkey"])
                    if !key.isEmpty {
                        let table = try await OANet.postOAJSON("/api/ec/dev/table/datas", form: ["dataKey": key, "current": "1", "pageSize": "80"])
                        let rows = (table["datas"] as? [[String: Any]] ?? []).map { mcpCompactDict($0) }
                        payload = ["departmentId": deptId, "count": rows.count, "members": rows]
                    } else {
                        payload = ["departmentId": deptId, "count": 0, "members": []]
                    }
                } else if !subId.isEmpty {
                    let enc = subId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? subId
                    let res = try await OANet.getOAJSON("/api/hrm/org/getDeptListBySub?subcompanyid=\(enc)")
                    payload = ["subCompanyId": subId, "data": res["datas"] ?? res["data"] ?? res]
                } else {
                    let res = try await OANet.getOAJSON("/api/hrm/org/getSubCompanyTree")
                    payload = ["data": res["datas"] ?? res["data"] ?? res]
                }

            case "oa_get_my_hrm_profile":
                let sync = try await OANet.getOAJSON("/api/ecode/sync")
                let titleObj = try? await OANet.getOAJSON("/api/hrm/resource/getResourceBaseTitle?isMobx=1")
                let u = ((sync["_data"] as? [String: Any])?["_user"] as? [String: Any]) ?? [:]
                payload = ["user": mcpCompactDict(u), "baseTitle": titleObj ?? [:]]

            case "oa_get_row_detail":
                let itemId = args["item_id"] as? String ?? ""
                let recordId = args["record_id"] as? String ?? ""
                let row = OATableRow(id: recordId, fields: ["id": recordId, "requestid": recordId, "docid": recordId, "mailid": recordId])
                let detail = await MainActor.run { OAStore() }.fetchRowDetail(itemId: itemId, row: row)
                payload = [
                    "itemId": itemId,
                    "recordId": recordId,
                    "body": detail.bodyText,
                    "isFallback": detail.isFallback,
                    "sourceNote": detail.sourceLabel,
                    "fields": detail.fields.map { ["key": $0.label, "value": $0.value] },
                    "attachments": detail.attachments.map { ["name": $0.name, "url": $0.url.absoluteString] },
                ]

            // === 智慧学工 XG 只读 ===
            case "xg_get_overview":
                let uData = try await XGNet.bootstrapFromCAS()
                let auditObj = try? await XGNet.getAPI("/api/sm-bpm-expansion/process/Audit/auditTabinfo/get")
                let statsObj = try? await XGNet.getAPI("/api/sm-student/openapi/queryStudentCount")
                payload = [
                    "user": mcpCompactDict(uData),
                    "auditCounts": (auditObj?["data"] as? [String: Any]) ?? [:],
                    "studentStats": (statsObj?["data"] as? [String: Any]) ?? [:],
                ]

            case "xg_list_todos":
                _ = try await XGNet.bootstrapFromCAS()
                let tabArg = args["tab"] as? Int
                let waiting = (args["waiting"] as? Bool) ?? true
                let kw = ((args["keyword"] as? String) ?? "").addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                let resolvedTab = tabArg ?? (waiting ? 0 : 1)
                let path: String
                switch resolvedTab {
                case 0: path = "/api/sm-mobile/processCenter/queryBpmwaitingProcess?pageNum=1&pageSize=30&keyword=\(kw)&lcids="
                case 1: path = "/api/sm-mobile/processCenter/queryBpmApplyedProcess?pageNum=1&pageSize=30&keyword=\(kw)"
                case 2: path = "/api/sm-mobile/processCenter/queryBpmReadProcess?pageNum=1&pageSize=30&keyword=\(kw)"
                case 3: path = "/api/sm-mobile/processCenter/queryBpmInvolvedProcess?pageNum=1&pageSize=30&keyword=\(kw)"
                case 4: path = "/api/sm-mobile/processCenter/queryBpmCompletedProcess?pageNum=1&pageSize=30&keyword=\(kw)"
                default: path = "/api/sm-mobile/processCenter/queryBpmDraftProcess?pageNum=1&pageSize=30&keyword=\(kw)"
                }
                let obj = try await XGNet.getAPI(path)
                let list = (((obj["data"] as? [String: Any])?["list"] as? [[String: Any]]) ?? []).map { mcpCompactDict($0) }
                payload = ["tab": resolvedTab, "count": list.count, "items": list]

            case "xg_list_notices":
                _ = try await XGNet.bootstrapFromCAS()
                let encodedUid = XGNet.userId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                let tzObj = try? await XGNet.getAPI("/api/zhxg-fwgl/zhxgTzggGgb/getTzggListByPageNum?pageNum=1&pageSize=20&userId=\(encodedUid)")
                let msgObj = try? await XGNet.postAPI("/api/zhxg-fwgl/xxzxpt/queryInnerMsgList")
                let notices = (((tzObj?["data"] as? [String: Any])?["list"] as? [[String: Any]]) ?? []).map { mcpCompactDict($0) }
                let reminds = ((msgObj?["data"] as? [[String: Any]]) ?? []).map { mcpCompactDict($0) }
                payload = ["notices": notices, "reminds": reminds]

            case "xg_list_leaves":
                _ = try await XGNet.bootstrapFromCAS()
                let waitingOnly = (args["waiting_only"] as? Bool) ?? true
                let path = waitingOnly
                    ? "/api/sm-holiday/openapi/queryBpmWaitingProcess?pageNum=1&pageSize=30&xmxh=&lclx=0&qjqx=-1&qjsclx=0"
                    : "/api/sm-holiday/openapi/getUserHolidayInfoListTea?qjztm=0&isxj=8&pageSize=30&pageNum=1&xmxh=&qjqx=-1&qjsclx=0"
                let obj = try await XGNet.getAPI(path)
                let list = (((obj["data"] as? [String: Any])?["list"] as? [[String: Any]]) ?? (obj["data"] as? [[String: Any]]) ?? []).map { mcpCompactDict($0) }
                payload = ["waitingOnly": waitingOnly, "count": list.count, "items": list]

            case "xg_get_colleges":
                _ = try await XGNet.bootstrapFromCAS()
                let obj = try await XGNet.getAPI("/api/sm-student/openapi/mailListForTea")
                payload = ["data": obj["data"] ?? obj]

            case "xg_list_collect_tasks":
                _ = try await XGNet.bootstrapFromCAS()
                let uid = XGNet.userId.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? XGNet.userId
                let obj = try await XGNet.postAPI("/api/sm-student/openapi/studentInfoCollect/getValidTask/\(uid)")
                payload = ["data": obj["data"] ?? obj]

            case "xg_list_apps":
                _ = try await XGNet.bootstrapFromCAS()
                let obj = try await XGNet.postAPI("/api/zhxg-fwgl/appManagement/getAllAppInfo")
                payload = ["data": obj["data"] ?? obj]

            // === 钉钉 dws CLI 只读 ===
            case "dws_status":
                payload = await DWSBridge.status()

            case "dws_help":
                payload = await DWSBridge.help(topic: args["topic"] as? String)

            case "dws_run_readonly":
                let rawArgs = (args["args"] as? [Any] ?? []).map { "\($0)" }
                payload = await DWSBridge.runReadOnly(args: rawArgs)

            case "dws_list_conversations":
                let convs = try await DWSBridge.Chat.fetchConversations()
                payload = ["count": convs.count, "conversations": convs.map { c in
                    ["id": c.id, "name": c.name, "type": c.type, "isUnread": c.isUnread, "latestTime": c.latestTime, "lastPreview": c.lastPreview] as [String: Any]
                }]

            case "dws_get_messages":
                let cid = args["conversation_id"] as? String ?? ""
                let limit = min(100, max(1, (args["limit"] as? Int) ?? 30))
                let cursor = (args["cursor"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
                let page = try await DWSBridge.Chat.fetchMessagePage(
                    conversationId: cid, limit: limit,
                    time: (cursor?.isEmpty == false) ? cursor : nil,
                    direction: (cursor?.isEmpty == false) ? "older" : nil
                )
                payload = [
                    "conversationId": cid, "hasMore": page.hasMore, "nextCursor": page.nextCursor,
                    "count": page.messages.count,
                    "messages": page.messages.map { m in
                        ["id": m.id, "sender": m.sender, "createTime": m.createTime, "type": m.messageType, "text": m.text, "attachments": m.attachments] as [String: Any]
                    },
                ]

            case "dws_search_messages":
                let cid = args["conversation_id"] as? String ?? ""
                let kw = args["keyword"] as? String ?? ""
                let limit = min(100, max(1, (args["limit"] as? Int) ?? 30))
                let hits = await DWSBridge.Chat.searchMessages(conversationId: cid, keyword: kw, limit: limit)
                payload = ["conversationId": cid, "keyword": kw, "count": hits.count, "messages": hits.map { m in
                    ["id": m.id, "sender": m.sender, "createTime": m.createTime, "text": m.text] as [String: Any]
                }]

            case "dws_group_members":
                let cid = args["conversation_id"] as? String ?? ""
                let members = try await DWSBridge.Chat.fetchGroupMembers(conversationId: cid)
                payload = ["conversationId": cid, "count": members.count, "members": members.map { m in
                    ["name": m.name, "userId": m.userId, "openDingTalkId": m.openDingTalkId, "role": m.roleBadge, "isBot": m.isBot, "title": m.title] as [String: Any]
                }]

            case "dws_search_users":
                let q = args["query"] as? String ?? ""
                let users = try await DWSBridge.Chat.searchUsers(query: q)
                payload = ["query": q, "count": users.count, "users": users.map { ["name": $0.name, "userId": $0.userId, "openDingTalkId": $0.openDingTalkId] }]

            case "dws_read_status":
                let cid = args["conversation_id"] as? String ?? ""
                let mid = args["message_id"] as? String ?? ""
                let rs = try await DWSBridge.Chat.fetchReadStatus(conversationId: cid, messageId: mid)
                payload = ["messageId": rs.messageId, "readCount": rs.readCount, "unreadCount": rs.unreadCount, "readUsers": rs.readUsers, "unreadUsers": rs.unreadUsers]

            // === 可选写操作（必须 AKSZY_MCP_ALLOW_WRITE=1 或 AppSafetyUnlock + confirm:true）===
            case "academic_submit_form":
                try await requireWritePermission(args)
                let path = normalizeAcademicPath(args["path"] as? String ?? "")
                let form = (args["form"] as? [String: Any] ?? [:]).mapValues { "\($0)" }
                let resp = try await Net.post(path, form: form)
                payload = ["path": path, "responsePreview": String(HTMLTable.strip(resp).prefix(400))]

            case "oa_workflow_action":
                try await requireWritePermission(args)
                let rid = args["request_id"] as? String ?? ""
                let actionStr = (args["action"] as? String ?? "").lowercased()
                let comment = args["comment"] as? String ?? ""
                let kind: OAWorkbenchActionKind = (actionStr == "reject") ? .reject : ((actionStr == "delete") ? .delete : .approve)
                let row = OATableRow(id: rid, fields: ["requestid": rid, "id": rid])
                let msg = try await runWithMCPEnvUnlock {
                    try await MainActor.run { OAStore() }.performWorkbenchAction(itemId: "doing", row: row, action: kind.rawValue, comment: comment)
                }
                payload = ["ok": true, "message": msg]

            case "oa_email_action":
                try await requireWritePermission(args)
                let mid = args["mail_id"] as? String ?? ""
                let actionStr = (args["action"] as? String ?? "").lowercased()
                let kind: OAWorkbenchActionKind = (actionStr == "delete") ? .delete : .markRead
                let row = OATableRow(id: mid, fields: ["mailid": mid, "id": mid])
                let msg = try await runWithMCPEnvUnlock {
                    try await MainActor.run { OAStore() }.performWorkbenchAction(itemId: "email", row: row, action: kind.rawValue, comment: "")
                }
                payload = ["ok": true, "message": msg]

            case "xg_approval_action":
                try await requireWritePermission(args)
                let path = args["path"] as? String ?? ""
                let body = args["body"] as? [String: Any]
                let res = try await XGNet.postAPI(path, jsonBody: body)
                payload = ["ok": true, "response": res]

            case "dws_send_message":
                try await requireWritePermission(args)
                let text = args["text"] as? String ?? ""
                let cid = (args["conversation_id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let uid = (args["user_id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                let oid = (args["open_dingtalk_id"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !cid.isEmpty {
                    let res = try await DWSBridge.Chat.sendMessage(conversationId: cid, content: text)
                    payload = ["ok": res.ok, "openTaskId": res.openTaskId, "message": res.message]
                } else if !uid.isEmpty || !oid.isEmpty {
                    let res = try await DWSBridge.Chat.sendDirectMessage(userId: uid, openDingTalkId: oid, content: text)
                    payload = ["ok": res.ok, "openTaskId": res.openTaskId, "message": res.message]
                } else {
                    throw NSError(domain: "MCP", code: -2, userInfo: [NSLocalizedDescriptionKey: "请传 conversation_id 或 user_id/open_dingtalk_id"])
                }

            case "dws_reply_message":
                try await requireWritePermission(args)
                let res = try await DWSBridge.Chat.replyMessage(
                    conversationId: args["conversation_id"] as? String ?? "",
                    refMsgId: args["message_id"] as? String ?? "",
                    refSenderId: args["sender_open_dingtalk_id"] as? String ?? "",
                    content: args["text"] as? String ?? ""
                )
                payload = ["ok": res.ok, "openTaskId": res.openTaskId, "message": res.message]

            case "dws_recall_message":
                try await requireWritePermission(args)
                try await DWSBridge.Chat.recallMessage(
                    conversationId: args["conversation_id"] as? String ?? "",
                    messageId: args["message_id"] as? String ?? ""
                )
                payload = ["ok": true]

            case "dws_run_command":
                try await requireWritePermission(args)
                guard let exe = DWSBridge.findExecutable() else {
                    throw NSError(domain: "MCP", code: -1, userInfo: [NSLocalizedDescriptionKey: "未检测到内置 dws CLI"])
                }
                let rawArgs = (args["args"] as? [Any] ?? []).map { "\($0)" }
                let res = await DWSBridge.runProcess(executable: exe, arguments: rawArgs, timeoutSec: 30)
                payload = ["exitCode": res.exitCode, "timedOut": res.timedOut, "stdout": res.stdout, "stderr": res.stderr]

            default:
                return err(id, code: -32602, message: "Unknown tool: \(name)")
            }

            let jsonData = try JSONSerialization.data(withJSONObject: payload, options: [.withoutEscapingSlashes])
            let text = String(data: jsonData, encoding: .utf8) ?? "{}"
            return ok(id, ["content": [["type": "text", "text": text]], "isError": false])
        } catch {
            return ok(id, ["content": [["type": "text", "text": "Error: \(error.localizedDescription)"]], "isError": true])
        }
    }

    private static func runWithMCPEnvUnlock<T>(_ work: () async throws -> T) async throws -> T {
        let locked = await MainActor.run { !AppSafetyUnlock.shared.isUnlocked }
        let shouldTempUnlock = envWriteEnabled && locked
        if shouldTempUnlock {
            await MainActor.run { AppSafetyUnlock.shared.isUnlocked = true }
        }
        defer {
            if shouldTempUnlock {
                Task { @MainActor in AppSafetyUnlock.shared.isUnlocked = false }
            }
        }
        return try await work()
    }

    private static func requireWritePermission(_ args: [String: Any]) async throws {
        guard await isWriteEnabled() else {
            throw NSError(domain: "MCP", code: 403, userInfo: [NSLocalizedDescriptionKey: "写操作未启用：请设置环境变量 AKSZY_MCP_ALLOW_WRITE=1 或在 App 内解锁隐藏口令"])
        }
        guard (args["confirm"] as? Bool) == true else {
            throw NSError(domain: "MCP", code: 400, userInfo: [NSLocalizedDescriptionKey: "安全确认：写操作必须显式传入 confirm: true"])
        }
    }

    private static func resolveAcademicRoute(_ raw: String) -> AcademicRouteInfo? {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return academicCatalog.first { $0.key == q || $0.title == q || $0.entryPath == q }
    }

    private static func normalizeAcademicPath(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.hasPrefix("http") || t.hasPrefix("/jsxsd") { return t }
        return t.hasPrefix("/") ? "/jsxsd\(t)" : "/jsxsd/\(t)"
    }

    private static func tableToDict(_ table: HTMLTable, maxRows: Int) -> [String: Any] {
        [
            "headers": table.headers,
            "totalRows": table.rows.count,
            "rows": Array(table.rows.prefix(maxRows)),
            "links": Array(table.rows.prefix(maxRows).indices.compactMap { rIdx -> [String: Any]? in
                let links = table.allRowLinks(at: rIdx)
                guard !links.isEmpty else { return nil }
                return ["rowIndex": rIdx, "actions": links.map { ["label": $0.label, "url": $0.url] }]
            }),
        ]
    }

    private static func readResource(id: Any, uri: String) async -> [String: Any] {
        let mapped: (String, [String: Any])? = {
            switch uri {
            case "akszy://timetable/current": return ("get_my_timetable", [:])
            case "akszy://weeks/current": return ("get_teaching_weeks", [:])
            case "akszy://routes/academic": return ("academic_list_routes", [:])
            case "akszy://oa/overview": return ("oa_get_overview", [:])
            case "akszy://xg/overview": return ("xg_get_overview", [:])
            default: return nil
            }
        }()
        guard let (toolName, toolArgs) = mapped else {
            return err(id, code: -32602, message: "Unknown resource: \(uri)")
        }
        let res = await callTool(id: id, name: toolName, args: toolArgs)
        if let r = res["result"] as? [String: Any],
           let content = r["content"] as? [[String: Any]],
           let text = content.first?["text"] as? String {
            return ok(id, ["contents": [["uri": uri, "mimeType": "application/json", "text": text]]])
        }
        return err(id, code: -32000, message: "Failed to read resource: \(uri)")
    }

    private static func ok(_ id: Any, _ result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    private static func mcpStr(_ any: Any?) -> String {
        guard let any else { return "" }
        if let s = any as? String { return HTMLTable.strip(s).trimmingCharacters(in: .whitespacesAndNewlines) }
        if let n = any as? NSNumber { return n.stringValue }
        if let d = any as? [String: Any], let label = d["label"] as? String {
            return HTMLTable.strip(label).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    private static func mcpInt(_ any: Any?) -> Int {
        if let i = any as? Int { return i }
        if let n = any as? NSNumber { return n.intValue }
        if let s = any as? String, let i = Int(s) { return i }
        return 0
    }

    private static func mcpCompactDict(_ raw: [String: Any]) -> [String: String] {
        var out: [String: String] = [:]
        for (k, v) in raw {
            let s = mcpStr(v)
            if !s.isEmpty && s.count <= 300 { out[k] = s }
        }
        return out
    }

    private static func err(_ id: Any, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }
}
#endif
