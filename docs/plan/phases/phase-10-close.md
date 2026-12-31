# Phase 10 — Close (3.0)

**Goal:** Brain 3.0 is hardened, accessible, documented for its users, measured at the owner's scale, and Brain 2 is
retired on the owner's machine (it stays installable for going back).

| ID | Task | Do | Done when | Rulings | Depends |
|---|---|---|---|---|---|
| P10-01a | Hardening, the doors | dependency audit; CSP and Trusted Types review; rate limits on `/mcp` and `/hooks/recall` | findings fixed or filed | M-06 | P9-03d |
| P10-01b | Hardening, what is read | fuzz the importer, the natural-date parser and the agent-text renderer | findings fixed or filed | M-06 | P9-03d |
| P10-02a | Accessibility, the pages | full WCAG 2.2 AA review in both themes ([checklist](../checklists/P10-02.md)) | the review report; fixes merged | E-01, E-19 | P9-03d |
| P10-02b | Accessibility, the day | the daily loop driven keyboard-only and mouse-only ([checklist](../checklists/P10-02.md)) | the review report; fixes merged | E-01, E-19 | P10-02a |
| P10-02c | Accessibility, the keys of one letter | a switch in Atalhos that turns them off ([checklist](../checklists/P10-02.md), part c) | WCAG 2.1.4 passes in the review report | E-05, E-19 | P10-02a |
| P10-02d | Accessibility, the edge of a field | the owner's pick of `campos`, B ([checklist](../checklists/P10-02.md), part d) | WCAG 1.4.11 passes in the review report | E-19, U1, P-22 | P10-02a |
| P10-03 | User guide | PT-BR, written around the screens, **no command lines**; first steps, the daily loop, agents, memory, doors, privacy, import, extensions and the store (and how to build one with your agent) | the guide merged; static check for command strings | L-07, U5 | P9-03d |
| P10-04a | Performance at scale, on generated data | every page, the agent's calls, the writes and the background measured at 1,000, 5,000 and 20,000 tasks; what misses its target or grows with the total is fixed ([checklist](../checklists/P10-04.md)) | the numbers recorded against the targets; one command that repeats them | E-19 | P9-03d |
| P10-04b | Performance at scale, at the owner's counts | the same command at the volume of his P9-04 report (counts only); fix regressions ([checklist](../checklists/P10-04.md)) | the numbers recorded beside those of P10-04a | E-19 | P9-04, P10-04a |
| P10-05 | **OWNER**: retire Brain 2 locally | Brain 2's units stay stopped; the folder is archived; Brain 2 stays installable for a period the owner sets; the owner closes Brain 2 issues that Brain 3 resolved | the owner's note in the report | A-04, A-05 | P9-04 |
| P10-06 | Final report | what shipped; what was dropped (with the ruling); measured numbers; open questions; every reference-map row resolved | `docs/reports/3.0.md` merged | M-07 | P0-08, P0-09, P1-17, P1-21, P3-12d, P3-16, P4-15, P5-11, P6-09, P8-06, P8-07, P8-10, P10-01a, P10-01b, P10-02a, P10-02b, P10-02c, P10-02d, P10-03, P10-04a, P10-04b, P10-05 |

P10-01, P10-02, P10-03 and P10-04a do not wait for the owner's own switch (P9-04), since 2026-12-30: nothing in them reads his Brain, and what they find is better fixed
before his real records are in it. P10-04b waits, because its volume comes from his report's counts.
