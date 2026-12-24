# 阿克苏教务助手 · MCP 接口文档

> 协议版本：`2024-11-05`（Model Context Protocol / JSON-RPC 2.0 over stdio）  
> 服务端实现：[MCPServer.swift](./Sources/MCPServer.swift)  
> 启动命令：`AkszyJW --mcp`

---

## 1. 概述与设计原则

`AkszyNative` 内置了无头 MCP 服务端模式。同一个原生二进制在传入 `--mcp` 参数时，不会拉起 GUI 窗口，而是通过标准输入/输出（`stdin` / `stdout`，每条消息一行 JSON）向外部 AI 客户端（Antigravity、Claude Desktop、Cursor 等）提供教务只读数据能力：

- **共享会话**：直接读取 `~/Library/Application Support/AkszyJW/cookies.json`（仅所有者可读写 `0600`），与桌面端及 Python 工具链互通。
- **自动续期**：若 `JSESSIONID` 空闲失效且 `TGC` 仍有效，`Net` 层会自动静默换取新票据并更新 Cookie。
- **严格只读**：所有 MCP 工具与资源**仅限读取与查询**，不包含任何调课提交、教室借用提交、成绩写入或密码修改等写接口。
- **标准输出洁净**：所有日志仅写入 `/tmp/akszy_native.log`，绝不向 `stdout` 输出非 JSON-RPC 内容。

---

## 2. 客户端接入配置

### 2.1 二进制路径

```text
/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW
# 或本地源码构建目录：./AkszyNative/阿克苏教务.app/Contents/MacOS/AkszyJW
```

也可在应用内「设置 → MCP 接口」卡片点击 **「复制 MCP 配置 JSON」** 获取本机实际可执行路径。

### 2.2 配置示例（[mcp-config.example.json](./mcp-config.example.json)）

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

### 2.3 前置条件

1. 本机需先通过 `阿克苏教务.app` 或 `python/akszy_login.py` 登录一次，在 `~/Library/Application Support/AkszyJW/cookies.json` 生成有效会话。
2. 如会话长期未使用导致 `TGC` 也失效，工具会返回登录态过期错误，届时在桌面端重新登录即可立即恢复。

---

## 3. 支持的 MCP 方法

| 方法 | 说明 |
|---|---|
| `initialize` | 返回服务端名称 `akszy-jwgl-mcp`、版本 `1.1.0` 及 `tools` / `resources` 能力声明 |
| `notifications/initialized` | 客户端初始化完成通知（无返回值） |
| `ping` | 心跳检查，返回 `{}` |
| `tools/list` | 列出全部 22 个只读工具（教务 9 + OA 6 + 学工 4 + 钉钉 `dws` 3）及 JSON Schema |
| `tools/call` | 调用指定只读工具，返回 `content: [{type: "text", text: "<JSON>"}]` 与 `isError` |
| `resources/list` | 列出 2 个只读资源 URI |
| `resources/read` | 读取指定资源 URI 的最新 JSON 内容 |

---

## 4. 只读 Tools 详解（共 22 个）

### 4.1 `get_session_status`
检查当前本地登录态是否有效。
- **参数**：无（`{}`）
- **返回示例**：
```json
{
  "loggedIn": true,
  "activeUsername": "20260001",
  "cookieCount": 3
}
```

### 4.2 `get_my_timetable`
获取当前登录教师的个人课表（底层调用 `/jsxsd/jskb/jskb_list.do`）。
- **参数**：
  - `week`（`integer`，可选）：筛选第几周；不传则返回整学期排课。
- **返回字段**：`count`、`courses[]`（含 `day`、`dayName`、`period`、`time`、`name`、`weeks`、`room`、`extra`）。

### 4.3 `get_teaching_weeks`
获取教学周历（`/jsxsd/jxzl/jxzl_query`）。
- **参数**：无
- **返回字段**：`week1Monday`（第 1 周周一日期）、`currentWeek`（推算当前教学周）、`weeks[]`（`week`、`dates`、`note`）。

### 4.4 `lookup_schedule`
四合一查全校课表（只读查询）。
- **参数**：
  - `kind`（`string`，必填）：`"teacher"` | `"class"` | `"classroom"` | `"course"`
  - `query`（`string`，必填）：教师姓名、班级名、教室名或课程名
  - `semester`（`string`，可选）：学年学期，如 `"2026-2027-1"`
- **底层接口映射**：
  - `teacher` → `POST /jsxsd/kbcx/kbxx_teacher_ifr`（`skjs`, `xnxqid`）
  - `class` → `POST /jsxsd/kbcx/kbxx_xzb_ifr`（`skbj`, `xnxqh`）
  - `classroom` → `POST /jsxsd/kbcx/kbxx_classroom_ifr`（`skjs`, `xnxqh`）
  - `course` → `POST /jsxsd/kbcx/kbxx_kc_ifr`（`kcmc`, `xnxqh`）

