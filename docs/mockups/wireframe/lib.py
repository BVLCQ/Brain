"""Brain 3 wireframe on Excalidraw: the app shell, the Core/extension marking, and the components every screen reuses.

Direction A of docs/mockups (the Cockpit) with the owner's rulings applied. Grey skin on purpose: the app is daisyUI on
Brain 2's tokens (docs/design/ui-style.md), so this board fixes structure, content and ownership, not colours.

Colour carries one meaning only: who owns the part.
  blue  = Core (always present)
  orange, dashed = an extension (gone when it is off)
  grey, dashed  = after 3.0
"""
from __future__ import annotations

import json
import sys
from contextlib import contextmanager
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))  # excalidraw_scene.py and wireframe_kit.py sit beside this file

import excalidraw_scene  # noqa: E402
from wireframe_kit import (  # noqa: E402,F401
    ACCENT, BAR, DARK, EDGE, HAND, INK, LINE, MUTE, NOTE, NOTE_BG, SOFT, TXT2, UI, W, WHITE,
)

HERE = Path(__file__).resolve().parent
META = json.loads((HERE / "meta.json").read_text())
BY_ID = {s["id"]: s for s in META["screens"]}
EXT = META["ext"]

# Glyphs Nunito lacks on the board (they render as boxes or "?"): spell them out once, for every text.
_GLYPHS = {"→": "->", "←": "<-", "↵": "Enter", "⌘": "Cmd+", "✓": "ok", "…": "...", "–": "-", "—": ",", "↑": "^", "↓": "v",
           "☐": "[ ]", "☑": "[x]", "●": "*", "○": "o", "◆": "*", "◌": "o", "▸": ">", "▾": "v", "☀": "", "⚠": "!"}
_orig_text = excalidraw_scene.Scene.text


def _clean(text):
    for a, b in _GLYPHS.items():
        text = text.replace(a, b)
    return text


def _text(self, eid, x, y, text, *a, **k):
    return _orig_text(self, eid, x, y, _clean(text), *a, **k)


excalidraw_scene.Scene.text = _text
_orig_tw = excalidraw_scene.Scene._text_size
excalidraw_scene.Scene._text_size = lambda self, text, size, family: _orig_tw(self, _clean(text), size, family)

P = "b3w-"
FW = 1280
SIDE = 232
PAD = 30
IW = FW - SIDE - 2 * PAD          # content width: 988
MIN_H = 880
GAP = 16
CORE_C = "#1971c2"
CORE_BG = "#e7f5ff"
EXT_C = "#e8590c"
EXT_BG = "#fff4e6"
LATER_C = "#868e96"
SIDE_BG = "#f1f3f5"
CUR = {"screen": ""}
ON = {"all": True}               # every extension is drawn on; ownership is shown, not simulated


def cx0(fx):
    return fx + SIDE + PAD


# --------------------------------------------------------------------------------------------- plumbing
def mark_start(s):
    return len(s.elements)


def grouped(s, start):
    els = s.elements[start:]
    if len(els) < 2:
        return
    g = s.uid("g")
    for e in els:
        e["groupIds"] = e["groupIds"] + [g]


def fit(s, text, size, avail):
    s.fit(text, size, avail, UI, where=CUR["screen"])


def wrap(text, chars):
    words, lines, cur = text.split(), [], ""
    for w_ in words:
        trial = w_ if not cur else cur + " " + w_
        if len(trial) <= chars:
            cur = trial
        else:
            if cur:
                lines.append(cur)
            cur = w_
    if cur:
        lines.append(cur)
    return lines


def para(s, x, y, text, chars, size=13, color=TXT2, lh=1.45):
    for line in wrap(text, chars):
        s.t(x, y, line, size, color)
        y += size * lh
    return y


def rule(s, x1, x2, y, color=LINE):
    return s.line([(x1, y), (x2, y)], stroke=color)


def chars_for(w, size=13):
    return max(8, int(w / (size * 0.56)))


# --------------------------------------------------------------------------------------------- small things
def chip(s, x, y, text, kind="gray", size=11, anchor="l", h=20, dashed=False):
    stroke, bg = ACCENT[kind]
    return s.pill(x, y, text, size, stroke=stroke, bg=bg, color=INK, h=h, padx=7, anchor=anchor, dashed=dashed)


def code(s, x, y, text, anchor="l"):
    return s.pill(x, y, text, 11, stroke=LINE, bg=SOFT, color=INK, h=20, padx=6, anchor=anchor)


