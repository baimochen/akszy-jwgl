# 阿克苏教务助手 · MCP 接口文档（v2.1.0）

> 协议版本：`2024-11-05`（Model Context Protocol / JSON-RPC 2.0 over stdio）  
> 服务端实现：[MCPServer.swift](./Sources/MCPServer.swift)  
> 启动命令：`AkszyJW --mcp`

---

## 1. 概述

`AkszyNative` 内置无头 MCP 服务端模式。传入 `--mcp` 参数时，不拉起 GUI 窗口，通过 `stdin` / `stdout`（每行一条 JSON-RPC 2.0 消息）向外部 AI 客户端（Antigravity、Claude Desktop、Cursor 等）暴露全部 **55 个工具 + 5 个资源**（覆盖正方教务 63 条专属路由、泛微 OA 18 项工作台/组织架构/HRM、联奕智慧学工与钉钉 `dws` CLI）：

- **共享会话**：直接读取 `~/Library/Application Support/AkszyJW/cookies.json`（`0600`），与桌面端、Python 工具链互通。
- **自动续期**：若 `JSESSIONID` 空闲失效且 `TGC` 仍有效，`Net` 层自动静默换票。
- **无额外限制**：所有 **55 个工具（47 个查询 + 8 个操作/写入工具）** 在 `--mcp` 与内置 AI 助手中均直接开放调用，无需环境变量开关或 `confirm` 参数门控。
- **标准输出洁净**：调试日志仅写入 `/tmp/akszy_native.log`，不污染 `stdout`。

---

## 2. 客户端接入配置

```json
{
  "mcpServers": {
    "akszy-jwgl": {
      "command": "/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW",
      "args": ["--mcp"]
    }
  }
}
```

也可在桌面端「设置 → MCP 接口」一键复制配置 JSON，或接入本地 Antigravity：

```bash
agy mcp add akszy-jwgl -- "/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW" --mcp
```

---

## 3. 支持的 MCP 方法

| 方法 | 说明 |
|---|---|
| `initialize` | 返回 `akszy-jwgl-mcp` `v2.1.0`（`writeEnabled: true`）与能力声明 |
| `ping` | 心跳检查，返回 `{}` |
| `tools/list` | 列出全部 **55** 个工具及其 JSON Schema |
| `tools/call` | 直接调用任意工具并返回紧凑 JSON |
| `resources/list` | 列出全部 **5** 个资源 URI |
| `resources/read` | 读取对应资源最新 JSON |

---

## 4. 全部工具清单（55 个）

### 4.1 教务系统（17 个查询 + 1 个表单提交）
| 工具名 | 参数 | 说明 |
|---|---|---|
| `get_session_status` | 无 | 登录态与当前账号 |
| `get_my_timetable` | `week?`, `semester?` | 个人课表 |
| `get_teaching_weeks` | `semester?` | 教学周历与当前周次 |
| `lookup_schedule` | `kind`, `query`, `semester?` | 全校查课表（`teacher`/`class`/`classroom`/`course`） |
| `get_attendance` | `semester`, `week`, `weekday?`, `course?`, `student?` | 学生考勤记录 |
| `get_reschedule_records` | `semester?` | 授课列表与调课记录 |
| `get_score_roster` | `semester`, `class_id?`, `keyword?` | 登分册课程与全列学生名单 |
| `get_notices` | 无 | 已收公告与消息通知 |
| `get_profile` | `dossier?` | 个人信息 / 教师基础档案 |
| `academic_list_routes` | `category?` | 列出全部 63 条教务专属路由 |
| `academic_fetch_route` | `route`, `max_rows?` | 读取任意教务路由表格、链接与表单结构 |
| `academic_query_route` | `route`, `form`, `max_rows?` | 向任意教务查询路由发起筛选 POST |
| `get_exam_schedule` | `kind`, `semester?` | 监考/课程考/考务信息/随堂考/申请 |
| `get_grades_summary` | `kind`, `semester?`, `form?` | 录入批次/修改/班级成绩/确认/过程成绩 |
| `get_workload` | `semester?`, `scope?` | 教学工作量查询 |
| `get_classroom_borrow` | `tab`, `semester?`, `campus?`, `room_type?` | 教室借用记录 / 可用教室筛选 |
| `get_graduation_status` | `stage` | 毕业设计全部 11 阶段列表 |
| `academic_submit_form` | `path`, `form` | 向教务接口 POST 提交表单 |