### 4.5 `get_attendance`
查询学生考勤记录（`/jsxsd/kqgl/cxKqjl.do`）。
- **参数**：
  - `semester`（`string`，必填）：如 `"2026-2027-1"`
  - `week`（`integer`，必填）：周次（1–25）
  - `weekday`（`string`，可选）：星期（`"1"`–`"7"`，空串查全周）

### 4.6 `get_reschedule_records`
只读查询个人调课页面的授课列表与申请记录（`/jsxsd/kbxx/jstksqxx_sd`）。
- **参数**：
  - `semester`（`string`，可选）：不传则自动使用当前页面默认学期。

### 4.7 `get_score_roster`
只读查询成绩登分册列表，或下钻查询某门课程的学生名单。
- **参数**：
  - `semester`（`string`，必填）：如 `"2026-2027-1"`
  - `class_id`（`string`，可选）：开课编号 `jx0404id`；不传则返回学期开课列表（`/jsxsd/kbxx/cjdfcxx`），传入则下钻返回全班学生名单（`/jsxsd/kbxx/printQdb`：`seq`、`studentId`、`name`）。

### 4.8 `get_notices`
获取已收公告（`/jsxsd/ggly/ysgg_query`）与消息通知（`/jsxsd/ggly/xxtz_query`）。
- **参数**：无

### 4.9 `get_profile`
获取当前账号基本信息（`/jsxsd/grsz/grsz_xggrxx.do`）。
- **参数**：无

### 4.10 办公 OA 只读工具（6 个）
| 工具名 | 参数 | 说明 |
|---|---|---|
| `oa_get_overview` | 无 | 当前 OA 用户信息、流程待办计数、消息中心与邮件未读数 |
| `oa_list_workflows` | `scope`（`doing`/`done`/`mine`/`complete`/`cc`）、`limit` | 只读查询 OA 流程列表 |
| `oa_get_news` | `limit` | OA 最新新闻公告列表 |
| `oa_get_messages` | 无 | OA 消息中心总未读数与各分类计数 |
| `oa_search_contacts` | `keyword`（必填） | 搜索 OA 单位通讯录同事 |
| `oa_get_emails` | `limit` | OA 收件箱未读数与最近邮件列表 |

### 4.11 智慧学工只读工具（4 个）
| 工具名 | 参数 | 说明 |
|---|---|---|
| `xg_get_overview` | 无 | 当前学工用户信息、审批待办计数与学生总数统计 |
| `xg_list_todos` | `waiting`（默认 `true`） | 学工事务中心待办 / 我发起的流程列表 |
| `xg_list_notices` | 无 | 学工通知公告与站内提醒列表 |
| `xg_list_leaves` | `waiting_only`（默认 `true`） | 学工请假待审批 / 请假记录列表 |

### 4.12 钉钉 `dws` CLI 只读工具（3 个）
由 [DWSBridge.swift](./Sources/DWSBridge.swift) 实现，直接以参数数组调起本机已安装的 `dws`（不经过 shell），并硬性拦截所有写/修改/删除/发送/审批类动词。
| 工具名 | 参数 | 说明 |
|---|---|---|
| `dws_status` | 无 | 检测本机是否安装 `dws`、路径、版本号与登录态 |
| `dws_help` | `topic`（可选） | 查看 `dws [topic] --help` |
| `dws_run_readonly` | `args`（字符串数组，必填） | 安全只读执行 `dws` 查询命令（如 `["todo", "list"]`、`["calendar", "events"]`） |

> 提示：访问学校/企业钉钉组织数据需管理员在后台开启 `DWS CLI` 权限开关。

---

## 4.13 DeepSeek / OpenAI 兼容接口（`--ai`）
由 [AIAssistantClient.swift](./Sources/AIAssistantClient.swift) 实现，API Key 存于 macOS Keychain（`com.akszy.jwgl.ai`），默认地址 `https://api.deepseek.com`、默认模型 `deepseek-chat`，可在「设置 → 账号与接口」配置或通过环境变量 `DEEPSEEK_API_KEY` 传入。

```bash
# 命令行一键提问（自动通过 Function Calling 调用上述 22 个只读工具）
"/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW" --ai "明天有什么课？OA 和学工有什么待办？"
```

---

## 4.14 接入本地反重力（Antigravity `agy`）
```bash
agy mcp add akszy-jwgl -- "/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW" --mcp
```

---

## 5. 只读 Resources 详解（共 2 个）

| URI | 名称 | MIME Type | 说明 |
|---|---|---|---|
| `akszy://timetable/current` | 当前教师个人课表 | `application/json` | 等价于无参调用 `get_my_timetable` |
| `akszy://weeks/current` | 当前学期教学周历 | `application/json` | 等价于调用 `get_teaching_weeks` |

---

## 6. 命令行调试示例

可使用管道直接测试 MCP stdio 协议是否正常响应：

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2024-11-05","capabilities":{},"clientInfo":{"name":"cli","version":"1.0"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' \
  '{"jsonrpc":"2.0","id":2,"method":"tools/list"}' \
  '{"jsonrpc":"2.0","id":3,"method":"tools/call","params":{"name":"get_session_status","arguments":{}}}' \
  | "/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW" --mcp
```
