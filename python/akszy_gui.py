#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
阿克苏职院 · 教务助手（macOS 桌面端）
=====================================
纯 Python + Tkinter，不依赖 Xcode。

    pip3 install -r requirements.txt
    python3 akszy_gui.py

结构
----
    左导航（可扩展）            右内容区
    ┌──────────┐   ┌──────────────────────────────┐
    │ 阿克苏教务 │   │  登录页 / 课表页 / 以后加的页  │
    │ 登录      │   │                              │
    │ 我的课表   │   │                              │
    │ ● 已登录   │   └──────────────────────────────┘
    └──────────┘

**加新功能只要三步**：
    1. 写一个 Page 子类（照 LoginPage / TimetablePage 的写法）
    2. 在文件末尾 PAGES 里加一行
    3. 需要后台请求就调 self.app.run_bg(函数, 成功回调, 失败回调)
导航项和状态栏会自动出现，不用改别处。

线程模型：Tkinter 不是线程安全的，所有网络请求都在后台线程，
结果只往 queue 里塞，主线程 _pump 每 60ms 取一次。
"""

from __future__ import annotations

import datetime as dt
import io
import re
import json
import os
import queue
import threading
import tkinter as tk
import tkinter.font as tkfont
import webbrowser
from tkinter import filedialog, messagebox, ttk

from PIL import Image, ImageDraw, ImageFilter, ImageTk

import akszy_kb as kb
import akszy_login as core
import akszy_portal as portal

COOKIE_DIR = os.path.expanduser("~/Library/Application Support/AkszyJW")
COOKIE_PATH = os.path.join(COOKIE_DIR, "cookies.json")
os.makedirs(COOKIE_DIR, mode=0o700, exist_ok=True)
_legacy_cookie = os.path.expanduser("~/akszy_cookies.json")
if os.path.exists(_legacy_cookie):
    if not os.path.exists(COOKIE_PATH):
        os.replace(_legacy_cookie, COOKIE_PATH)
        os.chmod(COOKIE_PATH, 0o600)
    else:
        os.remove(_legacy_cookie)

# ---------------------------------------------------------------- 配色/字体（液态玻璃）
SIDE_FILL = (246, 247, 251)        # 侧栏玻璃底色
CARD_FILL = (252, 252, 254)        # 内容玻璃底色
GLASS_ALPHA = 244                  # 玻璃不透明度（越低越透，超过 250 就看不出壁纸了）

BG = "#FAFAFC"                     # 页面背景（要和 CARD_FILL 接近，否则边缘会有色差）
SIDEBAR = "#F6F7FB"
SIDEBAR_HOVER = "#E8ECF4"
SIDEBAR_ACTIVE = "#0A84FF"
SIDEBAR_FG = "#2C2C2E"
SIDEBAR_DIM = "#8A8F98"
CARD = "#FFFFFF"
BORDER = "#E3E6EC"
TEXT = "#1D1D1F"
MUTED = "#6E6E73"
ACCENT = "#0A84FF"
OK = "#28A745"
BAD = "#FF3B30"
SEP = "#EAEDF3"

F_TITLE = ("PingFang SC", 22, "bold")
F_BODY = ("PingFang SC", 13)
F_SMALL = ("PingFang SC", 11)
F_TINY = ("PingFang SC", 10)

# 旧名字保留，避免大改
SIDEBAR_OLD = SIDEBAR

# 课程配色（浅色玻璃风格下用低饱和色块，文字用深色）
COURSE_COLORS = [
    ("#DCEBFB", "#1B4F8A"), ("#DCF3E4", "#14603A"), ("#FBE2E2", "#8A2020"),
    ("#FDF0D5", "#7A4A10"), ("#EBE4FB", "#43208F"), ("#D8F3F0", "#0F5A54"),
    ("#FBE4EF", "#8A1F51"), ("#E4E9FB", "#25307F"), ("#FDE8DA", "#7A3512"),
]

CAPTCHA_ZOOM = 2          # 118x40 -> 236x80


def course_color(name: str) -> tuple[str, str]:
    return COURSE_COLORS[sum(map(ord, name)) % len(COURSE_COLORS)]


# ---------------------------------------------------------------- 玻璃主题
def make_wallpaper(w: int, h: int) -> Image.Image:
    """macOS 那种模糊壁纸：竖向渐变 + 三团大色斑模糊。"""
    w, h = max(w, 32), max(h, 32)
    grad = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(grad)
    top, bot = (223, 232, 246), (247, 240, 238)
    for y in range(h):
        t = y / max(1, h - 1)
        d.line([(0, y), (w, y)],
               fill=tuple(int(a + (b - a) * t) for a, b in zip(top, bot)))
    layer = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    ld.ellipse([-w * .35, -h * .40, w * .60, h * .58], fill=(110, 165, 255, 130))
    ld.ellipse([w * .45, h * .30, w * 1.20, h * 1.15], fill=(255, 145, 190, 95))
    ld.ellipse([w * .05, h * .62, w * .75, h * 1.25], fill=(130, 225, 195, 85))
    layer = layer.filter(ImageFilter.GaussianBlur(radius=max(48, w // 16)))
    return Image.alpha_composite(grad.convert("RGBA"), layer)


def make_panel(w: int, h: int, radius: int, fill: tuple, alpha: int,
               shadow: int = 16) -> Image.Image:
    """圆角玻璃板 + 外阴影 + 1px 高光描边。"""
    w, h = max(w, 8), max(h, 8)
    pad = shadow * 2
    canvas = Image.new("RGBA", (w + pad * 2, h + pad * 2), (0, 0, 0, 0))

    sh = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rounded_rectangle(
        [pad, pad + 4, pad + w, pad + h + 4], radius, fill=(20, 30, 50, 46))
    sh = sh.filter(ImageFilter.GaussianBlur(shadow * 0.75))
    canvas = Image.alpha_composite(canvas, sh)

    body = Image.new("RGBA", canvas.size, (0, 0, 0, 0))
    bd = ImageDraw.Draw(body)
    bd.rounded_rectangle([pad, pad, pad + w, pad + h], radius, fill=fill + (alpha,))
    bd.rounded_rectangle([pad, pad, pad + w, pad + h], radius,
                         outline=(255, 255, 255, 230), width=1)
    return Image.alpha_composite(canvas, body)


def _round_rect(cv: tk.Canvas, x1, y1, x2, y2, r, **kw):
    """Canvas 上画圆角矩形（用多边形 + 平滑）。"""
    pts = [x1 + r, y1, x2 - r, y1, x2, y1, x2, y1 + r,
           x2, y2 - r, x2, y2, x2 - r, y2, x1 + r, y2,
           x1, y2, x1, y2 - r, x1, y1 + r, x1, y1]
    return cv.create_polygon(pts, smooth=True, **kw)


class GlassButton(tk.Canvas):
    """胶囊按钮：白玻璃底 / 蓝底主按钮，带 hover 与按下反馈。"""

    def __init__(self, master, text: str, command=None, primary: bool = False,
                 height: int = 30, pad: int = 16, radius: int = 15,
                 font=("PingFang SC", 12)):
        try:
            bg = master.cget("bg")
        except tk.TclError:
            bg = CARD
        self._wfont = tkfont.Font(family=font[0], size=font[1],
                                  weight="bold" if primary else "normal")
        width = self._wfont.measure(text) + pad * 2
        super().__init__(master, width=width, height=height, bg=bg,
                         highlightthickness=0, bd=0, cursor="hand2")
        self._text = text
        self._cmd = command
        self._primary = primary
        self._radius = radius
        self._h = height
        self._pad = pad
        self._enabled = True
        self._draw("normal")
        self.bind("<Button-1>", self._on_press)
        self.bind("<ButtonRelease-1>", self._on_release)
        self.bind("<Enter>", lambda _e: self._enabled and self._draw("hover"))
        self.bind("<Leave>", lambda _e: self._enabled and self._draw("normal"))

    def _draw(self, state: str) -> None:
        self.delete("all")
        w = int(self["width"])
        h = self._h
        if not self._enabled:
            fill, fg = ("#EDEFF3", "#AEB3BB") if not self._primary else ("#BFD8FF", "#FFFFFF")
        elif self._primary:
            fill = {"normal": "#0A84FF", "hover": "#2B93FF", "press": "#0069D9"}[state]
            fg = "#FFFFFF"
        else:
            fill = {"normal": "#FFFFFF", "hover": "#F2F4F8", "press": "#E6E9F0"}[state]
            fg = TEXT
        _round_rect(self, 1, 1, w - 1, h - 1, self._radius, fill=fill,
                    outline=("#FFFFFF" if not self._primary else "#0A84FF"), width=1)
        self.create_text(w // 2, h // 2, text=self._text, fill=fg, font=self._wfont)

    # tk.Button 的兼容接口
    def configure(self, **kw):                       # noqa: A003
        if "text" in kw:
            self._text = kw.pop("text")
            new_w = self._wfont.measure(self._text) + self._pad * 2
            self.configure(width=new_w)
            self._draw("normal")
        if "state" in kw:
            self._enabled = kw.pop("state") != "disabled"
            self._draw("normal")
        if kw:
            super().configure(**kw)

    config = configure

    def invoke(self) -> None:
        if self._enabled and self._cmd:
            self._cmd()

    def _on_press(self, _e) -> None:
        if self._enabled:
            self._draw("press")

    def _on_release(self, e) -> None:
        if not self._enabled:
            return
        inside = 0 <= e.x <= int(self["width"]) and 0 <= e.y <= self._h
        self._draw("hover" if inside else "normal")
        if inside:
            self.invoke()


# ---------------------------------------------------------------- 可滚动容器
class ScrollFrame(tk.Frame):
    """竖向滚动，内容不够高时自动隐藏滚动条。"""

    def __init__(self, master, bg: str = CARD):
        super().__init__(master, bg=bg, highlightbackground=BORDER, highlightthickness=1)
        self.canvas = tk.Canvas(self, bg=bg, highlightthickness=0, bd=0)
        self.bar = ttk.Scrollbar(self, orient="vertical", command=self.canvas.yview)
        self.canvas.configure(yscrollcommand=self._on_scroll)
        self.canvas.pack(side="left", fill="both", expand=True, padx=4, pady=4)

        self.inner = tk.Frame(self.canvas, bg=bg)
        self._win = self.canvas.create_window((0, 0), window=self.inner, anchor="nw")
        self.inner.bind("<Configure>", self._on_inner)
        self.canvas.bind("<Configure>", self._on_canvas)
        self.canvas.bind_all("<MouseWheel>", self._wheel)

    def _on_inner(self, _e=None) -> None:
        self.canvas.configure(scrollregion=self.canvas.bbox("all"))
        self.after_idle(self._sync_bar)

    def _on_canvas(self, event) -> None:
        self.canvas.itemconfigure(self._win, width=event.width)
        self.after_idle(self._sync_bar)

    def _sync_bar(self) -> None:
        """内容比画布高才显示滚动条（否则一根灰条白占地方）。"""
        need = self.inner.winfo_reqheight() > self.canvas.winfo_height() + 1
        if need and not self.bar.winfo_ismapped():
            self.bar.pack(side="right", fill="y")
            self.bar.lift()
        elif not need and self.bar.winfo_ismapped():
            self.bar.pack_forget()

    def _on_scroll(self, first, last) -> None:
        self.bar.set(first, last)
        self.after_idle(self._sync_bar)

    def _wheel(self, event) -> None:
        if not self.winfo_ismapped():
            return
        self.canvas.yview_scroll(-1 if event.delta > 0 else 1, "units")


# ---------------------------------------------------------------- 周视图网格
def short_room(room: str) -> str:
    """'厚溥实训机房五[01-02]节' -> '厚溥实训机房五'（节次行里已经有了）"""
    return re.sub(r"\[[^\]]*\]节?$", "", room).strip() or room


class ScheduleGrid(tk.Frame):
    """7 天 × N 节次的周视图。我的课表和查课表共用这一套。"""

    def __init__(self, master, days: list[str]):
        super().__init__(master, bg=CARD)
        self.days = days

    def render(self, periods: list[dict], courses: list[dict],
               week: int | None = None, one_room: str | None = None) -> None:
        for w in self.winfo_children():
            w.destroy()

        self.columnconfigure(0, weight=0)
        for c in range(1, len(self.days) + 1):
            self.columnconfigure(c, weight=1, uniform="day")
        self.rowconfigure(0, weight=0)
        for r in range(1, len(periods) + 1):
            self.rowconfigure(r, weight=1, minsize=88)

        for i, d in enumerate(self.days):
            tk.Label(self, text=d, bg=CARD, fg=MUTED,
                     font=("PingFang SC", 12, "bold")).grid(
                row=0, column=i + 1, sticky="nsew", pady=(0, 2))

        by_cell: dict[tuple[int, int], list[dict]] = {}
        for c in courses:
            by_cell.setdefault((c["periodIndex"], c["day"]), []).append(c)

        for r, p in enumerate(periods, 1):
            head = tk.Frame(self, bg=CARD)
            head.grid(row=r, column=0, sticky="nsew", padx=(0, 8))
            tk.Label(head, text=p.get("name", ""), bg=CARD, fg=TEXT,
                     font=("PingFang SC", 12, "bold")).pack(anchor="e")
            if p.get("time"):
                tk.Label(head, text=p["time"], bg=CARD, fg=MUTED,
                         font=("PingFang SC", 10)).pack(anchor="e")

            for d in range(len(self.days)):
                self._cell(r, d + 1, by_cell.get((r - 1, d + 1), []), week, one_room)

    # ------------------------------------------------------------------ #
    def _cell(self, row: int, col: int, courses: list[dict],
              week: int | None, one_room: str | None) -> None:
        cell = tk.Frame(self, bg=CARD, highlightbackground=BORDER, highlightthickness=1)
        cell.grid(row=row, column=col, sticky="nsew", padx=1, pady=1)
        if not courses:
            return

        # 同一格里教室/班级通常一样，抽出来只写一次，省一半高度
        rooms = {short_room(c["room"]) for c in courses if c.get("room")}
        extras = {(c.get("classes") or c.get("teacher") or "").split(":")[0]
                  for c in courses if (c.get("classes") or c.get("teacher"))}
        shared_room = rooms.pop() if len(rooms) == 1 else None
        shared_extra = extras.pop() if len(extras) == 1 else None

        for c in courses:
            active = week is None or week in kb.parse_weeks(c.get("weeks", ""))
            bg, fg = course_color(c["name"]) if active else ("#f9fafb", "#c9cdd4")
            box = tk.Frame(cell, bg=bg, padx=6, pady=3)
            box.pack(fill="both", expand=True, pady=1)

            meta = c.get("weeks", "")
            extra = (c.get("classes") or c.get("teacher") or "").split(":")[0]
            if extra and not shared_extra:
                meta += "  " + extra

            labels = []
            for text, size, weight in ((c["name"], 10, "bold"), (meta, 9, "normal")):
                lb = tk.Label(box, text=text, bg=bg, fg=fg,
                              font=("PingFang SC", size, weight),
                              justify="left", anchor="w", wraplength=110)
                lb.pack(fill="x")
                labels.append(lb)

            def _rewrap(event, ls=labels):
                w = max(60, event.width - 14)
                for lb in ls:
                    lb.configure(wraplength=w)
            box.bind("<Configure>", _rewrap)

        foot = []
        if shared_room and not one_room:
            foot.append(shared_room)
        if shared_extra:
            foot.append(shared_extra)
        if foot:
            tk.Label(cell, text=" · ".join(foot), bg=CARD, fg=MUTED,
                     font=("PingFang SC", 9), anchor="w",
                     wraplength=110, justify="left").pack(fill="x", padx=6, pady=(0, 3))


# ---------------------------------------------------------------- 共享状态
class State:
    def __init__(self) -> None:
        self.session = None
        self.username: str = ""
        self.tt: dict | None = None
        self.week1: dt.date | None = None
        self.semesters: list[tuple[str, str]] = []
        self.cur_sem: str = ""
        self.cur_week: int = 0
        self.sems_loading: bool = False
        self.menu: list[tuple[str, list[tuple[str, str]]]] = []
        self.menu_loading: bool = False


# ---------------------------------------------------------------- 主窗口
class App(tk.Tk):
    """左侧是可折叠的功能树（登录后从后台菜单生成），右侧是内容区。"""

    def __init__(self) -> None:
        super().__init__()
        self.title("阿克苏职院 · 教务助手")
        self.geometry("1240x880")
        self.minsize(1020, 660)
        self.configure(bg=BG)

        self.state = State()
        self.q: queue.Queue = queue.Queue()
        self.pages: dict[str, "Page"] = {}
        self.nav_rows: dict[str, tk.Label] = {}
        self.open_groups: set[int] = set()
        self.current = ""
        self._wall_img = None
        self._side_img = None
        self._cont_img = None
        self._last_size = (0, 0)
        self._resize_job = None

        self.canvas = tk.Canvas(self, bg=BG, highlightthickness=0, bd=0)
        self.canvas.pack(fill="both", expand=True)

        self._build_sidebar()
        self._build_content()
        self.bind("<Configure>", self._on_resize)
        self.after(60, self._pump)
        self.show("login")
        self._render_nav()
        self.after(120, self._redraw_shell)
        self.after(300, self._try_saved_cookie)

    # ------------------------------------------------------------ 侧栏
    def _build_sidebar(self) -> None:
        side = tk.Frame(self.canvas, bg=SIDEBAR)
        side.pack_propagate(False)
        self.side = side

        head = tk.Frame(side, bg=SIDEBAR)
        head.pack(fill="x", pady=(16, 10), padx=16)
        tk.Label(head, text="阿克苏教务", bg=SIDEBAR, fg=TEXT,
                 font=("PingFang SC", 16, "bold"), anchor="w").pack(fill="x")
        tk.Label(head, text="教师端 · 统一身份认证", bg=SIDEBAR, fg=SIDEBAR_DIM,
                 font=F_TINY, anchor="w").pack(fill="x", pady=(2, 0))

        box = tk.Frame(side, bg="#FFFFFF", highlightbackground=BORDER,
                       highlightthickness=1)
        box.pack(fill="x", padx=14, pady=(0, 8))
        self.nav_search = tk.Entry(box, bg="#FFFFFF", fg=TEXT, relief="flat",
                                   insertbackground=TEXT, font=("PingFang SC", 11),
                                   highlightthickness=0)
        self.nav_search.pack(fill="x", padx=8, pady=4)
        self.nav_search.bind("<KeyRelease>", lambda _e: self._render_nav())

        wrap = tk.Frame(side, bg=SIDEBAR)
        wrap.pack(fill="both", expand=True)
        self.nav_canvas = tk.Canvas(wrap, bg=SIDEBAR, highlightthickness=0, bd=0)
        self.nav_inner = tk.Frame(self.nav_canvas, bg=SIDEBAR)
        self._nav_win = self.nav_canvas.create_window((0, 0), window=self.nav_inner, anchor="nw")
        self.nav_inner.bind("<Configure>", lambda _e: self.nav_canvas.configure(
            scrollregion=self.nav_canvas.bbox("all")))
        self.nav_canvas.bind("<Configure>", lambda e: self.nav_canvas.itemconfigure(
            self._nav_win, width=e.width))
        self.nav_canvas.pack(side="left", fill="both", expand=True)
        self.nav_canvas.bind_all("<MouseWheel>", self._on_wheel)

        foot = tk.Frame(side, bg="#EEF0F5")
        foot.pack(fill="x", side="bottom")
        self.dot = tk.Label(foot, text="●", bg="#EEF0F5", fg=SIDEBAR_DIM,
                            font=("PingFang SC", 11))
        self.dot.pack(side="left", padx=(16, 4), pady=8)
        self.who = tk.Label(foot, text="未登录", bg="#EEF0F5", fg=SIDEBAR_DIM,
                            font=F_TINY, anchor="w")
        self.who.pack(side="left", pady=8)

    def _on_wheel(self, event) -> None:
        """滚轮：只滚鼠标所在的那个容器（侧栏或内容区）。"""
        w = self.winfo_containing(self.winfo_pointerx(), self.winfo_pointery())
        node = w
        while node is not None:
            if node is self.nav_canvas:
                self.nav_canvas.yview_scroll(-1 if event.delta > 0 else 1, "units")
                return
            node = getattr(node, "master", None)
        if hasattr(self.pages.get(self._page_key(self.current), None), "scroll"):
            sc = self.pages[self._page_key(self.current)].scroll
            sc.canvas.yview_scroll(-1 if event.delta > 0 else 1, "units")

    # ------------------------------------------------------------ 导航渲染
    def _render_nav(self) -> None:
        for w in self.nav_inner.winfo_children():
            w.destroy()
        self.nav_rows.clear()

        self._nav_leaf("login", "登 录", level=0)
        menu = self.state.menu
        if not menu:
            tk.Label(self.nav_inner, text="  登录后加载全部功能", bg=SIDEBAR,
                     fg=SIDEBAR_DIM, font=("PingFang SC", 10), anchor="w").pack(
                fill="x", padx=10, pady=(4, 0))
            return

        kw = self.nav_search.get().strip().lower()
        for gi, (group, items) in enumerate(menu):
            hit = [(l, u) for l, u in items if not kw or kw in l.lower() or kw in group.lower()]
            if not hit:
                continue
            expanded = bool(kw) or gi in self.open_groups
            self._nav_group(group, gi, len(hit), expanded, clickable=not kw)
            if expanded:
                for label, url in hit:
                    self._nav_leaf(self._key_for(url), label, level=2, url=url)

    def _nav_group(self, group: str, gi: int, count: int, expanded: bool,
                   clickable: bool = True) -> None:
        row = tk.Label(self.nav_inner, text=f"{'▾' if expanded else '▸'} {group}",
                       bg=SIDEBAR, fg="#9aa3b2", font=("PingFang SC", 11, "bold"),
                       anchor="w", padx=10, pady=3)
        row.pack(fill="x", pady=(3, 0))
        if clickable:
            def toggle(_e=None, i=gi):
                if i in self.open_groups:
                    self.open_groups.discard(i)
                else:
                    self.open_groups = {i}          # 手风琴，一次只开一组
                self._render_nav()
            row.bind("<Button-1>", toggle)

    def _nav_leaf(self, key: str, label: str, level: int = 0, url: str = "") -> None:
        active = key == self.current
        row = tk.Label(self.nav_inner, text=label, bg=ACCENT if active else SIDEBAR,
                       fg="#ffffff" if active else SIDEBAR_FG,
                       font=("PingFang SC", 11), anchor="w",
                       padx=14 + 10 * level, pady=3)
        row.pack(fill="x", pady=0)
        row.bind("<Button-1>", lambda _e, k=key: self.show(k))
        row.bind("<Enter>", lambda _e, w=row, k=key: (
            w.configure(bg=SIDEBAR_HOVER) if k != self.current else None))
        row.bind("<Leave>", lambda _e, w=row, k=key: (
            w.configure(bg=SIDEBAR if k != self.current else ACCENT)))
        self.nav_rows[key] = row

    @staticmethod
    def _key_for(url: str) -> str:
        return NATIVE_BY_URL.get(url) or ("menu:" + url)

    # ------------------------------------------------------------ 内容区
    def _build_content(self) -> None:
        self.content = tk.Frame(self.canvas, bg=BG)
        self.content.pack_propagate(False)

        for key, cls in NATIVE_PAGES:
            page = cls(self.content, self)
            page.place(x=0, y=0, relwidth=1, relheight=1)
            page.lower()
            self.pages[key] = page

        self.pages["generic"] = GenericPage(self.content, self)
        self.pages["generic"].place(x=0, y=0, relwidth=1, relheight=1)
        self.pages["generic"].lower()

    # ------------------------------------------------------------ 玻璃外壳
    def _on_resize(self, event) -> None:
        if event.widget is not self:
            return
        if self._resize_job:
            self.after_cancel(self._resize_job)
        self._resize_job = self.after(90, self._redraw_shell)

    def _redraw_shell(self) -> None:
        self._resize_job = None
        w = self.canvas.winfo_width()
        h = self.canvas.winfo_height()
        if w < 200 or h < 200 or (w, h) == self._last_size:
            return
        self._last_size = (w, h)

        M, GAP, SIDE_W, R = 12, 10, 238, 18

        wall = make_wallpaper(w, h)
        self._wall_img = ImageTk.PhotoImage(wall)
        self.canvas.delete("wall")
        self.canvas.create_image(0, 0, image=self._wall_img, anchor="nw", tags="wall")

        sh = 16
        side_rect = (M, M, M + SIDE_W, h - M)
        cont_rect = (side_rect[2] + GAP, M, w - M, h - M)

        sp = make_panel(side_rect[2] - side_rect[0], side_rect[3] - side_rect[1], R,
                        SIDE_FILL, GLASS_ALPHA, sh)
        self._side_img = ImageTk.PhotoImage(sp)
        self.canvas.create_image(side_rect[0] - sh, side_rect[1] - sh,
                                 image=self._side_img, anchor="nw", tags="wall")

        cp = make_panel(cont_rect[2] - cont_rect[0], cont_rect[3] - cont_rect[1], R,
                        CARD_FILL, GLASS_ALPHA, sh)
        self._cont_img = ImageTk.PhotoImage(cp)
        self.canvas.create_image(cont_rect[0] - sh, cont_rect[1] - sh,
                                 image=self._cont_img, anchor="nw", tags="wall")

        inset = R - 6
        self.side.place(x=side_rect[0] + inset, y=side_rect[1] + inset,
                        width=side_rect[2] - side_rect[0] - inset * 2,
                        height=side_rect[3] - side_rect[1] - inset * 2)
        self.content.place(x=cont_rect[0] + inset, y=cont_rect[1] + inset,
                           width=cont_rect[2] - cont_rect[0] - inset * 2,
                           height=cont_rect[3] - cont_rect[1] - inset * 2)
        self.canvas.tag_lower("wall")

    @staticmethod
    def _page_key(key: str) -> str:
        return "generic" if key.startswith("menu:") else key.split("@")[0]

    def show(self, key: str) -> None:
        page_key = self._page_key(key)
        if page_key not in self.pages:
            return

        self._reveal(key)
        self.current = key
        self._highlight(key)

        page = self.pages[page_key]
        page.lift()

        if key.startswith("menu:"):
            url = key[5:]
            label, group_name = url, ""
            for grp, items in self.state.menu:
                hit = next((l for l, u in items if u == url), None)
                if hit:
                    label, group_name = hit, grp
                    break
            page.subtitle.configure(text=group_name)
            page.open_item(url, label)
            return

        if key.startswith("lookup@"):
            mode = key.split("@", 1)[1]
            page.mode.current(0 if mode == "teacher" else 1)
        page.on_show()

    def _reveal(self, key: str) -> None:
        """展开当前页所在的分组，保证侧栏能看到并高亮它。"""
        if not self.state.menu:
            return
        target = key[5:] if key.startswith("menu:") else None
        if target is None:
            for url, k in NATIVE_BY_URL.items():
                if k == key or k.split("@")[0] == key.split("@")[0]:
                    target = url
                    break
        if not target:
            return
        for gi, (_g, items) in enumerate(self.state.menu):
            if any(u == target for _l, u in items):
                if self.open_groups != {gi}:
                    self.open_groups = {gi}
                    self._render_nav()
                return

    def _highlight(self, key: str) -> None:
        for k, row in self.nav_rows.items():
            row.configure(bg=ACCENT if k == key else SIDEBAR,
                          fg="#ffffff" if k == key else SIDEBAR_FG)

    # ------------------------------------------------------------ 状态栏
    def set_login(self, ok: bool, who: str = "") -> None:
        self.dot.configure(fg=OK if ok else SIDEBAR_DIM)
        self.who.configure(text=(who + " 已登录") if ok else "未登录",
                           fg=SIDEBAR_FG if ok else SIDEBAR_DIM)

    # ------------------------------------------------------------ 线程
    def run_bg(self, fn, on_ok=None, on_err=None) -> None:
        def work() -> None:
            try:
                self.q.put(("ok", fn(), on_ok))
            except Exception as e:                      # noqa: BLE001
                self.q.put(("err", e, on_err))

        threading.Thread(target=work, daemon=True).start()

    def _pump(self) -> None:
        while True:
            try:
                kind, payload, cb = self.q.get_nowait()
            except queue.Empty:
                break
            try:
                if cb:
                    cb(payload)
                elif kind == "err":
                    messagebox.showerror("出错", str(payload))
            except Exception as e:                      # noqa: BLE001
                print("回调出错:", e)
        self.after(60, self._pump)

    # ------------------------------------------------------------ 功能菜单
    def load_menu(self) -> None:
        st = self.state
        if st.menu or st.menu_loading or not st.session:
            return
        st.menu_loading = True

        def work():
            return portal.fetch_menu(st.session)

        def done(menu):
            st.menu = menu
            st.menu_loading = False
            self._render_nav()

        def fail(e):
            st.menu_loading = False
            self._render_nav()

        self.run_bg(work, done, fail)

    # ------------------------------------------------------------ 学期列表（各页共用）
    def semesters_async(self, cb) -> None:
        st = self.state
        if st.semesters:
            cb(st.semesters, st.cur_sem)
            return
        if st.sems_loading:
            self.after(150, lambda: self.semesters_async(cb))
            return
        if not st.session:
            return
        st.sems_loading = True

        def work():
            s = st.session
            sems = portal.semesters(portal.get(s, portal.TEACHER_PAGE), "xnxqh")
            try:
                cal = portal.fetch_week_calendar(s)
                term = cal.get("term", "")
                week = portal.current_week(cal) or 0
            except Exception:                           # noqa: BLE001
                term, week = "", 0
            return sems, term, week

        def done(res):
            sems, term, week = res
            cur = ""
            m = re.search(r"(\d{4}-\d{4})\s*学年\s*第\s*(\d)\s*学期", term)
            if m:
                cur = f"{m.group(1)}-{m.group(2)}"
            if not cur and sems:
                cur = sems[0][0]
            st.semesters, st.cur_sem, st.cur_week = sems, cur, week
            st.sems_loading = False
            cb(sems, cur)

        def fail(_e):
            st.sems_loading = False
            cb([], "")

        self.run_bg(work, done, fail)

    # ------------------------------------------------------------ 启动时续用 cookie
    def _try_saved_cookie(self) -> None:
        if not os.path.exists(COOKIE_PATH):
            return

        def work():
            s = core.load_cookies(COOKIE_PATH)
            return s if core.is_logged_in(s) else None

        def done(s):
            if s:
                self.state.session = s
                self.set_login(True, "")
                self.load_menu()
                self.after(400, lambda: self.show("kb"))

        self.run_bg(work, done)


# ---------------------------------------------------------------- 页面基类
class Page(tk.Frame):
    def __init__(self, master, app: App):
        super().__init__(master, bg=BG)
        self.app = app
        self.build()

    def build(self) -> None: ...
    def on_show(self) -> None: ...

    # -------------------------------------------------- 统一样式（所有页面共用）
    def header(self, title: str, subtitle: str = "") -> tk.Frame:
        """页面顶栏：左标题 + 副标题，右边返回按钮容器。全站同一套间距。"""
        top = tk.Frame(self, bg=BG)
        top.pack(fill="x", padx=22, pady=(18, 8))
        left = tk.Frame(top, bg=BG)
        left.pack(side="left")
        self.title_label = tk.Label(left, text=title, bg=BG, fg=TEXT, font=F_TITLE)
        self.title_label.pack(side="left")
        self.subtitle = tk.Label(left, text=subtitle, bg=BG, fg=MUTED, font=F_SMALL)
        self.subtitle.pack(side="left", padx=12, pady=(10, 0))
        right = tk.Frame(top, bg=BG)
        right.pack(side="right")
        self.head_left, self.head_right = left, right
        return right

    def btn(self, parent: tk.Frame, text: str, cmd, primary: bool = False):
        b = GlassButton(parent, text, cmd, primary=primary, height=30, pad=14)
        b.pack(side="right", padx=(6, 0))
        return b

    def bar(self, pady=(0, 10)) -> tk.Frame:
        f = tk.Frame(self, bg=BG)
        f.pack(fill="x", padx=22, pady=pady)
        return f

    def hint_label(self, parent) -> tk.Label:
        lb = tk.Label(parent, text="", bg=CARD, fg=MUTED, font=F_BODY)
        lb.place(relx=0.5, rely=0.5, anchor="center")
        lb.place_forget()
        return lb


# ---------------------------------------------------------------- 登录页
class LoginPage(Page):
    def build(self) -> None:
        self.session = None
        self.execution = None
        self._img = None

        wrap = tk.Frame(self, bg=BG)
        wrap.place(relx=0.5, rely=0.5, anchor="center")

        card = tk.Frame(wrap, bg=CARD, highlightbackground="#E6E9F0", highlightthickness=1)
        card.pack()
        inner = tk.Frame(card, bg=CARD, padx=36, pady=26)
        inner.pack()

        tk.Label(inner, text="统一身份认证", bg=CARD, fg=TEXT, font=F_TITLE,
                 anchor="w").pack(fill="x")
        tk.Label(inner, text="sso.akszy.com · 教务系统", bg=CARD, fg=MUTED,
                 font=F_SMALL, anchor="w").pack(fill="x", pady=(2, 12))

        self.user = self._field(inner, "学号 / 工号")
        self.pwd = self._field(inner, "密码", show="•")

        tk.Label(inner, text="验证码", bg=CARD, fg=MUTED, font=F_SMALL,
                 anchor="w").pack(fill="x", pady=(10, 3))
        row = tk.Frame(inner, bg=CARD)
        row.pack(fill="x")
        self.code = ttk.Entry(row, width=11, font=F_BODY)
        self.code.pack(side="left")
        self.captcha = tk.Label(row, bg=CARD, cursor="hand2", text="加载中",
                                fg=MUTED, font=F_SMALL, width=20, height=3)
        self.captcha.pack(side="left", padx=(10, 6))
        self.captcha.bind("<Button-1>", lambda _e: self.refresh_captcha())
        tk.Label(row, text="点图换一张", bg=CARD, fg=MUTED, font=F_SMALL,
                 cursor="hand2").pack(side="left")
        self.captcha_tip = tk.Label(inner, text="", bg=CARD, fg=MUTED, font=F_SMALL,
                                    anchor="w")
        self.captcha_tip.pack(fill="x")

        self.remember = tk.BooleanVar(value=False)
        ttk.Checkbutton(inner, text="一周内免登录", variable=self.remember).pack(
            anchor="w", pady=(8, 12))

        btns = tk.Frame(inner, bg=CARD)
        btns.pack(fill="x")
        self.login_btn = GlassButton(btns, "登  录", self.do_login, primary=True,
                                     height=38, pad=30, radius=19,
                                     font=("PingFang SC", 13))
        self.login_btn.configure(width=150)
        self.login_btn.pack(side="left")
        tk.Button(btns, text="用本地 cookie", command=self.app._try_saved_cookie,
                  bg="#f3f4f6", fg=TEXT, relief="flat", font=F_SMALL,
                  padx=14, pady=8, cursor="hand2", highlightthickness=0).pack(
            side="left", padx=8)

        self.msg = tk.Label(inner, text="", bg=CARD, fg=MUTED, font=F_SMALL,
                            anchor="w", justify="left", wraplength=420, height=2)
        self.msg.pack(fill="x", pady=(12, 0))

        self.code.bind("<Return>", lambda _e: self.do_login())
        self.pwd.bind("<Return>", lambda _e: self.do_login())

    def _field(self, parent, label: str, show: str | None = None):
        tk.Label(parent, text=label, bg=CARD, fg=MUTED, font=F_SMALL,
                 anchor="w").pack(fill="x", pady=(8, 3))
        e = ttk.Entry(parent, width=42, font=F_BODY, show=show or "")
        e.pack(fill="x")
        return e

    # --------------------------------------------------------
    def on_show(self) -> None:
        if self._img is None:
            self.refresh_captcha()

    def refresh_captcha(self) -> None:
        self.captcha.configure(image="", text="加载中", width=20, height=3)
        self.captcha_tip.configure(text="")
        self.execution = None

        def work():
            s = core.new_session()
            execution = core.open_login_page(s, core.DEFAULT_SERVICE)
            with open(core.fetch_captcha(s), "rb") as f:
                data = f.read()
            return s, execution, data

        def done(res):
            s, execution, data = res
            self.session, self.execution = s, execution
            img = Image.open(io.BytesIO(data)).convert("RGB")
            img = img.resize((img.width * CAPTCHA_ZOOM, img.height * CAPTCHA_ZOOM),
                             Image.LANCZOS)
            self._img = ImageTk.PhotoImage(img)
            self.captcha.configure(image=self._img, text="", bg=CARD,
                                   width=img.width, height=img.height)
            self.captcha_tip.configure(
                text=f"会话 {str(s.cookies.get('SESSION', ''))[:8]}…  输错会自动换图")

        def fail(e):
            self.captcha.configure(image="", text="点我重试", width=20, height=3)
            self.captcha_tip.configure(text=f"验证码加载失败：{e}")

        self.app.run_bg(work, done, fail)

    def do_login(self) -> None:
        if not self.session or not self.execution:
            self.msg.configure(text="验证码还没加载好", fg=BAD)
            return
        user, pwd, code = self.user.get().strip(), self.pwd.get(), self.code.get().strip()
        if not (user and pwd and code):
            self.msg.configure(text="学号、密码、验证码都要填", fg=BAD)
            return

        self.login_btn.configure(state="disabled", text="登录中…")
        self.msg.configure(text="正在提交…", fg=MUTED)
        session, execution, remember = self.session, self.execution, self.remember.get()

        def work():
            return core.login(user, pwd, code, session=session,
                              execution=execution, remember=remember)

        def done(res):
            self.login_btn.configure(state="normal", text="登  录")
            if res.ok:
                core.save_cookies(res.session, COOKIE_PATH)
                self.app.state.session = res.session
                self.app.state.username = user
                self.app.state.tt = None
                self.app.set_login(True, user)
                self.msg.configure(text=f"登录成功 · 票据 {res.ticket}", fg=OK)
                self.app.load_menu()
                self.app.show("kb")
            else:
                self.msg.configure(text="登录失败：账号 / 密码 / 验证码有误", fg=BAD)
                self.code.delete(0, "end")
                self.refresh_captcha()

        def fail(e):
            self.login_btn.configure(state="normal", text="登  录")
            self.msg.configure(text=f"出错：{e}", fg=BAD)

        self.app.run_bg(work, done, fail)


# ---------------------------------------------------------------- 课表页
class TimetablePage(Page):
    def build(self) -> None:
        self._loaded = False
        self._one_room = None

        right = self.header("我的课表")
        self.term = tk.Label(self.head_left, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.term.pack(side="left", padx=12, pady=(10, 0))
        self.room_label = tk.Label(self.head_left, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.room_label.pack(side="left", pady=(10, 0))

        self.btn_ics = self.btn(right, "导出日历", self.export_ics)
        self.btn_json = self.btn(right, "导出 JSON", self.export_json)
        self.btn(right, "刷新", self.reload)

        bar = self.bar()
        tk.Label(bar, text="查看", bg=BG, fg=MUTED, font=F_SMALL).pack(side="left")
        self.week_box = ttk.Combobox(bar, state="readonly", width=10, font=F_SMALL)
        self.week_box.pack(side="left", padx=(6, 14))
        self.week_box.bind("<<ComboboxSelected>>", lambda _e: self._paint())
        self.summary = tk.Label(bar, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.summary.pack(side="left")

        self.body = tk.Frame(self, bg=BG)
        self.body.pack(fill="both", expand=True, padx=22, pady=(0, 18))
        self.scroll = ScrollFrame(self.body)
        self.scroll.pack(fill="both", expand=True)

        self.hint = tk.Label(self.body, text="请先在「登录」页登录", bg=CARD,
                             fg=MUTED, font=F_BODY)
        self.hint.place(relx=0.5, rely=0.5, anchor="center")

    def _btn(self, parent, text: str, cmd) -> tk.Button:
        b = self.btn(parent, text, cmd)
        b.configure(state="disabled")
        return b

    def _hint(self, text: str | None) -> None:
        if text is None:
            self.hint.place_forget()
        else:
            self.hint.configure(text=text)
            self.hint.place(relx=0.5, rely=0.5, anchor="center")

    # --------------------------------------------------------
    def on_show(self) -> None:
        if not self.app.state.session:
            self._hint("请先在「登录」页登录")
            return
        if not self._loaded:
            self.reload()

    def reload(self) -> None:
        s = self.app.state.session
        if not s:
            self._hint("请先在「登录」页登录")
            return

        self._hint("正在加载课表…")

        def work():
            tt = kb.parse_timetable(kb.get(s, kb.KB_PATH))
            try:
                week1 = kb.parse_week1(kb.get(s, kb.WEEKS_PATH))
            except Exception:                           # noqa: BLE001
                week1 = None
            return tt, week1

        def done(res):
            self.app.state.tt, self.app.state.week1 = res
            self._loaded = True
            self._fill_week_box()
            self._paint()
            state = "normal" if self.app.state.week1 else "disabled"
            self.btn_ics.configure(state=state)
            self.btn_json.configure(state="normal")

        def fail(e):
            self._hint(f"加载失败：{e}")

        self.app.run_bg(work, done, fail)

    def _fill_week_box(self) -> None:
        tt, week1 = self.app.state.tt, self.app.state.week1
        maxw = 18
        for c in tt["courses"]:
            ws = kb.parse_weeks(c["weeks"])
            if ws:
                maxw = max(maxw, max(ws))
        self.week_box.configure(
            values=["本学期"] + [f"第 {i} 周" for i in range(1, maxw + 1)])

        cur = max(1, (dt.date.today() - week1).days // 7 + 1) if week1 else 1
        cur = min(cur, maxw)
        self.week_box.current(cur)          # 索引 0 是"本学期"，所以索引 = 周次
        self.term.configure(text=f"第 1 周起 {week1.isoformat()} · 今天第 {cur} 周"
                            if week1 else "")

    # --------------------------------------------------------
    def _paint(self) -> None:
        self._hint(None)
        for w in self.scroll.inner.winfo_children():
            w.destroy()

        tt = self.app.state.tt
        if not tt:
            return

        sel = self.week_box.current()
        week = None if sel <= 0 else sel

        # 全部课在同一间教室时，教室提到标题栏只写一次，格子里不再重复
        rooms = {short_room(c["room"]) for c in tt["courses"] if c.get("room")}
        self._one_room = rooms.pop() if len(rooms) == 1 else None
        self.room_label.configure(
            text=f"   ·   教室 {self._one_room}" if self._one_room else "")

        grid = ScheduleGrid(self.scroll.inner, tt["days"])
        grid.pack(fill="both", expand=True)
        grid.render(tt["periods"], tt["courses"], week, self._one_room)

        shown = sum(1 for c in tt["courses"]
                    if week is None or week in kb.parse_weeks(c["weeks"]))
        if week:
            text = f"共 {len(tt['courses'])} 个排课，第 {week} 周上 {shown} 个"
            if shown < len(tt["courses"]):
                text += "   ·   灰掉的是本周不上"
        else:
            text = f"共 {len(tt['courses'])} 个排课   ·   全学期总览"
        self.summary.configure(text=text)

    # --------------------------------------------------------
    def export_json(self) -> None:
        tt, week1 = self.app.state.tt, self.app.state.week1
        if not tt:
            return
        path = filedialog.asksaveasfilename(
            title="导出课表 JSON", defaultextension=".json",
            initialfile="课表.json", filetypes=[("JSON", "*.json")])
        if not path:
            return
        with open(path, "w", encoding="utf-8") as f:
            json.dump({"week1Monday": week1.isoformat() if week1 else None, **tt},
                      f, ensure_ascii=False, indent=2)
        messagebox.showinfo("导出完成", path)

    def export_ics(self) -> None:
        tt, week1 = self.app.state.tt, self.app.state.week1
        if not tt or not week1:
            messagebox.showwarning("导不了", "没拿到教学周历，无法换算日期")
            return
        path = filedialog.asksaveasfilename(
            title="导出日历", defaultextension=".ics",
            initialfile="教师课表.ics", filetypes=[("日历", "*.ics")])
        if not path:
            return
        with open(path, "w", encoding="utf-8") as f:
            f.write(kb.to_ics(tt, week1))
        messagebox.showinfo("导出完成", path + "\n双击即可导入日历 App")


# ---------------------------------------------------------------- 查课表
class LookupPage(Page):
    """查任意教师 / 班级的课表。服务端支持按名字过滤，所以查询很轻。"""

    def build(self) -> None:
        self._semesters: list[tuple[str, str]] = []
        self._result: dict | None = None
        self._anim = None

        right = self.header("查课表")
        self.term = tk.Label(self.head_left, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.term.pack(side="left", padx=12, pady=(10, 0))

        bar = self.bar(pady=(0, 8))
        tk.Label(bar, text="类型", bg=BG, fg=MUTED, font=F_SMALL).pack(side="left")
        self.mode = ttk.Combobox(bar, state="readonly", width=5,
                                 values=["教师", "班级"], font=F_SMALL)
        self.mode.current(0)
        self.mode.pack(side="left", padx=(6, 12))
        self.mode.bind("<<ComboboxSelected>>", lambda _e: self._on_mode())

        self.name = ttk.Entry(bar, width=16, font=F_SMALL)
        self.name.pack(side="left")
        self.name.bind("<Return>", lambda _e: self.query())
        self.query_btn = tk.Button(bar, text="查 询", command=self.query,
                                   bg=ACCENT, fg="#ffffff", relief="flat",
                                   font=F_SMALL, padx=14, pady=4, cursor="hand2",
                                   highlightthickness=0)
        self.query_btn.pack(side="left", padx=8)

        tk.Label(bar, text="学期", bg=BG, fg=MUTED, font=F_SMALL).pack(side="left", padx=(16, 4))
        self.sem = ttk.Combobox(bar, state="readonly", width=13, font=F_SMALL)
        self.sem.pack(side="left")
        self.sem.bind("<<ComboboxSelected>>", lambda _e: self.query())

        tk.Label(bar, text="查看", bg=BG, fg=MUTED, font=F_SMALL).pack(side="left", padx=(16, 4))
        self.week_box = ttk.Combobox(bar, state="readonly", width=9, font=F_SMALL)
        self.week_box.pack(side="left")
        self.week_box.bind("<<ComboboxSelected>>", lambda _e: self._paint())
        self.summary = tk.Label(bar, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.summary.pack(side="left", padx=14)

        self.body = tk.Frame(self, bg=BG)
        self.body.pack(fill="both", expand=True, padx=22, pady=(0, 18))
        self.scroll = ScrollFrame(self.body)
        self.scroll.pack(fill="both", expand=True)
        self.hint = tk.Label(self.body, text="", bg=CARD, fg=MUTED, font=F_BODY)
        self._hint("输入教师姓名（如 张老师）或班级名（如 网络26301），回车查询")

    def _hint(self, text: str | None) -> None:
        if text is None:
            self.hint.place_forget()
        else:
            self.hint.configure(text=text)
            self.hint.place(relx=0.5, rely=0.5, anchor="center")

    def _on_mode(self) -> None:
        if self.mode.get() == "教师":
            self._hint("输入教师姓名，如 张老师")
        else:
            self._hint("输入班级名，如 网络26301")

    # --------------------------------------------------------
    def on_show(self) -> None:
        if not self.app.state.session:
            self._hint("请先在「登录」页登录")
            return
        if not self._semesters:
            self._hint("正在读取学期列表…")

            def ready(sems, cur):
                self._semesters = sems
                self.sem.configure(values=[t for _, t in sems])
                if not sems:
                    self._hint("学期列表读取失败")
                    return
                idx = next((i for i, (v, _) in enumerate(sems) if v == cur), 0)
                self.sem.current(idx)
                self._hint("输入教师姓名或班级名，回车查询")

            self.app.semesters_async(ready)

    def _sem_value(self) -> str:
        i = self.sem.current()
        return self._semesters[i][0] if 0 <= i < len(self._semesters) else ""

    # --------------------------------------------------------
    def query(self) -> None:
        s = self.app.state.session
        if not s:
            self._hint("请先在「登录」页登录")
            return
        name = self.name.get().strip()
        if not name:
            self._hint("先输入教师姓名或班级名")
            return
        sem = self._sem_value()
        if not sem:
            self._hint("学期还没加载好，稍等一下")
            return

        kind = self.mode.get()
        self.query_btn.configure(state="disabled", text="查询中")
        self._hint("查询中…")

        def work():
            if kind == "教师":
                return portal.fetch_teacher_schedule(s, sem, name)
            return portal.fetch_class_schedule(s, sem, name)

        def done(res):
            self.query_btn.configure(state="normal", text="查 询")
            self._result = res
            for w in self.scroll.inner.winfo_children():
                w.destroy()
            if not res["courses"]:
                self._hint(f"没查到「{name}」——{kind}名要写完整")
                self.summary.configure(text="")
                return
            self.term.configure(text=f"{sem} · {res['title']}")
            self._fill_weeks()
            self._paint()

        def fail(e):
            self.query_btn.configure(state="normal", text="查 询")
            self._hint(f"查询失败：{e}")

        self.app.run_bg(work, done, fail)

    def _fill_weeks(self) -> None:
        res = self._result or {"courses": []}
        maxw = 0
        for c in res["courses"]:
            ws = kb.parse_weeks(c.get("weeks", ""))
            if ws:
                maxw = max(maxw, max(ws))
        maxw = maxw or 20
        self.week_box.configure(
            values=["本学期"] + [f"第 {i} 周" for i in range(1, maxw + 1)])
        self.week_box.current(0)

    def _paint(self) -> None:
        res = self._result
        if not res:
            return
        sel = self.week_box.current()
        week = None if sel <= 0 else sel

        rooms = {short_room(c["room"]) for c in res["courses"] if c.get("room")}
        one_room = rooms.pop() if len(rooms) == 1 else None

        for w in self.scroll.inner.winfo_children():
            w.destroy()
        grid = ScheduleGrid(self.scroll.inner, res["days"])
        grid.pack(fill="both", expand=True)
        grid.render(res["periods"], res["courses"], week, one_room)

        shown = sum(1 for c in res["courses"]
                    if week is None or week in kb.parse_weeks(c.get("weeks", "")))
        base = f"共 {len(res['courses'])} 个排课"
        self.summary.configure(
            text=f"{base}，第 {week} 周上 {shown} 个" if week else f"{base}   ·   全学期总览")


# ---------------------------------------------------------------- 教学周历
class WeeksPage(Page):
    def build(self) -> None:
        self._loaded = False

        right = self.header("教学周历")
        self.term = tk.Label(self.head_left, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.term.pack(side="left", padx=12, pady=(10, 0))
        self.btn(right, "刷新", self.reload)

        box = tk.Frame(self, bg=BG)
        box.pack(fill="both", expand=True, padx=22, pady=(0, 18))

        cols = ("week", "d1", "d2", "d3", "d4", "d5", "d6", "d7", "note")
        self.tree = ttk.Treeview(box, columns=cols, show="headings", height=20)
        heads = {"week": "周次", "d1": "周一", "d2": "周二", "d3": "周三",
                 "d4": "周四", "d5": "周五", "d6": "周六", "d7": "周日", "note": "备注"}
        for c in cols:
            self.tree.heading(c, text=heads[c])
            self.tree.column(c, width=90 if c == "week" else 84, anchor="center")
        self.tree.column("note", width=180, anchor="w")
        self.tree.tag_configure("now", background="#dbeafe")

        bar = ttk.Scrollbar(box, orient="vertical", command=self.tree.yview)
        self.tree.configure(yscrollcommand=bar.set)
        bar.pack(side="right", fill="y")
        self.tree.pack(side="left", fill="both", expand=True)

        self.hint = tk.Label(box, text="", bg=BG, fg=MUTED, font=F_BODY)
        self._hint("正在加载…")

    def _hint(self, text: str | None) -> None:
        if text is None:
            self.hint.place_forget()
        else:
            self.hint.configure(text=text)
            self.hint.place(relx=0.5, rely=0.5, anchor="center")

    def on_show(self) -> None:
        if not self.app.state.session:
            self._hint("请先在「登录」页登录")
            return
        if not self._loaded:
            self.reload()

    def reload(self) -> None:
        s = self.app.state.session
        if not s:
            self._hint("请先在「登录」页登录")
            return
        self._hint("正在加载…")

        def work():
            return portal.fetch_week_calendar(s)

        def done(cal):
            self._loaded = True
            self.tree.delete(*self.tree.get_children())
            now = dt.date.today()
            cur = portal.current_week(cal)
            for w in cal["weeks"]:
                dates = [d.strftime("%m-%d") if isinstance(d, dt.date) else str(d)
                         for d in w["dates"]]
                mark = "  ←本周" if w["week"] == cur else ""
                tags = ("now",) if w["week"] == cur else ()
                self.tree.insert("", "end", tags=tags,
                                 values=[f"第 {w['week']} 周"] + dates + [w["note"] + mark])
            self._hint(None)
            label = cal.get("term", "")
            if cur:
                label += f"   ·   今天 {now.strftime('%Y-%m-%d')}，第 {cur} 周"
            self.term.configure(text=label)
            if cur:
                self.tree.see(self.tree.get_children()[cur - 1])

        def fail(e):
            self._hint(f"加载失败：{e}")

        self.app.run_bg(work, done, fail)


# ---------------------------------------------------------------- 通用列表页
class ListPage(Page):
    """成绩/考务/评价/消息/工作量 都是「选学期 → 查 → 一张表」，
    差别只在接口和参数，所以做成声明式：子类填几个类属性就够了。"""

    TITLE = ""
    PATH = ""
    METHOD = "POST"
    SEM_PARAM: str | None = None      # "xnxqid" / "xnxq01id" / None
    EXTRA: dict = {}
    NOTE = ""

    def build(self) -> None:
        self._loaded = False
        self._sems: list[tuple[str, str]] = []

        right = self.header(self.TITLE, self.NOTE)
        self.btn(right, "在浏览器打开", self.open_web)
        self.btn(right, "刷新", self.reload)

        bar = self.bar()
        if self.SEM_PARAM:
            tk.Label(bar, text="学期", bg=BG, fg=MUTED, font=F_SMALL).pack(side="left")
            self.sem = ttk.Combobox(bar, state="readonly", width=14, font=F_SMALL)
            self.sem.pack(side="left", padx=(6, 14))
            self.sem.bind("<<ComboboxSelected>>", lambda _e: self._fetch())
        self.summary = tk.Label(bar, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.summary.pack(side="left")

        box = tk.Frame(self, bg=BG)
        box.pack(fill="both", expand=True, padx=22, pady=(0, 18))
        self.tree = ttk.Treeview(box, columns=(), show="headings", height=18)
        vsb = ttk.Scrollbar(box, orient="vertical", command=self.tree.yview)
        hsb = ttk.Scrollbar(box, orient="horizontal", command=self.tree.xview)
        self.tree.configure(yscrollcommand=vsb.set, xscrollcommand=hsb.set)
        vsb.pack(side="right", fill="y")
        hsb.pack(side="bottom", fill="x")
        self.tree.pack(side="left", fill="both", expand=True)
        self.hint = tk.Label(box, text="", bg=BG, fg=MUTED, font=F_BODY)
        self._hint("")

    def _hint(self, text: str | None) -> None:
        if not text:
            self.hint.place_forget()
        else:
            self.hint.configure(text=text)
            self.hint.place(relx=0.5, rely=0.5, anchor="center")

    def open_web(self) -> None:
        webbrowser.open(core.JWGL + self.PATH)

    # --------------------------------------------------------
    def on_show(self) -> None:
        if not self.app.state.session:
            self._hint("请先在「登录」页登录")
            return
        if not self._loaded:
            self.reload()

    def reload(self) -> None:
        if not self.app.state.session:
            self._hint("请先在「登录」页登录")
            return
        self._hint("正在查询…")

        def go(sems, cur):
            self._sems = sems
            if self.SEM_PARAM:
                if not self.sem.cget("values"):
                    self.sem.configure(values=[t for _, t in sems])
                    idx = next((i for i, (v, _) in enumerate(sems) if v == cur), 0)
                    self.sem.current(idx)
            self._fetch()

        if self.SEM_PARAM:
            self.app.semesters_async(go)
        else:
            go([], "")

    def _fetch(self) -> None:
        st = self.app.state
        data = dict(self.EXTRA)
        if self.SEM_PARAM:
            i = self.sem.current()
            if i < 0 or i >= len(self._sems):
                return
            data[self.SEM_PARAM] = self._sems[i][0]

        def work():
            return portal.fetch_list(st.session, self.PATH, data, self.METHOD)

        def done(res):
            self._loaded = True
            self._render(res)

        def fail(e):
            self._hint(f"查询失败：{e}")

        self.app.run_bg(work, done, fail)

    def _render(self, data: dict) -> None:
        self.tree.delete(*self.tree.get_children())
        heads = data.get("headers") or []
        cols = [f"c{i}" for i in range(len(heads))]
        self.tree.configure(columns=cols, show="headings")
        for c, h in zip(cols, heads):
            self.tree.heading(c, text=h)
            self.tree.column(c, width=max(88, min(260, 14 * len(h) + 44)), anchor="w")

        for row in data.get("rows", []):
            self.tree.insert("", "end", values=row[:len(cols)])

        n = len(data.get("rows", []))
        if n:
            self._hint(None)
            self.summary.configure(text=f"共 {n} 条")
        else:
            self._hint("本学期暂无记录" if self.SEM_PARAM else "暂无记录")
            self.summary.configure(text="0 条")


# ---- 具体模块：一行一个 ----
class ScorePage(ListPage):
    TITLE = "成绩录入"
    PATH = "/jsxsd/cjgl/cjlr_list.do"
    SEM_PARAM = "xnxqid"
    NOTE = "期末学校开放后这里会出现待录入的课程"


class ExamPage(ListPage):
    TITLE = "考务安排"
    PATH = "/jsxsd/jskw/jskwap_list"
    SEM_PARAM = "xnxqid"
    EXTRA = {"xqlb": ""}
    NOTE = "监考安排"


class WorkloadPage(ListPage):
    TITLE = "工作量"
    PATH = "/jsxsd/jxgzl/jsgzl_list"
    SEM_PARAM = "xnxq01id"
    EXTRA = {"jsfwdm": ""}


class EvalPage(ListPage):
    TITLE = "教学评价"
    PATH = "/jsxsd/jspj/jspj_find.do"
    METHOD = "GET"


class NoticePage(ListPage):
    TITLE = "消息通知"
    PATH = "/jsxsd/ggly/xxtz_query"
    METHOD = "GET"


# ---------------------------------------------------------------- 考勤
class AttendancePage(Page):
    KEYS = [("kcmc", "课程"), ("zc", "周次"), ("xq", "星期"), ("jc", "节次"),
            ("bj", "班级"), ("xh", "学号"), ("xm", "姓名"), ("kqjg", "考勤结果"),
            ("xss", "学时"), ("sfqq", "全勤"), ("kqsj", "考勤时间")]

    def build(self) -> None:
        self._loaded = False
        self._sems: list[tuple[str, str]] = []

        right = self.header("考勤管理", "按周查看学生考勤记录")
        self.btn(right, "在浏览器打开",
                 lambda: webbrowser.open(core.JWGL + "/jsxsd/kqgl/kqglfind.do"))

        bar = self.bar()
        for text, attr, width in (("学期", "sem", 14), ("周次", "week", 8), ("星期", "day", 8)):
            tk.Label(bar, text=text, bg=BG, fg=MUTED, font=F_SMALL).pack(side="left", padx=(0 if attr == "sem" else 12, 4))
            cb = ttk.Combobox(bar, state="readonly", width=width, font=F_SMALL)
            cb.pack(side="left")
            cb.bind("<<ComboboxSelected>>", lambda _e: self._fetch())
            setattr(self, attr if attr != "week" else "week_box", cb)
        self.week_box.configure(values=[f"第 {i} 周" for i in range(1, 26)])
        self.week_box.current(0)
        self.day.configure(values=["全部"] + ["周一", "周二", "周三", "周四", "周五", "周六", "周日"])
        self.day.current(0)
        self.summary = tk.Label(bar, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.summary.pack(side="left", padx=12)

        box = tk.Frame(self, bg=BG)
        box.pack(fill="both", expand=True, padx=22, pady=(0, 18))
        self.tree = ttk.Treeview(box, columns=[k for k, _ in self.KEYS],
                                 show="headings", height=18)
        for k, label in self.KEYS:
            self.tree.heading(k, text=label)
            self.tree.column(k, width=110, anchor="w")
        sb = ttk.Scrollbar(box, orient="vertical", command=self.tree.yview)
        self.tree.configure(yscrollcommand=sb.set)
        sb.pack(side="right", fill="y")
        self.tree.pack(side="left", fill="both", expand=True)
        self.hint = tk.Label(box, text="", bg=BG, fg=MUTED, font=F_BODY)
        self._hint("")

    def _hint(self, text: str | None) -> None:
        if not text:
            self.hint.place_forget()
        else:
            self.hint.configure(text=text)
            self.hint.place(relx=0.5, rely=0.5, anchor="center")

    def on_show(self) -> None:
        if not self.app.state.session:
            self._hint("请先在「登录」页登录")
            return
        if not self._loaded:
            self._hint("正在查询…")

            def go(sems, cur):
                self._sems = sems
                self.sem.configure(values=[t for _, t in sems])
                idx = next((i for i, (v, _) in enumerate(sems) if v == cur), 0)
                if sems:
                    self.sem.current(idx)
                wk = self.app.state.cur_week
                if wk:
                    self.week_box.current(min(max(wk - 1, 0), 24))
                self._loaded = True
                self._fetch()

            self.app.semesters_async(go)

    def _fetch(self) -> None:
        st = self.app.state
        if not st.session:
            return
        i = self.sem.current()
        if i < 0 or i >= len(self._sems):
            return
        sem = self._sems[i][0]
        week = str(self.week_box.current() + 1)
        day = "" if self.day.current() <= 0 else str(self.day.current())
        self._hint("正在查询…")

        def work():
            return portal.fetch_attendance(st.session, sem, week, day)

        def done(rows):
            self.tree.delete(*self.tree.get_children())
            for r in rows:
                self.tree.insert("", "end", values=[str(r.get(k, "") or "") for k, _ in self.KEYS])
            if rows:
                self._hint(None)
                self.summary.configure(text=f"共 {len(rows)} 条")
            else:
                self._hint("这一周没有考勤记录（或学校还没开放考勤时间）")
                self.summary.configure(text="0 条")

        def fail(e):
            self._hint(f"查询失败：{e}")

        self.app.run_bg(work, done, fail)


# ---------------------------------------------------------------- 个人信息
class ProfilePage(Page):
    def build(self) -> None:
        self._loaded = False

        right = self.header("个人信息")
        self.btn(right, "在浏览器打开",
                 lambda: webbrowser.open(core.JWGL + "/jsxsd/grsz/grsz_xggrxx.do"))
        self.btn(right, "刷新", self.reload)

        self.card = tk.Frame(self, bg=CARD, highlightbackground=BORDER, highlightthickness=1)
        self.card.pack(fill="x", padx=22, pady=(0, 18), anchor="n")
        self.hint = tk.Label(self, text="", bg=BG, fg=MUTED, font=F_BODY)
        self._hint("")

    def _hint(self, text: str | None) -> None:
        if not text:
            self.hint.place_forget()
        else:
            self.hint.configure(text=text)
            self.hint.place(relx=0.5, rely=0.4, anchor="center")

    def on_show(self) -> None:
        if not self.app.state.session:
            self._hint("请先在「登录」页登录")
            return
        if not self._loaded:
            self.reload()

    def reload(self) -> None:
        st = self.app.state
        if not st.session:
            self._hint("请先在「登录」页登录")
            return
        self._hint("正在读取…")

        def work():
            return portal.fetch_profile(st.session)

        def done(info: dict):
            self._loaded = True
            self._hint(None)
            for w in self.card.winfo_children():
                w.destroy()
            if not info:
                self._hint("没读到个人信息")
                return
            for i, (k, v) in enumerate(info.items()):
                tk.Label(self.card, text=k, bg=CARD, fg=MUTED, font=F_SMALL,
                         width=12, anchor="e").grid(row=i, column=0, padx=(18, 10), pady=7, sticky="e")
                tk.Label(self.card, text=v, bg=CARD, fg=TEXT, font=F_BODY,
                         anchor="w").grid(row=i, column=1, padx=(0, 18), pady=7, sticky="w")

        def fail(e):
            self._hint(f"读取失败：{e}")

        self.app.run_bg(work, done, fail)


# ---------------------------------------------------------------- 全部功能（原生小浏览器）
class GenericPage(Page):
    """任意菜单项的原生渲染器：能出表就出表，是表单就渲染成原生控件。"""

    def build(self) -> None:
        self._cache: dict[str, dict] = {}
        self._history: list[str] = []
        self._url = ""

        right = self.header("选一个功能")
        self.meta = tk.Label(self.head_left, text="", bg=BG, fg=MUTED, font=F_SMALL)
        self.meta.pack(side="left", padx=10, pady=(10, 0))
        self.back_btn = self.btn(right, "← 返回", self._back)
        self.back_btn.configure(state="disabled")
        self.btn(right, "在浏览器打开", self._open_web)

        self.hold = tk.Frame(self, bg=BG)
        self.hold.pack(fill="both", expand=True, padx=22, pady=(0, 18))
        self.hint = tk.Label(self.hold, text="左边选一个功能", bg=BG, fg=MUTED, font=F_BODY)
        self.hint.place(relx=0.5, rely=0.5, anchor="center")

    def open_item(self, url: str, label: str) -> None:
        self.title_label.configure(text=label)
        if url != self._url:
            self._history.clear()
            self._load(url, label, push=False)
        else:
            self.back_btn.configure(state="normal" if self._history else "disabled")

    def _hint(self, text: str | None) -> None:
        if not text:
            self.hint.place_forget()
        else:
            self.hint.configure(text=text)
            self.hint.place(relx=0.5, rely=0.5, anchor="center")

    def _open_web(self) -> None:
        if not self._url:
            return
        webbrowser.open(self._url if self._url.startswith("http")
                        else core.JWGL + "/jsxsd" + self._url)

    def _back(self) -> None:
        if not self._history:
            return
        url = self._history.pop()
        self._load(url, self.title_label.cget("text"), push=False)

    # -------------------------------------------------------- 打开页面
    def _load(self, url: str, label: str, push: bool = True) -> None:
        if push and self._url:
            self._history.append(self._url)
        self._url = url
        self.back_btn.configure(state="normal" if self._history else "disabled")
        self.title_label.configure(text=label)
        self._clear()
        self._hint("正在打开…")

        if url in self._cache:
            self._render(self._cache[url], url)
            return

        def work():
            res = portal.fetch_page(self.app.state.session, url)
            res["forms"] = portal.parse_forms(res.get("html", ""))
            res["links"] = portal.parse_links(res.get("html", ""))
            return res

        def done(res):
            self._cache[url] = res
            self._render(res, url)

        self.app.run_bg(work, done, lambda e: self._hint(f"打开失败：{e}"))

    def _clear(self) -> None:
        for w in self.hold.winfo_children():
            if w is not self.hint:
                w.destroy()

    # -------------------------------------------------------- 渲染
    def _render(self, res: dict, url: str) -> None:
        self._clear()
        self._hint(None)
        self._url = url

        forms = [f for f in res.get("forms", [])
                 if any(not x["hidden"] for x in f["fields"]) or f["submit"]]
        heads, rows = res["headers"], res["rows"]

        self.meta.configure(
            text=f"HTTP {res['status']} · {len(heads)} 列 · {len(rows)} 条"
                 + (f" · {len(forms)} 个表单" if forms else ""))

        if not forms and len(heads) < 2:
            self._hint("这个页面没有可渲染的内容，去浏览器看 →")
            return

        for f in forms:
            self._render_form(f, url)

        if len(heads) >= 2:
            self._render_table(heads, rows)
        elif not forms:
            self._hint("没有表格，也没有可用表单")

        links = res.get("links", [])
        if links:
            bar = tk.Frame(self.hold, bg=BG)
            bar.pack(fill="x", pady=(8, 0))
            tk.Label(bar, text="页面链接：", bg=BG, fg=MUTED, font=F_SMALL).pack(side="left")
            for text, href in links[:10]:
                tk.Button(bar, text=text, font=("PingFang SC", 10), bg="#ffffff", fg=ACCENT,
                          relief="flat", cursor="hand2", padx=8, pady=2,
                          highlightthickness=1, highlightbackground=BORDER,
                          command=lambda h=href, t=text: self._load(h, t)).pack(side="left", padx=2)

    def _render_table(self, heads: list[str], rows: list[list[str]]) -> None:
        box = tk.Frame(self.hold, bg=BG)
        box.pack(fill="both", expand=True, pady=(6, 0))
        tv = ttk.Treeview(box, columns=[f"c{i}" for i in range(len(heads))],
                          show="headings", height=min(20, max(6, len(rows) + 2)))
        for i, h in enumerate(heads):
            tv.heading(f"c{i}", text=h)
            tv.column(f"c{i}", width=max(88, min(240, 14 * len(h) + 40)), anchor="w")
        for row in rows:
            tv.insert("", "end", values=list(row[:len(heads)]) +
                      [""] * max(0, len(heads) - len(row)))
        vsb = ttk.Scrollbar(box, orient="vertical", command=tv.yview)
        hsb = ttk.Scrollbar(box, orient="horizontal", command=tv.xview)
        tv.configure(yscrollcommand=vsb.set, xscrollcommand=hsb.set)
        vsb.pack(side="right", fill="y")
        hsb.pack(side="bottom", fill="x")
        tv.pack(side="left", fill="both", expand=True)
        if not rows:
            tk.Label(self.hold, text="（这个条件下没有数据，换个学期/条件再试）",
                     bg=BG, fg=MUTED, font=F_SMALL).pack(anchor="w")

    def _render_form(self, form: dict, page_url: str) -> None:
        card = tk.Frame(self.hold, bg=CARD, highlightbackground=BORDER, highlightthickness=1)
        card.pack(fill="x", pady=(0, 8))
        inner = tk.Frame(card, bg=CARD, padx=14, pady=10)
        inner.pack(fill="x")

        values: dict[str, object] = {}
        file_paths: dict[str, str] = {}
        row = 0
        for f in form["fields"]:
            if f["hidden"]:
                values[f["name"]] = f["value"]
                continue
            label = tk.Label(inner, text=f["label"], bg=CARD, fg=MUTED, font=F_SMALL,
                             anchor="e", width=12)
            label.grid(row=row, column=0, sticky="e", padx=(0, 8), pady=3)

            t = f["type"]
            if t == "select":
                labels = [o[1] for o in f["options"]] or ["（空）"]
                cb = ttk.Combobox(inner, values=labels, state="readonly",
                                  width=28, font=F_SMALL)
                idx = 0
                for i, (ov, _ol) in enumerate(f["options"]):
                    if ov == f["value"]:
                        idx = i
                        break
                cb.current(idx)
                cb.grid(row=row, column=1, sticky="w", pady=3)
                values[f["name"]] = (cb, f["options"])
            elif t == "textarea":
                tx = tk.Text(inner, width=40, height=3, font=F_SMALL)
                tx.insert("1.0", f["value"])
                tx.grid(row=row, column=1, sticky="w", pady=3)
                values[f["name"]] = tx
            elif t == "checkbox":
                var = tk.BooleanVar(value=bool(f.get("checked")))
                ttk.Checkbutton(inner, variable=var).grid(row=row, column=1, sticky="w")
                values[f["name"]] = var
            elif t == "file":
                btn = tk.Button(inner, text="选择文件…", font=F_SMALL, bg="#f3f4f6",
                                relief="flat", padx=10, pady=2, cursor="hand2",
                                highlightthickness=0)
                lab = tk.Label(inner, text="未选择", bg=CARD, fg=MUTED, font=F_SMALL)

                def pick(n=f["name"], l=lab):
                    path = filedialog.askopenfilename(title="选择要上传的文件")
                    if path:
                        file_paths[n] = path
                        l.configure(text=path.split("/")[-1])
                btn.configure(command=pick)
                btn.grid(row=row, column=1, sticky="w", pady=3)
                lab.grid(row=row, column=2, sticky="w", padx=6)
                values[f["name"]] = ("file", file_paths)
            else:
                e = ttk.Entry(inner, width=30, font=F_SMALL, show="•" if t == "password" else "")
                e.insert(0, f["value"])
                e.grid(row=row, column=1, sticky="w", pady=3)
                values[f["name"]] = e
            row += 1

        def submit() -> None:
            data, files = {}, {}
            for f in form["fields"]:
                v = values.get(f["name"])
                if f["type"] in ("checkbox",):
                    if v and v.get():
                        data[f["name"]] = "on"
                elif isinstance(v, tuple) and v and v[0] == "file":
                    path = v[1].get(f["name"])
                    if path:
                        files[f["name"]] = (path.split("/")[-1], open(path, "rb"))
                elif isinstance(v, tuple):              # select
                    cb, opts = v
                    i = cb.current()
                    data[f["name"]] = opts[i][0] if 0 <= i < len(opts) else ""
                elif isinstance(v, tk.Text):
                    data[f["name"]] = v.get("1.0", "end").strip()
                elif v is not None:
                    data[f["name"]] = v.get()
            for f in form["fields"]:
                if f["hidden"]:
                    data[f["name"]] = f["value"]

            self._hint("正在提交…")
            action = form.get("js_target") or form["action"] or page_url
            method = form["method"]

            def work():
                try:
                    html = portal.submit_form(self.app.state.session, action, data, method,
                                              base=page_url, files=files or None)
                finally:
                    for _, fh in files.values():
                        try:
                            fh.close()
                        except Exception:
                            pass
                return {"html": html, "headers": portal.parse_list(html)["headers"],
                        "rows": portal.parse_list(html)["rows"],
                        "forms": portal.parse_forms(html),
                        "links": portal.parse_links(html), "status": 200}

            def done(res):
                self._cache.pop(page_url, None)
                self._render(res, page_url)

            self.app.run_bg(work, done, lambda e: self._hint(f"提交失败：{e}"))

        tk.Button(inner, text=form["submit"], command=submit, bg=ACCENT, fg="#ffffff",
                  relief="flat", font=F_SMALL, padx=16, pady=4, cursor="hand2",
                  highlightthickness=0).grid(row=row, column=1, sticky="w", pady=(8, 2))

        if form["has_js"] and not form.get("js_target"):
            tk.Label(inner, text="提示：这个表单靠 JS 联动的（下拉要按上一级填），原生只能提交当前这层，"
                                 "拿不到数据就点右上角「在浏览器打开」",
                     bg=CARD, fg="#b45309", font=("PingFang SC", 9),
                     wraplength=520, justify="left").grid(row=row + 1, column=0,
                                                         columnspan=3, sticky="w")


# ---------------------------------------------------------------- 页面注册表
# 以后加功能：写一个 Page 子类，然后在这个列表里加一行即可。
# 原生页面（key -> 类）。侧栏不再用这张表，而是用后台返回的菜单树；
# 这张表只负责把页面实例建出来。
NATIVE_PAGES = [
    ("login", LoginPage),
    ("kb", TimetablePage),
    ("lookup", LookupPage),
    ("weeks", WeeksPage),
    ("score", ScorePage),
    ("exam", ExamPage),
    ("attend", AttendancePage),
    ("workload", WorkloadPage),
    ("eval", EvalPage),
    ("notice", NoticePage),
    ("profile", ProfilePage),
]

# 菜单项 -> 我们已经专门做过的原生页面。没在这里的走通用渲染器。
NATIVE_BY_URL = {
    "/jskb/jskb_list.do": "kb",
    "/kbcx/kbxx_teacher": "lookup@teacher",
    "/kbcx/kbxx_xzb": "lookup@class",
    "/jxzl/jxzl_query": "weeks",
    "/kqgl/kqglfind.do": "attend",
    "/jspj/jspj_find.do": "eval",
    "/jxgzl/jsgzl_find": "workload",
    "/ggly/xxtz_query": "notice",
    "/grsz/grsz_xggrxx.do": "profile",
    "/jskw/jskwap_query": "exam",
    "/cjgl/cjlrcx": "score",
}


if __name__ == "__main__":
    App().mainloop()
