# P0-05 — Memory runtime and Hindsight 1.3 spike

Measured on 2026-12-01 against Brain 3 baseline (`547026b`), using only the Forno & Farinha bakery demo plus short
English and Spanish fictional notes. Brain 2's live `hindsight` container on `:8888` and the running LM Studio server
on `:1234` were never stopped, restarted or reconfigured.

## 1. Container runtime (unattended)

| Platform | Runtime & installer | Download size / checksum | Prompts Brain must announce beforehand | Measured / expected time |
|---|---|---|---|---|
| macOS (arm64) | OrbStack `v2.2.5` (`OrbStack_v2.2.5_21124_arm64.dmg` or `brew install --cask orbstack`), started via `orb start` | `469.6 MB` DMG (`469,551,453` bytes) | 1. macOS password for privileged helper on first launch; 2. macOS Login Item / network extension approval; 3. OrbStack first-run window (dismissed once `orb start` reports ready) | Download + copy + VM boot ~60–120 s on broadband (existing OrbStack `v2.2.5` on this Mac was preserved without reinstall) |
| Linux (Ubuntu 24.04) | Docker Engine via `https://get.docker.com` | `get-docker.sh` (`818` lines, sha256 `c9e2607b313b7a208027fa225b9d0454e72c9ff4cd0e2c5f7a9edd8eb6a890e4`) | 1. `sudo` password (`get.docker.com` runs `sudo -E sh -c` for apt repo + `systemctl enable --now docker.service`); 2. Optional `usermod -aG docker` group refresh (or `sg docker`) | ~45–90 s on Ubuntu 24.04 |
| Windows 11 + WSL2 | Docker Engine inside the WSL2 distro (native Windows refused per B-05) | Same `get.docker.com` script inside WSL2 (`get.docker.com` prints a recommendation for Docker Desktop on WSL, which Brain ignores when installing Engine directly in WSL2 with systemd) | 1. `sudo` password inside WSL2; 2. None on Windows side | Not run on physical Windows hardware; same script path as Ubuntu 24.04 |

**Coexistence (B-10):** Brain 3's Compose project (`config/brain/hindsight/compose.yaml`) uses project name
`brain3-memory`, container name `brain3-hindsight`, named volumes `brain3-hindsight-data` and `brain3-hindsight-auth`,
and loopback port `127.0.0.1:8890:8888` (with `HINDSIGHT_ENABLE_CP=false` so port `9999` is never claimed). Brain 2's
`segundo-cerebro` / `hindsight` container on `:8888` is untouched.

## 2. Hindsight 1.3.0 image pin and Compose project

- **Compose files:** `config/brain/hindsight/compose.yaml` (embed default) and `config/brain/hindsight/compose.full.yaml` (full-mode override), both validated with `docker compose config` (Docker Compose `v5.5.0`).
- **Pinned image (default):** `ghcr.io/vectorize-io/hindsight@sha256:d311bdee313f4be08d7f33ab7070ace35ebdec27985a6678acfc6ad186515b44`
  - Tag: `1.3.0-slim` · OCI revision label: `937886199e0e3443f41f4d8180a16b12cc95c547` · `/version` reports `api_version: "1.3.0"`.
  - Multi-arch compressed download: `linux/arm64` `537.7 MB` (`sha256:500d3a4c...`, `2.01 GB` unpacked), `linux/amd64` `557.9 MB` (`sha256:f8fefd3c...`).
  - Cold boot with fresh embedded `pg0`: `7.16–8.53 s` to `GET /health` returning `200 {"status":"healthy","database":"connected"}`.
  - Fresh `pg0` volume after ingesting the 9-document corpus + 1 knowledge-bank document: `127 MB`.
- **Full image (reference only):** `ghcr.io/vectorize-io/hindsight@sha256:469ca4b49bf3863ec383cc0c509483bb58180def7c6ae0e6a592dc27369c9ff5` (`1.3.0`, compressed `1,952.8 MB` arm64 / `2,012.3 MB` amd64 — ~3.6× larger because it bundles `torch` and `sentence-transformers`).

## 3. Verified Hindsight 1.3.0 API

Every endpoint below was exercised live against `1.3.0-slim` backed by LM Studio (`text-embedding-bge-m3`) on `127.0.0.1:18888`, then recorded into sanitised VCR cassettes under `test/vcr_cassettes/hindsight/`.

