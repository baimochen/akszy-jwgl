# 阿克苏职业技术学院 教务助手 · 交接与项目总档

> 写给下一个新窗口 / 接手开发的 AI 与开发者。读完这份即可无缝衔接当前代码、架构、构建环境与已知坑位。  
> 最近更新：2026-12-25（当前已发布：`v1.5.23` / Build `32`，含 iOS `.ipa`、macOS `.zip`、Android `.apk`）

---

## 0. 一句话定位

给阿克苏职业技术学院（`sso.akszy.com` + `jwgl.akszy.com/jsxsd`，Apereo CAS + 正方教务）打造的 **跨 Apple 平台原生客户端（macOS + iOS 26 液态玻璃）** 与 **全功能 MCP 服务（55 个工具 + 5 个资源）**：
涵盖原生 CAS RSA 登录、响应式/移动端工作台主页、个人课表（iOS 支持单手日课表时间轴 + 周课表网格）、四合一查课表（含班级/教师/教室/课程防抖联想）、个人调课（支持口令解锁后提交与时段冲突检测）、系统日历/`ics`/JSON/CSV 导出（含授课班级信息），以及覆盖 **63 项**服务端菜单的各业务专属原生套件。

**三套目录协同并存**：

| 模块 | 位置 | 当前状态 |
|---|---|---|
| **共享核心 + macOS 原生客户端 + MCP** | `AkszyNative/` | SwiftUI 原生桌面端 + CAS/OA/学工/教务共享核心 + `--mcp` |
| **iOS 专属视图 + 打包工程** | `AkszyIOS/` | iOS 专属视图（Apple HIG + iOS 26 Liquid Glass）+ `SchoolCrest.imageset` |
| **Android 原生客户端** | `AkszyAndroid/` | 纯原生 Kotlin + Jetpack Compose + Material 3（CAS/教务/OA/学工 + `./build.sh` 本地出 APK） |
| **Python 对照与离线测试** | `python/` | 5 个 `.py` + `AKSZY-接口文档.md`（11 项离线自检全过） |

桌面端与 Python 工具共用同一个本地会话目录 `~/Library/Application Support/AkszyJW/`（`cookies.json` 及 `accounts/<账号>.json`，权限 `0700` / `0600`），支持 `TGC` 静默续期并会自动清理/迁移早期遗留在 `$HOME` 下的 `~/akszy_cookies*.json`。iOS 端在应用沙盒 `Application Support/AkszyJW/` 中独立运行。

---

## 1. 仓库与产物最新状态

- **GitHub 仓库**：`https://github.com/baimochen/akszy-jwgl`（分支：`main`）
- **最新 iOS 安装包（`v1.5.21` / `1.5.21 (30)`）**：
  - 直连：`https://github.com/baimochen/akszy-jwgl/releases/download/v1.5.21/AkszyJW-iOS-unsigned.ipa`
- **最新 macOS 安装包（`v1.5.21` / `1.5.21 (30)`）**：
  - 直连：`https://github.com/baimochen/akszy-jwgl/releases/download/v1.5.21/AkszyJW-macOS-arm64.zip`
- **最新 Android 安装包（`v1.5.21` / `versionCode 30`）**：
  - 直连：`https://github.com/baimochen/akszy-jwgl/releases/download/v1.5.21/AkszyJW-Android-v1.5.21.apk`
  - 本地产物：`AkszyAndroid/AkszyJW-Android-v1.5.21.apk`
- ⚠️ **注意工作区根目录杂项**：本机工作区根目录下存在未追踪的个人文档（`Linux操作系统实训手册.md`、`mycossurvey/`、`孙浩然_*`、`离职交接文档.*`、`辞职报告.docx`），提交代码时**绝对不要**执行 `git add -A` 或 `git add .`，务必只用 `git add -u` 并显式指定新增项目路径。

---

## 2. 目录结构