### 4.2 办公 OA 泛微 e-cology 9（14 个查询 + 2 个操作）
| 工具名 | 参数 | 说明 |
|---|---|---|
| `oa_get_overview` | 无 | 用户、流程待办、消息与邮件未读数 |
| `oa_list_workflows` | `scope?`, `limit?` | 全部 8 种流程视图（`doing`/`done`/`mine`/`complete`/`copy`/`proxy`/`supervise`/`center`） |
| `oa_list_create_workflows` | 无 | 新建流程分组与模板 |
| `oa_get_news` | `limit?` | 新闻公告列表 |
| `oa_get_docs` | `all?`, `limit?` | 我的文档 / 全部文档 |
| `oa_get_cowork` | `limit?` | 协作交流主题列表 |
| `oa_get_messages` | 无 | 消息中心未读数与分类计数 |
| `oa_get_emails` | `limit?` | 收件箱未读数与邮件列表 |
| `oa_get_schedule` | 无 | 个人日程列表 |
| `oa_get_meetings` | 无 | 会议日程列表 |
| `oa_search_contacts` | `keyword` | 搜单位通讯录同事 |
| `oa_get_org_tree` | `sub_company_id?`, `department_id?` | 分部 → 部门 → 成员组织树 |
| `oa_get_my_hrm_profile` | 无 | 当前用户 OA 人事档案 |
| `oa_get_row_detail` | `item_id`, `record_id` | 单条流程/邮件/新闻/文档/协作/日程/会议正文与附件 |
| `oa_workflow_action` | `request_id`, `action`, `comment?` | OA 流程同意/退回/删除 |
| `oa_email_action` | `mail_id`, `action` | OA 邮件标已读/删除 |

### 4.3 智慧学工 XG（7 个查询 + 1 个操作）
| 工具名 | 参数 | 说明 |
|---|---|---|
| `xg_get_overview` | 无 | 用户、审批计数、学生总数与男女统计 |
| `xg_list_todos` | `tab?`, `waiting?`, `keyword?` | 事务中心 0–5 全页签流程 |
| `xg_list_notices` | 无 | 通知公告与站内提醒 |
| `xg_list_leaves` | `waiting_only?` | 请假待办 / 全部请假记录 |
| `xg_get_colleges` | 无 | 二级学院通讯录、班级与人数分布 |
| `xg_list_collect_tasks` | 无 | 有效学生信息采集任务 |
| `xg_list_apps` | 无 | 全部移动学工应用入口与路由 |
| `xg_approval_action` | `path`, `body` | 向学工接口发送审批/业务 POST |

### 4.4 钉钉 `dws` CLI（9 个查询 + 4 个操作）
| 工具名 | 参数 | 说明 |
|---|---|---|
| `dws_status` | 无 | CLI 安装、版本与登录态 |
| `dws_help` | `topic?` | 查看 `dws` 帮助 |
| `dws_run_readonly` | `args[]` | 执行 `dws` CLI 命令（已移除动词拦截，兼容旧调用） |
| `dws_list_conversations` | 无 | 最近单聊/群聊/未读会话 |
| `dws_get_messages` | `conversation_id`, `limit?`, `cursor?` | 拉取会话消息（分页） |
| `dws_search_messages` | `conversation_id`, `keyword`, `limit?` | 会话内搜索消息 |
| `dws_group_members` | `conversation_id` | 群成员与机器人列表 |
| `dws_search_users` | `query` | 搜索钉钉同事 |
| `dws_read_status` | `conversation_id`, `message_id` | 消息已读/未读人数与名单 |
| `dws_send_message` | `conversation_id?`/`user_id?`/`open_dingtalk_id?`, `text` | 发送群聊或单聊消息 |
| `dws_reply_message` | `conversation_id`, `message_id`, `sender_open_dingtalk_id?`, `text` | 引用回复消息 |
| `dws_recall_message` | `conversation_id`, `message_id` | 撤回消息 |
| `dws_run_command` | `args[]` | 执行任意 `dws` CLI 命令 |

---

## 5. 资源（Resources，5 个）

- `akszy://timetable/current` — 当前教师个人课表
- `akszy://weeks/current` — 当前学期教学周历
- `akszy://routes/academic` — 教务全部 63 条专属路由目录
- `akszy://oa/overview` — 办公 OA 实时概览
- `akszy://xg/overview` — 智慧学工实时概览

---

## 6. DeepSeek / OpenAI 兼容 CLI（`--ai`）

内置 AI 助手直接复用同一套 55 个工具（API Key 存于 `~/Library/Application Support/AkszyJW/secrets/` 或环境变量 `DEEPSEEK_API_KEY`）：

```bash
"/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW" --ai "明天有什么课？OA 和学工有什么待办？"
```
