# AkszyNative · 阿克苏教务共享核心与 macOS 原生客户端

纯 Swift + SwiftUI + AppKit + WebKit + EventKit 编写，作为 **macOS 原生客户端（含 `--mcp` 服务）** 以及 **macOS / iOS 跨端共享核心层** 存在。iOS 专属 SwiftUI 界面位于 `../AkszyIOS/Sources/`。

---

## 目录与源码地图（44 个 `.swift` 文件）

| 分层 | 文件 | 职责 |
|---|---|---|
| **入口与跨平台兼容** | `App.swift`、`AppTheme.swift`、`PlatformCompat.swift` | macOS (`--mcp`/GUI) 与 iOS 启动分流；`sessionEpoch` 账号切换整包刷新；全局字号缩放、颜色与跨平台分享/剪贴板抽象 |
| **认证与凭据** | `CASCore.swift`、`Auth.swift`、`LoginView.swift`、`WebLoginSheet.swift`、`Credentials.swift`、`Biometrics.swift` | CAS 协议流、无填充大数 RSA、Keychain 密码存取、Face ID / Touch ID 解锁、网页登录接管 |
| **网络与会话** | `Network.swift`、`Cookies.swift` | 统一 `Net` 请求封装、`Application Support/AkszyJW/`（`0700`/`0600`）多账号存取与旧文件迁移、`SessionRenewer`（`TGC` 自动续期）、`WKWebsiteDataStore` Cookie 注入 |
| **主框架与共享路由** | `Store.swift`、`ModuleRoute.swift`、`ContentView.swift`、`WebView.swift`、`HomeView.swift` | `AppStore.loadMenuNatively()` 与 8 大逻辑分组重组；**`ModuleRoute` 跨端 59 项专属路由、图标语义与构建器**；macOS 侧栏、工作台主页及 `WKWebView` 兜底 |
| **课表与导出** | `Timetable.swift`、`TimetableView.swift`、`ScheduleGrid.swift`、`LookupView.swift`、`WeeksView.swift`、`ExportMenu.swift`、`Export.swift`、`ICS.swift`、`Calendar.swift` | 课表解析（含 `classes`/`shortClasses`）、周课表网格、四合一查课表、教学周历、系统日历（带班级）与 `.ics`/JSON/CSV 导出 |
| **核心业务视图** | `RescheduleView.swift`、`ScoreBookView.swift`、`ClassroomBorrowView.swift`、`AttendanceView.swift`、`ProfileView.swift` | 个人调课（可用教室联动与 35 格可用时间网格，只读预览）、成绩登分册与名单下钻、教室借用、考勤管理、个人信息与教师档案 |
| **领域原生套件** | `NativeDomainKit.swift`、`TeachingOpsView.swift`、`ExamSuiteView.swift`、`GradesSuiteView.swift`、`TrainingPlanView.swift`、`QualityAndResourcesView.swift`、`GraduationView.swift`、`MessagesAndSecurityView.swift` | 级联筛选引擎 + GET 只读下钻弹窗（已兼容 iPhone 窄屏堆叠布局）；覆盖授课拓展（4 项）、考试（5 项）、成绩（5 项）、培养方案与开课专业（7 项）、评价工作量教材科研（9 项）、毕业设计全流程（11 项）、公告问答改密（5 项） |
| **通用探测引擎** | `HTMLTable.swift`、`HTMLForm.swift`、`NativeTableView.swift`、`NativePageView.swift` | 通用单表/多表 HTML 解析（含 `openWindow`/`jsOpen` 链接下钻、CSV 导出、外壳过滤）与表单安全引擎 |
| **设置与 MCP** | `SettingsView.swift`、`MCPServer.swift` | macOS 字号设置、多账号快速切换、MCP JSON-RPC 2.0 stdio 只读服务端 |

---

## 构建与运行（macOS）

```bash
cd AkszyNative
./build.sh
open "阿克苏教务.app"
```

- **编译注意事项**：`swiftc` 在含中文的路径下可能触发 `SIGTRAP`，[build.sh](./build.sh) 会自动将源码复制到 `mktemp -d` 临时目录编译，并针对无完整 Xcode 的 Command Line Tools 环境自动匹配可用的 `MacOSX26*.sdk` / `MacOSX15*.sdk`。
- **部署目标**：`macOS 13.0+`（arm64）。
- **签名**：当前为 ad-hoc 签名（跨设备分发首次打开需在系统设置中放行或执行 `xattr -cr`）。

---

## 安全边界

- **只读原则**：个人调课申请、教室借用、成绩录入、随堂考试申请、修改密码等涉及数据修改或审批的页面默认锁定为只读预览；真实提交操作需用户主动进入网页自行确认。
- **MCP 模式**：`AkszyJW --mcp` 仅暴露 9 个只读查询工具与 2 个资源，详情见 [MCP-接口文档.md](./MCP-接口文档.md)。