```text
akszy-jwgl/
├── README.md                    ← 仓库首页总览
├── HANDOFF.md                   ← 本文件（跨窗口完整交接档案）
├── .gitignore                   ← 忽略构建产物、缓存、日志与本地会话文件
├── .github/workflows/ios.yml    ← GitHub Actions 云端 iOS IPA 自动打包（Xcode 26.6 + iphoneos26.5）
├── AkszyNative/                 ← 共享域逻辑 + macOS 原生客户端 + MCP
│   ├── Sources/                 ← 44 个 .swift（含 ModuleRoute.swift 与 PlatformCompat.swift）
│   ├── Info.plist
│   ├── AppIcon.icns             ← 学院校徽图标
│   ├── build.sh                 ← macOS 构建脚本（无 Xcode 时自动匹配 MacOSX26*.sdk / MacOSX15*.sdk）
│   ├── README.md
│   ├── MCP-接口文档.md           ← MCP JSON-RPC 2.0 全功能协议与 55 工具文档
│   └── mcp-config.example.json
├── AkszyIOS/                    ← iOS 专属界面与工程（严格隔离，不与 macOS 源码混杂）
│   ├── Sources/                 ← 8 个 iOS 专属 .swift（HIG + iOS 26 Liquid Glass）
│   │   ├── IOSGlassKit.swift    ← Liquid Glass 封装、IOSAuroraBackdrop、IOSSchoolCrestIcon
│   │   ├── IOSLoginView.swift   ← 极光流体单屏居中液态玻璃登录页（三层校徽 + 胶囊输入 + Face ID）
│   │   ├── IOSTabRootView.swift ← 5 标签 TabView（工作台/课表/查课表/教务/我的，支持滚动收起）
│   │   ├── IOSHomeView.swift    ← 移动端工作台卡片 + 快捷入口芯片 + 公告通知
│   │   ├── IOSTimetableView.swift ← 单手日课表时间轴（IOSDayScheduleList）+ 周网格切换 + 导出
│   │   ├── IOSLookupView.swift  ← 原生 .searchable + 联想候选列表 + 日/周视图查课表
│   │   ├── IOSModulesHubView.swift ← .insetGrouped 8 大分组教务大厅 + 59 项路由 + 网页兜底
│   │   └── IOSSettingsView.swift ← 账号热切、字号调节、安全护栏说明、WebCache 清理
│   ├── Assets.xcassets/         ← AppIcon.appiconset + 512x512 裁切校徽 SchoolCrest.imageset
│   ├── project.yml              ← XcodeGen 工程描述（iOS 17.0+；排除 macOS 专属 7 个文件）
│   ├── Info.plist               ← 版本变量（由 project.yml 注入 1.5.21 / 30）、日历与 Face ID 权限声明
│   ├── README.md                ← iOS 端结构、云端打包与自签安装说明
│   └── AkszyJW-iOS-unsigned.ipa ← 从云端回落的最新未签名 IPA
└── python/                      ← Python 对照实现 + 接口文档 + 离线测试
    ├── akszy_login.py
    ├── akszy_kb.py
    ├── akszy_portal.py
    ├── akszy_gui.py
    ├── test_akszy.py
    └── AKSZY-接口文档.md
```

---

## 3. 构建、调试与云端打包环境

### 本机环境特征（Apple Silicon Mac，仅 CommandLineTools）
- 本机 **没有安装完整 Xcode.app**，仅装有 `CommandLineTools`（无 `iphoneos` SDK，也不应强行装庞大 Xcode 占用硬盘），因此：
  - **macOS 构建**：运行 `./AkszyNative/build.sh`（`build.sh` 检测到缺少 `libSwiftUIMacros.dylib` 时会自动回退到 `MacOSX26*.sdk` / `MacOSX15*.sdk`）。
  - **iOS 构建**：**必须通过 GitHub Actions 云端 `macos-latest` Runner**（实测云端已配备 **`Xcode 26.6` + `iphoneos26.5` SDK**，支持全部 iOS 26 Liquid Glass API）。
