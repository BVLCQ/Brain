"""UI wireframe helpers on top of excalidraw_scene.Scene (proven on a 7-screen, 794-element board).

    from wireframe_kit import W, ACCENT, INK, MUTE
    def build(s0):
        s = W(measure=s0._measure)          # text_requests()/table_measure() work unchanged
        with s.frame("s1", 0, 0, 1200, 800, "1 · Screen name"):
            ...                               # children get frameId and roughness 0
        s.note(1240, 0, 1, "Note text")       # hand-drawn, outside frames
        return s

Rules baked in (all verified on the live canvas, 2026-12-03):
- The board page re-centres container-bound text and ignores textAlign/verticalAlign, so lab()
  binds only centred labels; left/top labels become free text grouped with their box.
- Frame elements are added after their children (on leaving the `with` block).
- Small ellipses get unbound, grouped numbers: an ellipse's bound-text width is tiny and wraps.
- Checkmarks and chevrons are drawn as lines: symbol glyphs fall back to system fonts.
"""
from __future__ import annotations

import sys
from contextlib import contextmanager
from pathlib import Path

_HERE = str(Path(__file__).resolve().parent)
if _HERE not in sys.path:
    sys.path.insert(0, _HERE)

from excalidraw_scene import EXCALIFONT, LINE_HEIGHT, NUNITO, PALETTE, Scene  # noqa: E402

UI, HAND = NUNITO, EXCALIFONT
INK = "#1e1e1e"
TXT2 = "#495057"
MUTE = "#868e96"
LINE = "#dee2e6"
EDGE = "#adb5bd"
BAR = "#f1f3f5"
SOFT = "#f8f9fa"
DARK = "#343a40"
WHITE = "#ffffff"
NOTE = "#c2255c"      # annotation ink: pink, so it never reads as UI state
NOTE_BG = "#fff0f6"
HATCH = "#fcc419"
# (stroke, light fill) pairs for chips and cards
ACCENT = {
    "yellow": ("#f08c00", "#fff3bf"),
    "violet": ("#6741d9", "#e5dbff"),
    "blue": ("#1971c2", "#d0ebff"),
    "green": ("#2f9e44", "#d3f9d8"),
    "gray": ("#868e96", "#f8f9fa"),
    "red": ("#e03131", "#ffe3e3"),
    "orange": ("#e8590c", "#fff4e6"),
}
PALETTE["ink"] = (INK, "transparent")
PALETTE["note"] = (NOTE, NOTE_BG)
PALETTE["mute"] = (MUTE, "transparent")


