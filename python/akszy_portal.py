#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
教务系统扩展功能：查课表（教师/班级）、教学周历
==============================================

数据来源（正方 jsxsd，登录后直接 POST 即可，不用点菜单）:

    教师课表   POST /jsxsd/kbcx/kbxx_teacher_ifr   {xnxqid, skjs}
    班级课表   POST /jsxsd/kbcx/kbxx_xzb_ifr       {xnxqh, skbj}
    教学周历   GET  /jsxsd/jxzl/jxzl_query

那两张课表页是"全校总表"（652 位老师 / 311 个班，单次 3MB），但**服务端支持按名字过滤**：
带上 skjs / skbj 就只回一到两行，所以按人查很轻。

返回结构统一成:

    {"days": [...], "periods": [{"name":"一二节","code":"0102"}],
     "courses": [{"day":1, "periodIndex":0, "name":..., "classes":...,
                  "teacher":..., "weeks":..., "room":...}],
     "title": "张老师"}

这样 GUI 的周视图可以直接复用「我的课表」那套渲染。
"""

from __future__ import annotations

import datetime as dt
import re
import sys

import akszy_login as core

TEACHER_PATH = "/jsxsd/kbcx/kbxx_teacher_ifr"
CLASS_PATH = "/jsxsd/kbcx/kbxx_xzb_ifr"
TEACHER_PAGE = "/jsxsd/kbcx/kbxx_teacher"
CLASS_PAGE = "/jsxsd/kbcx/kbxx_xzb"
WEEKS_PATH = "/jsxsd/jxzl/jxzl_query"

DAYS = ["星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"]
PERIOD_NAMES = ["一二节", "三四节", "五六节", "七八节", "九十节"]


# --------------------------------------------------------------------------- #
# 底层
# --------------------------------------------------------------------------- #
def post(s: "core.requests.Session", path: str, data: dict) -> str:
    r = s.post(core.JWGL + path, data=data, timeout=60)
    r.raise_for_status()
    return r.text


def get(s: "core.requests.Session", path: str) -> str:
    r = s.get(core.JWGL + path, timeout=60)
    r.raise_for_status()
    return r.text


def semesters(page_html: str, name: str = "xnxqid") -> list[tuple[str, str]]:
    """从页面里抠出学年学期下拉的 (value, 显示文本)。"""
    m = re.search(r'<select[^>]*name="' + name + r'"[^>]*>(.*?)</select>', page_html, re.S)
    if not m:
        return []
    out = []
    for v, t in re.findall(r'<option[^>]*value="([^"]*)"[^>]*>([^<]*)', m.group(1)):
        t = t.strip()
        if v and t and "请选择" not in t:
            out.append((v, t))
    return out


# --------------------------------------------------------------------------- #
# 课表解析
# --------------------------------------------------------------------------- #
def _clean(html: str) -> str:
    t = re.sub(r"<br\s*/?>", "\n", html, flags=re.I)
    t = re.sub(r"<[^>]+>", "", t)
    t = t.replace("&nbsp;", " ").replace("&amp;", "&")
    return t


def _cell_courses(td: str) -> list[dict]:
    """一个格子里可能有多门课（多个 kbcontent1 div）。

    行序固定为:  课程名+班级 / 教师 / (周次) / 教室
    所以按位置取，别用正则猜——有的老师名字里带 "·" 或 "."，猜会错位。
    """
    divs = re.findall(r'<div[^>]*class="kbcontent1"[^>]*>(.*?)</div>', td, re.S)
    if not divs:
        raw = _clean(td).strip()
        return [{"name": raw, "weeks": "", "room": "", "classes": "", "teacher": ""}] if raw else []

    out = []
    for div in divs:
        lines = [ln.strip() for ln in _clean(div).split("\n") if ln.strip()]
        if not lines:
            continue
        wi = next((i for i, ln in enumerate(lines)
                   if re.fullmatch(r"[（(][^）)]*[）)]", ln)), -1)
        course = {
            "name": lines[0],
            "teacher": lines[1] if wi > 1 else "",
            "weeks": lines[wi].strip("（）() ") if wi >= 0 else "",
            "room": lines[wi + 1] if wi >= 0 and len(lines) > wi + 1 else "",
            "classes": "",
        }
        if course["name"]:
            out.append(course)
    return out


def parse_schedule_table(html: str) -> dict:
    i = html.find('id="kbtable"')
    if i < 0:
        raise RuntimeError("页面里没有 kbtable")
    end = html.find("</table>", i)
    if end < 0:
        raise RuntimeError("kbtable 缺少闭合 </table> 标签")
    seg = html[i:end + 8]

    rows = re.findall(r"<tr[^>]*>(.*?)</tr>", seg, re.S)
    if not rows:
        raise RuntimeError("表格是空的")

    days = [re.sub(r"<[^>]+>", "", d).strip()
            for d in re.findall(r'<th[^>]*colspan="5"[^>]*>(.*?)</th>', seg, re.S)] or DAYS

    periods = []
    for code in re.findall(r"<td[^>]*>\s*(\d{4})\s*</td>", seg):
        if len(periods) < 5:
            periods.append({"name": PERIOD_NAMES[len(periods)], "code": code})
    if not periods:
        periods = [{"name": n, "code": c} for n, c in
                   zip(PERIOD_NAMES, ["0102", "0304", "0506", "0708", "0910"])]

    courses = []
    title = ""
    for row in rows[2:]:
        tds = re.findall(r"<td[^>]*>(.*?)</td>", row, re.S)
        if len(tds) < 2:
            continue
        head = _clean(tds[0]).strip()
        if head and not title:
            title = head
        for idx, td in enumerate(tds[1:1 + 5 * len(days)]):
            d, p = divmod(idx, 5)
            for c in _cell_courses(td):
                courses.append({"day": d + 1, "periodIndex": p, **c, "rowName": head})

    return {"days": days, "periods": periods, "courses": courses, "title": title}


def fetch_teacher_schedule(s, xnxqh: str, name: str) -> dict:
    return parse_schedule_table(post(s, TEACHER_PATH, {"xnxqid": xnxqh, "skjs": name}))


def fetch_class_schedule(s, xnxqh: str, name: str) -> dict:
    return parse_schedule_table(post(s, CLASS_PATH, {"xnxqh": xnxqh, "skbj": name}))


# --------------------------------------------------------------------------- #
# 教学周历
# --------------------------------------------------------------------------- #
def parse_week_calendar(html: str) -> dict:
    term = ""
    flat = html.replace("&nbsp;", " ").replace("\xa0", " ")
    m = re.search(r"(\d{4}-\d{4})\s*学年\s*第\s*(\d)\s*学期", flat)
    if m:
        term = f"{m.group(1)} 学年 第 {m.group(2)} 学期"

    weeks = []
    for row in re.findall(r"<tr[^>]*>(.*?)</tr>", html, re.S):
        # 日期藏在 <td title='2026年08月31'> 的属性里，不在正文
        dates: list[dt.date | str] = []
        for y, mo, d in re.findall(r"title='(\d{4})年(\d{1,2})月(\d{1,2})'", row):
            dates.append(dt.date(int(y), int(mo), int(d)))
        if len(dates) < 7:
            continue
        num = re.search(r"<td[^>]*>\s*(\d{1,2})\s*</td>", row)
        if not num:
            continue
        note = re.search(r"<textarea[^>]*>(.*?)</textarea>", row, re.S)
        weeks.append({
            "week": int(num.group(1)),
            "dates": dates[:7],
            "note": re.sub(r"<[^>]+>", "", note.group(1)).strip() if note else "",
        })

    return {"term": term, "weeks": weeks}


def fetch_week_calendar(s) -> dict:
    return parse_week_calendar(get(s, WEEKS_PATH))


# --------------------------------------------------------------------------- #
# 小工具
# --------------------------------------------------------------------------- #
def current_week(cal: dict) -> int | None:
    """按周历里包含今天的行反推当前周。"""
    today = dt.date.today()
    for w in cal.get("weeks", []):
        if any(isinstance(d, dt.date) and d == today for d in w["dates"]):
            return w["week"]
    return None


if __name__ == "__main__":  # 离线自测: python3 akszy_portal.py <文件>
    if len(sys.argv) > 2:
        html = open(sys.argv[2], encoding="utf-8", errors="replace").read()
        data = (parse_week_calendar if sys.argv[1] == "weeks"
                else parse_schedule_table)(html)
        if sys.argv[1] == "weeks":
            print(data["term"])
            for w in data["weeks"][:4]:
                print(w["week"], [str(d) for d in w["dates"]])
        else:
            print(data["title"], len(data["courses"]), "门")
            for c in data["courses"][:6]:
                print(c)


# --------------------------------------------------------------------------- #
# 通用列表查询（成绩 / 考务 / 评价 / 消息 / 工作量 都是同一套：POST 后返回一张表）
# --------------------------------------------------------------------------- #
def _cell_text(html: str) -> str:
    t = re.sub(r"<br\s*/?>", " ", html, flags=re.I)
    t = re.sub(r"<[^>]+>", "", t)
    return t.replace("&nbsp;", " ").replace("&amp;", "&").strip()


def parse_list(html: str) -> dict:
    """从页面里抠出那张主表：表头 + 行 + 是否「未查询到数据」。"""
    best = None
    for tm in re.findall(r"<table[\s\S]*?</table>", html):
        heads = [_cell_text(h) for h in re.findall(r"<th[^>]*>([\s\S]*?)</th>", tm)]
        if len(heads) < 2:
            continue
        rows, empty = [], False
        for r in re.findall(r"<tr[^>]*>([\s\S]*?)</tr>", tm):
            cells = [_cell_text(c) for c in re.findall(r"<td[^>]*>([\s\S]*?)</td>", r)]
            if not cells:
                continue
            if len(cells) == 1 and ("未查询到数据" in cells[0] or "无数据" in cells[0]):
                empty = True
                continue
            rows.append(cells)
        if best is None or len(heads) > len(best["headers"]):
            best = {"headers": heads, "rows": rows, "empty": empty}
    return best or {"headers": [], "rows": [], "empty": True}


def fetch_list(s, path: str, data: dict | None = None, method: str = "POST") -> dict:
    url = core.JWGL + path
    if method.upper() == "POST":
        r = s.post(url, data=data or {}, timeout=40)
    else:
        r = s.get(url, params=data or {}, timeout=40)
    r.raise_for_status()
    return parse_list(r.text)


def fetch_attendance(s, xnxq: str, zc: str, xq: str = "") -> list[dict]:
    """考勤是 JSON 接口，返回每条考勤记录。"""
    r = s.post(core.JWGL + "/jsxsd/kqgl/cxKqjl.do",
               data={"xnxq": xnxq, "zc": zc, "xq": xq, "kcmc": "", "xmxh": ""}, timeout=40)
    r.raise_for_status()
    try:
        return r.json() or []
    except ValueError:
        return []


def fetch_profile(s) -> dict:
    """个人信息页是表单，把 name=value 抠出来做只读展示。"""
    html = get(s, "/jsxsd/grsz/grsz_xggrxx.do")
    out = {}
    for name, value in re.findall(r'<input[^>]*name="([^"]+)"[^>]*value="([^"]*)"', html):
        if value and name != "pageSize":
            out[name] = value.strip()
    labels = {"account": "登录帐号", "realName": "姓名", "pageSize": "每页条数",
              "zjftxt": "总积分", "kyjftxt": "可用积分"}
    # 页面上没填值的积分字段，从正文里捞
    flat = re.sub(r"<[^>]+>", " ", html).replace("&nbsp;", " ")
    for key, label in (("zjftxt", "总积分"), ("kyjftxt", "可用积分")):
        m = re.search(label + r"\s*[:：]\s*([0-9.]+)", flat)
        if m and key not in out:
            out[key] = m.group(1)
    return {labels.get(k, k): v for k, v in out.items()}


# --------------------------------------------------------------------------- #
# 菜单：把后台整个功能树扒下来，给「全部功能」页用
# --------------------------------------------------------------------------- #
def parse_menu(html: str) -> list[tuple[str, list[tuple[str, str]]]]:
    """解析左侧菜单：[(分组名, [(功能名, url), …]), …]

    结构是 <li class="treeview"><a><span>组名</span></a>
                <ul class="treeview-menu">
                  <li data-url="/xxx"><a><i></i>功能名</a></li>
    """
    if "sidebar-menu" in html:
        html = html[html.find("sidebar-menu"):]

    out: list[tuple[str, list[tuple[str, str]]]] = []
    for chunk in re.split(r'<li class="treeview[^"]*"[^>]*>', html)[1:]:
        gm = re.search(r"<span>([^<]+)</span>", chunk)
        group = gm.group(1).strip() if gm else "其它"
        items: list[tuple[str, str]] = []
        for m in re.finditer(r'data-url="([^"]+)"[^>]*>([\s\S]*?)</a>', chunk):
            url, inner = m.group(1), m.group(2)
            label = re.sub(r"<[^>]+>", "", inner).replace("&nbsp;", " ").strip()
            if label and url:
                items.append((label, url))
        if items:
            out.append((group, items))
    return out


def fetch_menu(s) -> list[tuple[str, list[tuple[str, str]]]]:
    return parse_menu(get(s, "/jsxsd/"))


def fetch_page(s, path: str) -> dict:
    """抓一个功能页，能出表就出表，出不了就告诉调用方它是个表单。"""
    if path.startswith("http"):
        url = path
    elif path.startswith("/jsxsd"):
        url = core.JWGL + path
    else:
        url = core.JWGL + "/jsxsd" + path      # 菜单里的 data-url 不带 /jsxsd 前缀
    r = s.get(url, timeout=40)
    html = r.text
    data = parse_list(html)
    is_form = bool(re.search(r"<input[^>]*type=\"(text|password|file)\"|<select|<textarea", html))
    return {
        "html": html,
        "status": r.status_code,
        "headers": data["headers"],
        "rows": data["rows"],
        "empty": data["empty"],
        "is_form": is_form and len(data["headers"]) < 3,
        "url": url,
    }


# --------------------------------------------------------------------------- #
# 通用表单引擎：把网页 form 解析成「原生控件描述」，由 GUI 渲染成真控件
# --------------------------------------------------------------------------- #
_CTRL = re.compile(r"<(input|select|textarea|button)\b([^>]*)>", re.I)


def _attr(attrs: str, name: str) -> str:
    esc = re.escape(name)
    m = re.search(rf"(?<![\w-]){esc}\s*=\s*\"([^\"]*)\"", attrs, re.I) or \
        re.search(rf"(?<![\w-]){esc}\s*=\s*'([^']*)'", attrs, re.I) or \
        re.search(rf"(?<![\w-]){esc}\s*=\s*([^\s>]+)", attrs, re.I)
    return m.group(1) if m else ""


def _label_before(body: str, pos: int) -> str:
    seg = body[max(0, pos - 160):pos]
    if ">" in seg:
        seg = seg[seg.rfind(">") + 1:]
    t = re.sub(r"<[^>]+>", "", seg).replace("&nbsp;", " ").strip()
    t = re.sub(r"^[\s:：*]+", "", t)
    return t[-14:]


def _js_targets(html: str) -> list[str]:
    """从内联 JS 里找提交地址：url:"/jsxsd/xxx" / form.action="/jsxsd/xxx" """
    out = []
    for m in re.finditer(r'(?:url|action)\s*[:=]\s*["\'](/jsxsd/[^"\']+)["\']', html):
        u = m.group(1)
        if u not in out:
            out.append(u)
    return out


def parse_forms(html: str) -> list[dict]:
    """返回 [{"action","method","fields":[…],"submit","has_js","js_target"}]"""
    forms: list[dict] = []
    js_targets = _js_targets(html)
    for fm in re.finditer(r"<form\b([^>]*)>([\s\S]*?)</form>", html, re.I):
        attrs, body = fm.group(1), fm.group(2)
        fields: list[dict] = []
        submit_label = ""
        has_js = bool(re.search(r"onsubmit\s*=", attrs))

        for m in _CTRL.finditer(body):
            tag, at = m.group(1).lower(), m.group(2)
            name = _attr(at, "name")
            typ = (_attr(at, "type") or "").lower()
            if tag == "button" or typ in ("submit", "button"):
                submit_label = _attr(at, "value") or re.sub(r"<[^>]+>", "", at) or "提交"
                if "onclick" in at:
                    has_js = True
                continue
            if typ in ("reset", "image"):
                continue

            if tag == "select":
                end = body.find("</select>", m.end())
                seg = body[m.end():end if end > 0 else len(body)]
                opts = []
                for om in re.finditer(r"<option([^>]*)>([^<]*)", seg, re.I):
                    ov = _attr(om.group(1), "value")
                    ol = om.group(2).replace("&nbsp;", " ").strip()
                    opts.append([ov if ov != "" else ol, ol])
                fields.append({"name": name, "type": "select", "label": _label_before(body, m.start()),
                               "value": (_attr(at, "value") or (opts[0][0] if opts else "")),
                               "options": opts, "hidden": False})
                continue

            if tag == "textarea":
                end = body.find("</textarea>", m.end())
                txt = body[m.end():end if end > 0 else len(body)]
                fields.append({"name": name, "type": "textarea", "label": _label_before(body, m.start()),
                               "value": re.sub(r"<[^>]+>", "", txt).strip(),
                               "options": [], "hidden": False})
                continue

            if not name:
                continue
            value = _attr(at, "value")
            if typ in ("hidden",):
                # 隐藏字段保留下来，提交时原样带回
                fields.append({"name": name, "type": "hidden", "label": "", "value": value,
                               "options": [], "hidden": True})
                continue
            fields.append({"name": name, "type": typ or "text",
                           "label": _label_before(body, m.start()) or name,
                           "value": value, "options": [],
                           "hidden": False,
                           "checked": "checked" in at.lower()})

        if not fields:
            continue
        action = _attr(attrs, "action")
        # action 为空但 JS 里写死了提交地址（修改密码就是这样）→ 用 JS 的目标
        js_target = ""
        if not action and js_targets:
            js_target = js_targets[0]
        forms.append({
            "action": action,
            "js_target": js_target,
            "method": (_attr(attrs, "method") or "post").lower(),
            "enctype": _attr(attrs, "enctype"),
            "fields": fields,
            "submit": submit_label or "提交",
            "has_js": has_js,
        })
    return forms


def submit_form(s, action: str, data: dict, method: str = "post",
                base: str = "", files: dict | None = None) -> str:
    if not action:
        raise ValueError("表单没有 action")
    from urllib.parse import urljoin
    if action.startswith("http"):
        url = action
    elif action.startswith("/"):
        url = core.JWGL + action
    else:
        url = urljoin(base or (core.JWGL + "/jsxsd/"), action)
    if method == "get":
        r = s.get(url, params=data, timeout=60)
    elif files:
        r = s.post(url, data=data, files=files, timeout=120)
    else:
        r = s.post(url, data=data, timeout=60)
    r.raise_for_status()
    return r.text


def parse_links(html: str, limit: int = 24) -> list[tuple[str, str]]:
    """页面上的可点链接（用于原生跳转）。只留站内的。"""
    out, seen = [], set()
    for m in re.finditer(r'<a\b([^>]*)>([\s\S]*?)</a>', html, re.I):
        href = _attr(m.group(1), "href")
        text = re.sub(r"<[^>]+>", "", m.group(2)).replace("&nbsp;", " ").strip()
        if not href or href.startswith(("javascript:", "#", "mailto:")) or not text:
            continue
        if href.startswith("/"):
            href = "/jsxsd" + href if not href.startswith("/jsxsd") else href
        if not href.startswith("/jsxsd"):
            continue
        if href in seen:
            continue
        seen.add(href)
        out.append((text[:24], href))
        if len(out) >= limit:
            break
    return out
