# 阿克苏职业技术学院 教务助手 · 交接文档

> 写给接手开发的 AI / 开发者。读完这份就能直接改代码。  
> 最近更新：2026-11-29

---

## 0. 一句话

给阿克苏职业技术学院（`sso.akszy.com` + `jwgl.akszy.com/jsxsd`，正方教务 + Apereo CAS）做的 **macOS 原生客户端** 与 **只读 MCP 服务**：  
涵盖原生登录、响应式工作台主页、个人课表、四合一查课表、教学周历、个人调课（安全预览），以及覆盖 59/63 项服务端菜单的各业务专属原生套件（剩余 4 项无法原生化的接口用同会话内嵌 `WKWebView` 兜底）。

**两套实现并存**：

| 实现 | 位置 | 状态 |
|---|---|---|
| **Swift 原生 App + MCP**（主力） | `AkszyNative/` | 42 个 `.swift`（约 10,880 行），59/63 专属原生化 |
| Python + Tkinter（对照/工具） | `python/` | 5 个 `.py`（含完整 CLI 与自检） |

两套**共用同一个登录态目录** `~/Library/Application Support/AkszyJW/`（`cookies.json` 及 `accounts/<账号>.json`，目录 `0700` / 文件 `0600`），支持 `TGC` 静默续期并会自动迁移/清理早期遗留在 `$HOME` 下的 `~/akszy_cookies*.json`。

---

## 1. 目录结构

```text
akszy-jwgl/
├── README.md                    ← 项目总览
├── HANDOFF.md                   ← 本文件（架构与踩坑记录）
├── .gitignore                   ← 忽略本地缓存、Cookie、日志与构建包体
├── AkszyNative/                 ← Swift 原生 App + MCP（主力）
│   ├── Sources/                 ← 42 个 .swift
│   ├── Info.plist
│   ├── AppIcon.icns             ← 官网校徽应用图标
│   ├── build.sh                 ← 一条命令出 .app
│   ├── README.md
│   ├── MCP-接口文档.md           ← MCP 协议与工具说明
│   └── mcp-config.example.json
└── python/                      ← Python 实现 + 底层 HTTP 接口文档
    ├── akszy_login.py
    ├── akszy_kb.py
    ├── akszy_portal.py
    ├── akszy_gui.py
    ├── test_akszy.py
    ├── AKSZY-接口文档.md
    ├── requirements.txt
    └── 启动.command
```

---

## 2. 构建与运行

```bash
cd AkszyNative
./build.sh
open "阿克苏教务.app"
```

- **不需要 Xcode**，只要 Command Line Tools（`xcode-select --install`）。
- 部署目标：`macOS 13.0+`（arm64）。
- ⚠️ **坑**：`swiftc` 在中文路径下会 `SIGTRAP` 崩溃。`build.sh` 已通过拷贝到 `mktemp -d` 临时目录编译解决，**别改成原地编译**。
- **MCP 无头模式**：`AkszyNative/阿克苏教务.app/Contents/MacOS/AkszyJW --mcp`。

Python 版离线自检：

```bash
python3 python/test_akszy.py
```

---

## 3. 架构要点

- **网络与会话 (`Network.swift` / `Cookies.swift` / `Auth.swift`)**：
  - 业务请求统一走 `Net.get` / `Net.post` / `Net.postMultipart`，自动带上 `~/Library/Application Support/AkszyJW/cookies.json`。
  - 检测到响应跳回 `sso.akszy.com/cas/login` 时，`SessionRenewer` 会尝试使用保存的 `TGC` Cookie 单飞静默换取新 `ST` 票据与 `JSESSIONID` 并重试原请求；彻底过期时抛出 `NetError.sessionExpired`。
  - 切换账号时通过 `Auth.sessionEpoch` 触发 `App.swift` 重建 `ContentView`，并先清空 `WKWebsiteDataStore` 旧域 Cookie 再注入新会话。
- **菜单与侧栏 (`Store.swift` / `ContentView.swift`)**：
  - 登录后首屏默认进入 `HomeView`（`mode = .home`），`AppStore.loadMenuNatively()` 直接用原生 HTTP 解析 `/jsxsd/` 的 `ul.sidebar-menu`（杜绝首屏闪网页）。
  - `AppStore.reorganize(_:)` 将后台 17 个零碎分组重整为 8 大逻辑分组，通过 `ContentView.routeTable` 精确分配 59 项专属原生模块。
- **领域原生套件与通用引擎 (`NativeDomainKit.swift` 等 7 个领域视图文件)**：
  - `DomainQueryView`：处理原网页通过 JS 动态切换 `action` 到 `fcenter` 隐藏帧与下拉级联刷新（如学院→年级→专业→班级、学期→计算范围、以及隐藏 `*mc` 文本同步）。
  - `RemoteDrilldownSheet`：仅执行 `GET` 拉取下钻详情与表单字段预览，任何写提交动作在原生层严格拦截，绝不静默发写请求。

---

## 4. 踩过的坑（改代码前必看）

1. **验证码与 RSA**：区分大小写且强绑定 `SESSION`；`getKey` 每次调用换新模数；密码加密无 PKCS#1 v1.5 填充（`pow(m, 65537, n)` 小写无前导零 hex）。
2. **查课表参数名**：教师 `xnxqid` + `skjs`/`skjsid`；班级 `xnxqh` + `skbj`/`skbjid`；教室 `xnxqh` + `skjs`/`skjsid`；课程 `xnxqh` + `kcmc`/`kcid`；工作量 `xnxq01id`。
3. **`queryKysj_sd` 嵌套 `<tr>`**：可用时间表格首列内嵌子 `<table>`，直接匹配 `headers="(\d{5})"`。
4. **`<option value="">`**：HTML 解析 `<option value="">--请选择--</option>` 时必须检查是否存在显式 `value=` 属性，不能把空串当无属性回退成 `--请选择--`。
5. **SwiftUI 陷阱**：`bootstrap()` 内切 `phase = .login` 会取消 `.task`；`List(selection:)` 的 `.tag()` 类型必须一致；启动不得以 `.web` 作初始 `DetailMode`。
6. **HTML 解析**：`&amp;` 先于 `&nbsp;` 解码；表单布局外壳 `<table>`（含 `<select>`/`<textarea>` 且无数据表 class）需跳过。

---

## 5. 调试手段

- **运行日志**：`/tmp/akszy_native.log`
- **验证码原图**：`/tmp/captcha_N.jpg`
- **MCP 协议文档**：见 [AkszyNative/MCP-接口文档.md](./AkszyNative/MCP-接口文档.md)
