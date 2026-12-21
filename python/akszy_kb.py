#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
教师课表抓取 / 解析 / 导出
==========================
数据来源（正方 jsxsd，登录后直接 GET 即可，不需要点菜单）:

    GET /jsxsd/jskb/jskb_list.do   个人课表信息（HTML 里的 <table id="kbtable">）
    GET /jsxsd/jxzl/jxzl_query     教学周历，用来把"第 N 周"换算成真实日期

用法:

    # 用已保存的 cookie 抓课表并打印（默认读 ~/Library/Application Support/AkszyJW/cookies.json）
    python3 akszy_kb.py --load ~/Library/Application\\ Support/AkszyJW/cookies.json

    # 导出 JSON + 日历（.ics 可直接双击导入日历 App）
    python3 akszy_kb.py --load ~/Library/Application\\ Support/AkszyJW/cookies.json --json kb.json --ics kb.ics

    # 只看第 7 周
    python3 akszy_kb.py --load ~/Library/Application\\ Support/AkszyJW/cookies.json --week 7

    # 没 cookie 就现登（会弹验证码图片让你输）
    python3 akszy_kb.py -u 20260001

注意: 这套接口只对**教师**账号有效。学生账号的课表路径是 /jsxsd/xskb/xskb_list.do，
在本账号上实测返回 404 或"非法访问"。
"""

from __future__ import annotations

import argparse
import datetime as dt
import hashlib
import html as H
import json
import re
import sys
from urllib.parse import quote

import akszy_login as core

KB_PATH = "/jsxsd/jskb/jskb_list.do"
WEEKS_PATH = "/jsxsd/jxzl/jxzl_query"


# --------------------------------------------------------------------------- #
# 抓取
# --------------------------------------------------------------------------- #
def get(s: "core.requests.Session", path: str) -> str:
    r = s.get(core.JWGL + path, timeout=30)
    r.raise_for_status()
    return r.text


# --------------------------------------------------------------------------- #
# 解析课表
# --------------------------------------------------------------------------- #
SEP = re.compile(r"-{6,}")


def _text(fragment: str) -> str:
    """把 <font title='X'>Y</font> 变成 @X@Y@, 再剥标签, 保留用换行表达的结构。"""
    t = re.sub(r"<br\s*/?>", "\n", fragment, flags=re.I)
    t = SEP.sub("\n", t)
    t = re.sub(r"<font[^>]*title='([^']*)'[^>]*>(.*?)</font>",
               lambda m: f"@{m.group(1)}@{m.group(2)}@", t, flags=re.S | re.I)
    t = re.sub(r"<[^>]+>", "", t)
    t = H.unescape(t).replace("\u00a0", " ")
    return t


def _parse_block(block: str) -> dict | None:
    lines = [ln.strip() for ln in _text(block).split("\n") if ln.strip()]
    if not lines:
        return None
    course: dict = {"name": "", "weeks": "", "room": "", "classes": "", "exam": "", "hours": ""}
    for ln in lines:
        if ln.startswith("@周次"):
            course["weeks"] = ln.split("@")[2] if ln.count("@") >= 2 else ln
        elif ln.startswith("@教室"):
            course["room"] = ln.split("@")[2] if ln.count("@") >= 2 else ln
        elif re.search(r"班\s*[:：]\s*\d+", ln) or re.fullmatch(r"[\u4e00-\u9fa5\w]+班.*", ln):
            course["classes"] = ln
        elif ln in ("考试", "考查", "考试/考查"):
            course["exam"] = ln
        elif ln.startswith("总学时"):
            course["hours"] = ln
        elif ln.startswith("@"):
            continue
        elif not course["name"]:
            course["name"] = ln
    if not course["name"] or course["name"] in ("&nbsp;", " "):
        return None
    return course


def _parse_cell(td: str) -> list[dict]:
    # 优先用隐藏的 kbcontent（信息最全：带班级/考核/学时）；没有就退回可见的 kbcontent1
    divs = re.findall(r'<div[^>]*class="kbcontent"[^>]*>(.*?)</div>', td, re.S)
    if not divs:
        divs = re.findall(r'<div[^>]*class="kbcontent1"[^>]*>(.*?)</div>', td, re.S)
    if not divs:
        return []
    body = divs[0]
    if not _text(body).strip():
        return []
    return [c for c in (_parse_block(b) for b in SEP.split(body)) if c]


def parse_timetable(html: str) -> dict:
    i = html.find('id="kbtable"')
    if i < 0:
        raise RuntimeError("页面里没有 kbtable，登录态或页面结构可能变了")
    end = html.find("</table>", i)
    if end < 0:
        raise RuntimeError("kbtable 缺少闭合 </table> 标签")
    seg = html[i:end + 8]

    rows = re.findall(r"<tr[^>]*>(.*?)</tr>", seg, re.S)
    days = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
    periods: list[dict] = []
    cells: dict[tuple[int, int], list[dict]] = {}

    for row in rows[1:]:
        th = re.search(r"<th[^>]*>(.*?)</th>", row, re.S)
        if not th:
            continue
        label = re.sub(r"\s+", " ", _text(th.group(1))).strip()
        if not label or "节" not in label:
            continue                      # 备注行之类
        m = re.match(r"(.*?节)\s*(\d{1,2}:\d{2}\s*-\s*\d{1,2}:\d{2})?", label)
        name = m.group(1) if m else label
        time = m.group(2).replace(" ", "") if m and m.group(2) else ""

        tds = re.findall(r"<td[^>]*>(.*?)</td>", row, re.S)
        if len(tds) != 7:
            continue
        p_idx = len(periods)
        periods.append({"name": name, "time": time})
        for d_idx, td in enumerate(tds):
            cs = _parse_cell(td)
            if cs:
                cells[(p_idx, d_idx)] = cs

    flat = []
    for (p_idx, d_idx), cs in sorted(cells.items()):
        for c in cs:
            flat.append({"day": d_idx + 1, "dayName": days[d_idx],
                         "periodIndex": p_idx,
                         "period": periods[p_idx]["name"],
                         "time": periods[p_idx]["time"], **c})

    return {"days": days, "periods": periods,
            "cells": [{"periodIndex": p, "day": d, "courses": cs}
                      for (p, d), cs in sorted(cells.items())],
            "courses": flat}


# --------------------------------------------------------------------------- #
# 教学周历：第 1 周的周一
# --------------------------------------------------------------------------- #
def parse_week1(html: str) -> dt.date | None:
    """<tr height='28'><td>1</td><td title='2026年08月31'>..."""
    m = re.search(r"<td>\s*1\s*</td>\s*<td[^>]*title='(\d{4})年(\d{1,2})月(\d{1,2})'", html)
    if not m:
        return None
    return dt.date(int(m.group(1)), int(m.group(2)), int(m.group(3)))


def parse_weeks(weeks: str) -> list[int]:
    """'6-17周' -> [6..17]; '1-5,7-9周' / '6-10周(单)' 也能处理。"""
    if not weeks:
        return []
    out: list[int] = []
    only_odd = "单" in weeks
    only_even = "双" in weeks
    for a, b in re.findall(r"(\d+)\s*(?:-\s*(\d+))?", weeks):
        lo = int(a)
        hi = int(b) if b else lo
        for w in range(lo, hi + 1):
            if only_odd and w % 2 == 0:
                continue
            if only_even and w % 2 == 1:
                continue
            out.append(w)
    return sorted(set(out))


# --------------------------------------------------------------------------- #
# 输出
# --------------------------------------------------------------------------- #
def render_text(tt: dict, week: int | None = None, week1: dt.date | None = None) -> str:
    lines = []
    if week1:
        lines.append(f"第 1 周周一: {week1.isoformat()}")
    if week:
        lines.append(f"只看第 {week} 周")
    lines.append("")

    for d_idx, day in enumerate(tt["days"]):
        items = [c for c in tt["courses"] if c["day"] == d_idx + 1]
        if week:
            items = [c for c in items if week in parse_weeks(c["weeks"])]
        if not items:
            continue
        lines.append(f"【{day}】")
        for c in sorted(items, key=lambda x: x["periodIndex"]):
            extra = " · ".join(x for x in (c["classes"], c["exam"], c["hours"]) if x)
            line = f"  {c['period']} {c['time']}  {c['name']}"
            detail = f"{c['weeks']}"
            if c["room"]:
                detail += f" @ {c['room']}"
            lines.append(line)
            lines.append(f"        {detail}")
            if extra:
                lines.append(f"        {extra}")
        lines.append("")

    total = len(tt["courses"])
    shown = sum(1 for c in tt["courses"]
                if not week or week in parse_weeks(c["weeks"]))
    lines.append(f"共 {total} 个排课{'' if not week else f'，第 {week} 周有 {shown} 个'}")
    return "\n".join(lines)


def _ics_escape(s: str) -> str:
    return (s.replace("\\", "\\\\").replace(";", "\\;")
             .replace(",", "\\,").replace("\n", "\\n"))


def to_ics(tt: dict, week1: dt.date) -> str:
    out = [
        "BEGIN:VCALENDAR",
        "VERSION:2.0",
        "PRODID:-//akszy-kb//CN",
        "CALSCALE:GREGORIAN",
        "METHOD:PUBLISH",
        "X-WR-CALNAME:教师课表",
        "X-WR-TIMEZONE:Asia/Shanghai",
    ]
    stamp = dt.datetime.now(dt.timezone.utc).strftime("%Y%m%dT%H%M%SZ")

    for c in tt["courses"]:
        weeks = parse_weeks(c["weeks"])
        if not weeks:
            continue
        t = c["time"]
        m = re.match(r"(\d{1,2}):(\d{2})\s*-\s*(\d{1,2}):(\d{2})", t)
        if not m:
            continue
        sh, sm, eh, em = map(int, m.groups())
        for w in weeks:
            day = week1 + dt.timedelta(days=(w - 1) * 7 + (c["day"] - 1))
            start = dt.datetime.combine(day, dt.time(sh, sm))
            end = dt.datetime.combine(day, dt.time(eh, em))
            uid = hashlib.md5(f"{c['name']}|{day}|{c['period']}".encode()).hexdigest()[:16]
            desc = f"周次: {c['weeks']}"
            if c["classes"]:
                desc += f"\\n班级: {c['classes']}"
            if c["exam"]:
                desc += f"\\n考核: {c['exam']}"
            out += [
                "BEGIN:VEVENT",
                f"UID:{uid}@akszy",
                f"DTSTAMP:{stamp}",
                f"DTSTART:{start.strftime('%Y%m%dT%H%M%S')}",
                f"DTEND:{end.strftime('%Y%m%dT%H%M%S')}",
                f"SUMMARY:{_ics_escape(c['name'])}",
                f"LOCATION:{_ics_escape(c['room'])}",
                f"DESCRIPTION:{_ics_escape(desc)}",
                "END:VEVENT",
            ]
    out.append("END:VCALENDAR")
    return "\r\n".join(out) + "\r\n"


# --------------------------------------------------------------------------- #
# CLI
# --------------------------------------------------------------------------- #
def get_session(args) -> "core.requests.Session":
    if args.load:
        s = core.load_cookies(args.load)
        if not core.is_logged_in(s):
            sys.exit("cookie 已失效，请重新登录（去掉 --load，用 -u 登录一次）")
        return s
    password = args.password or core.os.environ.get("AKSZY_PASSWORD")
    if not args.username or not password:
        sys.exit("需要 --load cookie.json，或者 -u 用户名 + AKSZY_PASSWORD 环境变量")

    s = core.new_session()
    execution = core.open_login_page(s, core.DEFAULT_SERVICE)
    path = core.fetch_captcha(s)
    core.show_image(path, True)
    code = input("请输入验证码: ").strip()
    res = core.login(args.username, password, code, session=s, execution=execution)
    if not res.ok:
        sys.exit("登录失败")
    cookie_dir = core.os.path.expanduser("~/Library/Application Support/AkszyJW")
    core.os.makedirs(cookie_dir, mode=0o700, exist_ok=True)
    cookie_file = core.os.path.join(cookie_dir, "cookies.json")
    core.save_cookies(res.session, cookie_file)
    core.os.chmod(cookie_file, 0o600)
    return res.session


def main() -> None:
    ap = argparse.ArgumentParser(description="抓取教师课表")
    ap.add_argument("--load", metavar="COOKIE_JSON", help="用已保存的 cookie")
    ap.add_argument("-u", "--username")
    ap.add_argument("-p", "--password")
    ap.add_argument("--week", type=int, help="只看某一周")
    ap.add_argument("--json", metavar="FILE", help="导出结构化 JSON")
    ap.add_argument("--ics", metavar="FILE", help="导出 .ics 日历")
    args = ap.parse_args()

    s = get_session(args)
    tt = parse_timetable(get(s, KB_PATH))

    week1 = None
    try:
        week1 = parse_week1(get(s, WEEKS_PATH))
    except Exception as e:                             # noqa: BLE001
        print(f"（拿教学周历失败，跳过日期换算: {e}）", file=sys.stderr)

    print(render_text(tt, args.week, week1))

    if args.json:
        with open(args.json, "w", encoding="utf-8") as f:
            json.dump({"week1Monday": week1.isoformat() if week1 else None, **tt},
                      f, ensure_ascii=False, indent=2)
        print(f"\n已导出 {args.json}")

    if args.ics:
        if not week1:
            sys.exit("没有教学周历日期，导不出 .ics")
        with open(args.ics, "w", encoding="utf-8") as f:
            f.write(to_ics(tt, week1))
        print(f"已导出 {args.ics}")


if __name__ == "__main__":
    main()
