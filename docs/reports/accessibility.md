# Accessibility report — WCAG 2.2, levels A and AA

Date: 2026-12-30 · Tasks: P10-02a (the pages), P10-02c (the keys of one letter), P10-02b (the day, still to come) · Checklist: [P10-02](../plan/checklists/P10-02.md) ·
Rulings: E-01, E-19

## 1. Verdict

**Brain does not meet WCAG 2.2 AA yet: one criterion is open, and the others that apply pass, as far as Chromium, axe and reading can tell.** The edge of a field is
too light (1.4.11): darkening it changes the look of every form, so it is the owner's to say ([Q-149](../plan/QUESTIONS.md)). Nobody who uses a screen reader took part, and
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
| Medium | The edge of fields, checkboxes and round buttons is 1.5:1 in light and 1.8:1 in dark | 1.4.11 | **open**: Q-149 |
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
| 1.4.11 Non-text contrast | **does not pass** | outlines fixed here and in the suite; the edge of fields is Q-149 |
| 1.4.12 Text spacing | pass | only titles cut with "…" get cut sooner, and each is whole on its own page |
| 1.4.13 Content on hover or focus | pass | only the browser's own `title` |
| 2.1.1 Keyboard, 2.1.2 No trap | pass | the walk; `keyboard_test`; the whole day is P10-02b |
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
- **A whole day** by the keyboard alone and by the mouse alone: P10-02b.

## 6. The daily loop

P10-02b writes here.
