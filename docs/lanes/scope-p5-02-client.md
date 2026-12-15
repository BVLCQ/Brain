# Lane plan: scope/p5-02-client (#81, P5-02 Memory client)

One PR, one commit (`P5-02 Memory client`, `Task: P5-02`, `Refs #81`). No migration and no data-model change: the
client only writes rows to the existing `egress_entries` table through `Outbound`. Not auth, not money; database rows
only.

## Decisions taken (recommended defaults; the open questions go to `docs/plan/QUESTIONS.md`)

- **Q1 = A.** The client lives in the official `hindsight` extension (`extensions/hindsight/`, N-02, N-13), reached
  through a new `Brain::Extensions.request` bridge scoped by the extension's manifest. A Core `Memory::Client` would
  put vendor code in the Core; building it in the Core and moving it later changes what shipped.
- **Q2 = A.** One new `Outbound` purpose, `memory.server`, local only: refused to any remote host in every memory mode.
- **Q3 = A.** `base_url:` on the constructor, defaulting to the compose default `http://127.0.0.1:8890`; P5-01 passes
  the port it picks.
- **Q4 = A.** Keep VCR's strict matcher; the client builds payloads in the P0-05 cassettes' key order.
- **Q5 = B.** The endpoints with a cassette, plus `transfer/import?mode=restore` (verified live in P0-05, covered by
  the fake app).
- **Q6 = A.** The manifest gets an `outbound:` list checked against `Outbound.purpose?`; the bridge allows only a
  declared purpose, and only while the extension is on.

## Files

| File | Change |
|---|---|
| `app/models/outbound.rb` | add `memory.server` to `PURPOSES` (local only) |
| `app/models/outbound/policy.rb` | `memory.server` to a remote destination is refused with `purpose_off` in every mode |
| `lib/brain/extensions.rb`, `lib/brain/extensions/manifest.rb` | `Brain::Extensions.request(extension, purpose, url, payload_class:, method:, body:, headers:)` hands the call to `Outbound.request`; manifest `outbound:` field validated against `Outbound.purpose?` |
| `extensions/hindsight/` (new) | `extension.yml`, `lib/hindsight/engine.rb`, a pt-BR locale file, `app/models/hindsight/client.rb` |
| `test/snapshots/extension_contracts/hindsight.yml` (new) | the extension's contract snapshot |
| `test/support/fake_hindsight.rb` (new), `test/test_helper.rb` | stateful in-memory fake Hindsight Rack app |
| docs | spec/01 §7 (purpose list), spec/05 §1–§2 (client), spec/11 §3–§4 (bridge, `outbound:`), phase-5 P5-02 checklist, `docs/engineering/testing.md` §6, `docs/plan/QUESTIONS.md` (Q1–Q6 with the default taken) |
| `docs/board/board.json` | one rule on `cfg-privacidade`: calls to the memory server on this machine are listed as local; nothing leaves it |

`Hindsight::Client` covers `health`, `version`, `upsert_bank`, `configure_bank`, `retain(items, async:)`, `stats`,
`recall`, `document`/`forget`, knowledge banks (`create`, `ingest`, `search`, `forget`), `export_template`,
`transfer_export`, `transfer_import(mode: restore)`. Errors: `Unavailable` (connection refused, timeout), `Failed`
(non-2xx or bad JSON, with status and `detail`), a 404 document read returns `nil`; ids are path-escaped and an id
with `/`, `..` or control characters (U+2028, U+2029, U+0085) raises `ArgumentError`; it reads `response.code` and
names no `Net::*` constant.

## Tests (each fails before, passes after)

1. `test/extensions/hindsight/client_test.rb` against the P0-05 cassettes (`health_and_version`, `bank_lifecycle`,
   `knowledge_bank`, `bank_export_transfer`): parsed answers, one `EgressEntry` per call (purpose `memory.server`,
   host `127.0.0.1`, `local`, allowed, `bytes_out` = body size, payload class `owner_text` / `metadata` / `none`).
2. Flows against the fake Rack app (WebMock `to_rack`): retain → recall → forget → `document` nil; async retain
   returns an operation id; transfer export → import restore; a Unicode document id round-trips.
3. Errors: refused and timeout raise `Unavailable` and still write the egress row; 500 with `detail` and malformed
   JSON raise `Failed`; a malformed id raises `ArgumentError` and nothing is sent.
4. Refusals: a remote `https` host (a `-demo` hostname, never a literal IP: the data gate flags IP addresses) refused with `purpose_off` even in `full` mode with every consent;
   `http://forno-demo.com` refused with `https_required`; `assert_not_requested` in both.
5. `test/models/outbound_test.rb`, `test/privacy/zero_egress_test.rb`: `memory.server` reaches loopback in `none`,
   `embed` and `full`, and is refused to a remote host in each.
6. `test/lib/brain/extensions/request_test.rb` (new) and `manifest_test.rb`: a declared purpose goes through; an
   undeclared or unknown purpose, or an extension that is off, is refused and nothing is sent; the validator refuses
   an `outbound:` entry not on the list.
7. Static suites stay green: `extensions_public_api_test`, `outbound_only_test`, `extension_contracts_test`;
   `hindsight_contract_test.rb` unchanged.

## Risks

- Payload key order drifting from the cassettes makes VCR answer "unhandled request".
- First official extension: run the extension, router and switchable suites early (empty-registry assumptions, boot
  loader, contract snapshot, `Extension` rows).
- Every recall now writes an egress row; spec/05 §4 "the router writes nothing" is clarified as "no domain records".
- `Outbound`'s 30 s read timeout vs recall deadlines belongs to P5-05; Hindsight's own cloud LLM calls in `full`
  mode are P5-04's consent problem. Both noted in the docs, not built here.
