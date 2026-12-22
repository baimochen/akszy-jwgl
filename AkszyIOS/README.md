# AkszyIOS · 阿克苏教务 iOS 原生客户端（Apple HIG + iOS 26 Liquid Glass）

本目录存放 **iOS 端专属 SwiftUI 界面（`Sources/`）与打包工程配置**，同时复用 `../AkszyNative/Sources/` 中的共享认证、网络、解析、日历导出及 59 项教务领域引擎（macOS 桌面视图与 MCP 服务在打包配置中被显式排除）。

---

## 目录结构与文件说明

| 文件 / 目录 | 职责 |
|---|---|
| `Sources/IOSGlassKit.swift` | iOS 26 原生 Liquid Glass 适配封装（`.glassEffect`、`GlassEffectContainer`、`.tabBarMinimizeBehavior(.onScrollDown)`，自动降级至 iOS 17–18 `.regularMaterial`）、极光流体动态背景 `IOSAuroraBackdrop` 与三层校徽图标 `IOSSchoolCrestIcon` |
| `Sources/IOSLoginView.swift` | 极光流体单屏居中液态玻璃登录页：校徽核心图标、工号/密码/验证码胶囊输入（点图放大）、钥匙串选项、Face ID 已保存账号填充、`使用内置网页登录` 兜底 |
| `Sources/IOSTabRootView.swift` | 底部 5 标签原生 `TabView`（工作台 / OA 消息 / 课表 / 教务 / 我的），支持 OA 未读角标、iOS 26 滚动收起底栏与跨账号菜单重载 |
| `Sources/IOSHomeView.swift` | 工作台主页卡片、第 N 周液态玻璃胶囊、横向快捷入口、4 宫格概览与今日/明日课程及公告 |
| `Sources/IOSTimetableView.swift` | 默认手机单手友好「日课表」时间轴（`IOSDayScheduleList` + 星期切换条 + 课程详情 Sheet），可一键切换「周课表」网格与日历导出 |
| `Sources/IOSLookupView.swift` | 原生 `.searchable` 查课表，支持教师/班级/教室/课程实时联想建议与日/周双视图切换 |
| `Sources/IOSModulesHubView.swift` | 原生 `.insetGrouped` 列表形式展示 8 大教务分组、支持 `.searchable` 搜索，Push 下钻 59 项专属原生模块或 `NativePageView` / `WebView` 兜底 |
| `Sources/IOSSettingsView.swift` | 原生 `.insetGrouped` 设置页（账号热切、字号缩放滑块、只读写操作安全护栏说明、WebCache 清理） |
| `Assets.xcassets/` | `AppIcon.appiconset` 应用桌面图标与 `SchoolCrest.imageset`（512×512 纯圆形无多余白边校徽图集） |
| `project.yml` | XcodeGen 工程配置（部署目标 `iOS 17.0+`；当前排除 `MCPServer.swift` 及 6 个 macOS 专属界面文件） |
| `Info.plist` | 当前版本 `1.5.19 (28)`（由 `project.yml` 注入）、日历与 Face ID 权限声明、支持 iPhone 横竖屏及 iPad |

---

## 云端自动构建与安装说明

1. **云端产物（推荐）**：推送修改至 GitHub 触发 `.github/workflows/ios.yml`（`Build iOS IPA`），在 `macos-latest`（`Xcode 26.6` + `iphoneos26.5` SDK）自动编译并产出未签名包 **`AkszyJW-iOS-unsigned.ipa`**。
   - **最新直连（`v1.5.19`）**：[`AkszyJW-iOS-unsigned.ipa`](../../releases/download/v1.5.19/AkszyJW-iOS-unsigned.ipa)
2. **安装到 iPhone / iPad**：
   - **AltStore / SideStore / Sideloadly / 爱思助手**（免越狱、个人 Apple ID 自签）：导入 `AkszyJW-iOS-unsigned.ipa` 签名安装（免费账号需每 7 天续签一次）。
   - **TrollStore（巨魔商店，适用对应系统版本）**：直接永久免签安装 `AkszyJW-iOS-unsigned.ipa`。
3. **本机 Xcode 编译**（若本机已安装 Xcode 与 iOS SDK）：
   ```bash
   brew install xcodegen
   xcodegen generate --spec AkszyIOS/project.yml --project AkszyIOS
   open AkszyIOS/AkszyJW.xcodeproj
   ```
