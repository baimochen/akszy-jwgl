# 阿克苏职业技术学院 统一身份认证 —— 接口文档

> 抓包与实测时间：2026-11-11
> 认证前端 `https://sso.akszy.com/cas`（Apereo CAS，`/cas` 上下文）
> 业务系统 `https://jwgl.akszy.com/jsxsd/`（正方教务，CAS 客户端）
> 本文所有请求/响应都是从真实服务器上抓的。除特别标注外均为**实测**：2026-11-11 用一个真实账号完整跑通了「登录页 → 验证码 → RSA 加密 → 提交 → 302 拿 ST 票据 → 换到教务 JSESSIONID」全流程。

---

## 0. 一句话流程

```
① GET  sso.akszy.com/cas/login?service=https%3A%2F%2Fjwgl.akszy.com%2Fjsxsd%2F
      ← 200 + Set-Cookie: SESSION=xxx，HTML 里藏着 execution 令牌
② GET  sso.akszy.com/cas/captcha           ← image/jpeg 118x40（和 ① 同一个 SESSION）
③ GET  sso.akszy.com/cas/getKey            ← {"modulus":"...","exponent":"10001"}
④ POST sso.akszy.com/cas/login?service=... ← 密码 RSA 加密后提交
      成功 → 302  Location: https://jwgl.akszy.com/jsxsd/?ticket=ST-...
      失败 → 200  重新渲染登录页（不告诉你错在哪）
⑤ GET  https://jwgl.akszy.com/jsxsd/?ticket=ST-...   ← 拿到 JSESSIONID，此后随便访问教务页面
```

关键点：**第 ① 步的 `SESSION`、第 ② 步的验证码、第 ④ 步的提交必须用同一个 cookie 罐**；**第 ③ 步的密钥只能取一次且必须紧贴第 ④ 步**。

---

## 1. 端点总表

| # | 方法 | URL | 作用 | 认证 |
|---|------|-----|------|------|
| 1 | GET | `https://sso.akszy.com/cas/login?service=<URL编码的service>` | 登录页 + execution + SESSION | 无 |
| 2 | GET | `https://sso.akszy.com/cas/captcha?timestamp=<ms>` | 图片验证码 JPEG | 依赖 SESSION |
| 3 | GET | `https://sso.akszy.com/cas/getKey` | RSA 公钥（每次都不一样） | 无 |
| 4 | POST | `https://sso.akszy.com/cas/login?service=<同上>` | 提交登录 | SESSION + execution |
| 5 | GET | `https://jwgl.akszy.com/jsxsd/...?ticket=ST-xxx` | 用票据换业务系统会话 | ticket |
| 6 | GET | `https://sso.akszy.com/cas/serviceValidate?service=&ticket=` | CAS 校验票据（XML） | 无 |
| 7 | GET | `https://sso.akszy.com/cas/p3/serviceValidate?service=&ticket=&format=JSON` | 同上，JSON 版 | 无 |
| 8 | POST | `https://sso.akszy.com/cas/getDynamicCode` | 短信登录发验证码 `mobile=<手机号>` | 无 |
| 9 | GET | `https://sso.akszy.com/cas/logout` | 退出 | SESSION |
| 10 | GET | `https://jwgl.akszy.com/jsxsd/jskb/jskb_list.do` | **教师个人课表**（`table#kbtable`） | 登录态 |
| 11 | GET | `https://jwgl.akszy.com/jsxsd/jxzl/jxzl_query` | 教学周历（第 N 周 → 真实日期） | 登录态 |
| 12 | POST | `https://jwgl.akszy.com/jsxsd/kbcx/kbxx_teacher_ifr` | **查任意教师课表**（`skjs=姓名`） | 登录态 |
| 13 | POST | `https://jwgl.akszy.com/jsxsd/kbcx/kbxx_xzb_ifr` | **查任意班级课表**（`skbj=班级`） | 登录态 |
| 14 | GET | `https://uap.akszy.com/uap/a/login` | 用户中心（会 302 到 CAS，service=`https://uap.akszy.com/uap/a/cas`） | 无 |

`service` 参数就是登录成功后要跳回去的业务地址。教务系统自己构造的是：

```
https://sso.akszy.com/cas/login?service=https%3A%2F%2Fjwgl.akszy.com%2Fjsxsd%2F
```

---

## 2. 逐个接口

### 2.1 GET /cas/login —— 登录页

请求示例：

```http
GET /cas/login?service=https%3A%2F%2Fjwgl.akszy.com%2Fjsxsd%2F HTTP/1.1
Host: sso.akszy.com
```

响应头（实测）：

```
HTTP/1.1 200 OK
Server: nginx
Content-Type: text/html;charset=UTF-8
Cache-Control: no-store
Set-Cookie: SESSION=da0e46c0-b2f8-4cca-b11b-d2977d44281f; Path=/cas/; HttpOnly
Access-Control-Allow-Origin: *
backendIP: 172.16.3.22:8080
backendCode: 200
```

HTML 里必须抠出来的隐藏字段：

```html
<input type="hidden" name="execution" value="e1s1">
<input type="hidden" name="_eventId" value="submit">
<input type="hidden" name="lm" value="usernameLogin">
<input type="hidden" name="geolocation">
```

- `execution` 是 CAS 的 flow 令牌，**每次进登录页都不同**；失败一次会从 `e1s1` 变成 `e1s2`。
- 页面顶部还有 `$.getJSON("getKey")` 和 `$.ajax("data/list")`（拿背景图/公告），跟登录无关。

正则（`akszy_login.py` 用的）：

```python
execution = re.search(r'name="execution"\s+value="([^"]+)"', html).group(1)
```

### 2.2 GET /cas/captcha —— 验证码

请求：

```http
GET /cas/captcha?timestamp=1762839xxx HTTP/1.1
Cookie: SESSION=...
```

响应（实测）：

