# 阿克苏职业技术学院 · 教务助手（Akszy JWGL Native）

面向阿克苏职业技术学院统一身份认证（`sso.akszy.com/cas`）与正方教务系统（`jwgl.akszy.com/jsxsd/`）的 **macOS 原生 SwiftUI 客户端** 与 **Python 工具集**，内置只读 **MCP（Model Context Protocol）服务端**。

- **59 / 63 项服务端教务菜单已专属原生化**（其余 4 项为服务端 404 / 空页面 / 第三方单点 iframe，自动平滑回落内嵌 `WKWebView`）。
- 桌面端与命令行工具共用同一个本地会话目录 `~/Library/Application Support/AkszyJW/`（`cookies.json` 及各账号缓存文件，权限 `0700`/`0600`，不散落在主目录），支持 `TGC` 静默续期。
- 对所有涉及写入、审批、调课、改密、成绩录入等敏感接口默认开启 **安全只读锁定（仅预览参数，绝不擅自提交）**。

---

## 目录结构

```text
akszy-jwgl/
├── README.md                    ← 项目总览（本文件）
├── HANDOFF.md                   ← 开发者交接与逆向踩坑记录
├── AkszyNative/                 ← macOS 原生 SwiftUI 客户端（42 个 .swift，约 10,800 行）
│   ├── Sources/                 ← Swift 源码（含 GUI、领域原生套件与 --mcp 服务端）
│   ├── Info.plist               ← Bundle 配置（含 AppIcon 与日历权限声明）
│   ├── AppIcon.icns             ← 基于学院校徽制作的应用图标
│   ├── build.sh                 ← 一键构建 .app（无需 Xcode，仅需 Command Line Tools）
│   ├── README.md                ← 原生客户端模块地图与说明
│   ├── MCP-接口文档.md           ← MCP 协议与只读工具文档
│   └── mcp-config.example.json  ← MCP 客户端配置示例
├── AkszyIOS/                    ← iOS 工程与打包配置目录（复用 AkszyNative/Sources）
│   ├── project.yml              ← XcodeGen iOS 工程描述
│   ├── Info.plist               ← iOS 权限与屏幕方向配置
│   ├── Assets.xcassets/         ← iOS 校徽图标资源
│   └── README.md                ← iOS 自签与云端构建说明
├── .github/workflows/ios.yml    ← GitHub Actions 云端自动构建未签名 .ipa
└── python/                      ← Python 对照实现与命令行工具
    ├── akszy_login.py           ← CAS 登录核心库 + CLI
    ├── akszy_kb.py              ← 个人课表抓取 / 解析 / .ics 与 JSON 导出
    ├── akszy_portal.py          ← 查课表、周历、菜单、通用列表与表单引擎
    ├── akszy_gui.py             ← Tkinter 桌面端
    ├── test_akszy.py            ← 离线自检 + 可选联网冒烟
    ├── AKSZY-接口文档.md         ← 教务与 CAS HTTP 接口逆向文档
    └── requirements.txt
```

---

## 核心功能矩阵

