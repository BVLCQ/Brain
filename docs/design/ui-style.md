# UI style: Tailwind v4 + daisyUI 5

This is the visual contract of Brain 3. It ports Brain 2's visual language (E-14, U1, U2) onto Tailwind v4 and
daisyUI 5, so the app looks like Brain while every component comes from daisyUI.

Before building a component, read three things:

- this file;
- [`keyboard.md`](keyboard.md);
- the matching pattern in the reference apps ([`sota.md`](../engineering/sota.md)).

## 1. Principles

1. **daisyUI first.** Never hand-roll what daisyUI ships (§4). Custom CSS is allowed only in the `b-*` layer (§6).
2. **Tokens only.** Raw colour values (hex, rgb, hsl, oklch) live in exactly one file,
   `app/assets/tailwind/themes.css`, inside the two theme blocks. Everything else uses semantic utilities
   (`bg-base-200`, `text-primary`, `badge-success`), the custom semantic tokens of §2, or `color-mix()` over them. A
   static test fails on a colour literal anywhere else. The five pages in `public/`, served when Rails cannot answer, are
   the exception: no stylesheet reaches them, so they carry the themes' own values, which `test/static/error_pages_test.rb`
   compares with that file.
3. **A closed type scale.** There are seven sizes and no others (§3). A static test fails on `text-[…]` arbitrary
   sizes and on any size utility outside the scale.
4. **Calm.** The page shows one primary action per area and no decorative colour. Uppercase is for section labels
   only, never for card titles (L-09). The only emoji are the established markers ☀ ⛏ ✓ ⚠.
5. **Mouse-first, keyboard-complete.** Every interactive element is a real `<a>` or `<button>` that a key can press
   ([`keyboard.md`](keyboard.md)).
6. **Same in both themes.** Every screen is checked in light and dark, and contrast meets WCAG 2.2 AA in both
   (E-19).

## 2. Setup and themes

- Use `tailwindcss-rails` (Tailwind v4 through the `tailwindcss-ruby` standalone binary, with no Node). The entry
  file is `app/assets/tailwind/application.css`, and `bin/dev` runs the watcher.
- **daisyUI is vendored.** `vendor/daisyui/daisyui.mjs` and `vendor/daisyui/daisyui-theme.mjs` are pinned to one
  5.x release. Record the version in `docs/engineering/stack.md`, and upgrade only in a PR that re-runs the
  screenshot sweep.
- The entry file has this shape:

```css
@import "tailwindcss";
@source not "../../../vendor/daisyui";
@plugin "../../../vendor/daisyui/daisyui.mjs" { themes: false; }
@import "./themes.css";      /* the ONLY file with raw colours */
@import "./tokens.css";      /* @theme: type scale, fonts, semantic aliases — no raw colours */
@import "./brain.css";       /* @layer components: the b-* layer */
```

- There are **two themes**: `brain` (light, the default) and `brain-dark` (`prefersdark: true`), each declared with
  `@plugin ".../daisyui-theme.mjs" { name: "…"; … }`. With no `data-theme` on `<html>`, the page follows the system's
  colour scheme. (The clickable prototype calls the dark theme `brain-escuro`; the app's name is `brain-dark`.)
- The server writes `data-theme` on `<html>` from `Preference#theme` (P3-13): with `auto` there is none, and the page
  follows the OS (`prefersdark`) until the owner chooses light or dark in Configurações › Aparência › Tema, or with the
  sidebar's switch (the same command, `settings.theme_set`). The choice holds in every browser he opens Brain in. The
  `theme` controller shows the switch's icon and sets the new theme at once while the server keeps it.

The colour values, but one (below), are Brain 2's tokens verbatim (`brainlib/assets/src/dashboard.css` `:root` and
`html[data-theme=dark]`). Each maps to a daisyUI theme variable as follows:

| Brain 2 token | Meaning | daisyUI variable | light | dark |
|---|---|---|---|---|
| `--bg` | page background | `--color-base-200` | `#f4f5f7` | `#0d0f13` |
| `--panel` | cards, panels, inputs | `--color-base-100` | `#ffffff` | `#151922` |
| `--line` | borders | `--color-base-300` | `#e5e8ee` | `#252b38` |
| `--ink` | text | `--color-base-content` | `#191c22` | `#e7eaef` |
| `--accent` | primary actions, links, focus | `--color-primary` | `#3b5bdb` | `#748ffc` |
| `--accent-ink` | text on primary | `--color-primary-content` | `#ffffff` | `#0d0f13` |
| `--ok` | done, healthy | `--color-success` | `#1e6b31` | `#4dab6f` |
| `--warn` | at risk, warning | `--color-warning` | `#9a4d00` | `#f5a623` |
| `--risk` | late, error | `--color-error` | `#b41e28` | `#f27272` |
| `--info` | info | `--color-info` | `#14599b` | `#5c9df2` |
| `--chip` | neutral chip | `--color-neutral` (soft) | `#eef0f4` | `#1f2530` |

The `*-content` colours (text on a solid fill) were chosen in P2-01 for AA contrast against each fill. Each reuses a
Brain 2 value (`--accent-ink`, `--panel`, `--bg`, `--ink`), so no new colour entered the palette. The ratios are
computed with WCAG's formula, and `test/static/themes_test.rb` fails below 4.5:1:

| Fill | light content | ratio | dark content | ratio |
|---|---|---|---|---|
| `primary` (and `secondary`, `accent`, aliased to it) | `#ffffff` | 5.67 | `#0d0f13` | 6.46 |
| `info` | `#ffffff` | 7.16 | `#0d0f13` | 6.91 |
| `success` | `#ffffff` | 6.56 | `#0d0f13` | 6.73 |
| `warning` | `#ffffff` | 6.11 | `#0d0f13` | 9.46 |
| `error` | `#ffffff` | 6.65 | `#0d0f13` | 6.78 |
| `neutral` | `#191c22` | 14.96 | `#e7eaef` | 12.75 |

daisyUI's `secondary` and `accent` are aliased to `primary`: Brain has one accent colour.

Brain 2 also has tokens with no daisyUI equivalent. They become **custom semantic tokens**, with the raw values in
`themes.css` (as `--brain-<name>`, for example `--brain-muted`, so the theme value and the Tailwind token never share a
name) and the utilities registered in `tokens.css` through `@theme inline` (`--color-muted: var(--brain-muted)`):

| Token | Brain 2 | light | dark | Utilities |
|---|---|---|---|---|
| `--color-muted` | `--muted` (secondary text) | `#525a67` | `#8f99a8` | `text-muted` |
| `--color-line-soft` | `--line2` | `#eff1f5` | `#1d232e` | `border-line-soft`, `divide-line-soft` |
| `--color-sug-date` | `--dsug` (suggested due date, purple, U15) | `#6741d9` | `#b197fc` | `text-sug-date`, `badge` variant |
| `--color-sug-score` | `--sug` (suggested ICE, pink, U15) | `#c2255c` | `#f06595` | `text-sug-score`, `badge` variant |
| `--color-chart-a` / `--color-chart-b` | charts | `#40c057` / `#91a7ff` | `#51cf66` / `#8193f8` | charts only |
| `--color-backdrop` | `--backdrop` (dialog dim, U14) | `rgba(10,12,16,.38)` | `rgba(0,0,0,.55)` | `.modal-backdrop` override only |
| `--color-chip-strong` | `--chip2` (hovered or selected chip) | `#e3e6ec` | `#2a3140` | `bg-chip-strong` |

One is Brain 3's own, the owner's pick (P-22), since Brain 2's edge of a field was under 3:1 (WCAG 1.4.11):