```
HTTP/1.1 200 OK
Content-Type: image/jpeg;charset=UTF-8
Cache-Control: no-cache

<jpeg 二进制>
```

- 尺寸 `118x40`，JPEG，约 2.3–2.5 KB。
- `timestamp` 只是防缓存，服务端不校验；页面点图刷新就是这么加的。
- **和 SESSION 强绑定**：换会话/换一张图，旧图上的答案立刻作废。
- 字符是 4 位，旋转 + 波浪线 + 噪点（Google Kaptcha 风格），**不建议做自动 OCR**——准确率不高，失败还会被记一次登录失败。给用户看一眼输 4 个字符只要 3 秒。
- 大小写是否敏感未知（没试错次数可浪费），建议**按图原样大小写提交**。

### 2.3 GET /cas/getKey —— RSA 公钥

响应（实测）：

```json
{"modulus":"e208963bb8c85ab80259b7dce5ad9d019060e5ad78e800a4119283d484b9fcb24b8179b73321a331ed2834aaa0ffe05282b335dded913302ddc09c22d22092d60a5ac07fb14492ab4347d326627cd4738437c65fe67faf8e3446e5ca27214a421c36f41941d870554ae624d6487545823f03dc08be9f8839f6ea002fb32fad65","exponent":"10001"}
```

- `modulus`：256 个十六进制字符 = **1024 bit**。
- `exponent`：`10001` = 65537。
- ⚠️ **每调一次就换一把新模数**（实测同一会话连调两次，模数完全不同）。所以：**只取一次，取完立刻加密并提交**。取两次的话前一把就废了。

### 2.4 POST /cas/login —— 提交

```
POST /cas/login?service=https%3A%2F%2Fjwgl.akszy.com%2Fjsxsd%2F
Content-Type: application/x-www-form-urlencoded
Cookie: SESSION=...
```

表单字段：

| 字段 | 值 | 说明 |
|------|-----|------|
| `execution` | 从 2.1 抠的 | 必填 |
| `_eventId` | `submit` | 固定 |
| `lm` | `usernameLogin` | 固定；短信登录是 `dynamicLogin` |
| `geolocation` | 空字符串 | 隐藏字段，可留空 |
| `username` | 学号/工号 | 明文 |
| `password` | 见第 3 节 | **RSA 加密后的十六进制串** |
| `captcha` | 4 位字符 | 2.2 那张图上的 |
| `rememberMe` | `on` | 勾"一周内免登录"时才带，`type=checkbox` |

**成功响应（已实测，教师账号跑通）**

```
HTTP/1.1 302 Found
Location: https://jwgl.akszy.com/jsxsd/?ticket=ST-5350-esq8swAe-8tAPCls4k6-xxxx-localhost
Set-Cookie: TGC=TGT-2502-VZwpBA9Ev...-localhost
```

票据格式注意：`ST-<序号>-<随机串>-localhost`。虽然主机名带 `localhost`，但**它能用**，别以为抓错了。

这一跳之后 cookie 罐里会多出三个（实测）：

```
SESSION     = dff017f4-...              # CAS 自己的会话
TGC         = TGT-2502-VZwpBA9Ev...     # CAS 票据授予 cookie
JSESSIONID  = 0B378FDB420E06C9F9A28CA78954A28C   # 教务系统会话 ← 这个才是登录成功的标志
```

⚠️ **`TGC` 跟 `rememberMe` 无关**：没勾"一周内免登录"也会下发，它是 CAS 的常规票据 cookie。

**失败响应（实测）**

```
HTTP/1.1 200 OK
Content-Type: text/html;charset=UTF-8
（重新渲染登录页，execution 变成 e1s2）
```

> ⚠️ 这是最坑的一点：**失败时服务端不返回任何错误文字**。页面里 `<li class="tipLi">` 是空的，
> `<script id="error">` 模板也是空的。所以客户端只能按 **"有没有 302"** 判断成功失败，
> 没法区分"验证码错 / 密码错 / 账号不存在 / 被锁"。UI 上只能给一句笼统提示。

### 2.5 用 ticket 换业务系统会话

拿到 302 后，**用同一个 cookie 罐**跟过去：

```
GET https://jwgl.akszy.com/jsxsd/?ticket=ST-1234-abcdef-cas
→ 302/200，Set-Cookie: JSESSIONID=...; Path=/jsxsd; Secure; HttpOnly
```

之后访问任何教务页面都带 `JSESSIONID` 即可。

⚠️ **`service` 必须和你之后访问的地址一致**。教务系统是拿"当前请求的完整 URL"当 service 去 CAS 登录的（实测每个页面都这样）：

```
GET /jsxsd/framework/xsMain.jsp
→ 200 <script>window.location.href='https://sso.akszy.com/cas/login?service=https%3A%2F%2Fjwgl.akszy.com%2Fjsxsd%2Fframework%2FxsMain.jsp'</script>
```

CAS 校验票据时会比对 service，不一致就不认。所以：**登录时 service 用哪个地址，登录后第一跳就用哪个地址**。图省事就用根地址 `https://jwgl.akszy.com/jsxsd/`。

### 2.6 失败的 ticket / 未登录特征

- 业务系统未登录：**HTTP 200**，body 只有一行 JS 跳转（不是 302！所以不能靠状态码判断）：

```html
<script languge='javascript'>window.location.href='https://sso.akszy.com/cas/login?service=...'</script>
```

  判断是否已登录：`"sso.akszy.com/cas/login" not in body`。

- 带一个假 ticket 请求 `/jsxsd/?ticket=ST-1-abc`：**HTTP 404，body 为空**（实测）。所以 ticket 无效会 404，不是跳登录页。

### 2.7 附录：CAS 协议端点（实测可用）

校验票据（服务端对服务端用，你写客户端用不到，但可以拿来调试）：