def prov(s, x, y, text, anchor="l"):
    return s.pill(x, y, f"[{text}]", 11, stroke=EDGE, bg=WHITE, color=TXT2, h=20, padx=6, anchor=anchor)


def kbd(s, x, y, text, anchor="l"):
    return s.pill(x, y, text, 10, stroke=EDGE, bg=WHITE, color=TXT2, h=18, padx=5, anchor=anchor)


def btn(s, x, y, text, primary=False, anchor="l", danger=False, h=28, size=12):
    if danger:
        return s.pill(x, y, text, size, stroke=ACCENT["red"][0], bg=WHITE, color=ACCENT["red"][0], h=h, padx=11, anchor=anchor)
    return s.button(x, y, text, primary=primary, size=size, h=h, padx=11, anchor=anchor)


def buttons(s, x, y, items, anchor="l"):
    """items: (label, primary) or label. Left-to-right from x, or right-to-left from x when anchor='r'."""
    seq = [(i, False) if isinstance(i, str) else i for i in items]
    if anchor == "r":
        rx = x
        for label_, prim in reversed(seq):
            b = btn(s, rx, y, label_, prim, anchor="r", danger=(prim == "danger"))
            rx -= b["width"] + 8
        return rx
    cx = x
    for label_, prim in seq:
        b = btn(s, cx, y, label_, prim is True, danger=(prim == "danger"))
        cx += b["width"] + 8
    return cx


def toggle(s, x, y, on, label_=None, size=13):
    s.rect(x, y + 2, 30, 16, stroke=DARK if on else EDGE, bg=DARK if on else BAR)
    s.oval(x + (16 if on else 2), y + 4, 12, 12, stroke=WHITE, bg=WHITE)
    if label_:
        s.t(x + 40, y + 1, label_, size, INK)


def dot(s, x, y, kind="green", r=8):
    c = ACCENT[kind][0]
    return s.oval(x, y, r, r, stroke=c, bg=c)


def ring(s, x, y, pct, d=40):
    s.oval(x, y, d, d, stroke=LINE, bg=WHITE, sw=4)
    if pct:
        s.oval(x, y, d, d, stroke=DARK, sw=4)
    s.tm(x + d / 2, y + d / 2, f"{pct}%", 11, INK, anchor="c")


def bar(s, x, y, w, pct, h=7):
    s.rect(x, y, w, h, stroke=LINE, bg=BAR)
    if pct > 0:
        s.rect(x, y, max(5, w * pct), h, stroke=DARK, bg=DARK)


def check_line(s, x, y, color=None):
    color = color or ACCENT["green"][0]
    s.line([(x, y + 6), (x + 4, y + 11), (x + 12, y + 1)], stroke=color, sw=2)


def mk(s, x, y, n):
    return s.mark(x, y, n, eid=s.uid("mk"))


def label(s, x, y, w, text):
    s.t(x, y, text.upper(), 10, MUTE)
    rule(s, x + len(text) * 7.2 + 14, x + w, y + 7)
    return y + 22


# --------------------------------------------------------------------------------------------- ownership zones
def tag(s, x, y, text, color, anchor="r"):
    e = s.pill(x, y, text, 10, stroke=color, bg=color, color=WHITE, h=18, padx=6, anchor=anchor)
    e["customData"] = {"tag": True}   # sits on its zone's border on purpose; the overlap check skips it
    return e


def xzone(s, x, y, w, h, ext, note=None):
    """An extension's slot: dashed orange box with its name on the top-right corner. Draw the content after it."""
    s.rect(x, y, w, h, stroke=EXT_C, bg=EXT_BG, dashed=True, sw=2)
    tag(s, x + w - 8, y - 9, "EXT · " + ext + (f" · {note}" if note else ""), EXT_C)


def czone(s, x, y, w, h, note="CORE"):
    """A Core part on an extension's screen (or a Core block worth naming)."""
    s.rect(x, y, w, h, stroke=CORE_C, bg="transparent", sw=2)
    tag(s, x + w - 8, y - 9, note, CORE_C)


def lzone(s, x, y, w, h, name):
    s.rect(x, y, w, h, stroke=LATER_C, bg=SOFT, dashed=True, sw=2)
    tag(s, x + w - 8, y - 9, "DEPOIS DO 3.0 · " + name, LATER_C)


