# Mockups — four directions for the v3 home, one shared set of screens

> **Screens are chosen in the clickable prototype, [`../prototipo/`](../prototipo/README.md)** (P-01, 2026-12-15): every
> screen, 4–5 versions each, on fake data. `_tokens.css` here holds its colours.
>
> **The full Brain 3 wireframe is [`wireframe/`](wireframe/README.md).** It is an Excalidraw scene of every screen, with
> the Core and each extension marked, drawn after the rulings. The HTML pages below are the earlier direction study.

> **Status for Brain 3. Read this before using the mockups.**
>
> These mockups were made **before** the owner's rulings ([`../product/decisions.md`](../product/decisions.md)). They
> fix **layout, content and flows** for the pages that survive. They do **not** fix the CSS: the visual layer is
> [`../design/ui-style.md`](../design/ui-style.md) (Tailwind + daisyUI on Brain 2's tokens).
>
> - **Chosen home: direction A, Cockpit** (E-08), with the first "Precisa de você" item expanded (from B) and "Fora do
>   plano" in Planejamento (from D). B, C and D are kept for reference only.
> - **Do not build these elements, which the mockups still show:**
>
>   | Element | Ruling |
>   |---|---|
>   | the **Mensagens** page and outbox items (`MSG-…`) | J-02, dropped |
>   | the **Time** area, "do time" chips, `TGOAL`/`TPROJ`, Fronteira, the "Forno & Farinha · Expansão" team card, quarantine | I-01, H-08; team features belong to the team hub ([`../spec/10-team-hub-client.md`](../spec/10-team-hub-client.md)) |
>   | the **faces carousel** ("Execução ‹ ›") and `tab face` | E-06; Tab is focus, and areas are on number keys |
>   | the `u` "Atualizar tudo" key bar and the static key bar | keys follow [`../design/keyboard.md`](../design/keyboard.md); Shift shows keycaps and `?` opens the cheat sheet |
>   | "Configuração guiada" and "Harnesses" | renamed: the setup wizard ("Configuração", B-13) and Configurações › Agentes (F-09) |
>   | "rotina diária" | renamed to Auto-sync (D-09) |
>   | Google rows in Privacidade (`googleapis.com`) and any Google sign-in | Q-01: Brain never calls Google; the agent's connector does ([ADR-0007](../adr/0007-google-through-the-agents-connector.md)) |
>
> - Shots were regenerated on 2026-11-30 from these files (headless Chrome, 1440 px). Screens of dropped features were
>   removed.

Open `index.html` in any browser (no server, no network). Every page reads the fictional bakery data in `assets/data.js` and the
v2 design tokens in `assets/base.css`; `assets/mock.css` adds the shell and the new components, on tokens only and on v2's closed type scale.
Light is the default; `?theme=dark` (or the toggle) switches. `assets/app.js` holds the shared view code.

## What differs and what does not

The four directions change only **the information architecture of the home page** (what the product puts at the centre of the owner's day) and
where the decision queue lives. Every other screen is the same view function in all four: Tarefas, Revisão (with the gates), Planejamento
(with the structural gate), Time › Fronteira, Memória, Privacidade, Harnesses, Configuração guiada, the palette and the activity drawer.
Pages marked in grey in the sidebar are out of this round (they port v2 pages with the general adjustments of `spec/04-ui.md`).

| | A · Cockpit | B · Fila | C · Fronteira | D · Mapa |
|---|---|---|---|---|
| Centre of the home | today: brief, decisions, agenda, goals | the decision queue, each item with its full gate | the two spaces (mine, team) and what crosses between them | the plan: goals → projects → deliverables, with work attached |
| Best for | the owner's daily loop; continuity with v2 | a day dominated by approvals (agents doing more work) | the first weeks of a team, building trust in what leaves | weekly review; the manager's view of "what moves what" |
| Learning cost from v2 | lowest | low | medium | medium |
| What it risks | density | hides plan and status behind the queue | the middle column is meta-information that matters less after trust is built | daily triage is slower; loose items feel like a reprimand |
| Build effort | lowest (port of the v2 home with fixes) | low | medium | medium (attachment logic per node) |

## Recommendation

**Build A**, with two borrowings that cost little and keep the others' best ideas:
1. from **B**: the first item of "Precisa de você" opens expanded, with its full text and gate inline (message drafts are never truncated on the home);
2. from **D**: Planejamento gets a "Fora do plano" section listing open work attached to no project.

D can return later as a "Semana" page for the weekly review. **The owner chose A with both borrowings (E-08).**

## Rulings the mockups follow (from v2's UI history, `spec/04-ui.md` §2)

One visual language (v2 tokens); closed type scale; scope chip only on shared or team records (nothing private wears one); no command strings
anywhere; live jobs for every action that does work (Harnesses, Configuração guiada); the key bar lists the page's keys and the globals; gated keys
marked; suggested dates in purple and suggested scores in pink; exact-text approvals show the text, its short hash and what happens next.

## How the screenshots were made

Headless Chrome, 1440 px wide, both themes for the home, from the files in this folder (`shots/`). Every route was also loaded with an error trap
and scanned for `undefined`/`NaN`: zero errors on 52 route × direction combinations.