```
GET /cas/serviceValidate?service=https%3A%2F%2Fjwgl.akszy.com%2Fjsxsd%2F&ticket=ST-123-abc
```

```xml
<cas:serviceResponse xmlns:cas='http://www.yale.edu/tp/cas'>
    <cas:authenticationFailure code="INVALID_TICKET">Ticket 'ST-123-abc' not recognized</cas:authenticationFailure>
</cas:serviceResponse>
```

```
GET /cas/p3/serviceValidate?...&format=JSON
```

```json
{ "serviceResponse": { "authenticationFailure": {
    "code": "INVALID_TICKET",
    "description": "Ticket 'ST-123-abc' not recognized" } } }
```

短信登录（页面 `#getDynamic` 按钮调的就是它，**会真发短信，别乱试**）：

```
POST /cas/getDynamicCode      mobile=138xxxxxxxx
→ {"success": true, "msg": "..."}
```

第三方登录（微信 / QQ）：

```
GET /cas/otherLogin?number=one&type=wechat&requestUrl=<当前登录页完整URL>
GET /cas/otherLogin?number=one&type=qq&requestUrl=<...>
```

`gateway=true`（有票据就不弹登录页、没有就直接回 service）：

```
GET /cas/login?gateway=true&service=https%3A%2F%2Fjwgl.akszy.com%2Fjsxsd%2F
→ 302 Location: https://jwgl.akszy.com/jsxsd/
```

### 2.8 登录成功之后：教务深链会被拦（实测，重要）

拿到 `JSESSIONID` 不代表能直接拼 URL 拿数据。实测（登录态有效时）：

| 路径 | 状态 | 大小 | 结果 |
|------|------|------|------|
| `/jsxsd/` | 200 | 45003 B | ✅ 正常（会跳到 `framework/jsMain.jsp`） |
| `/jsxsd/framework/xsMain.jsp` | 200 | 52316 B | ✅ 正常（学生主页，可用来判断登录态） |
| `/jsxsd/framework/main.jsp` | 404 | 0 B | ❌ 这版没有这个页面 |
| `/jsxsd/kscj/cjcx_list` | 200 | **730 B** | ⛔ `提示：非法访问！` |
| `/jsxsd/kbcx/xskbcx_cxXskbcxIndex` | 200 | 730 B | ⛔ 同上 |
| `/jsxsd/xskb/xskb_list.do` | 200 | 730 B | ⛔ 同上 |
| `/jsxsd/xsxkkc/comeInXk` | 200 | 730 B | ⛔ 同上 |

- 那个 730 字节的页面 `<title>` 是「错误提示页面」，正文只有一句 `提示：非法访问！`。
- **加 `Referer` 不管用**（`xsMain.jsp`、`/jsxsd/` 两种都试了，照样拦）。
- 结论：正方的业务页不是靠拼 URL 访问的，得走系统菜单点进去那套流程（大概率校验了菜单下发的会话标记）。**"登录"和"取数据"是两件独立的事**——登录这套接口已经完全够用，但要抓成绩/课表，还得再扒菜单那一层。
- 顺带：`classify()` 就是为此加的。**别拿"HTTP 200"当成功判据**，也别只看有没有跳 CAS，要把这 730 字节的拦截页排除掉。

---

### 2.9 教师课表接口（已跑通，抓出真实课表）

**先说结论**：课表**不需要点菜单**，登录后直接 GET 就能拿到整页 HTML，里面就是完整的表格。

```
GET https://jwgl.akszy.com/jsxsd/jskb/jskb_list.do
Cookie: JSESSIONID=...
→ 200, 55827 字节, <table id="kbtable">
```

> 之前探测时那几个 `/jsxsd/xskb/xskb_list.do`、`/jsxsd/kscj/cjcx_list` 返回"非法访问"，
> 是因为**路径不对**：这个账号是**教师**，学生路径自然没有。教师的课表路径是 `jskb`（js=教师, kb=课表），
> 学生的才是 `xskb`。换对路径后没有任何拦截。

#### 表格结构

```
<tr>
  <th>一二节 10:00-11:40</th>          ← 5 个节次行
  <td>…星期一…</td> <td>星期二</td> … <td>星期日</td>   ← 7 列
</tr>
```

一节课格子里是若干个 `<div>`：

| class | 可见 | 内容 |
|-------|------|------|
| `kbcontent1` | ✅ 显示 | 课程名 + `font[title='周次(节次)']` + `font[title='教室']` |
| `kbcontent`（无 1） | ❌ `display:none` | **信息最全**：多了班级/考核方式/总学时 |

所以解析要**优先读隐藏的那个 `kbcontent`**，别读可见的 `kbcontent1`。

一个格子里可能有多门课（不同周次错开），用一串 `----------------------` 分隔：

```html
<div id="…-3-1" class="kbcontent1">
  Windows Server操作系统<br/>
  <font title='周次(节次)'>6-10周</font><br/>
  <font title='教室'>厚溥实训机房五[01-02]节</font><br/>
  ----------------------<br/>
  计算机网络技术<br/>
  <font title='周次(节次)'>11-16周</font><br/>
  …
</div>
```

隐藏版带的全套信息：

```html
<div class="kbcontent">
  Windows Server操作系统<br/>
  <font title='周次(节次)'>6-17周</font><br/>
  <font title='教室'>厚溥实训机房五[01-02]节</font><br/>
  网络26301班:41<br/>考试<br/>总学时：48<br/>
</div>
```

#### 教学周历：把"第 N 周"换成真实日期

```
GET https://jwgl.akszy.com/jsxsd/jxzl/jxzl_query
```

表格里第 1 行就是第 1 周：

```html
<tr height='28'><td>1</td><td title='2026年08月31'>…</td><td title='2026年09月01'>…
```

正则：`<td>\s*1\s*</td>\s*<td[^>]*title='(\d{4})年(\d{1,2})月(\d{1,2})'` → 本学期第 1 周周一 = `2026-08-31`。