def xchip(s, x, y, text, anchor="l"):
    """An inline piece that comes from an extension (a chip on a card, a field, a button)."""
    return s.pill(x, y, text, 11, stroke=EXT_C, bg=EXT_BG, color=INK, h=20, padx=7, anchor=anchor, dashed=True)


def xbtn(s, x, y, text, anchor="l"):
    return s.pill(x, y, text, 12, stroke=EXT_C, bg=WHITE, color=INK, h=28, padx=11, anchor=anchor, dashed=True)


# --------------------------------------------------------------------------------------------- the shell
NAV = [("1", "Início", None, "inicio"), ("2", "Tarefas", None, "tarefas"), ("3", "Revisão", "7", "revisao"),
       ("4", "Planejamento", None, "planejamento"), ("5", "Portfólio", None, "portfolio"),
       ("6", "Documentos", "3", "documentos"), ("7", "Pessoas", None, "pessoas")]
NAV_EXT = {"portfolio": "opportunities", "foco": "focus", "relatorios": "reports", "encomendas": "encomendas"}
MORE = [("Decisões", "decisoes"), ("Conquistas", "conquistas"), ("Linha do tempo", "linha"), ("Foco", "foco"),
        ("Relatórios", "relatorios"), ("Encomendas", "encomendas")]


def sidebar(s, fx, fy, H, active, w=SIDE):
    s.rect(fx, fy, w, H, stroke=SIDE_BG, bg=SIDE_BG, r=False)
    s.line([(fx + w, fy), (fx + w, fy + H)], stroke=LINE)
    s.rect(fx + 18, fy + 20, 20, 20, stroke=DARK, bg=DARK)
    s.t(fx + 46, fy + 19, "Brain", 17, INK)
    y = fy + 60

    def item(key, name, badge, nid, y):
        on = nid == active
        if on:
            s.rect(fx + 8, y - 2, w - 16, 28, stroke=LINE, bg=WHITE)
        ext = NAV_EXT.get(nid)
        if ext:
            s.line([(fx + 8, y), (fx + 8, y + 24)], stroke=EXT_C, sw=3)
        if key:
            s.t(fx + 20, y + 5, key, 11, MUTE)
        s.t(fx + 38, y + 4, name, 13, INK)
        if badge:
            s.pill(fx + w - 18, y + 3, badge, 10, stroke=DARK, bg=DARK, color=WHITE, h=18, padx=6, anchor="r")
        elif ext:
            s.t(fx + w - 18, y + 6, "ext", 10, EXT_C, anchor="r")
        return y + 30

    for key, name, badge, nid in NAV:
        y = item(key, name, badge, nid, y)
    y += 8
    s.t(fx + 20, y, "MAIS", 10, MUTE)
    y += 20
    for name, nid in MORE:
        y = item(None, name, None, nid, y)
    y += 6
    s.t(fx + 38, y + 4, "Ir para...", 13, TXT2)
    kbd(s, fx + w - 18, y + 4, "Cmd+K", anchor="r")
    y += 30
    item(None, "Configurações", None, "config", y)
    fy2 = fy + H - 96
    rule(s, fx + 14, fx + w - 14, fy2)
    s.t(fx + 20, fy2 + 12, "Você (demo)", 13, INK)
    dot(s, fx + 20, fy2 + 38, "green")
    s.t(fx + 34, fy2 + 33, "memória ok", 11, TXT2)
    s.t(fx + w - 18, fy2 + 33, "hindsight", 10, EXT_C, anchor="r")
    dot(s, fx + 20, fy2 + 56, "green")
    s.t(fx + 34, fy2 + 51, "agente: Claude Code", 11, TXT2)
    s.t(fx + 20, fy2 + 70, "3.0.0 · Novidades", 11, MUTE)


def page_head(s, fx, fy, title, sub, actions=(), xactions=()):
    """h1, one-line purpose, actions right (extension actions dashed orange), the activity dot. Returns content y."""
    x = cx0(fx)
    y = fy + 26
    fit(s, title, 22, IW - 330)
    s.t(x, y, title, 22, INK)
    if sub:
        fit(s, sub, 13, IW - 330)
        s.t(x, y + 34, sub, 13, TXT2)
    rx = x + IW
    s.oval(rx - 24, y + 2, 24, 24, stroke=EDGE, bg=WHITE)
    s.tm(rx - 12, y + 14, "`", 12, MUTE, anchor="c")
    rx -= 34
    for label_ in reversed(list(xactions)):
        b = xbtn(s, rx, y, label_, anchor="r")
        rx -= b["width"] + 8
    buttons(s, rx, y, actions, anchor="r")
    rule(s, x, x + IW, y + 62)
    return y + 80


