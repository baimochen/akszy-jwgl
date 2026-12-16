# AkszyIOS · 阿克苏教务 iOS 客户端构建工程

本目录仅存放 **iOS 端专属的工程与资源配置**（`project.yml`、`Info.plist`、`Assets.xcassets`），业务逻辑与 SwiftUI 界面代码直接复用 `../AkszyNative/Sources/`（通过 `#if os(iOS)` / `PlatformCompat.swift` 与 macOS 端共享，无重复源码拷贝）。

---

## 目录边界说明

| 目录 | 用途 |
|---|---|
| `../AkszyNative/` | macOS 原生客户端目录（`build.sh`、`Info.plist`、`AppIcon.icns`、`MCP-接口文档.md`） |
| `../AkszyNative/Sources/` | macOS / iOS 跨平台共享 Swift 源码（`MCPServer.swift` 仅在 macOS 编译） |
| `./`（`AkszyIOS/`） | iOS 专属 XcodeGen 配置、iOS `Info.plist` 权限声明与 `Assets.xcassets` 图标资源 |

---

## 云端自动构建与安装说明

1. **云端产物**：推送代码或手动触发 GitHub Actions 工作流（`Build iOS IPA`）后，系统会在 `macos-latest` 上使用 Xcode + iOS SDK 编译产出 **`AkszyJW-iOS-unsigned.ipa`**（位于 GitHub Actions Artifacts，带 `v*` 标签发布时同步上传到 Release）。
2. **安装到 iPhone / iPad**：
   - **AltStore / SideStore / Sideloadly / 爱思助手**（免越狱、使用免费个人 Apple ID）：导入下载的 `AkszyJW-iOS-unsigned.ipa` 并签名安装（7 天续签一次）。
   - **TrollStore（巨魔商店，适用对应系统版本）**：直接永久免签安装 `AkszyJW-iOS-unsigned.ipa`。
3. **本机 Xcode 编译**（若本机已安装 Xcode 与 iOS SDK）：
   ```bash
   brew install xcodegen
   xcodegen generate --spec AkszyIOS/project.yml --project AkszyIOS
   open AkszyIOS/AkszyJW.xcodeproj
   ```
