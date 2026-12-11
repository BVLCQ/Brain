#!/usr/bin/env python3
"""Brain 3 wireframe: every screen, Core and extensions, as one Excalidraw scene (stdlib only, no network).

    python3 -I build.py                     all screens_*.py modules -> scene.excalidraw
    python3 -I build.py --only screens_a    just these modules -> scene-partial-<names>.excalidraw

Text and notes come from meta.json (exported from the spec-driven screen list); the drawing of each screen lives in
screens_*.py. Ids start with b3w-.
"""
from __future__ import annotations

import importlib
import json
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import lib  # noqa: E402
from lib import FW, SCREENS, W, notes_col, screen_title  # noqa: E402

MODULES = ["screens_intro", "screens_daily", "screens_plan", "screens_ext", "screens_settings", "screens_platform",
           "screens_wizard"]
COLW = FW + 30 + 430
COLGAP = 160
SECTIONS = [
    ("A", "Comece aqui", "Como ler este board, o que é Core, as 12 extensões e suas dependências, a matriz e as lacunas.", lib.DARK),
    ("B", "Core · O dia a dia", "O shell, o Início, o Ir para, a atividade, os atalhos e o celular.", lib.CORE_C),
    ("C", "Core · Tarefas e Revisão", "Tarefas, a fila única de decisões, os cinco portões, a autonomia e o /ask.", lib.CORE_C),
    ("D", "Core · Planejamento, Documentos, Pessoas e registros", "Objetivos, originais, pessoas, decisões, conquistas, linha do tempo e áreas.", lib.CORE_C),
    ("E", "Extensões · Portfólio", "processes, opportunities e opportunity_drive. A área 5 existe só com elas ligadas.", lib.EXT_C),
    ("F", "Extensões · Foco, Relatórios e uma extensão do usuário", "focus, reports e Encomendas, uma declarativa feita pelo agente do dono.", lib.EXT_C),
    ("G", "Core · Configurações", "O Core é dono das seções; Memória (hindsight) e Repositórios (git_repos) vêm de extensões.", lib.CORE_C),
    ("H", "Core · Plataforma de extensões", "Instaladas, Loja, instalar, cadeias, desligar, criar com o agente, modo desenvolvedor.", lib.CORE_C),
    ("I", "Core · Configuração (wizard) e importação", "Os 12 passos, com os novos O que você quer usar e Instalar como app, e a importação do Brain 2 (extensão).", lib.CORE_C),
    ("K", "Core · Estados e depois do 3.0", "Falhas, banners, jobs ao vivo, toasts, modo seguro, e o Time (depois do 3.0).", lib.CORE_C),
]


def build(only=None):
    SCREENS.clear()
    for m in (only or MODULES):
        importlib.import_module(m)
    s = W(measure=lambda line, size, family: len(line) * size * (0.60 if family == 5 else 0.56), seed=7, prefix=lib.P)
    s.t(0, -170, "Brain 3 · wireframe completo · Core + extensões", 44, lib.INK)
    s.t(0, -108, "Todas as telas do 3.0 com a demo Forno & Farinha. Borda azul = Core. Borda e caixas laranja tracejadas = extensão "
            "(somem quando ela é desligada). Cinza tracejado = depois do 3.0. Notas numeradas à direita de cada tela.", 18, lib.MUTE)
    y = 0
    placed = []
    full_w = 2 * COLW + COLGAP
    for sec, title, sub, color in SECTIONS:
        items = [sc for sc in SCREENS if sc["code"].startswith(sec)]
        if not items:
            continue
        s.rect(0, y, full_w, 110, stroke=color, bg=color, r=False, eid=s.uid("banner"))
        s.t(40, y + 20, sec, 44, lib.WHITE)
        s.t(120, y + 22, title, 30, lib.WHITE)
        s.t(120, y + 66, sub, 16, "#f1f3f5")
        y += 110 + 80
        for i in range(0, len(items), 2):
            row = items[i:i + 2]
            tops = [screen_title(s, j * (COLW + COLGAP), y, sc["id"], sc["code"], FW) for j, sc in enumerate(row)]
            fy = max(tops) + 34
            bottoms = []
            for j, sc in enumerate(row):
                fx = j * (COLW + COLGAP)
                sc["fn"](s, fx, fy)
                nb = notes_col(s, fx, fy, sc["id"], fw=sc["W"])
                bottoms.append(max(fy + sc["H"], nb))
                placed.append((sc, fx, fy))
            y = max(bottoms) + 140
        y += 80
    return s, placed