@contextmanager
def screen(s, sid, code_, fx, fy, H, W_=FW):
    m = BY_ID[sid]
    CUR["screen"] = code_
    fid = P + "f-" + sid
    own = m["own"]
    with s.frame(fid, fx, fy, W_, H, f"{code_} · {m['t']}"):
        s.rect(fx, fy, W_, H, stroke=WHITE, bg=WHITE, r=False)
        yield
    f = s.get(fid)
    f["strokeColor"] = CORE_C if own == "core" else LATER_C if own == "later" else DARK if own == "doc" else EXT_C
    f["strokeWidth"] = 3


def app(s, sid, fx, fy, H, nav, title, sub="", actions=(), xactions=()):
    """Shell + page head. Returns (x, y, w) of the content area."""
    sidebar(s, fx, fy, H, nav)
    y = page_head(s, fx, fy, title, sub, actions, xactions)
    return cx0(fx), y, IW


# --------------------------------------------------------------------------------------------- blocks
def box(s, x, y, w, h, title=None, right=None, bg=WHITE, dashed=False):
    s.rect(x, y, w, h, stroke=EDGE, bg=bg, dashed=dashed)
    if title:
        fit(s, title, 13, w - 30 - (s.tw(right, 11) if right else 0))
        s.t(x + 14, y + 11, title, 13, INK)
        if right:
            s.t(x + w - 14, y + 13, right, 11, MUTE, anchor="r")
        return y + 38
    return y + 12


def rows(s, x, y, w, items, rh=30, size=12):
    """items: (codes, text, right). codes: str or list; text truncated to fit. Returns next y."""
    for it in items:
        codes, text, right = (it + (None,) * 3)[:3]
        cx = x
        for c in ([codes] if isinstance(codes, str) else (codes or [])):
            if c.startswith("x:"):
                e = xchip(s, cx, y + 5, c[2:])
            else:
                e = code(s, cx, y + 5, c)
            cx = e["x"] + e["width"] + 8
        rw = s.tw(right, 11) + 10 if right else 0
        if text:
            avail = x + w - cx - rw - 6
            t_ = text
            while s.tw(t_, size) > avail and len(t_) > 8:
                t_ = t_[:-4].rstrip() + "..."
            s.tm(cx, y + 15, t_, size, INK)
        if right:
            s.tm(x + w, y + 15, right, 11, MUTE, anchor="r")
        rule(s, x, x + w, y + rh)
        y += rh
    return y


def table(s, x, y, cols, data, rh=34, size=12, head=True):
    """cols: (label, width). Cells: str, ('muted', t), ('chip', t, kind), ('code', t), ('x', t) extension chip,
    ('btn', t), ('toggle', on), ('dot', kind, t)."""
    w = sum(c[1] for c in cols)
    if head:
        s.rect(x, y, w, 28, stroke=LINE, bg=BAR, r=False)
        cx = x
        for lab_, cw in cols:
            if lab_:
                s.t(cx + 10, y + 8, lab_.upper(), 10, MUTE)
            cx += cw
        y += 28
    for ri, row in enumerate(data):
        s.rect(x, y, w, rh, stroke=LINE, bg=WHITE if ri % 2 == 0 else SOFT, r=False)
        cx = x
        for (lab_, cw), c in zip(cols, row):
            _cell(s, cx + 10, y, rh, cw - 18, c, size)
            cx += cw
        y += rh
    return y


def _cell(s, x, y, rh, cw, c, size):
    mid = y + rh / 2
    if c in ("", None):
        return
    if isinstance(c, str):
        t_ = c
        while s.tw(t_, size) > cw and len(t_) > 6:
            t_ = t_[:-4].rstrip() + "..."
        s.tm(x, mid, t_, size, INK)
        return
    k = c[0]
    if k == "muted":
        s.tm(x, mid, c[1], 11, MUTE)
    elif k == "chip":
        chip(s, x, mid - 10, c[1], c[2] if len(c) > 2 else "gray")
    elif k == "code":
        code(s, x, mid - 10, c[1])
    elif k == "x":
        xchip(s, x, mid - 10, c[1])
    elif k == "btn":
        btn(s, x, mid - 13, c[1], h=26, size=11)
    elif k == "toggle":
        toggle(s, x, mid - 10, c[1])
    elif k == "dot":
        dot(s, x, mid - 4, c[1])
        s.tm(x + 14, mid, c[2], size, INK)
    elif k == "bold":
        s.tm(x, mid, c[1], size, INK)


