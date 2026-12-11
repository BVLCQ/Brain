"""Build Excalidraw scene files (.excalidraw) from Python.

Shapes get centred, container-bound labels; arrows bind to shapes and can carry
labels. Text boxes are sized with `measure(line, font_size, font_family) -> px`.
Pass a real measurer (see fonts_js / measure_js / table_measure: canvas
measureText inside the Excalidraw page, after the fonts load) for exact boxes.
The default estimate over-sizes text boxes so glyphs never clip.
Bindings use the legacy shape ({elementId, focus, gap}); Excalidraw's restore()
migrates it. Fractional indices are left for the editor to assign.
"""
from __future__ import annotations

import json
import random
import time
from pathlib import Path

VIRGIL, HELVETICA, CASCADIA, EXCALIFONT, NUNITO, LILITA, COMIC_SHANNS = 1, 2, 3, 5, 6, 7, 8
FONT_NAMES = {1: "Virgil", 2: "Helvetica", 3: "Cascadia", 5: "Excalifont",
              6: "Nunito", 7: "Lilita One", 8: "Comic Shanns"}
LINE_HEIGHT = 1.25
INK = "#1e1e1e"
MUTED = "#868e96"
# Excalidraw's own palette: (stroke, background)
PALETTE = {
    "black": (INK, "transparent"),
    "red": ("#e03131", "#ffc9c9"),
    "green": ("#2f9e44", "#b2f2bb"),
    "blue": ("#1971c2", "#a5d8ff"),
    "yellow": ("#f08c00", "#ffec99"),
    "violet": ("#6741d9", "#d0bfff"),
    "gray": (MUTED, "#e9ecef"),
}


def estimate_width(line: str, size: float, family: int) -> float:
    """Generous width guess for when no browser measurement is available."""
    return len(line) * size * 0.62