于是第 N 周周 X 的日期 = `第1周周一 + (N-1)*7 + (X-1)` 天。这样就能导出 `.ics` 直接导进日历 App。

#### 解析出来的示例数据（2026-2027 学年第一学期）

5 个节次：一二节 10:00-11:40、三四节 12:00-13:40、五六节 16:00-17:40、七八节 17:50-19:30、九十节 20:30-22:30。

一共 16 个排课，全在工作日，周六周日空：

| 星期 | 节次 | 课程 | 周次 | 教室 | 班级 |
|------|------|------|------|------|------|
| 一 | 一二节 | Windows Server操作系统 | 6-17 | 厚溥实训机房五[01-02] | 网络26301班:41 |
| 一 | 三四节 | Windows Server操作系统 | 6-16 | 厚溥实训机房五[03-04] | 网络26302班:37 |
| 二 | 三四节 | Windows Server操作系统 | 11-16 | 厚溥实训机房五[03-04] | 网络26302班:37 |
| 二 | 五六节 | 计算机网络技术 | 6-16 | 厚溥实训机房五[05-06] | 网络26302班:37 |
| 二 | 七八节 | Windows Server操作系统 | 17 | 厚溥实训机房五[07-08] | 网络26303班:41 |
| 三 | 一二节 | Windows Server操作系统 | 6-10 | 厚溥实训机房五[01-02] | 网络26302班:37 |
| 三 | 一二节 | 计算机网络技术 | 11-16 | 厚溥实训机房五[01-02] | 网络26302班:37 |
| 三 | 一二节 | Windows Server操作系统 | 17-18 | 厚溥实训机房五[01-02] | 网络26302班:37 |
| 三 | 三四节 | Windows Server操作系统 | 15-16 | 厚溥实训机房五[03-04] | 网络26303班:41 |
| 三 | 七八节 | Windows Server操作系统 | 6-17 | 厚溥实训机房五[07-08] | 网络26301班:41 |
| 四 | 一二节 | Windows Server操作系统 | 6-14 | 厚溥实训机房五[01-02] | 网络26303班:41 |
| 四 | 三四节 | Windows Server操作系统 | 15-16 | 厚溥实训机房五[03-04] | 网络26303班:41 |
| 四 | 三四节 | Windows Server操作系统 | 17 | 厚溥实训机房五[03-04] | 网络26303班:41 |
| 四 | 七八节 | 计算机网络技术 | 11-16 | 厚溥实训机房五[07-08] | 网络26302班:37 |
| 五 | 七八节 | Windows Server操作系统 | 6-14 | 厚溥实训机房五[07-08] | 网络26303班:41 |
| 五 | 七八节 | 计算机网络技术 | 17 | 厚溥实训机房五[07-08] | 网络26302班:37 |

（全部 考试 / 总学时 48）

#### 用法

```bash
python3 akszy_kb.py --load ~/Library/Application\ Support/AkszyJW/cookies.json              # 打印整学期
python3 akszy_kb.py --load ~/Library/Application\ Support/AkszyJW/cookies.json --week 11    # 只看本周
python3 akszy_kb.py --load ~/Library/Application\ Support/AkszyJW/cookies.json --json kb.json --ics kb.ics
```

`.ics` 是**每次课一个事件**（不是 RRULE），96 个事件，双击就能导进日历 App。

---

### 2.10 查课表（教师 / 班级）与教学周历

#### 两节课表接口

```
POST /jsxsd/kbcx/kbxx_teacher_ifr     xnxqid=2026-2027-1&skjs=张老师
POST /jsxsd/kbcx/kbxx_xzb_ifr         xnxqh=2026-2027-1&skbj=网络26301
```

⚠️ **注意参数名不一样**：教师课表是 `xnxqid`，班级课表是 `xnxqh`。写错就查不出来。

这两个是"全校总表"：

| | 不带过滤 | 带过滤（`skjs` / `skbj`） |
|---|---|---|
| 教师课表 | 3.1 MB，652 位老师 | 11 KB，1 行 |
| 班级课表 | 2.1 MB，311 个班 | 12 KB，1 行 |

所以**一定要带过滤参数**，按人查很轻；想拉全量再说。

返回的是同一套表格结构（`<table id="kbtable">`）：

```html
<thead>
  <tr><th>&nbsp;</th><th colspan="5">星期一</th> … <th colspan="5">星期日</th></tr>
  <tr><td>教师\节次</td><td>0102</td><td>0304</td><td>0506</td><td>0708</td><td>0910</td> …</tr>
</thead>
<tr>
  <td><nobr>张老师</nobr></td>
  <td><nobr><div class='' class="kbcontent1">Windows Server操作系统网络26301班<br>
      张老师<br>(6-17周)<br>厚溥实训机房五</div></nobr></td>
  …共 35 个 td…
</tr>
```

- 一行 = 一个教师/班级，后面 **35 个 td**（7 天 × 5 节），顺序是**按天优先**：`0102,0304,0506,0708,0910` 然后下一个天。
  换算：`day = idx // 5 + 1`，`period = idx % 5`。
- 空格子是真 `&nbsp;`，没有 div。
- 一格多门课时会有**多个 `kbcontent1` div**。
- div 里的行序固定：**课程名+班级 / 教师 / (周次) / 教室**。按行号取，别用正则猜教师名——
  这个学校老师名字里有 `·` 和 `.`（如 `阿依祖合热.牙生`、`依巴代提·亚合甫`），猜会错位。
- 课程名和班级是**粘在一起**的（`Windows Server操作系统网络26301班`），没有可靠分界，别硬拆，原样显示最省事。

#### 学期下拉

在 `/jsxsd/kbcx/kbxx_teacher`（和 `kbxx_xzb`）页面里：

```html
<select name="xnxqh">
  <option value="2026-2027-2">2026-2027-2</option>
  <option value="2026-2027-1">2026-2027-1</option>
  …
```