def ritem(s, x, y, w, kind, code_, title, why, kind_tone="gray", src=None, effect=None, acts=(), open_=False, age=None):
    """The one review anatomy (spec/04 §5). Returns the height used."""
    start = mark_start(s)
    h = 132 if open_ else 58
    if open_ and effect:
        h += 22
    s.rect(x, y, w, h, stroke=EDGE, bg=WHITE)
    k = chip(s, x + 12, y + 10, kind, kind_tone)
    c = code(s, k["x"] + k["width"] + 6, y + 10, code_)
    tx = c["x"] + c["width"] + 8
    t_ = title
    while s.tw(t_, 13) > x + w - tx - 70 and len(t_) > 8:
        t_ = t_[:-4].rstrip() + "..."
    s.t(tx, y + 10, t_, 13, INK)
    if age:
        s.t(x + w - 12, y + 12, age, 11, MUTE, anchor="r")
    if open_:
        yy = para(s, x + 12, y + 38, why, chars_for(w - 30, 12), 12, TXT2)
        if src:
            s.t(x + 12, yy + 2, "evidência:", 11, MUTE)
            cc = code(s, x + 76, yy, src)
            prov(s, cc["x"] + cc["width"] + 6, yy, "observado")
            yy += 24
        if effect:
            s.t(x + 12, yy + 2, "Se aceitar: " + effect, 12, INK)
            yy += 22
        buttons(s, x + 12, y + h - 38, acts)
    else:
        t2 = why
        while s.tw(t2, 12) > w - 260 and len(t2) > 8:
            t2 = t2[:-4].rstrip() + "..."
        s.t(x + 12, y + 35, t2, 12, TXT2)
        buttons(s, x + w - 12, y + 26, acts, anchor="r")
    grouped(s, start)
    return h


def kpi(s, x, y, w, value, label_, h=64):
    s.rect(x, y, w, h, stroke=EDGE, bg=WHITE)
    s.t(x + 14, y + 8, str(value), 22, INK)
    s.t(x + 14, y + 40, label_, 11, TXT2)


def board(s, x, y, w, cols, card_h=78):
    """cols: (title, [(code, text, chips)]) — chips: str, "label|kind", or "x:label" (extension). Chips wrap to new lines
    inside narrow columns and the card grows. Returns bottom y."""
    n = len(cols)
    cw = (w - (n - 1) * 8) / n

    def chip_w(ch):
        return s.tw(ch[2:] if ch.startswith("x:") else ch.split("|")[0], 11 if ch.startswith("x:") else 10) + 16

    def layout(chips):
        rows_, cur, used = [], [], 0
        for ch in chips or []:
            cwid = chip_w(ch)
            if cur and used + cwid > cw - 24:
                rows_.append(cur)
                cur, used = [], 0
            cur.append(ch)
            used += cwid + 4
        if cur:
            rows_.append(cur)
        return rows_

    heights = [[card_h + max(0, len(layout(c[2])) - 1) * 24 for c in cards] for _, cards in cols]
    bottom = y
    for i, (title, cards) in enumerate(cols):
        x0 = x + i * (cw + 8)
        hh = 34 + (sum(heights[i]) + 6 * len(cards) if cards else card_h + 6) + 4
        s.rect(x0, y, cw, hh, stroke=SIDE_BG, bg=SIDE_BG)
        s.t(x0 + 10, y + 10, title.upper(), 10, MUTE)
        yy = y + 34
        for (c_, text, chips), ch_h in zip(cards, heights[i]):
            s.rect(x0 + 6, yy, cw - 12, ch_h, stroke=LINE, bg=WHITE)
            code(s, x0 + 12, yy + 6, c_)
            t_ = text
            while s.tw(t_, 12) > cw - 30 and len(t_) > 8:
                t_ = t_[:-4].rstrip() + "..."
            s.t(x0 + 12, yy + 29, t_, 12, INK)
            cy = yy + 52
            for line in layout(chips):
                ccx = x0 + 12
                for ch in line:
                    e = xchip(s, ccx, cy, ch[2:]) if ch.startswith("x:") else \
                        chip(s, ccx, cy + 1, ch.split("|")[0], ch.split("|")[1] if "|" in ch else "gray", size=10, h=18)
                    ccx += e["width"] + 4
                cy += 24
            yy += ch_h + 6
        bottom = max(bottom, y + hh)
    return bottom