def checks(s):
    frames = {e["id"]: e for e in s.elements if e["type"] == "frame"}
    out, over = [], []
    by_frame: dict[str, list] = {}
    for e in s.elements:
        fid = e.get("frameId")
        if not fid:
            continue
        f = frames[fid]
        if e["x"] < f["x"] - 1 or e["y"] < f["y"] - 1 or e["x"] + e["width"] > f["x"] + f["width"] + 1 or \
                e["y"] + e["height"] > f["y"] + f["height"] + 1:
            out.append((fid, e["id"], e["type"], (e.get("text") or "")[:30]))
        cd = e.get("customData") or {}
        if e["type"] == "rectangle" and e["width"] < f["width"] - 2 and not cd.get("tag"):
            by_frame.setdefault(fid, []).append(e)
    for fid, rects in by_frame.items():
        # everything drawn after an overlay (dialog, drawer) sits on it on purpose
        cut = next((i for i, r in enumerate(rects) if (r.get("customData") or {}).get("overlay")), None)
        if cut is not None:
            rects = rects[:cut]
        for i, a in enumerate(rects):
            ax2, ay2 = a["x"] + a["width"], a["y"] + a["height"]
            for b in rects[i + 1:]:
                bx2, by2 = b["x"] + b["width"], b["y"] + b["height"]
                ix = min(ax2, bx2) - max(a["x"], b["x"])
                iy = min(ay2, by2) - max(a["y"], b["y"])
                if ix > 3 and iy > 3:
                    a_in_b = a["x"] >= b["x"] - 1 and a["y"] >= b["y"] - 1 and ax2 <= bx2 + 1 and ay2 <= by2 + 1
                    b_in_a = b["x"] >= a["x"] - 1 and b["y"] >= a["y"] - 1 and bx2 <= ax2 + 1 and by2 <= ay2 + 1
                    if not a_in_b and not b_in_a and b.get("opacity", 100) == 100 and a.get("opacity", 100) == 100:
                        over.append((fid, a["id"], b["id"], round(ix), round(iy)))
    return out, over


def tidy(path):
    """Make the saved scene stable and scanner-friendly: round coordinates to 2 decimals and replace the random seeds and
    the timestamp with small fixed numbers, so a rebuild with no change gives the same file and no long digit run reads
    as a phone number or a CPF to the data gate."""
    scene = json.loads(path.read_text())

    def rnd(v):
        if isinstance(v, float):
            v = round(v, 2)
            return int(v) if v == int(v) else v
        if isinstance(v, list):
            return [rnd(x) for x in v]
        if isinstance(v, dict):
            return {k: rnd(x) for k, x in v.items()}
        return v

    for n, e in enumerate(scene["elements"], 1):
        e.update({k: rnd(v) for k, v in e.items()})
        e["seed"] = n
        e["versionNonce"] = n
        e["updated"] = 1
    path.write_text(json.dumps(scene, indent=1, ensure_ascii=False))


def main():
    args = sys.argv[1:]
    only = args[args.index("--only") + 1].split(",") if "--only" in args else None
    s, placed = build(only)
    out_of, over = checks(s)
    texts = [e for e in s.elements if e["type"] == "text"]
    empty = [e["id"] for e in texts if not e["text"].strip()]
    out = HERE / ("scene.excalidraw" if only is None else "scene-partial-" + "-".join(only) + ".excalidraw")
    s.save(out)
    tidy(out)
    print(f"screens {len(placed)}  elements {len(s.elements)}  empty texts {len(empty)}")
    print(f"fit warnings {len(s.warn)}")
    for w_ in s.warn[:50]:
        print("  WARN", w_)
    print(f"outside frame {len(out_of)}")
    for o in out_of[:30]:
        print("  OUT", o)
    print(f"overlaps {len(over)}")
    for o in over[:30]:
        print("  OVER", o)
    print(out)


if __name__ == "__main__":
    main()