值就是 `学年-学期` 的形式，可以直接拿来当 `xnxqid` / `xnxqh` 用。

#### 教学周历

```
GET /jsxsd/jxzl/jxzl_query     →  19 KB，20 周
```

日期**藏在 td 的 title 属性里**，正文只有「31」「01」这种两位数字：

```html
<tr height='28'>
  <td>1</td>
  <td title='2026年08月31'><B><font …>31</font></B></td>
  <td title='2026年09月01'>…</td>   × 7
  <td><textarea>备注</textarea></td>
</tr>
```

- 正则：`title='(\d{4})年(\d{1,2})月(\d{1,2})'` —— 注意**只有第一个 `月`**，日期是紧跟在月份后面的两位数。
- 学期名要从 `&nbsp;` 转义过的文本里抠：`2026-2027&nbsp;学年&nbsp;第&nbsp;1&nbsp;学期`，
  先把 `&nbsp;` 换成空格再 `(\d{4}-\d{4})\s*学年\s*第\s*(\d)\s*学期`。
- 拿到第 1 周周一后，`第 N 周周 X = 第1周周一 + (N-1)*7 + (X-1)`，`.ics` 和「本周」都靠它。

#### 实测数据（2026-2027-1）

- 教师课表：示例教师 17 个排课；网络26301 班 30 个排课。
- 教学周历：20 周，第 1 周 2026-08-31 起；抓取当天（2026-11-20）是**第 12 周**。

---

### 2.11 其它模块（成绩 / 考务 / 评价 / 消息 / 工作量 / 考勤）

这些页面**结构完全一样**：选学年学期 → POST → 返回一张 HTML 表。
所以客户端只需要一个通用列表解析，不用一个模块写一套。

#### 通用表格解析

```html
<table>
  <tr><th>序号</th><th>学年学期</th><th>活动名称</th>…</tr>
  <tr><td>1</td><td>2026-2027-1</td><td>期末成绩录入</td>…</tr>
</table>
```

没数据时不是返回空表，而是**一行「未查询到数据」**（有时合并在一个 td 里），
所以判空要认这个文案，不能只看 `len(rows) == 0`。

#### 各模块接口

| 模块 | 请求 | 参数 | 表头 |
|------|------|------|------|
| 成绩录入 | POST `/jsxsd/cjgl/cjlr_list.do` | `xnxqid` | 序号/学年学期/活动名称/录入开始时间/录入结束时间/操作 |
| 考务安排（监考） | POST `/jsxsd/jskw/jskwap_list` | `xnxqid`, `xqlb`(期初/期中/期末,可空) | 序号/校区/考试场次/课程代码/课程名称/授课教师/考试时间/考场/类别/考生数/考务办/领卷培训时间 |
| 工作量 | POST `/jsxsd/jxgzl/jsgzl_list` | `xnxq01id`, `jsfwdm`(计算范围,可空) | 序号/姓名/职称/院系/学年学期/计算范围/上课周数/工作量/操作 |
| 教学评价 | GET `/jsxsd/jspj/jspj_find.do` | — | 序号/学年学期/评价分类/评价批次/开始时间/结束时间/操作 |
| 消息通知 | GET `/jsxsd/ggly/xxtz_query` | — | 序号/业务名称/消息内容/推送时间/操作 |

注意 `xnxqid` / `xnxq01id` 两种写法**不能混用**：成绩和考务是 `xnxqid`，工作量是 `xnxq01id`。
值的格式都一样（`2026-2027-1`），可以直接用 2.10 里教师课表页面那 50 个学期的 value。

#### 考勤（唯一一个 JSON 接口）

```
POST /jsxsd/kqgl/cxKqjl.do
Content-Type: application/x-www-form-urlencoded
xnxq=2026-2027-1&zc=12&xq=&kcmc=&xmxh=
→ application/json;charset=utf-8
→ []                     ← 这周没有考勤记录就是空数组
```

有记录时每条形如：

```json
{"kcmc":"Windows Server操作系统","zc":"12","xq":"3","jc":"0102","bj":"网络26302班",
 "xh":"...","xm":"...","kqjg":"出勤","xss":"2","sfqq":"是","kqjs":"...","kqsj":"...","clr":"...","sftg":"..."}
```

`xq` 是星期（1-7，空=全部），`zc` 是周次。
⚠️ 直接请求 `kqglfind.do` 时服务端可能弹「教学周历没有对应的考勤时间」，
那是因为该周没配置考勤时间；走 `cxKqjl.do` 只会返回空数组，更好处理。

#### 个人信息

```
GET /jsxsd/grsz/grsz_xggrxx.do     →  8.7 KB 表单
```

表单是**回填**的，直接读 input 的 value：

```html
<input name="account"  value="20260001">
<input name="realName" value="张老师">
```

`pwdQuestion1/2`、`zjftxt/kyjftxt`（积分）这几个是空的，页面用 JS 填，抓不到也不影响。
这一页是「修改」页，要改密码得在浏览器里做（需要旧密码 + 校验码）。

---

### 2.12 整个功能菜单（17 组 63 项）

后台左侧菜单是服务端渲染的，直接 GET `/jsxsd/`（就是 `jsMain.jsp`，45 KB）就能整棵树扒下来：

```html
<ul class="sidebar-menu">
  <li class="treeview" data-code="NEW_JSD_JXFW_WDKB" data-parent="NEW_JSD_JXFW">
    <a href="javascript:void(0)"><i class=""></i><span>我的课表</span></a>
    <ul class="treeview-menu">
      <li data-yjcode="…" data-sjcode="…" data-url="/jskb/jskb_list.do">
        <a href="javascript:void(0)"><i class="fa fa-circle-o"></i>个人课表信息</a>
      </li>
      …
    </ul>
  </li>
  …
</ul>
```

解析规则：