| Token | What | light | dark | Utilities |
|---|---|---|---|---|
| `--color-field-edge` | the edge of a field or a box at rest | `#7c8492` | `#6b7587` | `border-field-edge`, only for a box that is a field and draws its own edge (the answer, on a question's page in Revisão); `brain.css` draws it on daisyUI's |

Every other value above was copied from Brain 2's `dashboard.css` (`:root` and `html[data-theme=dark]`) and checked against
it. Re-check before changing one: the owner ruled that Brain 2's tokens win (U1).

Soft backgrounds (Brain 2's `--okbg`, `--warnbg`, `--riskbg`, `--infobg`) are **not** separate tokens. Use daisyUI's
`*-soft` variants (`badge-soft`, `alert-soft`, `btn-soft`), which derive the tint from the colour.

**Shape.** `--radius-box: 0.75rem` (Brain 2's 12px panels), `--radius-field: 0.5rem` (8px buttons and inputs),
`--radius-selector: 1rem` (chips render as pills through the `rounded-full` badge style), `--border: 1px`,
`--depth: 0` in dark, a subtle depth in light (Brain 2's shadows), and `--noise: 0`.

## 3. Typography

| Token | Size | Use |
|---|---|---|
| `text-2xs` | 10.5px | sidebar section labels, keycaps on dense rows |
| `text-xs` | 11.5px | chips, metadata, section labels (uppercase, tracking `0.07em`) |
| `text-sm` | 12.5px | secondary text, tables' small columns |
| `text-base` | 14px | body (Brain 2's base: `14px/1.5`) |
| `text-lg` | 16px | section headings (`h2`) |
| `text-xl` | 20px | page title (`h1`) |
| `text-2xl` | 26px | headline numbers (KPIs) |

`tokens.css` resets the namespace (`--text-*: initial;`) and declares exactly these seven, with line heights. The body
is `text-base` (14px).

daisyUI's small variants size their text at 12px (`btn-sm`, `menu-sm`, `table-sm` rows, `kbd-sm`), and its badges
and stat labels at 14px and 12px, which are off the scale. Pair them with a scale utility in the markup: `btn-sm
text-sm`, `text-sm` on each `menu-sm` link and `table-sm` row, `kbd-sm text-xs`, chips `badge text-xs`, `stat-title
text-xs`, `stat-desc text-xs`, `stat-value text-2xl`. The styleguide's system test checks the computed size of every
visible text against the seven.

Fonts:

- **sans** is the system stack, exactly as Brain 2: `system-ui, -apple-system, "Segoe UI", Roboto, Ubuntu,
  sans-serif`.
- **mono**, for codes, keycaps and digests, is `ui-monospace, SFMono-Regular, Menlo, monospace`.
- There are no web fonts, so the app works offline and loads nothing from a CDN.

Weights: 400 body, 500 nav, 600 card titles and chips, 700 page titles and numbers.

## 4. Components: Brain 2 → daisyUI

| Need | daisyUI | Notes |
|---|---|---|
| button | `btn` (`btn-primary` for the one primary action, `btn-ghost`, `btn-soft`, `btn-sm`) | the key, when it has one, shows as a `kbd` on Shift (keyboard.md) |
| status, provenance and list chips | `badge badge-soft badge-<color>` | provenance chips `[doc]`, `[observado]`… are `badge-ghost` with mono text |
| code chip (`TASK-0146`) | `b-code` (§6) inside a link | mono, on one line; the title shows on hover and in the jump menu |
| card or panel | `card card-border bg-base-100` (`card-body`, `card-title`) | the card title is sentence case, 14px, weight 600 (L-09) |
| KPI numbers | `stats` / `stat` (`stat-title`, `stat-value`) | three on Início, the full strip on Tarefas as filters (E-20) |
| table | `table table-sm` (`table-pin-rows` for long lists) | decisions, processes, aguardando |
| list rows | `list` / `list-row` | review items, search results |
| tabs | `tabs tabs-border` | the reader (Original · Resumo), Configurações sections |
| dialog | `<dialog class="modal">` + `modal-box` + `modal-backdrop` | light dim, never blur (U14); never a modal for a running job (E-12); a tall one scrolls under its presses, which stay at its foot with nothing read under them (`application/_dialog_actions`, #396) |
| sidebar, off-canvas | `drawer lg:drawer-open` | `lib/nav.rb` renders it; below 900 px the toggle is a real button |
| activity drawer | `modal modal-bottom` + `modal-box`, held by a `modal-toggle` checkbox (not a `<dialog>`), its entries a `table table-sm table-pin-rows` | the owner's pick D of `atividade`: a panel from the bottom, the page in view above; overlay, internal scroll; below 900 px each row is a block (`max-shell:grid`) |
| menus and dropdowns | `dropdown` + `menu` | `aria-expanded` kept in sync (L-19) |
| toast with undo | `toast toast-end` + `alert` | one line plus **Desfazer** (E-11), and a long one wraps, no wider than a card (`sm:max-w-md`, #407); in the setup it stands beside the step, and at the page's end on a phone (spec/08 §4) |
| banners | `alert alert-soft alert-<color>` | one slot, the highest priority wins |
| live job steps | `steps steps-vertical` or `list` with `loading`, `✓` / `✗` | in place on the page, never blocking (E-12) |
| setup wizard progress | `steps` | each step reachable later (U9) |
| progress ring and bar | `radial-progress` (`--value`), `progress` | goals and projects |
| keycaps | `kbd kbd-sm` | keyboard.md |
| forms | `fieldset`, `fieldset-legend`, `label`, `input`, `select`, `textarea`, `checkbox`, `toggle`, `validator` | rendered from the command's params (E-15) |
| tooltip | `tooltip` (`data-tip`) | shows the key too (E-03) |
| filter chips | `filter` | Tarefas KPIs, Revisão kinds |
| empty state | `card` + one sentence + the next action | every list (E-19) |
| skeleton or loading | `skeleton`, `loading loading-spinner` | |
| theme switch | `theme-controller` (or the `theme` Stimulus controller) | Aparência |
| avatar | `avatar` with initials | people (no photos) |

If daisyUI has the component, use it. If it almost has it, use it with utilities. Add a `b-*` component only when
the evidence rule (AGENTS.md: three real uses) or a genuinely Brain-specific need justifies it.

## 5. Layout and rhythm

- **The shell** is a sidebar (236 px, Brain 2's `--side`), one content column, and the activity drawer as an overlay.
- **One page width** (P-19): the content column is Tarefas' width (`max-w-6xl` on the layout's `main`), and every page
  fills it, the Core's and the extensions' alike, official or native. A page never sets a width of its own: no
  page-sized cap (`max-w-3xl` and up) and no centred narrow column on a page's body. Cards, dialogs, form fields and
  empty-state cards keep their own smaller widths inside the column. The scrollbar's gutter is always reserved, so a page
  that scrolls sits exactly where one that does not. `test/static/page_width_test.rb` holds it.
- **Rhythm** is the 4-px grid. Pages use `px-6 py-5`, cards `p-4`, gaps `gap-2` inline and `gap-4` between cards,
  and sections are separated by `gap-6`. Change a default only with a reason in the PR.
- **Page header:** `h1` (`text-xl`), a one-line purpose (`text-muted`), page actions on the right, and the banner
  slot below.
- **Boards** (Tarefas, Oportunidades): columns are `b-board` and `b-column`. A column header is a section label (the
  one place uppercase is allowed); cards inside are daisyUI `card`s with sentence-case titles.
- **A row that opens one thing opens it anywhere** (`b-press-whole`: Revisão, Precisa de você): its one link takes a press on the whole row, and its
  circle, its buttons and its other links keep their own. Under the mouse and with the keys on it, a card on the page's ground gains a stronger edge and a
  shadow, in both themes (`b-lift`, P-29); it never takes `base-200`, which is the ground's own colour. A number in a `stats` row draws the edge inside the row, and the
  row has the shadow. What has no surface of its own (a row in a list or inside a white card) does take `base-200`. `test/static/hover_surface_test.rb` holds it, in each
  tag of the pages and in the rules of `b-lift`; it does not see a white that another tag, a variable or a package's own styles give.
- **Narrow screens** (E-21): below 900 px the sidebar goes off-canvas, boards scroll horizontally (a filtered board
  opens on its first column with cards), and so does the row of Configurações' sections, which opens on the current one. Below
  1024 px Tarefas' board, a package's board, the tables of a report and that row fade at the side that has more (`b-more-x`, with the `strip` controller, #396). A
  table with buttons stands its columns one under the other, so that no button waits past the edge. Keycaps and list
  navigation are off. The cut is `--breakpoint-shell` (56.25rem) in `tokens.css`: `shell:` styles the desktop frame and
  `max-shell:` the narrow one, never daisyUI's `lg` (1024 px).
- **The shell's partials** live in `app/views/layouts/shell/`: the sidebar (one markup for the open sidebar and the
  drawer, from `lib/nav.rb`), the top bar below 900 px (the owner's pick A of `mobile`: ☰ and the page title), the
  page header (`render "layouts/shell/page_header", title:, purpose:`, with `content_for :page_actions` and
  `content_for :banner`; the actions go under a title they would leave less than 16rem, so no word of it is split), the activity
  drawer and the toasts. The controller builds a `Shell` for the layout, so the
  layout never queries.

## 6. The `b-*` layer (Brain-specific CSS)

The `b-*` layer lives in `app/assets/tailwind/brain.css`, inside `@layer components`. It is small and every selector
is used. **A selector no view, helper or Stimulus controller applies is deleted**, and a static test greps each
`b-*` class against `app/views`, `app/helpers` and `app/javascript`.

Below the `b-*` members, `brain.css` tunes a few daisyUI defaults to Brain 2's look, in `@layer utilities` (daisyUI 5
writes its components into layers nested under `utilities`, so a rule there wins without `!important`):

- the plain `btn` is a panel with a line border (Brain 2's `.btn`); daisyUI's border follows the fill and the depth,
  which left a plain button on a dark card with no visible edge;
- table heads and stat labels use `text-muted`; daisyUI's 60% mix of the text colour read 4.49:1 on white, under AA;
- the edge of `input`, `select`, `textarea`, `file-input`, `checkbox` and `radio` at rest is `--color-field-edge`, and `muted` under the mouse, 3:1 or more; daisyUI's
  fifth of the text's colour read 1.5:1. It is written in daisyUI's layer of variants, so `input-error` and the like win over it;
- a ghost button on a filled red alert (a toast's Fechar) takes the alert's own text colour; daisyUI's, the page's, read 2.6:1 on
  red in light and 2.3:1 in dark;
- a closed `[popover]` stays hidden even when its component sets a display (toasts);
- an open dialog dims with `--brain-backdrop`;
- `prefers-reduced-motion` turns transitions and animations off.

Each tuning has a comment with its reason. Add one only for a defect or a Brain 2 rule, never for taste.

The expected members, each built only when it is needed (P2-01 shipped `b-code` only):

- `b-code`: the code chip;
- `b-line`: a line of a gate, whose wrapped text hangs under it; `b-theirs`: what somebody else wrote inside one (#72);
- `b-lift`: a white box on the page's ground that is pressed whole, under the mouse, with the keys on it and chosen (`data-chosen`: a tint, the primary edge);
- `b-prov`: provenance chip tuning;
- `b-board`, `b-column`: the boards;
- `b-week`: the focus week grid;
- `b-reader`: reading width and typography;
- `b-review-item`: the review anatomy;
- `b-keycap`: absolute keycap positioning on Shift (keyboard.md).

## 7. Copy

- **PT-BR, in locale files only** (B-11). A raw i18n key on screen is a bug.
- **Sentence case** everywhere. Uppercase is only for section labels.
- **Say what it does for the owner, in the owner's direction** (U5). For example "Tarefas que você deve", not
  "mine".
- **No command strings** in any view, locale, toast or error (L-07). A static test refuses `brain `, `./`, `--`,
  `rails `, `docker ` and backticks in locale values.
- **Codes are chips with titles**: `TASK-0146 · Conferir o forno`. Agent prose that contains codes gets its chips
  from the data, never from the prose (U13).
- **Dates and numbers in PT-BR**: `sex 05/12`, `há 3 dias`, `1.234,5`. Times are in the machine's time zone (B-14).
- **Empty states teach the next step.** For example "Nenhuma decisão registrada. Decisões chegam das reuniões
  processadas ou de você: Nova decisão (n)."

## 8. Accessibility (E-19)

- WCAG 2.2 AA contrast in both themes. axe-core runs in the system tests, from the `axe-core-api` gem and loaded only in tests.
- Visible focus: `focus-visible` outlines in `--color-primary`, never removed. One rule of `brain.css` draws them on every link, button and box, 2 px wide and 2 px
  away, inside the edge where the box around would cut them (`.menu`, `.tabs`, `.steps`, `.breadcrumbs`, `.stats`, a plain button in a strip that scrolls, or `data-outline-inside`), and in the text's colour over a filled band or toast. A text
  field has daisyUI's outline or its caret. The route sweep focuses each control of every page in both themes, measures 3:1 and asks that no box around cuts the outline. What was looked at, and what no test sees, is in
  [`accessibility.md`](../reports/accessibility.md).
- A page fits 320 px, which is a computer's window at 400%: only a board or a table scrolls sideways, in its own strip.
- Targets are at least 24×24 px. On the owner's phone, at its own door, they are at least 44×44: one rule of the shared controls in `brain.css`, under `:root[data-phone]`. A link inside a sentence is a word of it. PhoneWidthsTest
  measures every page a phone opens at 360, 390 and 430 px, so a control of a new kind joins that rule and no page sizes its own. It measures them too with names that have no space and at 180 px, which is what letters
  twice as big leave. A name with no space breaks, and an ordinary word is never cut in two: the text beside others takes a line of its own first. A paragraph that is links and no sentence says so (`data-phone-line`), and each is
  a control.
- The Configurações tabs keep that minimum by their box's height, never by their type: daisyUI's `tabs-sm` fixes it
  whatever the font draws, and the suite reads the box itself as a lower bound, so a page rendered without its built
  stylesheet is caught wherever it renders.
- `prefers-reduced-motion` turns off transitions and drag animations.
- Every page has exactly one `h1` and headings in order. Dialogs trap focus and restore it on close: after the page that a press with the keys brings,
  a focus that was lost goes back to that same control, proven by all that it sends, or to the first field that a refusal is about, or else to a place where Enter acts on nothing: what the control was in, or the
  title (`focus_helpers.js`). The mouse, a live refresh, a stream and a frame move nothing. A list that takes the focus as it is drawn keeps it, but from a
  control that holds his place by its id (`data-keeps-focus`): Tarefas' number cards, over the board (P-29). Gone on to another such control before the page came, he is on that one. A page's title says the dialog open over it first. Live job and
  toast regions are `aria-live="polite"`.
- Controls with a key carry `aria-keyshortcuts` ([`keyboard.md`](keyboard.md)).

## 9. Icons

- The one set is **Heroicons v2.2.0, outline 24 (MIT)**, chosen in P2-01 and recorded in `stack.md`. Only the icons a
  view uses are vendored, unmodified, in `app/assets/images/icons/` (its `README.md` names the version and licence).
- An `icon("name")` helper (`IconsHelper`) inlines and caches them, so they take the text colour. Without `label:` an
  icon is decorative (`aria-hidden`) and sits next to its text; with `label:` it is `role="img"` with that name.
- No icon fonts, no CDN, and no icon without a text label or `aria-label`.

## 10. The styleguide

`/styleguide` (development and test only; production has no route) shows every component, in the owner's pick C of
the clickable prototype's `estilos` screen: a left index of the sections, each section in its own card, one theme at a
time. It follows the system's colour scheme, so evidence captures it once per theme (in Chrome, DevTools › Rendering ›
"Emulate CSS media feature prefers-color-scheme"; in Playwright, `colorScheme: "dark"`). A component added to the
design system gets its section or its example there in the same PR.

## 11. Mockups

**Since P-01 the screen reference is the prototype pick** ([`../prototipo/escolhas.js`](../prototipo/escolhas.js),
read as [`../prototipo/README.md`](../prototipo/README.md) § "Reading a pick (for builders)" says). Where the text
below and a pick differ, the pick decides layout; this file still decides classes and tokens.

[`docs/mockups/`](../mockups/) holds the navigable mockups made before this style guide. They fix **layout,
content and flows**: what each page shows, in which order, with which actions. They do not fix CSS. The visual
layer is this file. Direction A (Cockpit) is the chosen home (E-08). The other directions are kept for reference
only.