| 模块 | 实现方式 | 主要能力 |
|---|---|---|
| **统一身份认证登录** | 原生 HTTP + 本地大数 RSA | `execution` 提取、同会话验证码（2x/4x 放大）、无填充 1024-bit RSA 加密、Keychain + Touch ID 自动填充、网页登录兜底 |
| **工作台主页** | 原生 SwiftUI（响应式首屏） | 问候与当前教学周、今日课程 & 明日预告、关键指标卡片、快捷入口、最近公告与消息 |
| **我的课表 & 导出** | 原生网格 | 按周筛选、`上一周/本周/下一周`、今天列高亮、课程详情气泡、直写系统日历（EventKit）、导出 `.ics` / JSON / CSV |
| **四合一查课表** | 原生网格 + 输入提示 | 支持 **教师 / 班级 / 教室 / 课程** 查询，对接 `queryJs`、`querySkbj`、`queryJs2`、`queryKc` 防抖下拉提示 |
| **授课与课务拓展** | 专属原生套件（4 项） | 选课学生增加（下钻教学班学生名单）、学生退课审核（只读）、教学进度管理、教学安排查询 |
| **个人调课 & 教室借用** | 原生多弹窗（安全只读） | 授课与调课记录查询、审核流程时间线、可用教室联动筛选、35 格可用时间网格、教室借用查询（**禁用真实提交**） |
| **考勤、周历与档案** | 专属原生视图 | 按周/星期查考勤 JSON、20 周教学周历高亮、个人账户与教师基础档案（`grsz_xggrxx.do` + `queryjsxxjb.do`） |
| **学生成绩全模块** | 专属原生套件（6 项） | 成绩登分册与名单导出、成绩录入批次只读查看、成绩修改管理、班级成绩（4 级联动）查看、成绩确认初审、过程成绩管理 |
| **考试事务全模块** | 专属原生套件（5 项） | 考务安排、课程考试安排、考试信息、随堂考试查询，及双视图随堂考试申请（GET 只读预览表单） |
| **培养方案与开课申报** | 专属原生套件（7 项） | 25 级方案版本下钻、专业培养方案、专业教学进程、教学计划（均支持级联）、通选开课/课程开课/专业申请 |
| **评价、工作量、教材与科研** | 专属原生套件（9 项） | 教学评价、双表评教结果、级联工作量查询与非教学工作量预览、教材管理 3 项、项目申报/奖励、实习基地查询 |
| **毕业设计全流程** | 专属原生套件（11 项） | 课题申报及选题处理、任务书、开题报告、过程指导、中期报告、明评/盲评审核与评阅、毕业设计成绩录入（全只读保护） |
| **消息、问答与修改密码** | 专属原生套件（5 项） | 已收公告、已收留言、消息通知、在线问答、修改密码（本地复杂度实时校验，严格拦截不提交） |
| **多账号与会话续期** | 本地隔离缓存 + `TGC` | 按账号缓存 Cookie，切换账号整包刷新视图；`JSESSIONID` 过期时尝试用 `TGC` 静默换票续期 |
| **MCP 只读服务端** | `AkszyJW --mcp` | 标准 JSON-RPC 2.0 over stdio，向 AI 客户端暴露 9 个只读工具与 2 个资源 |

---

## 下载与快速开始

### 方式 1：直接下载预编译产物（推荐）

前往本仓库 **[Releases](../../releases)** 下载最新打包产物 `AkszyJW-macOS-arm64.zip`，解压后将 `阿克苏教务.app` 拖入 `/Applications`（若首次打开提示未签名开发者，请在「系统设置 → 隐私与安全性」点击仍要打开，或执行 `xattr -cr /Applications/阿克苏教务.app`）。

### 方式 2：本地从源码构建 macOS 客户端

> 仅需安装 Apple Command Line Tools（`xcode-select --install`），不需要完整 Xcode（部署目标：`macOS 13.0+`，Apple Silicon / arm64）。

```bash
cd AkszyNative
./build.sh
open "阿克苏教务.app"
```

### 方式 3：使用内置只读 MCP 服务

详见 [MCP 接口文档](./AkszyNative/MCP-接口文档.md) 与 [mcp-config.example.json](./AkszyNative/mcp-config.example.json)：

```bash
/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW --mcp
```

### 方式 4：运行 Python 命令行或自检

```bash
cd python
python3 test_akszy.py                         # 离线自检（11 项）
python3 akszy_kb.py --load ~/Library/Application\ Support/AkszyJW/cookies.json
```

---

## 安全边界说明

1. **写入操作安全保护**：个人调课申请、教室借用申请、成绩录入、随堂考试申请、修改密码等非查询类写操作均在原生层强制锁定为只读参数预览，**绝不静默发送真实写请求**；需要真正提交时需用户主动点击「网页模式」在浏览器内自行确认完成。
2. **凭据与会话安全**：密码仅保存于 macOS Keychain（`com.akszy.jwgl`），读取前需 Touch ID / 开机密码验证；`~/Library/Application Support/AkszyJW/cookies.json`（仅所有者可读写的 `0600` 文件）含会话凭证，切勿外传或提交至仓库。
3. **MCP 只读隔离**：`--mcp` 服务模式仅暴露 9 个只读查询工具与 2 个只读资源，无任何写入接口。