- **组**：`<li class="treeview" …>`，组名取里面第一个 `<span>`
- **功能项**：组内 `<li data-url="…">`，名字取 `<a>` 里的文本
- ⚠️ **`data-url` 不带 `/jsxsd` 前缀**（`/jskb/jskb_list.do`），拼完整地址要补上：
  `https://jwgl.akszy.com/jsxsd` + `data-url`

实测 **17 组 / 63 项**，按能不能直接渲染分类：

| 类型 | 数量 | 处理方式 |
|------|------|----------|
| 表格页（`<th>` ≥ 2） | 19 项 | 直接渲染成表格（项目申报、已收公告、评价结果、班级成绩…） |
| 表单页（`input/select/textarea`，列数 < 3） | 9 项 | 只能去浏览器操作（修改密码、教室借用申请、成绩登分册…） |
| 需要先点菜单/带参数的 | 其余 | 打开会得到空表头，换浏览器点更省事 |

判定代码就两行：

```python
is_table = len(re.findall(r"<th[^>]*>", html)) >= 2
is_form  = bool(re.search(r"<input[^>]*type=\"(text|password|file)\"|<select|<textarea", html)) and not is_table
```

这样「全部功能」页不需要给 63 个入口各写一套代码：抓回来能出表就出表，
不能出表就显示一句提示加「在浏览器打开」。

---

### 2.13 原生表单引擎（把表单页也搬进客户端）

2.12 只解决了"能出表的页面"。表单页（修改密码、成绩登分册、教室借用…）要原生可用，
得把 HTML form 解析成控件、填完再提交回去。这套是通用的，不针对某个页面写死。

#### 解析出什么

```html
<form action="/jsxsd/kbxx/cjdfcxx" method="post" target="fcenter">
  <select name="xnxqid" id="xnxqid"><option value="2026-2027-1">2026-2027-1</option>…</select>
  <input name="key" type="hidden" value="">
  <input type="submit" value="批量打印成绩登分册">
</form>
```

解析成：

```python
{"action": "/jsxsd/kbxx/cjdfcxx", "method": "post", "has_js": False,
 "submit": "批量打印成绩登分册",
 "fields": [{"name": "xnxqid", "type": "select", "label": "",
             "options": [["2026-2027-1", "2026-2027-1"], …]},
            {"name": "key", "type": "hidden", "value": ""}]}
```

- 标签文本取控件**前面最近的文字**（正方把 `旧密码：<input>` 写在同一个 td 里）
- `hidden` 字段一并保留，提交时原样带回
- `onsubmit=` / `onclick=` 出现就当 `has_js=True`，界面上给个黄字提醒

#### 提交

- `action` 为空 → 提交回**当前页**（正方很多页都是这个写法）
- `action` 相对路径 → 用当前页地址 `urljoin`
- `enctype=multipart/form-data` → 走 multipart，文件字段用文件选择框
- 提交后把返回值当新页面重新渲染（表格 / 表单 / 链接）

实测（成绩登分册）：选 `2026-2027-1` → POST `/jsxsd/kbxx/cjdfcxx` →
返回 12 列 4 行真实数据：

```
[1, 30100240, 'Windows Server操作系统', '', 202620271002831, '必修', …]
```

#### 全部 63 项的原生覆盖

| 情况 | 数量 | 说明 |
|------|------|------|
| 直接渲染表格 | 35 | 项目申报、已收公告、班级成绩查看… |
| 渲染成原生表单 | 23 | 成绩登分册、修改密码、教室借用申请… |
| 打不开（需浏览器） | 5 | 个人教学任务查询(404)、各类课表查询(需参数)、验证/创建会议室(纯 JS)、教师信息查看(hidden 字段靠 JS 填) |

**92%（58/63）完全在 app 内可用**，剩 5 个顶部「在浏览器打开」一键兜底。

#### 三个坑

1. `data-url` 不带 `/jsxsd` 前缀，拼地址要补（见 2.12）。
2. **有些页面的 hidden 字段是 JS 填的**（教师信息查看的 `jg0101id`），原生提交时是空的，
   服务端直接返回「出错页面」（730 字节的小页面），这类只能走浏览器。
3. `onsubmit="return doupdate()"` 这种（修改密码），服务端可能还校验 JS 生成的参数；
   原生提交不一定成功，所以界面上留了黄字提醒 + 浏览器按钮。

---

### 2.14 角色与「管理端」接口（实测，未改代码）

> 现在登录的是教师（普通用户），领导是管理员。这一节记录两边的差别，以及管理端在哪。

#### 教务系统（jwgl）：同一入口，服务端按角色渲染菜单

```
GET /jsxsd/  →  jsMain.jsp
```

菜单**不是前端过滤，是服务端按角色生成的**。实测教师账号：

- `data-code` 只有 `NEW_JSD_*` 一种前缀，**27 个组 code**
- 解析出 17 组 / 63 项
- 页面里搜不到「学生管理 / 教师管理 / 系统管理」任何一项
- 隐藏的组（`style="display:none"`）也是教师能用的，不是管理功能

所以**管理员登录后，同一个 URL 会返回另一套菜单**（前缀不同）。这对客户端是好消息：
菜单是抓服务端的，**换个账号登录，侧栏自动变成他的功能**，一行代码都不用改。

⚠️ 但有个坑：`/jsxsd/` 下访问不存在的路径，返回的也是那 730 字节的「提示：非法访问！」，
跟"有页面但没权限"**完全一样**。所以没有 admin 账号时，靠猜路径无法枚举管理页
（我试了 37 个（xsgl/jsgl/jxgl/kwgl/bmgl/…），全部 730B，无法区分真假）。

#### 统一鉴权平台（uap）：管理端在这里

`https://uap.akszy.com/uap` 是一个 JeePlus 定制版，页脚写着「统一鉴权平台 V1.0」，
用户/角色/权限这些管理功能在这个平台里，不在教务系统里。

