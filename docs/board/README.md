# Board

`board.json` lists Brain's screens and user paths in the delivery platform's board contract (v1: `version`, `app`,
`screens` with `id`, `title`, `route`, `access`, `status`, `purpose`, `states`, `rules`, `layout`, and `flows` of
`screen` + `action` steps). After Brain moves to the platform (P0-09), the platform redraws Brain's Excalidraw board
from this file after each merge.

- Every page is `planned` until it ships; the PR that ships it sets `live` in the same commit.
- A change that adds or changes a page, a flow or a behaviour updates this file in the same PR.
- From Phase 2 on, `test/static/board_test.rb` checks that every route has a screen and every `live` screen a route
  ([ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §10).
- Product words in titles and layouts are PT-BR, as on screen; purposes, rules and flow actions are English.
