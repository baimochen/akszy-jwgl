# 阿克苏教务 · Android 原生客户端（Kotlin + Jetpack Compose）

面向阿克苏职业技术学院师生的 **纯原生 Kotlin + Jetpack Compose + Material 3** Android 客户端，整合 **教务系统（正方）**、**办公 OA（泛微 e-cology）** 与 **移动学工（联奕智慧学工）** 三大平台，图标体系全部采用 **Google Material Symbols Rounded（`Icons.Rounded.*`）**。

---

## 核心特性

1. **统一身份认证登录（`sso.akszy.com/cas`）**
   - 原生 HTTP 拉取 `execution` 与会话绑定验证码（支持点击刷新、弹窗放大），基于 JVM `BigInteger.modPow` 实现 1024-bit 无填充 RSA 加密。
   - 精准区分密码错误、验证码错误与账号锁定提示，避免输出冗长 HTML 原文。
   - 凭据使用 **Android KeyStore（AES-256-GCM）** 加密保存于沙盒私有存储，支持多账号切换与内置 `WebView` 登录兜底。
   - 访问教务接口遇会话失效时，自动使用持久化 `TGC` Cookie 单飞静默续期。
2. **工作台与可自定义常用功能**
   - 展示当前教学周、今日/明日排课（含授课班级、教室、节次）、快捷直达芯片与四宫格统计；**常用功能**支持跨教务 / OA / 学工自由增删、排序并按需放置任意数量入口。
   - 「最近公告与消息」卡片统一聚合教务公告通知、办公 OA 待办/新闻与移动学工待办/公告/站内提醒。
3. **个人课表 & 4 合 1 查课表**
   - 日课表时间轴（支持周一至周日切换、按周筛选）与周网格双视图。
   - 支持导出 `.ics` 日历文件（通过 `FileProvider` 分享）及一键写入系统日历（事件标题自动附带班级信息）。
   - 查课表支持 **教师 / 班级 / 教室 / 课程** 四合一防抖联想查询。
4. **卡片化教务大厅（Bento Grid）& 跨平台模糊搜索**
   - 教务大厅顶部提供 **4 列可自定义常用功能入口**、**办公 OA / 移动学工双平台概览卡** 以及 **8 大教务板块 Bento 概览卡片网格**（展示项数与核心子项预览，点击弹窗直达），即使下方折叠目录默认收起也不显得空旷。
   - 顶部模糊搜索覆盖教务、OA 与学工所有入口，支持多关键词、跳字子序列以及 Android 10+ 汉字拼音全拼/首字母匹配。
   - 原生未覆盖或交互复杂的页面自动平滑回落至内嵌 `WebView`（自动同步多域 Cookie，支持浏览器打开）。
5. **办公 OA & 移动学工深度集成**
   - **办公 OA**：复用教务 `TGC` 经 `auth.akszy.com` + Portal AES-256-CBC 自动换票，提供 18 项工作台入口、待办/已办/请求/办结/抄送/新闻/文档/协作/邮件/日程/会议及单位通讯录（我的部门、组织结构树、成员详情与一键拨号）。
   - **移动学工**：基于联奕 `MD5("timestamp=<ms>,key=lianyi2019")` CSRF 签名，提供 6 项事务统计、流程中心、请假管理、学生统计、8 大二级学院通讯录与通知提醒（仅按真实未读提醒计数，空消息不误显角标）。
6. **只读写操作安全护栏（`SafetyLock`）**
   - 调课提交、教室借用提交、成绩修改/录入、密码修改等写接口在客户端强制拦截为只读参数预览，绝不静默向学校服务器发送真实写入请求。

---

## 目录结构

```text
AkszyAndroid/
├── build.gradle.kts                     ← 顶层 Gradle 与 AGP 8.7.3 / Kotlin 2.0.21 配置
├── settings.gradle.kts
├── gradle.properties
├── build.sh                             ← 一键单测 + 编译 APK + adb 自动装机脚本
├── README.md                            ← 本文档
└── app/
    ├── build.gradle.kts                 ← 应用模块（compileSdk 35 / minSdk 26 / targetSdk 35）
    └── src/
        ├── main/
        │   ├── AndroidManifest.xml      ← 网络权限、明文配置与 FileProvider 声明
        │   ├── res/                     ← 校徽、启动图标与网络安全配置（network_security_config）
        │   └── java/com/akszy/jwgl/
        │       ├── MainActivity.kt      ← Edge-to-Edge 入口与 5 标签底部导航
        │       ├── core/                ← AkszyRSA、FuzzySearch、SafetyLock、SessionStorage
        │       ├── network/             ← CASClient / AcademicNet、OANet、XGNet
        │       ├── data/                ← HTMLParsers、TimetableParser、ICSExporter、DomainModels
        │       ├── viewmodel/           ← MainViewModel（统一状态编排与并发拉取）
        │       └── ui/                  ← Material 3 Compose 页面（登录/工作台/课表/查课/大厅/OA/学工/我的）
        └── test/                        ← JUnit 单元测试（RSA 测试向量、模糊搜索与写保护校验）
```

---

## 环境要求与构建安装

### 1. 构建前置条件
- **JDK 17**（AGP 8.7.3 要求，macOS Homebrew 可用 `openjdk@17`）
- **Android SDK**（`platforms;android-35`、`build-tools;35.0.0`、`platform-tools`）
- **Gradle 8.10.2+**（或配置系统 `gradle`）

### 2. 一键单元测试 + 编译 APK + ADB 安装到手机
手机开启「开发者选项 → USB 调试」并连接电脑后，执行：

```bash
cd AkszyAndroid
./build.sh
```

脚本会自动：
1. 自动探测本机 JDK 17、`$HOME/Library/Android/sdk` 与本地代理（`127.0.0.1:7897`）；
2. 运行单元测试 `testDebugUnitTest`；
3. 编译输出安装包 `AkszyAndroid/AkszyJW-Android-v1.5.22.apk`；
4. 若检测到已授权的 `adb` 在线设备，自动执行 `adb install -r AkszyJW-Android-v1.5.22.apk`。

### 3. 手动 ADB 安装 / 卸载命令
```bash
# 查看已连接设备
adb devices -l

# 安装或覆盖升级
adb install -r AkszyAndroid/AkszyJW-Android-v1.5.22.apk

# 如遇签名冲突先卸载再装
adb uninstall com.akszy.jwgl && adb install AkszyAndroid/AkszyJW-Android-v1.5.22.apk
```
