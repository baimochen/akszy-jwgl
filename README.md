# 阿克苏职业技术学院 · 教务助手（Akszy JWGL Native）

面向阿克苏职业技术学院统一身份认证（`sso.akszy.com/cas`）、正方教务系统（`jwgl.akszy.com/jsxsd/`）、泛微 **办公 OA（e-cology）** 与联奕 **移动学工** 的 **macOS + iOS + Android 三端原生客户端** 与 **Python 工具集**，macOS 端同时内置只读 **MCP（Model Context Protocol）服务端**。

- **三端原生体验**：
  - **macOS 桌面端（`AkszyNative/`）**：`macOS 13.0+`，全分组默认折叠紧凑侧栏 + 模糊搜索 + 响应式工作台首页（聚合教务/OA/学工消息）+ 内置 `--mcp` 服务端。
  - **iOS 移动端（`AkszyIOS/`）**：`iOS 17.0+` 兼容并深度适配 **iOS 26 液态玻璃（Liquid Glass）** 与 Apple HIG（极光流体三层校徽登录页、底部自动收起 `TabView`、单手日课表时间轴、`.searchable` 模糊检索、`.insetGrouped` 教务/OA/学工大厅）。
  - **Android 移动端（`AkszyAndroid/`）**：纯原生 **Kotlin + Jetpack Compose + Material 3**（`Android 8.0+ / API 26–35`），全套采用 Material Symbols Rounded 图标，支持 KeyStore AES-GCM 密码加密、日/周课表与 `.ics`/系统日历导出、4 合 1 查课表、全模块模糊搜索与 OA/学工单点接入。
- **三校务平台统一打通**：通过同一 `TGC` 票据静默单点衔接 **正方教务**、**泛微 OA**（Portal AES + OA API）与 **联奕智慧学工**（MD5 CSRF 签名），无需重复登录。
- **63 项服务端教务菜单已专属原生化**（含原漏映射的 4 项，支持卡片/表格切换、排序、状态徽章与详情弹窗；其余自动平滑回落内嵌同会话浏览器）。
- **写操作默认预览 + 口令解锁提交**：涉及写入、审批、调课送审、改密、成绩录入等敏感接口默认展示参数预览，通过隐藏口令（`AppSafetyUnlock` / `SafetyLock`）解锁并二次确认后可直接提交真实请求。

---

## 下载与快速安装

| 平台 | 最新版本 | 直接下载地址 / 产物位置 |
|---|---|---|
| **iOS（未签名 `.ipa`）** | **`v1.5.23`** | [`AkszyJW-iOS-unsigned.ipa`](../../releases/download/v1.5.23/AkszyJW-iOS-unsigned.ipa) |
| **macOS（Apple Silicon）** | **`v1.5.23`** | [`AkszyJW-macOS-arm64.zip`](../../releases/download/v1.5.23/AkszyJW-macOS-arm64.zip) |
| **Android（Kotlin Compose `.apk`）** | **`v1.5.23`** | [`AkszyJW-Android-v1.5.23.apk`](../../releases/download/v1.5.23/AkszyJW-Android-v1.5.23.apk)（亦见 [AkszyAndroid/README.md](./AkszyAndroid/README.md) 本地一键编译与 `adb install`） |

- **iOS 安装方式**：将 `AkszyJW-iOS-unsigned.ipa` 导入 **AltStore / SideStore / Sideloadly / 爱思助手** 自签安装，或通过 **TrollStore** 免签安装；详情见 [AkszyIOS/README.md](./AkszyIOS/README.md)。
- **macOS 安装方式**：解压 `AkszyJW-macOS-arm64.zip` 并将 `阿克苏教务.app` 拖入 `/Applications`；若首次打开提示未签名开发者，可在「系统设置 → 隐私与安全性」点击仍要打开，或执行 `xattr -cr /Applications/阿克苏教务.app`。
- **Android 安装方式**：手机开启 USB 调试并连接 Mac 后执行 `cd AkszyAndroid && ./build.sh` 自动编译并 `adb install -r` 到手机；详见 [AkszyAndroid/README.md](./AkszyAndroid/README.md)。