**认证链（实测可走通）**：

```
已登录 CAS（有 TGC）
  GET /cas/login?service=https://uap.akszy.com/uap/a/cas
  → 302 https://uap.akszy.com/uap/a/cas?ticket=ST-...
  → 302 /uap/a?login          （建立 uap 自己的会话）
  → GET /uap/a 返回 200
```

**普通用户能访问的（200）**：

| 路径 | 页面 |
|------|------|
| `/uap/a` | 个人中心首页（17 KB） |
| `/uap/a/sys/user/info` | 个人信息（29 KB） |
| `/uap/a/sys/user/accountSafe` | 账号安全 |
| `/uap/a/sys/user/userLogList` | 登录日志 |
| `/uap/a/ident/userapplication/card` | 我的应用（29 KB） |
| `/uap/a/account/files/get?file_id=` | 附件下载 |

**管理端点（普通用户访问 → 302 回 `/uap/`，即"无权限"）**：

| 路径 | 用途 |
|------|------|
| `/uap/a/sys/user/list` | 用户列表 |
| `/uap/a/sys/role/list` | 角色列表 |
| `/uap/a/sys/user` | 用户管理 |
| `/uap/a/sys/menu/tree` | 菜单树（实测 500，可能要带参数） |

这个 **302 → `/uap/` 就是权限信号**：管理员访问会返回 200 正常页面。
拿它当"是不是管理员"的探针挺好用。

#### 想抓管理端菜单，需要做的一次动作

用领导账号登录一次（app 里或浏览器里都行），然后：

```
GET https://jwgl.akszy.com/jsxsd/     → 解析 <ul class="sidebar-menu">
```

我们现有的解析器直接就能跑（`akszy_portal.parse_menu`），拿到后侧栏会自动出现他的功能。
到时候把那一份菜单发我，我就能按模块判断哪些能原生、哪些表单页要单独处理。

---

## 3. 密码加密算法（重要，容易踩错）

登录页 `js/security.js` 里的逻辑：

```javascript
var key = new RSAUtils.getKeyPair(public_exponent, "", Modulus);
var reversedPwd = password.split("").reverse().join("");   // ① 先整体反转
var encrypedPwd = RSAUtils.encryptedString(key, reversedPwd);  // ② 加密
$("#password").val(encrypedPwd);
```

`RSAUtils.encryptedString` 是**老版 BigInt RSA**（Kevin Hakanson 那套），**不是 PKCS#1 v1.5**：

- 不做随机填充，明文直接当大整数；
- 每 2 个字节塞进一个 16 bit digit；
- 输出十六进制、小写、**无前导零**。

把 ① 和 ② 合起来化简：**"字符串反转 + 小端字节序" 等价于 "原串 + 大端字节序"**，于是整个加密就是：

```python
m = int.from_bytes(password.encode("utf-8"), "big")
cipher_hex = format(pow(m, 0x10001, modulus), "x")
```

### 验证向量（用于自测，已和页面 JS 逐位比对通过）

```
modulus  = b8339c34b8e19441095c4aebf64e4abd0eb150584a96fb2999b95c0f8ad649f9
           0da64003aa442acf0640c77c701cff38d7ab71b9cbc16abd91ee3b4944665d0b
           5d731137b5d6114429576cc16e8467cc430697965ab15ef915f2ce203bfd72cf
           3d9d3a7b89e212dc5e76e3fcee07047a0fbf0331d943aabdddac9f249d7c6bb5
exponent = 10001
password = Abc123!@#
cipher   = 77e0f0329f782c723b01fcc83334722c18dd58708503c370326208270a0a4d0b
           6a3b326eac5826c51de17205212c2148fb9dd7025e00d6c8872229f711cd6c2c
           0ad51f2d0836ae3d761d646d87b559c8102aae46534b4454de5da94924cb55d5
           b4e311592cffc13d0c1602de785d976826796f08632f34e1367515c0aa46355e
```

`python3 test_akszy.py` 里就跑这条，改坏了立刻能发现。

### 三个坑

1. **别用 `SecKeyCreateEncryptedData` / `RSA_public_encrypt`**。那些走 PKCS#1 v1.5 填充，密文完全不同，服务端解密失败 → 表现为"密码错误"，你会查很久。
2. **别加前导零、别用大写、别做 base64**。就是 `hex(pow(m, e, n))`，`0x` 都不要。
3. **非 ASCII 密码（中文）这套算法是坏的**：它用 16 bit digit 装 `charCodeAt`，中文字符 >255 会溢出，页面自己算出来的值也是垃圾。所以密码请按 ASCII 处理；用户真用了中文密码，网页也登不上。

---

## 4. Cookie 清单

| 名字 | 域名 / Path | 属性 | 说明 |
|------|-------------|------|------|
| `SESSION` | `sso.akszy.com` `/cas/` | HttpOnly，会话级 | Spring Session 的 UUID，绑登录页/验证码/execution |
| `JSESSIONID` | `jwgl.akszy.com` `/jsxsd` | HttpOnly，**Secure** | 教务系统会话，登录成功的标志 |
| `TGC` | `sso.akszy.com` `/cas` | 会话级 | 值是 `TGT-2502-...`，CAS 的票据授予 cookie；**不勾"免登录"也会下发** |
| `jeeplus.session.id` | `uap.akszy.com` `/uap` | HttpOnly, SameSite=lax | 用户中心自己的会话，教务用不到 |

注意 `JSESSIONID` 带 `Secure`，所以**必须走 https**，http 会被丢掉。
另外失败重试时 `SESSION` 会变（服务端换会话），**别复用上一次的 `SESSION` 和 `execution`**——重新走 ①。

---

## 5. Mac App 两条路线

### 路线 A：原生 HTTP（纯 Python / Swift 都行，本项目已实现）