- **网络代理提示**：在本机非交互 Shell 中执行 `git push` 或 `gh` 命令出现连接超时时，请加上本机代理前缀：
  ```bash
  http_proxy=http://127.0.0.1:7897 https_proxy=http://127.0.0.1:7897 <command>
  ```
- **XcodeGen 源码边界**：`AkszyIOS/project.yml` 引用了 `Sources`（即 `AkszyIOS/Sources/`）和 `../AkszyNative/Sources`，并明确排除以下 7 个仅限 macOS 的文件：
  - `MCPServer.swift`、`LoginView.swift`、`ContentView.swift`、`SettingsView.swift`、`TimetableView.swift`、`LookupView.swift`、`HomeView.swift`
  - **共用分发器**：`AkszyNative/Sources/ModuleRoute.swift` 是 macOS 侧栏与 iOS `IOSModulesHubView` 共用的 59 项专属路由、SF Symbol 映射及构建器；`App.swift` 通过 `#if os(macOS)` / `#else` 分别挂载 `LoginView`/`ContentView` 与 `IOSLoginView`/`IOSTabRootView`。

### 常用命令速查
```bash
# 1. 本地编译 macOS 桌面应用（如修改了 macOS 或共享代码时运行）
./AkszyNative/build.sh

# 2. 运行 Python 离线单元测试（11 项）
python3 python/test_akszy.py

# 3. 跟踪 GitHub Actions iOS 云端打包并下载最新 .ipa
RUN_ID=$(gh run list -R baimochen/akszy-jwgl --workflow=ios.yml --limit 1 --json databaseId --jq '.[0].databaseId')
gh run watch "$RUN_ID" -R baimochen/akszy-jwgl --exit-status
rm -f AkszyIOS/AkszyJW-iOS-unsigned.ipa
gh run download "$RUN_ID" -R baimochen/akszy-jwgl -n AkszyJW-iOS-unsigned -D AkszyIOS
```

---

## 4. 关键技术架构与已解决的坑

### A. 认证、会话与写保护安全锁
1. **CAS + RSA**：验证码区分大小写且强绑定 `SESSION`；`getKey` 每次请求换新模数；密码 RSA 加密采用无 PKCS#1 v1.5 填充（`pow(m, 65537, n)` 小写无前导零 hex）。
2. **Cookie 静默续期**：`Net.get` / `Net.post` / `Net.postMultipart` 检测到响应跳回 `sso.akszy.com/cas/login` 时，`SessionRenewer` 使用 `TGC` Cookie 单飞静默换取新 `ST` 与 `JSESSIONID` 并重放请求；账号切换时递增 `Auth.sessionEpoch` 整包刷新根视图并清理旧域 `WKWebsiteDataStore`。
3. **写操作门控（`AppSafetyUnlock` / `SafetyLock`）**：个人调课申请、教室借用申请、成绩修改/录入、随堂考试申请、修改密码等非查询类写提交默认展示参数预览；通过隐藏口令解锁并二次确认后可向服务端发送真实写请求。

### B. 课程解析与日历导出
1. **授课班级提取 (`Timetable.swift` / `ICS.swift` / `Calendar.swift`)**：`KBCourse.classes` 保留完整班级字符串，`shortClasses` 去除末尾 `:人数`；系统日历事件与 `.ics` 导出均将班级写入日程标题（如 `课程名（网络26301班）`）并在备注中列出完整班级、周次与备注。

### C. iOS UI / Liquid Glass 踩过的坑
1. **Liquid Glass SDK 与版本兼容 (`IOSGlassKit.swift`)**：
   - iOS 26 API 均包裹在 `if #available(iOS 26.0, *)` 中：`Glass.regular.tint(...).interactive()`、`.glassEffect(_:in:)`、`GlassEffectContainer`、`.glassEffectID(_:in:)`、`.buttonStyle(.glassProminent)`、`.buttonStyle(.glass)`、`.tabBarMinimizeBehavior(.onScrollDown)`。iOS 17–18 自动优雅降级至 `.regularMaterial` 和 `.bordered*`。