---

## 目录结构

```text
akszy-jwgl/
├── README.md                    ← 项目总览（本文件）
├── HANDOFF.md                   ← 开发者 / AI 窗口交接与架构坑位总档
├── AkszyNative/                 ← 共享核心层 + macOS 原生客户端 + MCP（SwiftUI）
│   ├── Sources/                 ← CAS、网络、课表解析/导出、OA/学工集成、59 项教务套件与 macOS UI
│   ├── Info.plist               ← macOS Bundle、ATS 与日历权限声明
│   ├── AppIcon.icns             ← 学院校徽桌面图标
│   ├── build.sh                 ← 一条命令构建 .app（无需 Xcode，仅需 Command Line Tools）
│   ├── README.md                ← 原生客户端模块地图与说明
│   ├── MCP-接口文档.md           ← MCP 协议与只读工具文档
│   └── mcp-config.example.json  ← MCP 客户端配置示例
├── AkszyIOS/                    ← iOS 专属界面（SwiftUI + Liquid Glass）与 XcodeGen 打包配置
│   ├── Sources/                 ← Apple HIG + iOS 26 Liquid Glass 原生界面层（含 OA/学工大厅）
│   ├── Assets.xcassets/         ← iOS AppIcon 与独立裁切校徽图集 SchoolCrest.imageset
│   ├── project.yml              ← XcodeGen iOS 工程配置（自动排除 macOS 专属视图与 MCP）
│   ├── Info.plist               ← iOS ATS、权限与版本配置
│   └── README.md                ← iOS 结构、云端编译与安装说明
├── AkszyAndroid/                ← Android 原生客户端（Kotlin + Jetpack Compose + Material 3）
│   ├── app/                     ← 完整认证、教务、OA、学工、模糊搜索与口令解锁源码
│   ├── build.sh                 ← 一键单测 + 编译 APK + adb 自动安装脚本
│   └── README.md                ← Android 架构说明、构建与 ADB 安装指南
├── .github/workflows/ios.yml    ← GitHub Actions（Xcode 26.6 + iphoneos26.5）云端打包 .ipa
└── python/                      ← Python 对照实现与命令行工具
    ├── akszy_login.py           ← CAS 登录核心库 + CLI
    ├── akszy_kb.py              ← 个人课表抓取 / 解析 / .ics 与 JSON 导出
    ├── akszy_portal.py          ← 查课表、周历、菜单、通用列表与表单引擎
    ├── akszy_gui.py             ← Tkinter 桌面端
    ├── test_akszy.py            ← 离线自检（11 项）+ 可选联网冒烟
    ├── AKSZY-接口文档.md         ← 教务与 CAS HTTP 接口逆向文档
    └── requirements.txt
```

---

## 核心功能矩阵