def steps(s, x, y, items, w=None):
    """Live job steps: (state, text, right). state ok | run | err | wait | skip."""
    for st, text, right in [(i + (None,))[:3] for i in items]:
        if st == "ok":
            s.oval(x, y + 1, 18, 18, stroke=ACCENT["green"][0], bg=ACCENT["green"][1])
            check_line(s, x + 3, y + 4)
        elif st == "run":
            s.oval(x, y + 1, 18, 18, stroke=ACCENT["blue"][0], bg=WHITE, sw=2)
            s.oval(x + 6, y + 7, 6, 6, stroke=ACCENT["blue"][0], bg=ACCENT["blue"][0])
        elif st == "err":
            s.oval(x, y + 1, 18, 18, stroke=ACCENT["red"][0], bg=ACCENT["red"][1])
            s.line([(x + 5, y + 6), (x + 13, y + 14)], stroke=ACCENT["red"][0], sw=2)
            s.line([(x + 13, y + 6), (x + 5, y + 14)], stroke=ACCENT["red"][0], sw=2)
        else:
            s.oval(x, y + 1, 18, 18, stroke=EDGE, bg=WHITE)
        s.t(x + 28, y + 1, text, 13, MUTE if st == "skip" else INK)
        if right:
            if w:
                s.t(x + w, y + 2, right, 11, MUTE, anchor="r")
            else:
                s.t(x + 34 + s.tw(text, 13) + 10, y + 2, right, 11, MUTE)
        y += 28
    return y


def field(s, x, y, w, label_, value, hint=None, placeholder=False, h=32):
    s.t(x, y, label_, 11, TXT2)
    s.field(x, y + 16, w, value, size=12, h=h, placeholder=placeholder)
    if hint:
        s.t(x, y + 16 + h + 4, hint, 10, MUTE)
        return y + 16 + h + 22
    return y + 16 + h + 10


def banner_strip(s, x, y, w, text, kind="yellow", action=None):
    stroke, bg = ACCENT[kind]
    s.rect(x, y, w, 34, stroke=stroke, bg=bg)
    s.tm(x + 14, y + 17, text, 12, INK)
    if action:
        btn(s, x + w - 8, y + 4, action, anchor="r", h=26, size=11)
    return y + 44


def scrim(s, x, y, w, h):
    s.rect(x, y, w, h, stroke="#868e96", bg="#868e96", r=False, fill="hachure", opacity=35)


def dialog(s, x, y, w, h, title, close="Esc"):
    s.rect(x, y, w, h, stroke=DARK, bg=WHITE, sw=2, customData={"overlay": True})
    s.t(x + 20, y + 16, title, 16, INK)
    kbd(s, x + w - 16, y + 16, close, anchor="r")
    rule(s, x, x + w, y + 50)
    return y + 64


def toast(s, x, y, w, text, action="Desfazer   Cmd+Z"):
    s.rect(x, y, w, 40, stroke=DARK, bg=DARK)
    s.tm(x + 14, y + 20, text, 12, WHITE)
    s.tm(x + w - 14, y + 20, action, 12, "#74c0fc", anchor="r")


def payload(s, x, y, w, lines_):
    h = 16 + len(lines_) * 18
    s.rect(x, y, w, h, stroke=LINE, bg=SOFT)
    yy = y + 8
    for ln in lines_:
        s.t(x + 12, yy, ln, 11, INK, family=8)
        yy += 18
    return y + h


def week(s, x, y, w, busy, focus, hours=(8, 9, 10, 11, 12, 13, 14, 15, 16)):
    days = ["seg", "ter", "qua", "qui", "sex"]
    cw = (w - 46) / 5
    for i, d in enumerate(days):
        s.t(x + 46 + i * cw + cw / 2, y, d, 11, MUTE, anchor="c")
    yy = y + 20
    for h in hours:
        s.t(x + 36, yy + 5, f"{h}:00", 10, MUTE, anchor="r")
        for i in range(5):
            key = (i, h)
            if key in focus:
                r = s.rect(x + 46 + i * cw + 2, yy, cw - 4, 22, stroke=DARK, bg=DARK)
                s.tm(x + 46 + i * cw + 8, yy + 11, focus[key], 10, WHITE)
            else:
                s.rect(x + 46 + i * cw + 2, yy, cw - 4, 22, stroke=LINE, bg="#ced4da" if key in busy else SOFT)
        yy += 26
    return yy