class W(Scene):
    def __init__(self, measure, seed=7, prefix=""):
        """prefix: put on every generated id (shapes, texts, groups, marks, notes). Use a unique
        one when merging a new section into a board that already holds an earlier build: the
        counters restart at 1, and a shared group id would fuse groups across sections."""
        super().__init__(measure=measure, seed=seed)
        self.cur = None
        self.n = 0
        self.prefix = prefix
        self.warn: list[str] = []

    # -- plumbing ---------------------------------------------------------
    def uid(self, p="e"):
        self.n += 1
        return f"{self.prefix}{p}-{self.n}"

    def _add(self, eid, etype, x, y, w, h, stroke=INK, bg="transparent", **extra):
        if self.cur and etype != "frame":
            extra.setdefault("frameId", self.cur)
        extra.setdefault("roughness", 0 if self.cur else 1)
        return super()._add(eid, etype, x, y, w, h, stroke=stroke, bg=bg, **extra)

    def get(self, eid):
        return self._by_id[eid]

    @contextmanager
    def frame(self, fid, x, y, w, h, name):
        prev, self.cur = self.cur, fid
        try:
            yield
        finally:
            self.cur = prev
            self._add(fid, "frame", x, y, w, h, stroke="#bbbbbb", bg="transparent", name=name,
                      roughness=0, strokeWidth=2, frameId=None)

    def group(self, *els):
        g = self.uid("g")
        for e in els:
            e["groupIds"] = e["groupIds"] + [g]
        return g

    # -- text -------------------------------------------------------------
    def tw(self, text, size=14, family=UI):
        return self._text_size(text, size, family)[0]

    def t(self, x, y, text, size=14, color=INK, family=UI, anchor="l", eid=None):
        """Free text; anchor l/c/r means x is its left edge, centre or right edge."""
        w, _ = self._text_size(text, size, family)
        if anchor == "c":
            x -= w / 2
        elif anchor == "r":
            x -= w
        align = {"l": "left", "c": "center", "r": "right"}[anchor]
        return self.text(eid or self.uid("t"), x, y, text, size, color, family, align)

    def tm(self, x, ymid, text, size=14, color=INK, family=UI, anchor="l", eid=None):
        """Free text vertically centred on ymid."""
        h = len(text.split("\n")) * size * LINE_HEIGHT
        return self.t(x, ymid - h / 2, text, size, color, family, anchor, eid)

    def fit(self, text, size, avail, family=UI, where=""):
        w = self.tw(text, size, family)
        if w > avail + 0.5:
            self.warn.append(f"{where}: {text!r} {w:.0f}px > {avail:.0f}px")
        return w

    # -- shapes -----------------------------------------------------------
    def rect(self, x, y, w, h, stroke=EDGE, bg="transparent", sw=1, dashed=False, r=True,
             fill="solid", eid=None, **kw):
        return self._add(eid or self.uid("r"), "rectangle", x, y, w, h, stroke=stroke, bg=bg,
                         strokeWidth=sw, strokeStyle="dashed" if dashed else "solid",
                         roundness={"type": 3} if r else None, fillStyle=fill, **kw)

    def oval(self, x, y, w, h, stroke=EDGE, bg="transparent", sw=1, eid=None):
        return self._add(eid or self.uid("o"), "ellipse", x, y, w, h, stroke=stroke, bg=bg,
                         strokeWidth=sw, roundness=None, fillStyle="solid")

    def line(self, pts, stroke=LINE, sw=1, dashed=False, eid=None):
        x0, y0 = pts[0]
        rel = [[px - x0, py - y0] for px, py in pts]
        xs, ys = [p[0] for p in rel], [p[1] for p in rel]
        return self._add(eid or self.uid("l"), "line", x0, y0, max(xs) - min(xs), max(ys) - min(ys),
                         stroke=stroke, strokeWidth=sw, strokeStyle="dashed" if dashed else "solid",
                         points=rel, lastCommittedPoint=None, startBinding=None, endBinding=None,
                         startArrowhead=None, endArrowhead=None, roundness=None)

    def lab(self, owner, text, size=14, color=INK, family=UI, align="center", valign="middle", pad=8):
        """Label inside a box: bound when centred, else free text grouped with the box."""
        w, h = self._text_size(text, size, family)
        ox, oy, ow, oh = owner["x"], owner["y"], owner["width"], owner["height"]
        inner = ow - 2 * max(pad, 5)
        if w > inner + 0.5:
            self.warn.append(f"label {owner['id']}: {text!r} {w:.0f}px > {inner:.0f}px")
        x = ox + (ow - w) / 2 if align == "center" else (ox + pad if align == "left" else ox + ow - pad - w)
        y = oy + (oh - h) / 2 if valign == "middle" else (oy + pad if valign == "top" else oy + oh - pad - h)
        if align != "center" or valign != "middle":
            el = self.text(self.uid("t"), x, y, text, size, color, family, align, "top")
            self.group(owner, el)
            return el
        tid = f"{owner['id']}.label"
        el = self.text(tid, x, y, text, size, color, family, align, valign, owner["id"])
        owner["boundElements"].append({"type": "text", "id": tid})
        return el

    # -- UI components ----------------------------------------------------
    def pill(self, x, y, text, size=13, stroke=EDGE, bg=WHITE, color=INK, h=None, padx=10,
             dashed=False, sw=1, eid=None, minw=0, anchor="l"):
        """Auto-width chip with a centred bound label; anchor='r' makes x its right edge."""
        w = max(self.tw(text, size) + 2 * padx, minw)
        h = h or round(size * LINE_HEIGHT + 10)
        if anchor == "r":
            x -= w
        el = self.rect(x, y, w, h, stroke=stroke, bg=bg, sw=sw, dashed=dashed, eid=eid)
        self.lab(el, text, size, color, UI, pad=padx)
        return el

    def button(self, x, y, text, primary=False, size=15, h=38, padx=18, eid=None, anchor="l"):
        return self.pill(x, y, text, size, stroke=DARK if primary else EDGE,
                         bg=DARK if primary else WHITE, color=WHITE if primary else INK,
                         h=h, padx=padx, eid=eid, anchor=anchor)

    def field(self, x, y, w, text, size=14, h=34, placeholder=False, dashed=False, eid=None,
              bg=WHITE, valign="middle"):
        el = self.rect(x, y, w, h, stroke=EDGE, bg=bg, dashed=dashed, eid=eid)
        if text:  # an empty label would be an empty text element on the board
            self.lab(el, text, size, MUTE if placeholder else INK, UI, align="left", valign=valign, pad=10)
        return el

    def chevron(self, x, y, s=8, stroke=TXT2):
        return self.line([(x, y), (x + s / 2, y + s / 2), (x + s, y)], stroke=stroke, sw=1)

    def dropdown(self, x, y, text, size=13, h=28, dashed=False, w=None, eid=None):
        w = w or self.tw(text, size) + 44
        r = self.rect(x, y, w, h, stroke=MUTE if dashed else EDGE, bg=WHITE, dashed=dashed, eid=eid)
        self.lab(r, text, size, TXT2 if dashed else INK, UI, align="left", pad=10)
        chev = self.chevron(x + w - 20, y + h / 2 - 2, 8)
        chev["groupIds"] = list(r["groupIds"])
        return r

    def check(self, x, y, on=True, s=16, color=INK):
        b = self.rect(x, y, s, s, stroke=TXT2, bg=WHITE, r=False)
        if on:
            self.line([(x + 3.5, y + s * 0.52), (x + s * 0.42, y + s - 4), (x + s - 3, y + 3.5)],
                      stroke=color, sw=2)
        return b

    def radio(self, x, y, on=False, s=16):
        o = self.oval(x, y, s, s, stroke=TXT2, bg=WHITE)
        if on:
            self.oval(x + 4, y + 4, s - 8, s - 8, stroke=INK, bg=INK)
        return o

    def avatar(self, x, y, initials, s=32, bg="#e7f5ff", stroke="#1971c2", square=False):
        o = self.rect(x, y, s, s, stroke=stroke, bg=bg) if square else self.oval(x, y, s, s, stroke=stroke, bg=bg)
        self.group(o, self.tm(x + s / 2, y + s / 2, initials, 12, INK, UI, anchor="c"))
        return o

    def mark(self, cx, cy, n, r=13, eid=None):
        """Numbered pink callout inside a screen; the matching note() sits beside the frame."""
        o = self.oval(cx - r, cy - r, 2 * r, 2 * r, stroke=NOTE, bg=NOTE, eid=eid or f"{self.prefix}mark-{n}")
        self.group(o, self.tm(cx, cy, str(n), 13, WHITE, UI, anchor="c"))
        return o

    def note(self, x, y, n, text, size=18, eid=None):
        """Numbered handwritten note (outside frames). Returns the text element.
        Pass eid when numbering restarts per screen: the default id repeats and raises a duplicate."""
        o = self.oval(x, y + 1, 26, 26, stroke=NOTE, bg=NOTE, eid=eid or f"{self.prefix}note-{n}")
        num = self.tm(x + 13, y + 14, str(n), 13, WHITE, UI, anchor="c")
        body = self.t(x + 36, y + 1, text, size, NOTE, HAND)
        self.group(o, num, body)
        return body