class Scene:
    def __init__(self, measure=estimate_width, seed: int = 1):
        self.elements: list[dict] = []
        self._by_id: dict[str, dict] = {}
        self._rng = random.Random(seed)
        self._measure = measure
        self._now = int(time.time() * 1000)

    # -- primitives -------------------------------------------------------
    def _add(self, eid, etype, x, y, w, h, stroke=INK, bg="transparent", **extra):
        if eid in self._by_id:
            raise ValueError(f"duplicate element id: {eid}")
        el = {
            "id": eid, "type": etype, "x": x, "y": y, "width": w, "height": h,
            "angle": 0, "strokeColor": stroke, "backgroundColor": bg,
            "fillStyle": "solid", "strokeWidth": 2, "strokeStyle": "solid",
            "roughness": 1, "opacity": 100, "groupIds": [], "frameId": None,
            "roundness": None, "seed": self._rng.randint(1, 2**31 - 1),
            "version": 1, "versionNonce": self._rng.randint(1, 2**31 - 1),
            "isDeleted": False, "boundElements": [], "updated": self._now,
            "link": None, "locked": False,
        }
        el.update(extra)
        self.elements.append(el)
        self._by_id[eid] = el
        return el

    def _text_size(self, text, size, family):
        lines = text.split("\n")
        width = max(self._measure(line, size, family) for line in lines) + 2
        return width, len(lines) * size * LINE_HEIGHT

    def text(self, eid, x, y, text, size=20, color=INK, family=EXCALIFONT,
             align="left", valign="top", container=None):
        w, h = self._text_size(text, size, family)
        return self._add(eid, "text", x, y, w, h, stroke=color, text=text,
                         originalText=text, fontSize=size, fontFamily=family,
                         textAlign=align, verticalAlign=valign,
                         containerId=container, lineHeight=LINE_HEIGHT,
                         autoResize=True)

    def _label(self, owner, cx, cy, text, size, color, family):
        w, h = self._text_size(text, size, family)
        label = self.text(f"{owner['id']}.label", cx - w / 2, cy - h / 2, text,
                          size, color, family, "center", "middle", owner["id"])
        owner["boundElements"].append({"type": "text", "id": label["id"]})
        return label

    # -- public shapes ----------------------------------------------------
    def box(self, eid, x, y, w, h, label=None, color="black", shape="rectangle",
            size=20, family=EXCALIFONT, rounded=True, dashed=False):
        """shape: rectangle | ellipse | diamond. color: a PALETTE key."""
        stroke, bg = PALETTE[color]
        roundness = None
        if rounded and shape == "rectangle":
            roundness = {"type": 3}
        elif rounded and shape == "diamond":
            roundness = {"type": 2}
        el = self._add(eid, shape, x, y, w, h, stroke=stroke, bg=bg,
                       roundness=roundness,
                       strokeStyle="dashed" if dashed else "solid")
        if label:
            self._label(el, x + w / 2, y + h / 2, label, size, INK, family)
        return el

    def side(self, eid, which, gap=8):
        """Point just outside the middle of a shape's side, for arrow ends."""
        e = self._by_id[eid]
        x, y, w, h = e["x"], e["y"], e["width"], e["height"]
        return {"left": (x - gap, y + h / 2), "right": (x + w + gap, y + h / 2),
                "top": (x + w / 2, y - gap), "bottom": (x + w / 2, y + h + gap)}[which]

    def arrow(self, eid, points, start=None, end=None, label=None, color="black",
              size=16, family=EXCALIFONT, curved=True, dashed=False):
        """points: absolute [(x, y), ...]; start/end: ids of shapes to bind."""
        x0, y0 = points[0]
        rel = [[px - x0, py - y0] for px, py in points]
        xs, ys = [p[0] for p in rel], [p[1] for p in rel]
        stroke, _ = PALETTE[color]
        el = self._add(
            eid, "arrow", x0, y0, max(xs) - min(xs), max(ys) - min(ys),
            stroke=stroke, roundness={"type": 2} if curved else None,
            strokeStyle="dashed" if dashed else "solid", points=rel,
            lastCommittedPoint=None, startArrowhead=None, endArrowhead="arrow",
            elbowed=False, startBinding=self._bind(start, eid),
            endBinding=self._bind(end, eid))
        if label:
            # Excalidraw puts an arrow label on the middle point (odd count)
            # or on the middle of the middle segment (even count).
            n = len(points)
            if n % 2:
                mx, my = points[n // 2]
            else:
                (ax, ay), (bx, by) = points[n // 2 - 1], points[n // 2]
                mx, my = (ax + bx) / 2, (ay + by) / 2
            self._label(el, mx, my, label, size, stroke, family)
        return el

    def _bind(self, target, arrow_id):
        if target is None:
            return None
        self._by_id[target]["boundElements"].append({"type": "arrow", "id": arrow_id})
        return {"elementId": target, "focus": 0, "gap": 8}

    # -- output -----------------------------------------------------------
    def fit_below_toolbar(self, left=60, top=110):
        """Move the drawing so its top-left lands at (left, top).

        A #url= scene opens at scroll 0,0 and zoom 100%, and Excalidraw's
        toolbar and menu cover roughly the top 100 px of the viewport.
        Arrow points are relative, so shifting x/y moves everything.
        """
        dx = left - min(e["x"] for e in self.elements)
        dy = top - min(e["y"] for e in self.elements)
        for e in self.elements:
            e["x"] += dx
            e["y"] += dy
        return self

    def to_dict(self, background="#ffffff"):
        return {"type": "excalidraw", "version": 2, "source": "hermes",
                "elements": self.elements,
                "appState": {"viewBackgroundColor": background}, "files": {}}

    def save(self, path):
        path = Path(path).expanduser()
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(json.dumps(self.to_dict(), indent=1, ensure_ascii=False))
        return path


# -- measuring text inside the Excalidraw page (browser_exec js()) -----------
def text_requests(build):
    """Run build(scene) once with a recorder; return sorted (line, size, family)."""
    seen = set()

    def rec(line, size, family):
        seen.add((line, size, family))
        return estimate_width(line, size, family)

    build(Scene(measure=rec))
    return sorted(seen)


def fonts_js(requests):
    """JS that loads every font face the drawing's text needs (js() awaits it).

    document.fonts.load(font, text) fetches the subsets that cover `text`. Without the text
    only the face covering a space loads, and characters outside it (→, ‹ ›) then measure in
    a fallback font.
    """
    chars = {}
    for line, _, f in requests:
        chars.setdefault(FONT_NAMES[f], set()).update(line)
    # Only the distinct characters: joining every line broke the harness connection at ~1,500 strings.
    payload = {fam: "".join(sorted(c)) for fam, c in chars.items()}
    return ("(async () => { const m = %s; for (const f in m) await document.fonts.load('20px \"' + f + '\"', m[f]);"
            " await document.fonts.ready; return true; })()" % json.dumps(payload))


def measure_js(requests):
    """JS returning canvas widths for `requests`, in order. Run after fonts_js."""
    payload = json.dumps([[line, size, FONT_NAMES[f]] for line, size, f in requests])
    return ("(() => { const c = document.createElement('canvas').getContext('2d'); return "
            + payload + ".map(([t, s, f]) => { c.font = s + 'px \"' + f + '\", Xiaolai, \"Segoe UI Emoji\"';"
            " return c.measureText(t).width; }); })()")


def measure_to_fixpoint(build, js, chunk=250, max_passes=40):
    """Measure every string build() asks for, re-running it until no new strings appear.

    Code that auto-wraps text measures candidate lines, and real widths change which candidates
    it tries next, so one pass leaves strings on the estimate (a 2,000-string board took 17
    passes). `js` is the browser_exec helper. Measures in chunks: one huge call broke the
    harness. Returns (measure, new_strings_per_pass).
    """
    table, passes = {}, []
    for _ in range(max_passes):
        seen = set()

        def rec(line, size, family):
            seen.add((line, size, family))
            return table.get((line, size, family)) or estimate_width(line, size, family)

        build(Scene(measure=rec))
        new = sorted(seen - set(table))
        passes.append(len(new))
        if not new:
            break
        js(fonts_js(new))
        for i in range(0, len(new), chunk):
            part = new[i:i + chunk]
            table.update(zip(part, js(measure_js(part))))
    return (lambda line, size, family: table.get((line, size, family))
            or estimate_width(line, size, family)), passes


def table_measure(requests, widths):
    """Measurer backed by measured widths; falls back to the estimate."""
    table = {tuple(r): w for r, w in zip(requests, widths)}
    return lambda line, size, family: table.get((line, size, family)) or estimate_width(line, size, family)
