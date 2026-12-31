# Accessibility report — WCAG 2.2, levels A and AA

Date: 2026-12-30 · Tasks: P10-02a (the pages), P10-02c (the keys of one letter), P10-02b (the day, §6), P10-02d (the edge of a field) · Checklist: [P10-02](../plan/checklists/P10-02.md) ·
Rulings: E-01, E-19

## 1. Verdict

**Every criterion of WCAG 2.2 AA that applies passes, as far as Chromium, axe and reading can tell.** The last one open, the edge of a field (1.4.11), was the
owner's to say, since it changes the look of every form: he picked the stronger one on 2026-12-31 (P-22). Nobody who uses a screen reader took part, and
neither did Safari or Firefox; what only they can settle says "not proven".

The suite already ran axe on every page and found nothing. What was wrong is what axe does not look at: where the keys are, and where they go.

## 2. What was wrong

| Weight | Fault | Criterion | What became of it |
|---|---|---|---|
| High | The keys' place did not show on the menus, on plain buttons (white outline on white) and on the number cards of Tarefas, on about 120 pages, in both themes; the number cards of Início and Portfólio cut the outline at their box | 2.4.7, 1.4.11 | fixed: one rule in `brain.css` |
| High | After a form was given up, a save refused, a card moved or a chip or toast taken away, the keys were lost at the top of the page | 2.4.3, 3.3.1 | fixed for who presses with the keys: `focus_helpers.js` and the dialog, the chips and the toasts. §5 says what stays |
| Medium | In a long dialog the row of presses covered the foot of a text box, or of its outline | 2.4.11 | fixed in `_dialog` |
| Medium | "O Brain está parado" reloaded itself every five seconds, under who was reading it | 2.2.1 | fixed: it asks, and moves only when Brain answers |
| Medium | The example in an empty field read 3.3:1 in the light theme | 1.4.3 | fixed: `--color-muted` |
| Medium | The edge of fields, checkboxes and round buttons is 1.5:1 in light and 1.8:1 in dark | 1.4.11 | fixed: `--brain-field-edge`, 3:1 or more on every surface, the owner's pick (P-22, P10-02d) |
| Medium | A page's keys of one letter (n, e, d) act outside a field and have no switch; who dictates to the computer sets them off with a word | 2.1.4 | fixed: a switch in Atalhos (P10-02c) |
| Low | The page of a form had the title of the page under it | 2.4.2 | fixed: the dialog's title comes first |
| Low | At 320 px Revisão and the uninstall page scrolled sideways | 1.4.10 | fixed |
| Low | "Mover" and "Editar" on a card did not say of what | 2.4.4 | fixed: the card's title describes them |
| Low | The jump menu's "nothing found" was not a status; the phone's refused code was not tied to its field | 4.1.3, 3.3.1 | fixed |
| Low | His own name, role and e-mail in Perfil told the browser to fill in nothing | 1.3.5 | fixed |

## 3. How it was looked at

- **Pages:** 193 addresses of the demo with every official extension on, dialogs that have an address included, at 1440×900 and at 390×844, in both themes. Import, switch and the
  setup are among them. The phone's own door is measured by the suite (`phone_widths_test`, `phone_test`), and the static error pages were read.
- **axe:** all its rules, the best practices too. No rule is switched off in the suite; the one thing it drops is Turbo's passing `aria-busy` on `<html>`, for a reason that still holds.
- **Measured by script:** the contrast of every text, example, field's edge and outline; a walk by Tab through each page, asking of each stop whether its outline is there and not covered. Whether it is whole, the route sweep asks of each control: no box around may end before the outline does;
  the width at 320 px; the text spacing of 1.4.12; the names of all controls.
- **By hand in the browser:** forms, gates, refusals, the card, chips, toasts, the drawer and the jump menu by the keyboard; forced colours on five pages.

## 4. By criterion

"Pass" is what the means above show. "Suite" is a test that runs in CI.

