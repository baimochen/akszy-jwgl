#if os(macOS)
import Foundation

/// 预留的原生 MCP (Model Context Protocol) JSON-RPC 2.0 stdio 服务端。
/// 通过 `AkszyJW --mcp` 启动，与桌面 App 共用 ~/Library/Application Support/AkszyJW/cookies.json，仅开放只读查询工具（绝不执行写/提交操作）。
enum MCPServer {
    static let protocolVersion = "2024-11-05"
    static let serverName = "akszy-jwgl-mcp"
    static let serverVersion = "1.1.0"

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

        // Notifications have no id
        if id == nil {
            return nil
        }
        let reqID: Any = id!

        switch method {
        case "initialize":
            return ok(reqID, [
                "protocolVersion": protocolVersion,
                "capabilities": [
                    "tools": ["listChanged": false],
                    "resources": ["subscribe": false, "listChanged": false],
                ],
                "serverInfo": [
                    "name": serverName,
                    "version": serverVersion,
                ],
            ])

        case "ping":
            return ok(reqID, [:])

        case "tools/list":
            return ok(reqID, ["tools": toolSchemas()])

        case "tools/call":
            let params = req["params"] as? [String: Any] ?? [:]
            let name = params["name"] as? String ?? ""
            let args = params["arguments"] as? [String: Any] ?? [:]
            return await callTool(id: reqID, name: name, args: args)

        case "resources/list":
            return ok(reqID, [
                "resources": [
                    [
                        "uri": "akszy://timetable/current",
                        "name": "当前教师个人课表",
                        "mimeType": "application/json",
                    ],
                    [
                        "uri": "akszy://weeks/current",
                        "name": "当前学期教学周历",
                        "mimeType": "application/json",
                    ],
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

    // MARK: - OpenAI / DeepSeek Function Calling 适配（复用同一套只读工具）

    static func openAIToolDefinitions() -> [[String: Any]] {
        toolSchemas().map { schema in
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

    // MARK: - Tool Schemas（严格只读）

    private static func toolSchemas() -> [[String: Any]] {
        [
            [
                "name": "get_session_status",
                "description": "检查当前教务登录态是否有效及当前账号",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            [
                "name": "get_my_timetable",
                "description": "获取当前教师个人课表（可按周次筛选）",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "week": ["type": "integer", "description": "可选：只筛选第几周（不传则返回整学期）"],
                    ],
                ],
            ],
            [
                "name": "get_teaching_weeks",
                "description": "获取教学周历、当前学期名称及当前教学周次",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            [
                "name": "lookup_schedule",
                "description": "查询全校课表（支持教师/班级/教室/课程四种只读查询）",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "kind": [
                            "type": "string",
                            "enum": ["teacher", "class", "classroom", "course"],
                            "description": "查询类型",
                        ],
                        "query": ["type": "string", "description": "姓名、班级名、教室名或课程名"],
                        "semester": ["type": "string", "description": "可选：学年学期，如 2026-2027-1"],
                    ],
                    "required": ["kind", "query"],
                ],
            ],
            [
                "name": "get_attendance",
                "description": "获取指定学期和周次的学生考勤记录",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "semester": ["type": "string", "description": "学年学期，如 2026-2027-1"],
                        "week": ["type": "integer", "description": "教学周次（1-25）"],
                        "weekday": ["type": "string", "description": "可选：星期（1-7）"],
                    ],
                    "required": ["semester", "week"],
                ],
            ],
            [
                "name": "get_reschedule_records",
                "description": "只读获取个人调课申请页面的授课列表与调课申请记录",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "semester": ["type": "string", "description": "可选：学年学期，如 2026-2027-1"],
                    ],
                ],
            ],
            [
                "name": "get_score_roster",
                "description": "只读获取成绩登分册课程列表；若传入 class_id (jx0404id) 则下钻返回学生名单",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "semester": ["type": "string", "description": "学年学期，如 2026-2027-1"],
                        "class_id": ["type": "string", "description": "可选：开课编号 jx0404id，传入则返回学生名单"],
                    ],
                    "required": ["semester"],
                ],
            ],
            [
                "name": "get_notices",
                "description": "获取教务系统的已收公告与消息通知",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            [
                "name": "get_profile",
                "description": "获取当前账号的基本个人信息",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            // MARK: 办公 OA（泛微 e-cology 9，只读）
            [
                "name": "oa_get_overview",
                "description": "获取办公 OA 概览：当前用户信息、流程待办计数、消息中心未读数",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            [
                "name": "oa_list_workflows",
                "description": "只读获取办公 OA 流程列表（待办/已办/我的请求/办结/抄送）",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "scope": [
                            "type": "string",
                            "enum": ["doing", "done", "mine", "complete", "cc"],
                            "description": "流程范围，默认 doing（待办）",
                        ],
                        "limit": ["type": "integer", "description": "可选：返回条数上限（默认 20，最大 50）"],
                    ],
                ],
            ],
            [
                "name": "oa_get_news",
                "description": "获取办公 OA 最新新闻公告列表",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "limit": ["type": "integer", "description": "可选：返回条数上限（默认 15）"],
                    ],
                ],
            ],
            [
                "name": "oa_get_messages",
                "description": "获取办公 OA 消息中心总未读数与各分类计数",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            [
                "name": "oa_search_contacts",
                "description": "按姓名或关键词只读搜索办公 OA 单位通讯录同事",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "keyword": ["type": "string", "description": "同事姓名或关键词"],
                    ],
                    "required": ["keyword"],
                ],
            ],
            [
                "name": "oa_get_emails",
                "description": "只读获取办公 OA 收件箱未读数与最近邮件标题列表",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "limit": ["type": "integer", "description": "可选：返回条数上限（默认 15）"],
                    ],
                ],
            ],
            // MARK: 智慧学工（联奕，只读）
            [
                "name": "xg_get_overview",
                "description": "获取移动学工概览：当前用户信息、审批待办计数、学生总数与男女统计",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            [
                "name": "xg_list_todos",
                "description": "只读获取智慧学工事务中心待办或已申请流程列表",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "waiting": ["type": "boolean", "description": "true=待办（默认），false=我发起的申请"],
                    ],
                ],
            ],
            [
                "name": "xg_list_notices",
                "description": "只读获取智慧学工通知公告与站内提醒列表",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            [
                "name": "xg_list_leaves",
                "description": "只读获取智慧学工请假管理待办或请假记录列表",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "waiting_only": ["type": "boolean", "description": "true=仅待审批请假（默认），false=全部记录"],
                    ],
                ],
            ],
            // MARK: 钉钉官方工作台 CLI (dws，严格只读白名单)
            [
                "name": "dws_status",
                "description": "检测本机是否安装钉钉 dws CLI、版本号以及登录授权状态",
                "inputSchema": ["type": "object", "properties": [:]],
            ],
            [
                "name": "dws_help",
                "description": "查看钉钉 dws CLI 帮助信息，用于在调用 dws_run_readonly 前确认子命令参数",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "topic": ["type": "string", "description": "可选：业务域或子命令，如 calendar、todo、contact"],
                    ],
                ],
            ],
            [
                "name": "dws_run_readonly",
                "description": "安全只读执行本机钉钉 dws CLI 查询命令（硬性拦截所有 send/create/update/delete/submit 等写操作）",
                "inputSchema": [
                    "type": "object",
                    "properties": [
                        "args": [
                            "type": "array",
                            "items": ["type": "string"],
                            "description": "传给 dws 的参数数组，例如 [\"todo\", \"list\"] 或 [\"calendar\", \"events\"]",
                        ],
                    ],
                    "required": ["args"],
                ],
            ],
        ]
    }

    // MARK: - Tool Execution

    private static func callTool(id: Any, name: String, args: [String: Any]) async -> [String: Any] {
        do {
            let payload: Any
            switch name {
            case "get_session_status":
                var cookies = CookieFile.load()
                let client = AkszyCASClient(cookies: cookies)
                var status = cookies.isEmpty ? .expired : await client.checkSessionStatus()
                if status == .expired && !cookies.isEmpty, await SessionRenewer.shared.renewIfPossible() {
                    cookies = CookieFile.load()
                    status = .valid
                }
                let user = UserDefaults.standard.string(forKey: "active_username") ?? ""
                payload = [
                    "loggedIn": status == .valid,
                    "activeUsername": user,
                    "cookieCount": cookies.count,
                ] as [String: Any]

            case "get_my_timetable":
                let kbHTML = try await Net.get("/jsxsd/jskb/jskb_list.do")
                let parsed = TimetableParse.parse(kbHTML)
                let weekFilter = args["week"] as? Int
                let courses = parsed.courses.filter { c in
                    guard let w = weekFilter else { return true }
                    return c.weekSet.contains(w)
                }
                let list = courses.map { c in
                    [
                        "day": c.day,
                        "dayName": parsed.days[safe: c.day - 1] ?? "星期\(c.day)",
                        "period": parsed.periods[safe: c.period]?.0 ?? "",
                        "time": parsed.periods[safe: c.period]?.1 ?? "",
                        "name": c.name,
                        "classes": c.classes,
                        "weeks": c.weeks,
                        "room": c.room,
                        "extra": c.extra,
                    ] as [String: Any]
                }
                payload = ["count": list.count, "courses": list]

            case "get_teaching_weeks":
                let whtml = try await Net.get("/jsxsd/jxzl/jxzl_query")
                let weeks = TimetableParse.parseWeeks(whtml)
                let fmt = DateFormatter()
                fmt.dateFormat = "yyyy-MM-dd"
                let w1 = TimetableParse.week1(whtml)
                let curWeek = w1.map { max(1, (Calendar.current.dateComponents([.day], from: $0, to: Date()).day ?? 0) / 7 + 1) }
                payload = [
                    "week1Monday": w1.map { fmt.string(from: $0) } ?? "",
                    "currentWeek": curWeek ?? 0,
                    "weeks": weeks.map { w in
                        [
                            "week": w.0,
                            "dates": w.1.map { d in d.map { fmt.string(from: $0) } ?? "" },
                            "note": w.2,
                        ] as [String: Any]
                    },
                ]

            case "lookup_schedule":
                let kind = args["kind"] as? String ?? "teacher"
                let q = args["query"] as? String ?? ""
                let sem = args["semester"] as? String ?? ""
                let path: String
                var form: [String: String] = [:]
                switch kind {
                case "class":
                    path = "/jsxsd/kbcx/kbxx_xzb_ifr"
                    form["skbj"] = q
                    if !sem.isEmpty { form["xnxqh"] = sem }
                case "classroom":
                    path = "/jsxsd/kbcx/kbxx_classroom_ifr"
                    form["skjs"] = q
                    if !sem.isEmpty { form["xnxqh"] = sem }
                case "course":
                    path = "/jsxsd/kbcx/kbxx_kc_ifr"
                    form["kcmc"] = q
                    if !sem.isEmpty { form["xnxqh"] = sem }
                default:
                    path = "/jsxsd/kbcx/kbxx_teacher_ifr"
                    form["skjs"] = q
                    if !sem.isEmpty { form["xnxqid"] = sem }
                }
                let html = try await Net.post(path, form: form)
                let t = TimetableParse.parseTeacherIfr(html)
                payload = [
                    "count": t.courses.count,
                    "courses": t.courses.map { c in
                        [
                            "day": c.day,
                            "period": t.periods[safe: c.period]?.0 ?? "",
                            "name": c.name,
                            "classes": c.classes,
                            "weeks": c.weeks,
                            "room": c.room,
                            "extra": c.extra,
                        ] as [String: Any]
                    },
                ]

            case "get_attendance":
                let sem = args["semester"] as? String ?? ""
                let wk = args["week"] as? Int ?? 1
                let xq = args["weekday"] as? String ?? ""
                let raw = try await Net.post("/jsxsd/kqgl/cxKqjl.do", form: [
                    "xnxq": sem, "zc": "\(wk)", "xq": xq, "kcmc": "", "xmxh": "",
                ])
                let arr = (raw.data(using: .utf8).flatMap { try? JSONSerialization.jsonObject(with: $0) }) ?? []
                payload = ["records": arr]

            case "get_reschedule_records":
                let home = try await Net.get("/jsxsd/kbxx/jstksqcx_sd")
                let sems = TimetableParse.semesters(home, selectName: "xnxqid")
                let modes = TimetableParse.semesters(home, selectName: "kbjcmsid")
                let sem = (args["semester"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? sems.first?.0 ?? ""
                let mode = modes.first?.0 ?? ""
                let html = try await Net.post("/jsxsd/kbxx/jstksqxx_sd", form: ["xnxqid": sem, "kbjcmsid": mode])
                let parsed = HTMLTable.parse(html)
                payload = [
                    "semester": sem,
                    "headers": parsed?.headers ?? [],
                    "rows": parsed?.rows ?? [],
                ]

            case "get_score_roster":
                let sem = args["semester"] as? String ?? ""
                if let classID = args["class_id"] as? String, !classID.isEmpty {
                    let html = try await Net.post("/jsxsd/kbxx/printQdb", form: [
                        "xnxqid": sem, "jx0404id": classID, "dyfs": "1",
                    ])
                    var students: [[String: String]] = []
                    for tr in HTMLTable.groupMatches("<tr[^>]*>([\\s\\S]*?)</tr>", html) where tr.count > 1 {
                        let tds = HTMLTable.groupMatches("<td[^>]*>([\\s\\S]*?)</td>", tr[1])
                            .map { HTMLTable.strip($0.count > 1 ? $0[1] : "") }
                        if tds.count >= 3, let seq = Int(tds[0]), seq > 0, tds[1].count >= 6 {
                            students.append(["seq": tds[0], "studentId": tds[1], "name": tds[2]])
                        }
                    }
                    payload = ["classId": classID, "count": students.count, "students": students]
                } else {
                    let html = try await Net.post("/jsxsd/kbxx/cjdfcxx", form: ["xnxqid": sem, "key": ""])
                    let t = HTMLTable.parse(html)
                    payload = ["headers": t?.headers ?? [], "rows": t?.rows ?? []]
                }

            case "get_notices":
                let gg = try? await Net.get("/jsxsd/ggly/ysgg_query")
                let xx = try? await Net.get("/jsxsd/ggly/xxtz_query")
                let ggTable = gg.flatMap { HTMLTable.parse($0) }
                let xxTable = xx.flatMap { HTMLTable.parse($0) }
                payload = [
                    "announcements": ["headers": ggTable?.headers ?? [], "rows": ggTable?.rows ?? []],
                    "messages": ["headers": xxTable?.headers ?? [], "rows": xxTable?.rows ?? []],
                ]

            case "get_profile":
                let html = try await Net.get("/jsxsd/grsz/grsz_xggrxx.do")
                var info: [String: String] = [:]
                for m in HTMLTable.groupMatches("<input[^>]*name=[\"']([^\"']+)[\"'][^>]*value=[\"']([^\"']*)[\"']", html) where m.count >= 3 {
                    let k = m[1], v = HTMLTable.decodeEntities(m[2]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !v.isEmpty, k != "pageSize" { info[k] = v }
                }
                payload = info

            // MARK: OA 只读工具实现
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
                ] as [String: Any]

            case "oa_list_workflows":
                let scopeRaw = (args["scope"] as? String ?? "doing").lowercased()
                let validScopes = ["doing", "done", "mine", "complete", "cc"]
                let scope = validScopes.contains(scopeRaw) ? scopeRaw : "doing"
                let limit = min(50, max(1, (args["limit"] as? Int) ?? 20))
                let res = try await OANet.getOAJSON("/api/workflow/mobile/getListResult?moduleid=10&menuid=10&viewType=1&mobileTabId=-1&ismobile=1&viewScope=\(scope)")
                let key = mcpStr(res["datas"] ?? res["sessionkey"])
                guard !key.isEmpty else {
                    payload = ["scope": scope, "count": 0, "items": []] as [String: Any]
                    break
                }
                let table = try await OANet.postOAJSON("/api/ec/dev/table/datas", form: [
                    "dataKey": key, "current": "1", "pageSize": "\(limit)",
                ])
                let rows = (table["datas"] as? [[String: Any]] ?? []).map { mcpCompactDict($0) }
                payload = ["scope": scope, "count": rows.count, "items": rows] as [String: Any]

            case "oa_get_news":
                let limit = min(50, max(1, (args["limit"] as? Int) ?? 15))
                let res = try await OANet.getOAJSON("/api/doc/news/list?id=1")
                let list = Array((res["list"] as? [[String: Any]] ?? []).prefix(limit)).map { mcpCompactDict($0) }
                payload = ["count": list.count, "items": list] as [String: Any]

            case "oa_get_messages":
                let cntObj = try await OANet.getOAJSON("/api/msgcenter/homepage/getMsgCount")
                let listObj = try? await OANet.getOAJSON("/api/msgcenter/homepage/getMsgTypeNumberList?groupid=&keyword=")
                let groups = (listObj?["item"] as? [[String: Any]] ?? []).map { it in
                    [
                        "id": mcpStr(it["id"]),
                        "title": mcpStr(it["typename"] ?? it["title"] ?? it["name"]),
                        "count": mcpInt(it["count"] ?? it["num"]),
                    ] as [String: Any]
                }
                payload = ["totalCount": mcpInt(cntObj["count"]), "groups": groups] as [String: Any]

            case "oa_search_contacts":
                let kw = (args["keyword"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !kw.isEmpty else {
                    payload = ["count": 0, "contacts": []] as [String: Any]
                    break
                }
                let searchRes = try await OANet.postOAJSON("/api/hrm/search/getHrmSearchResult", form: [
                    "tabkey": "default_3",
                    "showAllLevel": "1",
                    "resourcename": kw,
                ])
                let key = mcpStr(searchRes["sessionkey"])
                guard !key.isEmpty else {
                    payload = ["keyword": kw, "count": 0, "contacts": []] as [String: Any]
                    break
                }
                let table = try await OANet.postOAJSON("/api/ec/dev/table/datas", form: [
                    "dataKey": key, "current": "1", "pageSize": "30",
                ])
                let contacts = (table["datas"] as? [[String: Any]] ?? []).map { mcpCompactDict($0) }
                payload = ["keyword": kw, "count": contacts.count, "contacts": contacts] as [String: Any]

            case "oa_get_emails":
                let limit = min(50, max(1, (args["limit"] as? Int) ?? 15))
                let uObj = try? await OANet.getOAJSON("/api/portal/emailmenu/unreadCount")
                let res = try await OANet.getOAJSON("/api/email/list/allList?folderid=0&menu_folderid=0&current=1&pageSize=\(limit)")
                let bean = res["tableBean"] as? [String: Any]
                let list = ((bean?["datas"] as? [[String: Any]]) ?? (res["datas"] as? [[String: Any]]) ?? [])
                    .prefix(limit)
                    .map { mcpCompactDict($0) }
                payload = ["unreadCount": mcpInt(uObj?["inboxUnreadCount"]), "count": list.count, "items": Array(list)] as [String: Any]

            // MARK: 学工只读工具实现
            case "xg_get_overview":
                let uData = try await XGNet.bootstrapFromCAS()
                let auditObj = try? await XGNet.getAPI("/api/sm-bpm-expansion/process/Audit/auditTabinfo/get")
                let statsObj = try? await XGNet.getAPI("/api/sm-student/openapi/queryStudentCount")
                payload = [
                    "user": mcpCompactDict(uData),
                    "auditCounts": (auditObj?["data"] as? [String: Any]) ?? [:],
                    "studentStats": (statsObj?["data"] as? [String: Any]) ?? [:],
                ] as [String: Any]

            case "xg_list_todos":
                _ = try await XGNet.bootstrapFromCAS()
                let waiting = (args["waiting"] as? Bool) ?? true
                let path = waiting
                    ? "/api/sm-mobile/processCenter/queryBpmwaitingProcess?pageNum=1&pageSize=20&keyword=&lcids="
                    : "/api/sm-mobile/processCenter/queryBpmApplyedProcess?pageNum=1&pageSize=20&keyword="
                let obj = try await XGNet.getAPI(path)
                let list = (((obj["data"] as? [String: Any])?["list"] as? [[String: Any]]) ?? []).map { mcpCompactDict($0) }
                payload = ["waiting": waiting, "count": list.count, "items": list] as [String: Any]

            case "xg_list_notices":
                _ = try await XGNet.bootstrapFromCAS()
                let encodedUid = XGNet.userId.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                let tzObj = try? await XGNet.getAPI("/api/zhxg-fwgl/zhxgTzggGgb/getTzggListByPageNum?pageNum=1&pageSize=15&userId=\(encodedUid)")
                let msgObj = try? await XGNet.postAPI("/api/zhxg-fwgl/xxzxpt/queryInnerMsgList")
                let notices = (((tzObj?["data"] as? [String: Any])?["list"] as? [[String: Any]]) ?? []).map { mcpCompactDict($0) }
                let reminds = ((msgObj?["data"] as? [[String: Any]]) ?? []).map { mcpCompactDict($0) }
                payload = ["notices": notices, "reminds": reminds] as [String: Any]

            case "xg_list_leaves":
                _ = try await XGNet.bootstrapFromCAS()
                let waitingOnly = (args["waiting_only"] as? Bool) ?? true
                let path = waitingOnly
                    ? "/api/sm-holiday/openapi/queryBpmWaitingProcess?pageNum=1&pageSize=20&xmxh=&lclx=0&qjqx=-1&qjsclx=0"
                    : "/api/sm-holiday/openapi/getUserHolidayInfoListTea?qjztm=0&isxj=8&pageSize=20&pageNum=1&xmxh=&qjqx=-1&qjsclx=0"
                let obj = try await XGNet.getAPI(path)
                let list = (((obj["data"] as? [String: Any])?["list"] as? [[String: Any]])
                    ?? (obj["data"] as? [[String: Any]])
                    ?? []).map { mcpCompactDict($0) }
                payload = ["waitingOnly": waitingOnly, "count": list.count, "items": list] as [String: Any]

            // MARK: 钉钉 dws CLI 只读工具实现
            case "dws_status":
                payload = await DWSBridge.status()

            case "dws_help":
                payload = await DWSBridge.help(topic: args["topic"] as? String)

            case "dws_run_readonly":
                let rawArgs = (args["args"] as? [Any] ?? []).map { "\($0)" }
                payload = await DWSBridge.runReadOnly(args: rawArgs)

            default:
                return err(id, code: -32602, message: "Unknown tool: \(name)")
            }

            let jsonData = try JSONSerialization.data(withJSONObject: payload, options: [.withoutEscapingSlashes])
            let text = String(data: jsonData, encoding: .utf8) ?? "{}"
            return ok(id, [
                "content": [["type": "text", "text": text]],
                "isError": false,
            ])
        } catch {
            return ok(id, [
                "content": [["type": "text", "text": "Error: \(error.localizedDescription)"]],
                "isError": true,
            ])
        }
    }

    private static func readResource(id: Any, uri: String) async -> [String: Any] {
        switch uri {
        case "akszy://timetable/current":
            let res = await callTool(id: id, name: "get_my_timetable", args: [:])
            if let r = res["result"] as? [String: Any],
               let content = r["content"] as? [[String: Any]],
               let text = content.first?["text"] as? String {
                return ok(id, ["contents": [["uri": uri, "mimeType": "application/json", "text": text]]])
            }
            return err(id, code: -32000, message: "Failed to read timetable")

        case "akszy://weeks/current":
            let res = await callTool(id: id, name: "get_teaching_weeks", args: [:])
            if let r = res["result"] as? [String: Any],
               let content = r["content"] as? [[String: Any]],
               let text = content.first?["text"] as? String {
                return ok(id, ["contents": [["uri": uri, "mimeType": "application/json", "text": text]]])
            }
            return err(id, code: -32000, message: "Failed to read weeks")

        default:
            return err(id, code: -32602, message: "Unknown resource: \(uri)")
        }
    }

    private static func ok(_ id: Any, _ result: [String: Any]) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "result": result]
    }

    private static func mcpStr(_ any: Any?) -> String {
        guard let any else { return "" }
        if let s = any as? String {
            return HTMLTable.strip(s).trimmingCharacters(in: .whitespacesAndNewlines)
        }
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
            if !s.isEmpty && s.count <= 300 {
                out[k] = s
            }
        }
        return out
    }

    private static func err(_ id: Any, code: Int, message: String) -> [String: Any] {
        ["jsonrpc": "2.0", "id": id, "error": ["code": code, "message": message]]
    }
}
#endif