| 模块 | 实现方式 | 主要能力 |
|---|---|---|
| **统一身份认证登录** | 原生 HTTP + 1024-bit RSA | `execution` 提取、同会话验证码（点图放大）、无填充 RSA 加密、Keychain + Face ID / Touch ID 自动填充、内置网页兜底；iOS 采用极光流体背景 + 三层校徽玻璃图标 |
| **工作台主页** | macOS / iOS 原生双端界面 | 问候与当前教学周、今日/明日课程（含授课班级）、关键统计卡片、快捷直达芯片、校园公告与通知 |
| **我的课表 & 日历导出** | iOS 日/周双视图 & macOS 网格 | iOS 支持单手日课表时间轴 + 星期切换条及周课表切换；直接写入系统日历（含班级名）及导出 `.ics` / JSON / CSV |
| **四合一查课表** | 原生 `.searchable` / 防抖提示 | 支持 **教师 / 班级 / 教室 / 课程** 实时联想下拉查询、学期切换与多格式导出 |
| **授课与课务拓展** | 专属原生套件（8 项） | 选课学生增加（下钻教学班学生名单）、学生退课审核、教学进度管理、教学安排查询、个人教学任务、理论实验课表、院系会议、创建会议 |
| **个人调课 & 教室借用** | 原生多弹窗（支持口令解锁提交） | 授课与调课记录查询、审核流程时间线、可用教室联动筛选、35 格可用时间网格、服务端时段冲突检测、教室借用查询与详情下钻 |
| **考勤、周历与档案** | 专属原生视图 | 按周/星期/课程/学号查考勤 JSON 与出勤率 KPI、学期进度教学周历、个人账户与教师基础档案（`grsz_xggrxx.do` + `queryjsxxjb.do`） |
| **学生成绩全模块** | 专属原生套件（6 项） | 成绩登分册与全列名单导出、成绩录入批次、成绩修改管理、班级成绩（4 级联动 + 分数分布）、成绩确认初审、过程成绩管理 |
| **考试事务全模块** | 专属原生套件（5 项） | 考务安排、课程考试安排、考试信息、随堂考试查询，及双视图随堂考试申请 |
| **培养方案与开课申报** | 专属原生套件（7 项） | 方案版本下钻、专业培养方案、专业教学进程、教学计划（均支持级联）、通选开课/课程开课/专业申请（翻页保留筛选参数） |
| **评价、工作量、教材与科研** | 专属原生套件（9 项） | 教学评价、双表评教结果、级联工作量查询与非教学工作量预览、教材管理 3 项、项目申报/奖励、实习基地查询 |
| **毕业设计全流程** | 专属原生套件（11 项） | 11 阶段进度流：课题申报及选题处理、任务书、开题报告、过程指导、中期报告、明评/盲评审核与评阅、毕业设计成绩录入 |
| **消息、问答与修改密码** | 专属原生套件（5 项） | 已收公告、已收留言、消息通知、在线问答、修改密码（本地复杂度实时校验，解锁隐藏口令后可二次确认提交） |
| **多账号与会话续期** | 沙盒分账号缓存 + `TGC` | 切换账号刷新全部界面与缓存；`JSESSIONID` 过期时用 `TGC` 静默换票续期 |
| **MCP 服务端** | `AkszyJW --mcp`（macOS） | 标准 JSON-RPC 2.0 over stdio：默认 **47 个只读工具 + 5 个资源**（覆盖教务 63 路由 / OA 18 项与组织架构 / 学工 / 钉钉 `dws`）；设 `AKSZY_MCP_ALLOW_WRITE=1` 或解锁口令后额外开放 **8 个需 `confirm: true` 的写操作工具**（合计 **55 个工具**） |

---

## 本地开发与命令行快速开始

### 1. 构建 macOS 客户端
```bash
cd AkszyNative
./build.sh
open "阿克苏教务.app"
```

### 2. 启动 macOS 内置只读 MCP 服务
详见 [MCP 接口文档](./AkszyNative/MCP-接口文档.md) 与 [mcp-config.example.json](./AkszyNative/mcp-config.example.json)：
```bash
/Applications/阿克苏教务.app/Contents/MacOS/AkszyJW --mcp
```

### 3. 运行 Python 自检与命令行工具
```bash
cd python
python3 test_akszy.py                         # 离线自检（11 项）
python3 akszy_kb.py --load ~/Library/Application\ Support/AkszyJW/cookies.json
```

---

## 安全边界说明

1. **写入操作门控**：个人调课申请、教室借用申请、成绩录入、随堂考试申请、修改密码等非查询类写操作默认展示参数预览；通过隐藏口令（`AppSafetyUnlock` / `SafetyLock`）解锁并二次确认后，可直接提交至服务端。
2. **凭据与会话安全**：密码保存于系统 Keychain（`com.akszy.jwgl`），macOS 应用级密钥（DeepSeek API Key / EMP 会话）与会话 Cookie 存放在 `Application Support/AkszyJW/`（`0700`/`0600` 权限），切勿外传或提交至仓库。
3. **MCP 能力边界**：`--mcp` 服务模式默认暴露 **47 个只读查询工具 + 5 个资源**；设环境变量 `AKSZY_MCP_ALLOW_WRITE=1`（或在 App 内解锁隐藏口令）后额外启用 **8 个写操作工具**（每次调用必须显式传入 `confirm: true`）。`dws_run_readonly` 硬性拦截写操作动词。
