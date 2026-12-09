# Board

`board.json` lists Brain's screens and user paths in the delivery platform's board contract (v1: `version`, `app`,
`screens` with `id`, `title`, `route`, `access`, `status`, `purpose`, `states`, `rules`, `layout`, and `flows` of
`screen` + `action` steps). Routes use the contract's `[param]` form, with a demo `visit` URL; overlays (Ir para…,
Atalhos, Atividade, the frame) sit on `/`.

The platform's `board-sync` redraws a board after a deploy, and only for `apps:` entries, so Brain's board at
`http://brain.localhost:3031` is drawn on demand from this file until the platform lets `board-sync` take a `repos:`
entry ([ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §10).

- Every page is `planned` until it ships; the PR that ships it sets `live` in the same commit.
- A change that adds or changes a page, a flow or a behaviour updates this file in the same PR.
- From Phase 2 on, `test/static/board_test.rb` checks that every route has a screen and every `live` screen a route
  ([ADR-0009](../adr/0009-delivery-through-the-local-pipeline.md) §10).
- Product words in titles and layouts are PT-BR, as on screen; purposes, rules and flow actions are English.