| Capability | Method & path | HTTP status | Measured latency | Verified behaviour & quirks |
|---|---|---|---|---|
| Health | `GET /health` | `200` | `21.7 ms` | Returns `{"status":"healthy","database":"connected"}` |
| Version | `GET /version` | `200` | `5.4 ms` | Returns `api_version: "1.3.0"` and feature flags |
| Bank create | `PUT /v1/default/banks/brain` | `200` | `45.0 ms` | Idempotent upsert with `retain_extraction_mode: "chunks"`, `enable_observations: false` |
| Bank config | `PATCH /v1/default/banks/brain/config` | `200` | `7.3 ms` | Persists `{"updates": {...}}` per-bank overrides |
| Retain (embed chunks) | `POST /v1/default/banks/brain/memories` | `200` | `248.1 ms` | 9 documents embedded synchronously (`async: false`) via LM Studio `bge-m3`, zero LLM calls |
| Bank stats | `GET /v1/default/banks/brain/stats` | `200` | `9.1 ms` | Reports `total_documents`, `total_nodes`, `pending_operations`, `total_observations` |
| Recall (one bank) | `POST /v1/default/banks/brain/memories/recall` | `200` | `19.9–37.8 ms` | Hybrid semantic + BM25 + graph + RRF; supports `trace: true` |
| Document delete | `DELETE /v1/default/banks/brain/documents/{doc_id}` | `200` | `10.2 ms` | Removes document and backing memory units; subsequent `GET` returns `404` (`4.7 ms`) |
| Knowledge bank create | `POST /v1/default/knowledge-banks` | `200` | `36.1 ms` | Separate route namespace (`/knowledge-banks`, not `/banks`) |
| Knowledge bank ingest | `POST /v1/default/knowledge-banks/brain-knowledge/ingest` | `200` | `45.5 ms` | Stores verbatim text with no LLM extraction; field is `filename` (not `title`). **Requires `HINDSIGHT_API_KB_EMBEDDINGS_PROVIDER=text` on `1.3.0-slim`** (default `local` tries to `import torch` and returns `500`) |
| Knowledge bank search | `POST /v1/default/knowledge-banks/brain-knowledge/search` | `200` | `22.6 ms` | Returns exact stored Markdown text, `document_id`, `filename`, `tags` |
| Knowledge bank delete | `DELETE /v1/default/knowledge-banks/brain-knowledge/documents/{doc_id}` | `200` | `4.9 ms` | Deletes the stored reference document |
| Template export | `GET /v1/default/banks/brain/export` | `200` | `9.3 ms` | Exports bank configuration/template JSON only (**not** documents) |
| Data export & restore | `POST /v1/default/banks/brain/transfer/export` + `POST /v1/default/banks/brain/transfer/import?mode=restore&target_bank_id=...` | `202` → `200` | `6.6 ms` queue, `0.23 s` worker | Exports `brain-bank.zip` (`7.0 KB`, 8 documents + bank config); `transfer/import` with `mode=restore&target_bank_id=brain-imported` restored all 8 documents and 56 temporal links into a fresh bank and answered recall identically |

**Reranker finding on `1.3.0-slim`:** Leaving `HINDSIGHT_API_RERANKER_PROVIDER` unset selects `local` (`hindsight-ai/hs-rerank-1`) and **crashes container startup (exit 3)** with `ImportError: sentence-transformers is required for LocalSTCrossEncoder`. Brain 3 therefore sets `HINDSIGHT_API_RERANKER_PROVIDER=${HINDSIGHT_API_RERANKER_PROVIDER:-rrf}` by default on `1.3.0-slim`, matching Brain 2's measured choice. Local `hs-rerank-1` remains available only if the full `:1.3.0` image (~2.0 GB compressed) or a remote reranker slot (`cohere`, `tei`, `openrouter`, etc.) is selected.

## 4. Local embeddings: LM Studio (`llmster`), unattended

- **Installer inspected:** `https://lmstudio.ai/install.sh` (`llmster 0.1.2-1`, 657 lines, sha256 `507ba9ae244c42eaa9c49e12c777e9165bf1de87ea2b5b0e3c1df74bf8ad68b7`) and `https://lmstudio.ai/install.ps1` (383 lines).
- **Unattended measurement (clean `ubuntu:24.04` aarch64 container):**
  - Command: `curl -fsSL https://lmstudio.ai/install.sh | bash -s -- --no-modify-path` (zero prompts, zero `sudo` when `libatomic1` is present; Linux requires `libatomic1` and `ldconfig`).
  - Wall-clock time: `38 s` install (`42 s` including `apt-get install curl ca-certificates libatomic1`).
  - Disk footprint: `3.5 GB` in `~/.lmstudio` (includes headless daemon + `lms` CLI commit `138dcff`).
- **Embedding model (`bge-m3`):**
  - Download command (non-interactive): `lms get text-embedding-bge-m3 -y` (`--yes` skips variant prompts).
  - Measured on-disk size (`lms ls` / `lms status`): **`634.55 MB`** (`567M` parameters, Q8/GGUF).
  - Server start: `lms server start` (loopback `127.0.0.1:1234`, OpenAI-compatible `/v1/embeddings` and `/v1/models`).