| Criterion | Result | Where |
|---|---|---|
| 1.1.1 Non-text content | pass | axe; icons beside words are hidden, those alone are named |
| 1.2.1 to 1.2.5 Audio and video | not applicable | there is none |
| 1.3.1 Info and relationships | pass | axe; headings in order in the suite |
| 1.3.2 Meaningful sequence | pass | the walk by Tab, both sizes |
| 1.3.3 Sensory characteristics | pass | the texts read |
| 1.3.4 Orientation | pass | nothing locks it |
| 1.3.5 Identify input purpose | fixed here | Perfil; the setup had it |
| 1.4.1 Use of colour | pass | a late date, a status and a badge have words |
| 1.4.2 Audio control | not applicable | |
| 1.4.3 Contrast, text | fixed here | examples of empty fields; every other text measured |
| 1.4.4 Resize text | pass | at 320 px, which is 400% |
| 1.4.5 Images of text | pass | none |
| 1.4.10 Reflow | fixed here | the suite measures every page at 320 px; boards and tables scroll in their own strip |
| 1.4.11 Non-text contrast | fixed here | outlines and the edge of every field at rest, measured by the suite in both themes on every page the sweep opens, and on the page where a phone comes in; dialogs and collapsed parts share the same rule |
| 1.4.12 Text spacing | pass | only titles cut with "…" get cut sooner, and each is whole on its own page |
| 1.4.13 Content on hover or focus | pass | only the browser's own `title` |
| 2.1.1 Keyboard, 2.1.2 No trap | fixed here | the walk; `keyboard_test`; the whole day, §6: the answers of a question could not be picked by the keys |
| 2.1.4 Character key shortcuts | fixed (P10-02c) | "Teclas de uma letra", in Atalhos, turns off every key of one character, the extensions' too; what each pressed is still a control that Tab reaches (`letter_keys_test`, in integration and in the browser). They are quiet while he types |
| 2.2.1 Timing adjustable | fixed here | `/parado` |
| 2.2.2 Pause, stop, hide | pass | what moves is a job at work; reduced motion stops the rest |
| 2.3.1 Three flashes | pass | nothing flashes |
| 2.4.1 Bypass blocks | pass | landmarks and headings; there is no "skip to the content" link |
| 2.4.2 Page titled | fixed here | dialogs |
| 2.4.3 Focus order | fixed here | §2 |
| 2.4.4 Link purpose | fixed here | cards |
| 2.4.5 Multiple ways | pass | the menu, the jump menu, the links between records |
| 2.4.6 Headings and labels | pass | the names read |
| 2.4.7 Focus visible | fixed here | the suite focuses every control, and asks that nothing cuts its outline |
| 2.4.11 Focus not obscured | fixed here | long dialogs |
| 2.5.1 Pointer gestures, 2.5.4 Motion | not applicable | none |
| 2.5.2 Pointer cancellation | pass | acts are on the click |
| 2.5.3 Label in name | pass | axe and the names read |
| 2.5.7 Dragging movements | pass | a card has ← and →, a focus block has Ajustar |
| 2.5.8 Target size | pass | axe, 24 px; 44 px on his phone |
| 3.1.1, 3.1.2 Language | pass | `pt-BR` on every page; names of products apart, nothing is in another language |
| 3.2.1, 3.2.2 On focus, on input | pass | no field sends or leaves by itself |
| 3.2.3, 3.2.4 Consistent navigation and identification | pass | one menu (`lib/nav.rb`), one word per act |
| 3.2.6 Consistent help | pass | `?` stands in the same corner of every page |
| 3.3.1 Error identification | fixed here | the keys go to the first field that is wrong, and its error is read with it. When the only wrong field is one that searches as he types (people, projects), they do not: its list would open over the error, which is under the field and tied to it |
| 3.3.2 Labels or instructions | pass | axe; hints are tied to their fields |
| 3.3.3 Error suggestion | pass | a refused date shows examples |
| 3.3.4 Error prevention | pass | gates, and Desfazer |
| 3.3.7 Redundant entry | pass | a refused form comes back filled in; the setup asks nothing twice |
| 3.3.8 Accessible authentication | pass | no password: the computer opens signed in, and the phone's code may be pasted or read by the camera |
| 4.1.2 Name, role, value | pass | axe; no control without a name |
| 4.1.3 Status messages | not proven | the regions are there; whether a reader says a toast that arrives with a new page needs one |

