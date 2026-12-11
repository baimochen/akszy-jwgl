# AkszyNative · 阿克苏教务 macOS 原生客户端

纯 Swift + SwiftUI + AppKit + WebKit + EventKit 编写的 macOS 原生客户端，无需 Xcode 与 Python 运行时，同一个原生二进制同时支持桌面 GUI 与 `--mcp` 无头只读服务模式。

---

## 目录与源码地图（42 个 `.swift` 文件）

| 分层 | 文件 | 职责 |
|---|---|---|
| **入口与主题** | `App.swift`、`AppTheme.swift` | 区分 GUI / `--mcp` 启动入口；切换账号 `sessionEpoch` 整包刷新；全局字号缩放与配色 |
| **认证与凭据** | `CASCore.swift`、`Auth.swift`、`LoginView.swift`、`WebLoginSheet.swift`、`Credentials.swift`、`Biometrics.swift` | CAS 协议流、无填充大数 RSA、Keychain 密码存取、Touch ID 解锁、网页登录接管 |
| **网络与会话** | `Network.swift`、`Cookies.swift` | 统一 `Net` 请求封装、`~/Library/Application Support/AkszyJW/`（`0700`/`0600`）多账号存取与旧文件自动迁移、`SessionRenewer`（`TGC` 自动续期）、`WKWebsiteDataStore` Cookie 清理注入 |
| **主框架与侧栏** | `Store.swift`、`ContentView.swift`、`WebView.swift`、`HomeView.swift` | 原生拉取并重组 8 大业务一级分组 + 顶部「常用功能」直达区；响应式首屏工作台主页；`routeTable` 59 项专属路由 + `WKWebView` 兜底 |
| **课表与导出** | `Timetable.swift`、`TimetableView.swift`、`ScheduleGrid.swift`、`LookupView.swift`、`WeeksView.swift`、`ExportMenu.swift`、`Export.swift`、`ICS.swift`、`Calendar.swift` | 个人课表、四合一查课表（教师/班级/教室/课程 + 防抖下拉提示）、教学周历、系统日历与 `.ics`/JSON/CSV 导出 |
| **核心业务视图** | `RescheduleView.swift`、`ScoreBookView.swift`、`ClassroomBorrowView.swift`、`AttendanceView.swift`、`ProfileView.swift` | 个人调课（含可用教室多级联动与 35 格可用时间网格，只读预览）、成绩登分册与名单下钻、教室借用、考勤管理、个人信息与教师档案 |
| **领域原生套件** | `NativeDomainKit.swift`、`TeachingOpsView.swift`、`ExamSuiteView.swift`、`GradesSuiteView.swift`、`TrainingPlanView.swift`、`QualityAndResourcesView.swift`、`GraduationView.swift`、`MessagesAndSecurityView.swift` | 级联筛选引擎 + GET 只读下钻弹窗；覆盖授课拓展（4 项）、考试（5 项）、成绩全模块（5 项）、培养方案与开课专业（7 项）、评价工作量教材科研（9 项）、毕业设计全流程（11 项）、公告问答改密（5 项） |
| **通用探测引擎** | `HTMLTable.swift`、`HTMLForm.swift`、`NativeTableView.swift`、`NativePageView.swift` | 通用单表/多表 HTML 解析（含 `openWindow`/`jsOpen` 链接下钻、CSV 导出、外壳过滤）与表单安全引擎 |
| **设置与 MCP** | `SettingsView.swift`、`MCPServer.swift` | 字号设置、多账号快速切换、MCP JSON-RPC 2.0 stdio 只读服务端与配置复制 |

---

## 构建与运行

```bash
cd AkszyNative
./build.sh
open "阿克苏教务.app"
```

- **编译注意事项**：`swiftc` 在含中文的路径下可能触发 `SIGTRAP`，[build.sh](./build.sh) 会自动将源码复制到 `mktemp -d` 临时目录编译后再组装 `.app` 并复制 [AppIcon.icns](./AppIcon.icns)。
- **部署目标**：`macOS 13.0+`（arm64）。
- **签名**：当前为 ad-hoc 签名（本机可直接运行；跨设备分发在首次启动时通过系统隐私设置允许或 `xattr -cr` 放行）。

---

## 侧栏菜单设计

应用启动后通过 `AppStore.loadMenuNatively()` 拉取服务端菜单，并在 `AppStore.reorganize(_:)` 中将后台原始 17 个零碎分组重组为 **8 个逻辑分组**（同时保留所有权限项，未知角色菜单会自动归并兜底）：

1. **顶部「常用功能」直达**：工作台主页、我的课表、查课表、教学周历、个人调课、考勤管理
2. **8 大折叠分组**：授课与课务、课表与周历查询、学生成绩、考试与考务、培养方案与开课、评价教材与科研、毕业设计、消息与个人设置

---

## 安全边界

- **只读原则**：个人调课申请、教室借用、成绩录入、随堂考试申请、修改密码等涉及数据修改或审批的页面默认锁定为只读预览；真实提交操作需用户主动进入网页模式自行确认。
- **MCP 模式**：`AkszyJW --mcp` 仅暴露 9 个只读查询工具与 2 个资源，详情见 [MCP-接口文档.md](./MCP-接口文档.md)。