# --------------------------------------------------------------------------------------------- settings and wizard
CFG = ["Visão geral", "Saúde", "Perfil", "Rotina", "Agentes", "Memória", "Fontes", "Repositórios", "Conexões", "Portas",
       "Privacidade", "Backup", "Atualização", "Novidades", "Sugestões", "Extensões", "Aparência", "Instância"]
CFG_EXT = {"Memória": "hindsight", "Repositórios": "git_repos"}


def settings(s, sid, fx, fy, H, cur, sub="", actions=(), xactions=()):
    """Configurações shell: app shell, then the section list on the left of the content. Returns (x, y, w)."""
    x, y, w = app(s, sid, fx, fy, H, "config", "Configurações · " + cur, sub, actions, xactions)
    ly = y
    for name in CFG:
        on = name == cur
        if on:
            s.rect(x - 6, ly - 3, 164, 24, stroke=LINE, bg=SIDE_BG)
        if name in CFG_EXT:
            s.line([(x - 6, ly - 3), (x - 6, ly + 21)], stroke=EXT_C, sw=3)
        s.t(x + 4, ly, name, 12, INK if on else TXT2)
        if name in CFG_EXT:
            s.t(x + 150, ly + 1, "ext", 10, EXT_C, anchor="r")
        ly += 25
    return x + 180, y, w - 180


WIZ = [("Você", "Boas-vindas", "wz-inicio"), ("Você", "Você e sua rotina", "wz-voce"), ("Você", "Sobre você", "wz-sobre"),
       ("Conexões", "Seu agente", "wz-agente"), ("Conexões", "O que você quer usar", "wz-extensoes"),
       ("Conexões", "Conectores e fontes", "wz-conectores"), ("Conexões", "Memória", "wz-memoria"),
       ("Conexões", "Chaves e portas", "wz-chaves"), ("O cérebro", "A máquina", "wz-maquina"), ("O cérebro", "Instalar como app", "wz-app"),
       ("Começando", "Goals e projetos", "wz-plan"), ("Começando", "Pronto", "wz-pronto")]


def wizard(s, sid, fx, fy, H, cur, title, sub=""):
    """Configuração: steps on the left (no app sidebar). Returns (x, y, w)."""
    s.rect(fx, fy, SIDE, H, stroke=SIDE_BG, bg=SIDE_BG, r=False)
    s.rect(fx + 18, fy + 20, 20, 20, stroke=DARK, bg=DARK)
    s.t(fx + 46, fy + 19, "Configuração", 17, INK)
    y = fy + 62
    g = ""
    idx = [w_[2] for w_ in WIZ].index(cur)
    for i, (grp, name, wid) in enumerate(WIZ):
        if grp != g:
            s.t(fx + 20, y, grp.upper(), 10, MUTE)
            y += 20
            g = grp
        if wid == cur:
            s.rect(fx + 8, y - 3, SIDE - 16, 26, stroke=LINE, bg=WHITE)
        if i < idx:
            check_line(s, fx + 18, y + 3)
        elif i == idx:
            s.oval(fx + 19, y + 5, 9, 9, stroke=DARK, bg=DARK)
        s.t(fx + 38, y + 2, name, 13, INK if wid == cur else TXT2)
        if wid == "wz-memoria":
            s.t(fx + SIDE - 16, y + 4, "ext", 10, EXT_C, anchor="r")
            s.line([(fx + 8, y - 3), (fx + 8, y + 23)], stroke=EXT_C, sw=3)
        if wid in ("wz-extensoes", "wz-app"):
            s.t(fx + SIDE - 16, y + 4, "novo", 10, CORE_C, anchor="r")
        y += 28
    para(s, fx + 20, fy + H - 70, "Cada passo fica acessível depois em Configurações › Visão geral.", 30, 11, MUTE)
    x = fx + SIDE + 50
    w = 760
    s.t(x, fy + 30, title, 22, INK)
    if sub:
        s.t(x, fy + 64, sub, 13, TXT2)
    rule(s, x, x + w, fy + 92)
    bx = fy + H - 60
    rule(s, x, x + w, bx - 12)
    btn(s, x, bx, "Voltar")
    buttons(s, x + w, bx, [("Pular", False), ("Continuar   Cmd+Enter", True)], anchor="r")
    return x, fy + 112, w


