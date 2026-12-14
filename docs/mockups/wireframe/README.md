# Wireframe: every Brain 3 screen, Core and extensions

`scene.excalidraw` has 79 frames: 74 screens and 5 guide pages. It covers every screen of Brain 3 as the rulings stand on
2026-12-11, with what belongs to the Core and what an extension adds. It follows mockup direction A (E-08) and the
rulings, and it fixes structure, content and ownership, not colours. The visual layer is
[`../../design/ui-style.md`](../../design/ui-style.md).

To open it, drop `scene.excalidraw` on [excalidraw.com](https://excalidraw.com) or any Excalidraw. The file is read
in the browser and nothing is uploaded. Start with the guide column (A01 to A05).

## How to read it

- **Colour means only who owns a part.** Blue is the Core. Orange dashed is an extension: on a Core screen, an orange
  dashed box names the extension that adds it, and an extension's own screen has an orange frame. Everything drawn
  ships in Brain 3; nothing is deferred (N-13). Guide pages have a dark border.
- **Notes.** Each pink number on a screen matches a note in the column to its right. The note's circle colour says
  whether the point is Core or extension.
- **Below the notes.** Three blocks: what changes without the extension, which extensions insert something on the
  screen (computed by drawing it with and without each one), and the keys.
- Keys read Cmd on macOS and Ctrl on Linux and Windows (N-10). No screen shows a command line (L-07). All data is the
  bakery demo (A-07).

| Column | What it holds |
|---|---|
| A | Guide: how to read the board, the Core, the 12 official extensions and their dependency graph, the extension × screen matrix, the open questions it raised |
| B, C, D | Core: Início, Ir para, activity, keys, mobile; Tarefas, Revisão and its gates, `/ask`; Planejamento, Documentos, Pessoas, records, Áreas |
| E, F | Extensions: Portfólio (`processes`, `opportunities`, `opportunity_drive`), Foco, Relatórios, and Encomendas as a user-made declarative extension |
| G | Configurações: the Core owns the sections; Memória (`hindsight`) and Repositórios (`git_repos`) come from extensions |
| H | The extension platform: installed list, store, install, chains, turning off, building with an agent, developer mode |
| I, K | The 12-step setup wizard, the Brain 2 import (an extension), states and failures |

The questions the drawing raised are [`QUESTIONS.md`](../../plan/QUESTIONS.md) Q-13 to Q-21, answered on 2026-12-14
(rulings O-01 to O-09). Each screen shows the recommended default; three answers differ from it and the drawing is not
redrawn yet: /ask is a conversation (O-02), a door's consent is restored when its extension is turned back on (O-07),
and every page's number key can be changed (O-09).

## Changing it

The scene is generated. Edit the Python and rebuild. Do not edit the scene by hand.

```
python3 -I build.py                      # every screens_*.py -> scene.excalidraw
python3 -I build.py --only screens_wizard   # one module -> scene-partial-screens_wizard.excalidraw
```

- `meta.json` holds each screen's title, route, key, rulings, purpose, notes and the extension matrix.
- `screens_*.py` draws the screens, one module per column group. `lib.py` holds the shell, the ownership marks and
  the components.
- `excalidraw_scene.py` and `wireframe_kit.py` are the scene writer and text measurer, copied in so the build needs
  nothing but Python 3.
- The build checks for empty text, text that does not fit its box, elements outside their frame, and overlaps. One
  overlap is expected: on B04 (Atalhos), a keycap is drawn over its button on purpose.

Commit the rebuilt `scene.excalidraw` with the source change. A screen that changes in the spec changes here in the
same PR.
