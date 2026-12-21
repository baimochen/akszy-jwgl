#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
阿克苏职业技术学院 统一身份认证 (Apereo CAS) 登录客户端
=======================================================
认证前端: https://sso.akszy.com/cas
业务系统: https://jwgl.akszy.com/jsxsd/   (正方教务)

三种用法
--------
1) 一步到位(交互): 弹出验证码图片, 你看着图输入
       python3 akszy_login.py -u 20260001

2) 两步(适合脚本/自写 OCR): 先只拿验证码, 再提交
       python3 akszy_login.py -u 20260001 --phase captcha
       python3 akszy_login.py -u 20260001 --phase login -c Z3Y4 --save cookies.json --probe

3) 复用 cookie
       python3 akszy_login.py --load cookies.json --check

依赖: requests    (pip3 install requests)

关于验证码: 它是"会话绑定"的 —— 图片必须和登录 POST 用同一个 SESSION cookie,
所以不能先存一张图、过一会儿再提交。本脚本把会话存在 /tmp/akszy_session.pkl 里,
保证两步走的是同一个会话。
"""

from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import sys
import tempfile
import time
from urllib.parse import quote

try:
    import requests
except ImportError:  # pragma: no cover
    sys.exit("需要 requests:  pip3 install requests")

CAS = "https://sso.akszy.com/cas"
JWGL = "https://jwgl.akszy.com"
DEFAULT_SERVICE = "https://jwgl.akszy.com/jsxsd/"
SESSION_FILE = os.path.join(tempfile.gettempdir(), "akszy_session.pkl")
CAPTCHA_FILE = os.path.join(tempfile.gettempdir(), "akszy_captcha.jpg")

UA = ("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/140.0.0.0 Safari/537.36")

# 登录后值得试的教务页面(正方 jsxsd 常见路径), --probe 用
PROBE_PATHS = [
    "/jsxsd/",
    "/jsxsd/framework/xsMain.jsp",
    "/jsxsd/framework/main.jsp",
    "/jsxsd/kscj/cjcx_list",              # 成绩查询
    "/jsxsd/kbcx/xskbcx_cxXskbcxIndex",   # 课表查询
    "/jsxsd/xskb/xskb_list.do",           # 课表
    "/jsxsd/xsxkkc/comeInXk",             # 选课
]


# --------------------------------------------------------------------------- #
# 会话
# --------------------------------------------------------------------------- #
def new_session() -> requests.Session:
    s = requests.Session()
    s.headers.update({
        "User-Agent": UA,
        "Accept-Language": "zh-CN,zh;q=0.9",
        "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
    })
    return s


def open_login_page(s: requests.Session, service: str) -> str:
    """GET 登录页, 返回隐藏字段 execution; 同时拿到 SESSION cookie。"""
    url = f"{CAS}/login?service={quote(service, safe='')}"
    r = s.get(url, timeout=20)
    r.raise_for_status()
    m = re.search(r'name="execution"\s+value="([^"]+)"', r.text)
    if not m:
        raise RuntimeError("登录页里找不到 execution, 页面结构可能变了")
    return m.group(1)


def fetch_captcha(s: requests.Session, path: str = CAPTCHA_FILE) -> str:
    """GET /cas/captcha -> 118x40 JPEG。必须和登录页/登录 POST 同一个会话。"""
    r = s.get(f"{CAS}/captcha?timestamp={int(time.time() * 1000)}", timeout=20)
    r.raise_for_status()
    if not r.content.startswith(b"\xff\xd8"):
        raise RuntimeError(f"验证码不是 JPEG: {r.headers.get('Content-Type')}")
    with open(path, "wb") as f:
        f.write(r.content)
    return path


def fetch_key(s: requests.Session) -> tuple[int, int]:
    """GET /cas/getKey -> (modulus, exponent)。

    每调一次就换一把新的模数(服务端按请求生成), 所以:
      - 只能取一次, 且必须紧挨着 POST 之前取;
      - 取两次的话前一把作废。
    """
    r = s.get(f"{CAS}/getKey", timeout=20)
    r.raise_for_status()
    d = r.json()
    return int(d["modulus"], 16), int(d["exponent"], 16)


def rsa_encrypt_password(password: str, modulus: int, exponent: int) -> str:
    """复刻页面 js/security.js 的加密。

    页面做法: password 先整体反转, 再交给那个老 RSAUtils.encryptedString。
    那个库不做 PKCS#1 v1.5 padding, 而是把明文直接当大整数(每 2 字节一个 16bit digit),
    输出十六进制小写、无前导零。

    实测等价于: m = 密码按 UTF-8 字节大端解释, 输出 pow(m, e, n) 的小写 hex。
    (因为"反转字符串 + 小端字节序" == "原串 + 大端字节序")
    已与页面 RSAUtils.encryptedString 的输出逐位比对通过。

    注意: 该算法只用 16bit digit 装字符, 非 ASCII(中文)密码会溢出,
    页面自己也会算出预期外的值 —— 密码请只按 ASCII 处理。
    """
    m = int.from_bytes(password.encode("utf-8"), "big")
    return format(pow(m, exponent, modulus), "x")


# --------------------------------------------------------------------------- #
# 登录
# --------------------------------------------------------------------------- #
class LoginResult:
    def __init__(self, ok: bool, status: int, ticket: str | None,
                 location: str | None, session: requests.Session, body: str = ""):
        self.ok = ok
        self.status = status
        self.ticket = ticket
        self.location = location
        self.session = session
        self.body = body

    def __repr__(self) -> str:
        return f"<LoginResult ok={self.ok} status={self.status} ticket={self.ticket}>"


def login(username: str, password: str, captcha: str,
          service: str = DEFAULT_SERVICE,
          session: requests.Session | None = None,
          execution: str | None = None,
          remember: bool = False) -> LoginResult:
    """完整走一次密码登录。ok=True 时 session 已带 jwgl 的 JSESSIONID。"""
    s = session or new_session()
    if execution is None:
        execution = open_login_page(s, service)

    modulus, exponent = fetch_key(s)                  # 只取一次
    data = {
        "execution": execution,
        "_eventId": "submit",
        "lm": "usernameLogin",
        "geolocation": "",
        "username": username,
        "password": rsa_encrypt_password(password, modulus, exponent),
        "captcha": captcha,
    }
    if remember:                                      # "一周内免登录"
        data["rememberMe"] = "on"

    r = s.post(f"{CAS}/login?service={quote(service, safe='')}",
               data=data, allow_redirects=False, timeout=30)

    loc = r.headers.get("Location")
    if r.status_code in (301, 302, 303) and loc:
        # 防止误把跳回 CAS 登录页的 302 当成登录成功
        if "sso.akszy.com/cas/login" in loc:
            return LoginResult(False, r.status_code, None, loc, s, r.text)
        # CAS 签发 ST 票据后 302 回业务系统, 同一 session 跟进去完成 ticket 校验
        r2 = s.get(loc, allow_redirects=True, timeout=30)
        if "sso.akszy.com/cas/login" in r2.text:
            return LoginResult(False, r2.status_code, None, loc, s, r2.text)
        m = re.search(r"ticket=(ST-[^&]+)", loc)
        return LoginResult(True, r2.status_code, m.group(1) if m else None, loc, s, r2.text)

    # 失败: 直接 200 重新渲染登录页, execution 递增(e1s1->e1s2), 体内无任何错误文字
    return LoginResult(False, r.status_code, None, None, s, r.text)


def is_logged_in(s: requests.Session, path: str = "/jsxsd/framework/xsMain.jsp") -> bool:
    """业务系统未登录时, 任何页面都返回一段 JS 跳 CAS, 据此判断。"""
    r = s.get(JWGL + path, allow_redirects=True, timeout=20)
    if r.status_code != 200:
        return False
    return "sso.akszy.com/cas/login" not in r.text


# --------------------------------------------------------------------------- #
# 会话存取 / 工具
# --------------------------------------------------------------------------- #
def save_state(s: requests.Session, execution: str | None, path: str = SESSION_FILE) -> None:
    payload = {"cookies": requests.utils.dict_from_cookiejar(s.cookies),
               "execution": execution}
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False)


def load_state(path: str = SESSION_FILE) -> tuple[requests.Session, str | None]:
    with open(path, encoding="utf-8") as f:
        d = json.load(f)
    s = new_session()
    for k, v in d.get("cookies", {}).items():
        s.cookies.set(k, v)
    return s, d.get("execution")


def save_cookies(s: requests.Session, path: str) -> None:
    data = [{"name": c.name, "value": c.value, "domain": c.domain, "path": c.path, "secure": bool(c.secure)}
            for c in s.cookies]
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_TRUNC, 0o600)
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)


def load_cookies(path: str) -> requests.Session:
    s = new_session()
    with open(path, encoding="utf-8") as f:
        for c in json.load(f):
            s.cookies.set(
                c["name"],
                c["value"],
                domain=c["domain"],
                path=c["path"],
                secure=bool(c.get("secure", c["name"] in ("JSESSIONID", "TGC", "SESSION"))),
            )
    return s


def classify(body: str) -> str:
    """给探到的页面定性。正方这里有几个坑:
    - 未登录: 返回一段 JS 跳 CAS
    - 拦深链: HTTP 200, 但只有约 730 字节的"提示: 非法访问!"
    - 真内容: 几十 KB 的 HTML
    """
    if "sso.akszy.com/cas/login" in body:
        return "需要登录"
    if "非法访问" in body:
        return "被拦截"
    if len(body) < 1500:
        return "内容异常"
    return "OK"


def probe(s: requests.Session) -> None:
    print("\n--- 教务页面探测 ---")
    for p in PROBE_PATHS:
        try:
            r = s.get(JWGL + p, allow_redirects=True, timeout=20)
            print(f"{r.status_code:>4}  {len(r.text):>7}B  {classify(r.text):<8} {p}")
        except Exception as e:                        # noqa: BLE001
            print(f" ERR  {p}  {e}")


def show_image(path: str, auto_open: bool) -> None:
    print(f"验证码图片: {path}")
    if auto_open and sys.platform == "darwin":
        subprocess.run(["open", path], check=False)


def report(res: LoginResult, args) -> None:
    print(f"3) POST /cas/login -> HTTP {res.status}")
    if not res.ok:
        print("   登录失败。服务端不返回任何错误文字(只有 200 + execution 递增),")
        print("   常见原因: 验证码错 / 密码错 / 账号不存在 / 账号被锁。")
        m = re.search(r'name="execution"\s+value="([^"]+)"', res.body)
        if m:
            print(f"   新 execution = {m.group(1)} (可换张验证码原地重试, 一般建议直接重开会话)")
        sys.exit(1)

    print(f"   ticket = {res.ticket}")
    print(f"   302 落点 = {res.location}")
    print("4) 教务登录态: " + ("OK" if is_logged_in(res.session) else "没通, 检查 service"))
    print("   cookies = " + json.dumps({c.name: c.value for c in res.session.cookies},
                                       ensure_ascii=False))
    if args.save:
        save_cookies(res.session, args.save)
        print(f"   已保存到 {args.save}")
    if args.probe:
        probe(res.session)


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #
def main() -> None:
    ap = argparse.ArgumentParser(description="阿克苏职院 CAS 登录 (sso.akszy.com)")
    ap.add_argument("-u", "--username", help="学号/工号")
    ap.add_argument("-p", "--password", help="密码(建议用环境变量 AKSZY_PASSWORD)")
    ap.add_argument("-c", "--captcha", help="验证码答案")
    ap.add_argument("--phase", choices=["captcha", "login"], help="两步模式: 先取验证码, 再提交")
    ap.add_argument("-s", "--service", help="CAS service 参数, 默认教务首页")
    ap.add_argument("--remember", action="store_true", help="勾选'一周内免登录'")
    ap.add_argument("--save", metavar="FILE", help="登录成功后保存 cookie 为 JSON")
    ap.add_argument("--load", metavar="FILE", help="用已保存 cookie, 跳过登录")
    ap.add_argument("--check", action="store_true", help="只检查登录态(配合 --load)")
    ap.add_argument("--probe", action="store_true", help="登录后探测教务页面")
    ap.add_argument("--no-open", action="store_true", help="不自动打开验证码图片")
    args = ap.parse_args()

    service = args.service or DEFAULT_SERVICE

    # ---- 只校验 cookie ----
    if args.load:
        s = load_cookies(args.load)
        ok = is_logged_in(s)
        print("cookie 有效, 已登录" if ok else "cookie 已失效, 需要重新登录")
        if args.probe and ok:
            probe(s)
        return

    # ---- 两步: 只取验证码 ----
    if args.phase == "captcha":
        if not args.username:
            ap.error("--phase captcha 需要 -u 用户名")
        s = new_session()
        execution = open_login_page(s, service)
        save_state(s, execution)
        path = fetch_captcha(s)
        print(f"1) SESSION={s.cookies.get('SESSION')}  execution={execution}")
        print(f"2) 会话已存到 {SESSION_FILE}")
        show_image(path, not args.no_open)
        print("3) 下一步: python3 akszy_login.py --phase login -u 用户名 -c 验证码 [--save cookies.json --probe]")
        return

    # ---- 两步: 用已存会话提交 ----
    if args.phase == "login":
        password = args.password or os.environ.get("AKSZY_PASSWORD")
        if not args.captcha or not password:
            ap.error("--phase login 需要 -c 验证码, 以及 -p 或 AKSZY_PASSWORD")
        if not args.username:
            ap.error("--phase login 需要 -u 用户名")
        if not os.path.exists(SESSION_FILE):
            ap.error(f"找不到 {SESSION_FILE}, 请先跑 --phase captcha")
        s, execution = load_state()
        res = login(args.username, password, args.captcha, service=service,
                    session=s, execution=execution, remember=args.remember)
        report(res, args)
        return

    # ---- 一步交互 ----
    password = args.password or os.environ.get("AKSZY_PASSWORD")
    if not args.username or not password:
        ap.error("需要 -u 用户名, 以及 -p 密码 或环境变量 AKSZY_PASSWORD")

    s = new_session()
    execution = open_login_page(s, service)
    print(f"1) 打开登录页  SESSION={s.cookies.get('SESSION')}  execution={execution}")

    captcha = args.captcha
    if captcha:
        fetch_captcha(s)          # 仍要抓一张, 让服务端把验证码绑到这个会话
    else:
        path = fetch_captcha(s)
        show_image(path, not args.no_open)
        captcha = input("请输入验证码: ").strip()
    print(f"2) 验证码 = {captcha}")

    res = login(args.username, password, captcha, service=service,
                session=s, execution=execution, remember=args.remember)
    report(res, args)


if __name__ == "__main__":
    main()