- **Non-interference rule (existing LM Studio):** Before installing or starting `llmster`, Brain checks `GET http://127.0.0.1:1234/v1/models` and `~/.lmstudio/bin/lms status`. If LM Studio is already up (desktop app or headless daemon) with `text-embedding-bge-m3` available, Brain reuses it read-only and never stops, restarts, or unloads models from an LM Studio process it did not start.

## 5. Multilingual keyword search: `portuguese` vs `simple`

Tested on identical fresh `pg0` volumes against the 9-document trilingual corpus (5 PT-BR bakery notes + 2 EN + 2 ES) and 13 queries (8 PT-BR, 2 EN, 3 ES) covering accent stripping, verb inflection, and singular/plural stemming:

| Query ID | Lang | Query | Kind | Expected | `portuguese` BM25 | `simple` BM25 | Hybrid Top-1 (both) |
|---|---|---|---|---|---|---|---|
| `pt-accent-coracao` | pt | `coracao manteiga` | accent strip | `SRC-0004` | hit (`SRC-0004`) | hit (`SRC-0004`) | `SRC-0004` (✓) |
| `pt-accent-reuniao` | pt | `reuniao organica` | accent strip | `SRC-0001` | miss | miss | `SRC-0001` (✓) |
| `pt-accent-decisao` | pt | `decisao fermentacao paes` | accent strip | `SRC-0002` | miss | miss | `SRC-0002` (✓) |
| `pt-stem-fornos` | pt | `fornos eletricos` | plural | `SRC-0002` | hit (`SRC-0002`) | hit (`SRC-0002`) | `SRC-0002` (✓) |
| `pt-stem-verbo` | pt | `renegociando contratos` | verb + plural | `SRC-0001` | **hit (`SRC-0001`)** | miss | `SRC-0001` (✓) |
| `pt-stem-entregavel` | pt | `entregavel eletrico` | singular/gender | `SRC-0003` | miss | miss | `SRC-0003` (✓) |
| `pt-stem-aprovacao` | pt | `aprovando receitas` | verb + plural | `SRC-0005` | hit (`SRC-0005`) | hit (`SRC-0005`) | `SRC-0005` (✓) |
| `pt-stem-trifasico` | pt | `quadro trifasico` | accent strip | `SRC-0003` | hit (`SRC-0003`) | hit (`SRC-0003`) | `SRC-0003` (✓) |
| `en-stem-schedule` | en | `scheduling deliveries` | inflection | `SRC-0006` | miss | miss | `SRC-0006` (✓) |
| `en-stem-oven` | en | `baking sourdough oven` | inflection | `SRC-0007` | hit (`SRC-0007`) | hit (`SRC-0007`) | `SRC-0007` (✓) |
| `es-accent-reunion` | es | `reunion produccion` | accent strip | `SRC-0008` | miss | miss | `SRC-0008` (✓) |
| `es-accent-corazon` | es | `corazon fermentacion` | accent strip | `SRC-0009` | miss | miss | `SRC-0009` (✓) |
| `es-stem-panaderia` | es | `panaderia artesanal` | singular/plural | `SRC-0008` | **hit (`SRC-0008`)** | miss | `SRC-0008` (✓) |
| **Totals** | | | | **13** | **7/13** (PT 5/8, EN 1/2, ES 1/3) | **5/13** (PT 4/8, EN 1/2, ES 0/3) | **13/13** |

**Decision:** Pin `HINDSIGHT_API_TEXT_SEARCH_EXTENSION_NATIVE_LANGUAGE=portuguese`. It strictly beats `simple` on PT-BR and Romance inflection (`7/13` vs `5/13` BM25 hits, zero EN/ES regressions). PostgreSQL's built-in `portuguese` dictionary does not fold diacritics (`unaccent`), so accentless queries rely on the `bge-m3` semantic leg — which recovered every single query (`13/13` hybrid top-1 in `20–38 ms`).

## 6. Recorded CI fixtures

Sanitised VCR cassettes recorded from the `portuguese` run live in `test/vcr_cassettes/hindsight/`:

- `health_and_version.yml` (`GET /health`, `GET /version`)
- `bank_lifecycle.yml` (`PUT /banks/brain`, `PATCH /config`, `POST /memories`, `GET /stats`, `POST /memories/recall`, `DELETE /documents/{id}`, `GET /documents/{id}` 404)
- `knowledge_bank.yml` (`POST /knowledge-banks`, `POST /ingest`, `POST /search`, `DELETE /documents/{id}`)
- `bank_export_transfer.yml` (`GET /export`, `POST /transfer/export`)

Replayed offline with `record: :none` in `test/integration/hindsight_contract_test.rb`, alongside static Compose invariants in `test/static/hindsight_compose_test.rb`.