# --------------------------------------------------------------------------------------------- registry, notes
SCREENS: list[dict] = []


def reg(sid, code_, H=MIN_H, W_=FW):
    def deco(fn):
        SCREENS.append(dict(id=sid, code=code_, H=H, W=W_, fn=fn))
        return fn
    return deco


LAYER = {"c": ("CORE", CORE_C), "x": ("EXT", EXT_C), "l": ("DEPOIS", LATER_C)}


def notes_col(s, fx, fy, sid, fw=FW, colw=430):
    """The explanation column right of a frame, from meta.json: numbered notes coloured by owner, then what happens
    without the extension and which extensions insert something here (computed)."""
    m = BY_ID[sid]
    x = fx + fw + 30
    y = fy
    ch = int(colw / 8.3)
    for n, nt in enumerate(m["notes"], 1):
        word, col = LAYER[nt["layer"]]
        if nt["layer"] != "c" and nt.get("ext"):
            word += " · " + nt["ext"]
        o = s.oval(x, y, 26, 26, stroke=col, bg=col, eid=s.uid("nt"))
        num = s.tm(x + 13, y + 13, str(n), 13, WHITE, anchor="c")
        hd = s.t(x + 36, y + 3, word, 11, col)
        body = wrap(nt["text"], ch)
        tx = s.t(x + 36, y + 20, "\n".join(body), 15, NOTE, HAND)
        s.group(o, num, hd, tx)
        y += 24 + len(body) * 15 * 1.25 + 18
    if m["off"] and m["off"] != "—":
        y += 6
        hd = s.t(x, y, "SEM A EXTENSÃO", 11, EXT_C)
        body = wrap(m["off"], ch + 4)
        tx = s.t(x, y + 18, "\n".join(body), 14, TXT2)
        s.group(hd, tx)
        y += 18 + len(body) * 14 * 1.25 + 18
    touch = [k for k, v in META["matrix"].items() if sid in v["touch"]]
    if touch:
        hd = s.t(x, y, "EXTENSÕES QUE INSEREM ALGO AQUI (CALCULADO)", 11, EXT_C)
        cx, cy = x, y + 20
        for k in touch:
            if cx + s.tw(k, 11) + 20 > x + colw:
                cx, cy = x, cy + 26
            e = xchip(s, cx, cy, k)
            cx += e["width"] + 6
        y = cy + 34
    if m["keys"]:
        s.t(x, y, "ATALHOS", 11, MUTE)
        y += 20
        for k, t_ in m["keys"]:
            kk = kbd(s, x, y, k)
            s.t(kk["x"] + kk["width"] + 8, y + 1, t_, 12, TXT2)
            y += 24
    return y


def screen_title(s, x, y, sid, code_, w=FW):
    m = BY_ID[sid]
    own = m["own"]
    head = f"{code_} · {m['t']}"
    s.t(x, y, head, 24, INK)
    hx = x + s.tw(head, 24) + 16
    if own == "doc":
        e = tag(s, hx, y + 5, "GUIA", DARK, anchor="l")
    elif own == "core":
        e = tag(s, hx, y + 5, "CORE", CORE_C, anchor="l")
    elif own == "later":
        e = tag(s, hx, y + 5, "DEPOIS DO 3.0 · " + (m["ext"] or ""), LATER_C, anchor="l")
    elif own == "community":
        e = tag(s, hx, y + 5, "EXTENSÃO DO USUÁRIO · " + m["ext"], EXT_C, anchor="l")
    else:
        e = tag(s, hx, y + 5, "EXTENSÃO · " + m["ext"], EXT_C, anchor="l")
    meta_ = ("" if own == "doc" else m["route"]) + (f"   ·   tecla {m['key']}" if m["key"] else "") + (f"   ·   {m['rulings']}" if m["rulings"] else "")
    if meta_.strip():
        s.t(e["x"] + e["width"] + 14, y + 6, meta_, 12, MUTE)
    yy = para(s, x, y + 36, m["what"], int(w / 7.6), 14, TXT2, 1.4)
    if m["who"]:
        yy = para(s, x, yy + 2, "Quem usa: " + m["who"], int(w / 7.2), 12, MUTE, 1.4)
    return yy