## 5. Not proven

- **A screen reader.** Nobody heard Brain through VoiceOver, NVDA or TalkBack. The first things to listen to: a toast after a save that opens another page, the combobox, and a job's progress.
- **Safari and Firefox.** Every measure is Chromium's.
- **The keys after some answers.** The helper acts only when Enter or a key made the press, on the page that the press brings. It leaves the keys where the browser does after a press of the mouse, after an
  answer that changes a part of the page and takes the pressed control away (a revoked token's row), and after the browser's own Voltar.
- **A person's day.** The two walks of §6 were driven by a script that presses real keys and moves a real pointer in Chromium, and judged by what it met. No owner timed them.

## 6. The daily loop

The day as the guide tells it, on the bakery, in Chromium, on 2026-12-31. Each step starts on the page of its area, whose own way there is one key (`1` to `0`) or one click (two
at 390 px: the menu and the page). Text that is typed is not counted, since it is the same both ways. "Tab ×9" is nine keys.

### By the keyboard alone and by the mouse alone, 1440×900, after the fixes

| Step | Keys | Which | Clicks | Which |
|---|---|---|---|---|
| Answer a question with another option | 6 | Tab ×3, ↓, `r`, `a` | 3 | the option, Responder, Aceitar |
| Answer in his own words, on its page | 3 | its letter, ⌘↵, `a` | 3 | Outra coisa, Enviar, Aceitar |
| Accept a proposal | 1 | `a` | 1 | Aceitar |
| Refuse with the reason, and undo | 3 | `x`, ⌘↵, ⌘Z | 3 | Rejeitar, Aceitar, Desfazer |
| Create a task | 2 | `n`, ⌘↵ | 2 | Nova tarefa, Criar |
| Move a card, and undo | 3 | →, `]`, ⌘Z | 2 | the drag (or ▶), Desfazer |
| Edit the title from the board | 3 | ↵, `e`, ⌘↵ | 3 | the card, Editar, Salvar |
| Close with how it went, from the board | 3 | →, `d`, ⌘↵ | 2 | ✓, Concluir |
| Reopen | 1 | `o` | 1 | Reabrir |
| Filter by Fazendo | **6** | Shift+Tab ×5, ↵ | 1 | the number card |
| From the board to Lista | **12** | Shift+Tab ×11, ↵ | 1 | Lista |
| Project, deliverable, progress declared, undo | **22** | Tab ×9, ↵, Tab ×8, ↵, `g`, ⌘↵, ⌘Z | 5 | project, deliverable, Declarar, Salvar, Desfazer |
| Move an opportunity, and undo | **8** | Tab ×4, ↵, its letter, ⌘↵, ⌘Z | 5 | Mover, the list and the stage, Mover, Desfazer |
| Quick note, and undo | 3 | `n`, ⌘↵, ⌘Z | 3 | Nota rápida, Guardar, Desfazer |
| Bring a file | 2 | ⌘↵, after its path is typed and the box reached by Tab | 2 | the box, Enviar; **the path is typed too** |
| Ask the agent to read the inbox | 1 | `a` | 1 | Pedir ao agente agora |
| New decision, and undo | 3 | `n`, ⌘↵, ⌘Z | 3 | Nova decisão, Registrar, Desfazer |
| Register a win, and undo | 3 | `n`, ⌘↵, ⌘Z | 3 | Registrar, Registrar, Desfazer |
| Jump to a record | 2 | ⌘K, ↵ | 2 | Ir para…, the row |
| Ask Brain | **10** | ⌘K, ↓ ×6, ↵, ↵, Esc | 4 | Ir para…, Perguntar ao Brain, Perguntar, ✕ |
| Undo from Atividade | 7 | `` ` ``, Tab ×4, ↵, Esc | 3 | Atividade, Desfazer, ✕ |
| Dark theme | **27** | Tab ×15, ↵, Tab ×10, ↵ | 2 | Aparência, Escuro |
| The page of Agentes | 6 | Tab ×5, ↵ | 1 | Agentes |
| Plan the week, open a block's form and leave it, take the block out, undo | 7 | `r`, `j`, ↵, `e`, Esc, `x`, ⌘Z | 6 | Planejar, the block, Ajustar, Cancelar, Tirar, Desfazer |
| Make a report and export it | 5 | `n`, Tab ×2, ↵, `e` | 2 | Gerar, Exportar |

**Sums: 149 keys, 64 clicks.** Of the 149, 82 are Tab or ↓ that only walk, and 53 of those are in three steps: Lista, Planejamento and the theme.

At 390×844 every step the mouse walked works, with no page wider than the screen. A press costs the same as on the wide screen, plus one: a form does not take the focus there, so that the
phone's keyboard does not jump over it, and the field is a tap more. By design no key acts there (E-21).

A door was not walked by hand, because a real one reaches a real agent. The project's own tests do it with the fake agent, and nothing is sent: each item opens by its key and is approved alone, on its exact words,
by its button (`export_drive_test`, `focus_test`). Its key was not pressed on a door, only on other gates (`daily_loop_test`).

### What the walks found

| Weight | By | Fault | What became of it |
|---|---|---|---|
| High | both | Desfazer on a win just registered led to "não encontrado", with no menu | fixed: it leads to the wins |
| High | keys | On a question, Outra coisa opened its box with the keys outside it: the first `a` he typed chose option A | fixed |
| High | keys | With Atividade open over Revisão, `r` and `x` acted on the item under it | fixed: only the drawer's keys, ⌘K and the toast's act |
| High | keys | In Foco, `j` went to block 2 and `x` took block 1 out; in Decisões, `s` replaced the open decision from another row | fixed: the key is quiet until ↵ picks the row |
| High | keys | The options of a question in Revisão could not be picked: ↓ went to the next item | fixed |
| Medium | keys | Every return to a list started at the first card, and every project he chose started again at the top of the page | fixed |
| Medium | both | A form given up led to the record's page, not to the filtered board or the tab he opened it from | fixed |
| Medium | keys | The board of opportunities had no j, k, ← → or ↵, though the contract says so | fixed |
| Medium | both | "O agente vai processar…" with no agent connected, and then a card "concluído" | fixed: it says that nobody will read the inbox, and why |
| Medium | both | A note he had taken back stayed under "Novos", and counted | fixed |
| Medium | keys | The reason's dialog opened on ✕, so the first letters were lost; Editar wrote before the title | fixed |
| Medium | keys | Atividade opened on ✕ the first time, and closing it lost his place | fixed |
| Medium | both | A file comes in only by its typed path | fixed: "Escolher arquivos" and dropping on the box (P-23, P3-12d) |

### Listed, not fixed

Each would change a screen he picked, or is his to say. Worst first.

| Weight | What | Recommendation |
|---|---|---|
| Medium | A saved form lands on its record: closing three tasks from the board is three trips back | save from the board, stay on the board, as a moved card does |
| Medium | Esc on a form with text in it throws the text away and says nothing | ask once, when something was typed |
| Medium | In the jump menu, "Perguntar ao Brain" is the last row, and a question with "?" and ↵ opens the first record found | with a "?", put it first |
| Medium | Ir para finds records of "reforma", and Perguntar says "Não consta" of the same word | let its answer point to the records found by title |
| Low | Lista, the filters and the themes are many Tabs away | a letter for Lista; issues 441 and 442 may settle the rest |
| Low | Changing the theme loads the page again and loses the keys' place | change it with no reload |
| Low | Esc goes back only where a Voltar is on screen, and a record's page has none (E-05 says "closes or goes back") | a Voltar on records |
| Low | Accepting a proposal has no Desfazer in its toast; the way back is on the task's own line in Atividade | say so in the toast |
| Low | Nova fonte with no source extension on shows an empty list, and "Falta o parâmetro kind."; Nova oportunidade with no area says "área ''" | say what to turn on, or create, first |
| Low | On a card, ◀ ✓ ▶ are 24×24 px and 2 px apart: they pass 2.5.8, and are easy to miss by one | 4 px more between them |