优点：轻、可以后台静默续期、能存 Keychain。
缺点：验证码必须让用户手输（4 位，可接受）；学校以后换加密方式得跟着改。

Python 直接用 `akszy_login.py`：

```python
import akszy_login as core

s = core.new_session()
execution = core.open_login_page(s, core.DEFAULT_SERVICE)   # ①
path = core.fetch_captcha(s)                                 # ② 把图片显示给用户
# ... 用户输入验证码 code ...
res = core.login("20260001", "密码", code, session=s, execution=execution)  # ③④⑤
if res.ok:
    print(res.ticket, res.session.cookies.get("JSESSIONID"))
```

### 路线 B：内嵌 WKWebView / pywebview（最稳，零逆向风险）

直接把 `https://sso.akszy.com/cas/login?service=...` 塞进 WebView，用户自己点自己输验证码，
登录完成后从 cookie store 里把 `JSESSIONID` 拿出来，之后用原生请求访问教务接口。

好处：验证码、改密码、微信/QQ 登录、学校以后加二次验证，全都不用管。
坏处：得糊一个 WebView（Mac 上 `WKWebView` 十行；Python 用 `pywebview`）。

> 建议：**先用 A 跑通，A 出问题（比如学校加了风控）就退回 B。** 两者 cookie 可以共用。

---

## 6. 交付物 & 怎么跑

| 文件 | 作用 |
|------|------|
| `akszy_login.py` | 核心库 + 命令行（登录、验证码、加密、cookie 存取、教务页面探测） |
| `akszy_gui.py` | Tkinter 桌面窗口（验证码 4 倍放大、点点换图、存 cookie） |
| `test_akszy.py` | 离线自检 + 可选联网冒烟（`AKSZY_LIVE=1`） |
| `akszy_portal.py` | 查任意教师/班级课表、教学周历、菜单解析、通用页面抓取、通用列表查询、考勤 JSON、个人信息 |
| `akszy_kb.py` | 抓教师课表：解析 `#kbtable`、换算周次日期、导 JSON / .ics |
| `AkszyNative/Sources/CASCore.swift` | 同逻辑的 Swift 版（本机 `swiftc` 直接能编，**不需要下载任何东西**） |
| `requirements.txt` | 依赖 |

```bash
cd python
pip3 install -r requirements.txt

# 图形界面
python3 akszy_gui.py

# 命令行（会弹出验证码图片，你输入 4 位）
python3 akszy_login.py -u 20260001

# 两步（方便接自己的 OCR）
python3 akszy_login.py -u 20260001 --phase captcha
python3 akszy_login.py -u 20260001 --phase login -c Z3Y4 --save cookies.json --probe

# 复用 cookie
python3 akszy_login.py --load cookies.json --check
```

密码别写进命令行（会进 shell 历史），用环境变量：

```bash
read -s AKSZY_PASSWORD && export AKSZY_PASSWORD
python3 akszy_login.py -u 20260001
```

---

## 7. 验证结果（已全部跑过）

| 项目 | 命令 | 结果 |
|------|------|------|
| 离线自检 | `python3 test_akszy.py` | ✅ 通过 11, 失败 0 |
| 联网自检 | `AKSZY_LIVE=1 python3 test_akszy.py` | ✅ 通过 20, 失败 0 |
| 图形界面 | `python3 akszy_gui.py` | ✅ 窗口 689×451，验证码 118×40 放大到 472×160 |
| 端到端登录 | 界面里输账号密码验证码 | ✅ 第一次验证码读错失败（符合预期），第二次成功 |
| 拿票据 | — | ✅ `302 → /jsxsd/?ticket=ST-5350-...` |
| 换教务会话 | — | ✅ `JSESSIONID=0B378FDB...`，`教务会话: 有效` |
| 登录态复用 | `--load cookies.json --check` | ✅ `cookie 有效, 已登录` |
| 教务深链（旧路径） | `--probe` | ⛔ 学生路径不存在，见 2.8 |
| **教师课表** | `akszy_kb.py --load ...` | ✅ 16 个排课全解析出来 |
| 周次换算 | 教学周历 | ✅ 第 1 周周一 = 2026-08-31 |
| 看本周 | `--week 11` | ✅ 第 11 周 9 个排课 |
| 导出日历 | `--ics kb.ics` | ✅ 96 个 VEVENT |
| 查教师课表 | `/kbcx/kbxx_teacher_ifr` | ✅ 示例教师 17 门 |
| 查班级课表 | `/kbcx/kbxx_xzb_ifr` | ✅ 网络26301 30 门 |
| 教学周历 | `/jxzl/jxzl_query` | ✅ 20 周，当前第 12 周 |
| 成绩/考务/评价/消息/工作量 | 各自 list 接口 | ✅ 表头全解析，当前均无记录 |
| 考勤 | `/kqgl/cxKqjl.do` | ✅ 返回 `[]`（本周无记录） |
| 个人信息 | `/grsz/grsz_xggrxx.do` | ✅ 20260001 / 张老师 |
| 功能菜单 | `/jsxsd/` | ✅ 17 组 63 项全解析 |
| 任意菜单项 | 通用抓取 | ✅ 35 表格 + 23 表单原生可用，5 项转浏览器 |
| 原生表单提交 | 成绩登分册 | ✅ 选学期→提交→12 列 4 行真实数据 |

登录成功后 `~/Library/Application Support/AkszyJW/cookies.json` 里存着会话 cookie（含 `TGC`，仅限当前用户 `0600` 读写）。这是等同于登录凭证的东西，
不想留就删掉，下次重新登录即可。

---

## 8. 安全提醒

- 账号密码只放 Keychain（`SecItemAdd`）或内存，别写进代码/配置文件/日志。
- 抓包和文档里别留真实密码（本文档里没有）。
- 这是给学校师生自己用的客户端，注意别把登录接口做成公开代理，容易被当成撞库入口。
- 别忘了给人一条"出问题就去网页登"的退路。
