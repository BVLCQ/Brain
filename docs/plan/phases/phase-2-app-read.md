# Phase 2 — The app, read-only

**Goal:** every Brain 2 page exists in the browser, read-only, on the final shell and design system, over the
imported demo. The owner can read his day in Brain 3.

Every task follows [`../../design/ui-style.md`](../../design/ui-style.md) and [`../../design/keyboard.md`](../../design/keyboard.md),
starts from the mockups (direction A; [`../../mockups/`](../../mockups/README.md)), and carries live evidence: both
viewports, both themes. Inventory: [`../../reference/v2/v2-inventory/04-panel-ui.md`](../../reference/v2/v2-inventory/04-panel-ui.md).

**Exit:** every page renders the demo in both themes with no `undefined`/`NaN`, one `h1`, axe AA clean, keys equal to
controls, and the render times measured with their targets set.

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P2-01 | Design system | Tailwind v4 + vendored daisyUI 5; `themes.css` with Brain 2's tokens (both themes; choose the `*-content` colours for AA); `tokens.css` (closed type scale, fonts, `@theme inline` semantic tokens); the `b-*` layer; one icon set (Heroicons or Lucide, recorded in stack.md); a dev-only `/styleguide` with every component in both themes; static tests (colour literals, type scale, `b-*` referenced); axe-core in system tests; evaluate Fizzy's Trusted Types helper | the styleguide screenshots in both themes; the static tests green | E-14, E-19, U1, U2, U15 | P1-15 |
| P2-02 | Owner session and local security | launcher one-time code → `HttpOnly`, `SameSite=Strict` cookie; `/dev/session` in development and test only; `config.hosts` loopback; foreign-`Origin` refusal; CSP with no inline script; `frame-ancestors 'none'`; CSRF | request tests per rule; `dev_routes_test` green | L-01, L-02 | P1-03 |
| P2-03 | Shell | layout; sidebar from `lib/nav.rb` (number keys, review badge, status dots, theme, version → Novidades); off-canvas below 900 px; banner slot; toasts container; page header pattern; activity drawer (read); static tests `locales_test`, `no_command_strings_test` and `html_safe_test` ([`testing.md`](../../engineering/testing.md) §5) | system test of the shell on desktop and mobile; nav single source; the three static tests green | E-05, E-10, E-21, U9, B-11, L-07, M-06 | P2-01, P2-02 |
| P2-04 | Keyboard foundation | `hotkey` (Fizzy's, extended); `hotkey_button_to` / `hotkey_link_to`; Shift keycaps (`b-keycap`, no layout shift); `?` cheat sheet from the DOM; `navigable_list`; ⌘K jump menu (go to screens, open records by code or title, legacy codes too); keys off on mobile | the five keyboard tests in keyboard.md §5 green on the shell | E-01 … E-06, U10 | P2-03 |
| P2-05 | Início (Cockpit) | "Seu dia" (the `agent_text` renderer: `##` sections, lists, ID tags from the data, plain-text fallback on malformed code spans; up to 3 sections open, then "Mostrar tudo"); "Precisa de você" (top 5, first expanded with its gate shown read-only); three numbers; today and the next 7 days; recent wins; goals strip; link to "O que o agente fez sozinho" | system test on the demo; untrusted-text and malformed-code-span fixtures render safely | E-08, E-20, E-22, M-06, U13 | P2-04, P1-14 |
| P2-06 | Tarefas | board (Depois · A fazer · Fazendo · Bloqueada/aguardando · Feita 14 dias) and list view; the KPI strip as filters; Aguardando (age); Observando; the task page with its history from events; provenance chips | system tests; sentence-case card titles (L-09 CSS test) | E-20, G-10, L-09 | P2-05 |
| P2-07 | Revisão | the unified queue with one anatomy, filtered by kind; the question page with its thread; proposal pages; gates shown read-only | system test per item kind | D-09, E-09 | P2-05 |
| P2-08 | Planejamento | tree: goals → projects → deliverables; progress, computed with the declared value beside it; health; late deliverables; each deliverable's own files (one row per document); **Fora do plano** | system test; L-05 test on the demo | E-08, K-01, L-05 | P2-05 |
| P2-09 | Portfólio | Visão geral (KPIs, clickable funnel, by area, by goal); Oportunidades board plus a lateral row; Processos (hours per month); Matriz (impact × ease, rubric); Mapa; Áreas; opportunity and process pages | system tests; suggested ICE in pink | K-02, U15 | P2-05 |
| P2-10 | Documentos and the reader | inbox list; all originals by kind and date; the reader with **Original · Resumo** tabs; "Mostrar no Finder" (macOS) / "Abrir pasta" (inert reveal only, never executing scripts or arbitrary IDE commands) | system test on a demo artifact; L-05 rows; refusal on executable open | E-16, E-17 | P2-05 |
| P2-11 | Pessoas, Decisões, Conquistas, Linha do tempo | person pages (owes, is owed, decisions together); decisions table (superseded struck through); wins by week; timeline by day with filters | system tests | K-03 | P2-05 |
| P2-12 | Configurações (read) | every section of [`spec/04`](../../spec/04-ui.md) §4, read-only; Saúde lists the checks from the model | system test; secrets show only "definida"/"ausente" | B-07, B-12, M-05 | P2-03 |
| P2-13 | Live updates | Turbo Stream broadcasts after commits (counts, cards, drawer entries); Solid Cable | system test: a write from another session appears without a reload | E-13 | P2-06 |
| P2-14 | Quality and performance pass | route sweep in both themes (no `undefined`/`NaN`, one `h1`, axe AA, no console errors); every empty state teaches the next step; measure Início on the demo and on `demo:scale` and set the targets; `docs/reports/phase-2.md` with try-it recipes | the sweep green; targets recorded with their measurements | E-19, L-19 | P2-01 … P2-13 |
