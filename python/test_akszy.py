#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
离线自检 + 可选联网冒烟测试。

    python3 test_akszy.py            # 只跑离线部分 (不需要网络/账号)
    AKSZY_LIVE=1 python3 test_akszy.py   # 额外打一次真实服务器, 验证接口还通
"""

from __future__ import annotations

import os
import sys

import akszy_login as core

# 这条向量是在真实登录页里用页面自带的 RSAUtils.encryptedString 现算出来的,
# 用来确保本地实现和服务端 JS 逐位一致。
MODULUS = ("b8339c34b8e19441095c4aebf64e4abd0eb150584a96fb2999b95c0f8ad649f9"
           "0da64003aa442acf0640c77c701cff38d7ab71b9cbc16abd91ee3b4944665d0b"
           "5d731137b5d6114429576cc16e8467cc430697965ab15ef915f2ce203bfd72cf"
           "3d9d3a7b89e212dc5e76e3fcee07047a0fbf0331d943aabdddac9f249d7c6bb5")
EXPECTED = ("77e0f0329f782c723b01fcc83334722c18dd58708503c370326208270a0a4d0b"
            "6a3b326eac5826c51de17205212c2148fb9dd7025e00d6c8872229f711cd6c2c"
            "0ad51f2d0836ae3d761d646d87b559c8102aae46534b4454de5da94924cb55d5"
            "b4e311592cffc13d0c1602de785d976826796f08632f34e1367515c0aa46355e")

PASSED = FAILED = 0


def check(name: str, cond: bool, extra: str = "") -> None:
    global PASSED, FAILED
    if cond:
        PASSED += 1
        print(f"  ok   {name}")
    else:
        FAILED += 1
        print(f"  FAIL {name} {extra}")


# --------------------------------------------------------------------------- #
def test_rsa() -> None:
    print("\n[RSA 加密]")
    n = int(MODULUS, 16)
    got = core.rsa_encrypt_password("Abc123!@#", n, 0x10001)
    check("与页面 JS 输出逐位一致", got == EXPECTED, f"\n    got={got}\n    exp={EXPECTED}")

    check("没有前导零", not got.startswith("0"))
    check("全是小写十六进制", got == got.lower() and all(c in "0123456789abcdef" for c in got))
    check("长度 <= 模数位宽", len(got) <= 256)

    # 同输入同输出(确定性), 不同密码不同输出
    a = core.rsa_encrypt_password("Passw0rd", n, 0x10001)
    b = core.rsa_encrypt_password("Passw0rd", n, 0x10001)
    c = core.rsa_encrypt_password("Passw0rD", n, 0x10001)
    check("确定性", a == b)
    check("不同密码结果不同", a != c)
    check("短密码也合法", len(core.rsa_encrypt_password("a", n, 0x10001)) == 256)


def test_pure_python() -> None:
    """不联网的结构性检查。"""
    print("\n[结构]")
    check("CAS 基地址", core.CAS == "https://sso.akszy.com/cas")
    check("默认 service", core.DEFAULT_SERVICE == "https://jwgl.akszy.com/jsxsd/")
    check("LoginResult 可构造", core.LoginResult(False, 200, None, None, None) is not None)

    s = core.new_session()
    check("会话带 UA", "User-Agent" in s.headers)


def test_live() -> None:
    """真实服务器冒烟测试: 只做只读请求, 不用账号。"""
    print("\n[联网冒烟]")
    s = core.new_session()

    execution = core.open_login_page(s, core.DEFAULT_SERVICE)
    check("拿到 execution", bool(execution), execution)
    check("拿到 SESSION cookie", bool(s.cookies.get("SESSION")), str(s.cookies.get_dict()))

    path = core.fetch_captcha(s)
    size = os.path.getsize(path)
    with open(path, "rb") as f:
        head = f.read(2)
    check("验证码是 JPEG", head == b"\xff\xd8", f"size={size}")
    check("验证码文件大小合理", 500 < size < 20000, f"size={size}")

    n, e = core.fetch_key(s)
    check("modulus 1024 位", n.bit_length() in (1023, 1024), str(n.bit_length()))
    check("exponent=65537", e == 65537, str(e))

    # 用不存在的账号走一次失败路径, 验证"200 = 失败"的判定
    res = core.login("0000000000", "dummy", "ZZZZ", session=s, execution=execution)
    check("错误凭证被判为失败", res.ok is False, f"status={res.status}")
    check("失败时返回登录页", "execution" in res.body)
    check("未登录时业务系统需要认证", core.is_logged_in(core.new_session()) is False)


# --------------------------------------------------------------------------- #
if __name__ == "__main__":
    print("=" * 60)
    test_rsa()
    test_pure_python()
    if os.environ.get("AKSZY_LIVE") == "1":
        test_live()
    print("=" * 60)
    print(f"通过 {PASSED}, 失败 {FAILED}")
    sys.exit(1 if FAILED else 0)