2. **`ZStack` 背景导致 iPhone 横向溢出屏幕**：
   - `LoginBackdrop` 最初在 `ZStack` 内放置固定 `520pt` 宽的光晕 `Circle`，会把外层 `ZStack` 和登录卡片撑出 `390pt` iPhone 屏幕。
   - **已彻底修复**：iOS 启动与登录页改为 `.background { IOSAuroraBackdrop() }`（基于 `GeometryReader` 按屏幕宽高比例计算光晕 + `.clipped().ignoresSafeArea()`），保证布局宽度严格受控于安全视口。
3. **登录页顶部校徽显示异常**：
   - `Assets.xcassets/AppIcon.appiconset/AppIcon.png` 外围自带白色圆角底框与阴影，且早期登录页用了带 `.tint` 的 `graduationcap.fill`，与 `.glassEffect(.regular.tint(...))` 叠加后发糊偏色。
   - **已彻底修复**：已提取裁切出纯圆形 `512×512` 的 [SchoolCrest.png](AkszyIOS/Assets.xcassets/SchoolCrest.imageset/SchoolCrest.png)，并通过 `IOSSchoolCrestIcon`（液态玻璃底座 + 校徽核心 + 顶层高光反射帽）实现立体通透展示。
4. **共享表单视图的 iOS 宽度适配**：
   - `NativeDomainKit.swift`、`NativePageView.swift`、`RescheduleView.swift`、`MessagesAndSecurityView.swift`、`PlatformCompat.swift` 已通过 `#if os(macOS)` / `#else` 兼容窄屏流式布局（将桌面固定最小宽高与双栏工具栏改为手机垂直堆叠和 `.navigationTitle`）。
5. **Cloud Runner 队列偶发排队超时**：
   - GitHub 公共 `macos-latest` 队列高峰期可能排队超过 15 分钟被取消（`steps: []` 零步骤失败），只需 `gh run rerun <run-id>` 即可顺利完成编译（通常运行耗时仅 ~1m30s - 2m15s）。

---

## 5. 给下一个窗口的待办 / 可选方向建议

如果接下来继续迭代，可以在新窗口按以下方向推进：
1. **真机自签实测与界面微调**：将本仓库 `v1.5.21`（`AkszyJW-iOS-unsigned.ipa`）通过 AltStore / SideStore / Sideloadly 安装到真机，检查除登录页外其余 4 个 Tab（工作台、消息、课表、教务大厅 59 项子页面、我的）在真机刘海/灵动岛及 iOS 深浅色模式下的实际渲染与交互体验。
2. **领域视图的 iOS 专项手感打磨**：共享的 7 个领域模块（`RescheduleView`、`GradesSuiteView`、`ExamSuiteView`、`TrainingPlanView`、`QualityAndResourcesView`、`GraduationView`、`ClassroomBorrowView`）目前虽已通过 `#if os(iOS)` 做窄屏堆叠兼容，但尚未像 8 个 `IOS*.swift` 视图一样全部重做为移动端专属手势/卡片交互，可根据真机常用度逐个优化。
3. **教学周历 / 个人调课 iOS 专属体验**：为 iOS 版「个人调课」与「教学周历」添加更贴近手机单手操作的筛选卡片与预览流程。
4. **同步发布 macOS / Android 增量版（如有改动）**：`v1.5.21` 已包含三端完整构建产物；未来若修改共享解析/领域模块影响到 macOS 或 Android，记得重新运行 `./AkszyNative/build.sh`、`./AkszyAndroid/build.sh` 并同步上传新版 Release 资产。
