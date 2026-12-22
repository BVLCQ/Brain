# 0024 — The readings of the cost meter

**Status:** accepted (interpretation of H-01, H-07, spec/05 §2 and §7, P5-09), amended below on 2026-12-23 (P5-09b, the
fold) and on 2026-12-22 (apps/brain #37, the `llm-requests` cassette and the trim rule). The owner may overrule any
item; each names its fallback.

## Context

P5-09 builds "the monthly cost meter by operation, the decider included, in `hindsight`" (H-01: full mode comes "with a
monthly cost meter"; the owner's ruling on Brain 2: "sem teto, sem bloqueio — só informação"). Brain 2's
`brain memory cost` read Hindsight's `llm-requests/stats`, summed the server's own `cost_usd` for the current month and
printed it by operation and model; its cases are the task's "done when". Brain 3 adds the law the owner set for this
lane: **the model computes the cost from recorded usage and the provider's prices, never an input and never the LLM's**,
every shown number names its source, and "custo não estimado" is honest when a price is unknown. Nothing says where the
usage or the prices live, and no screen has the meter yet: P5-10 builds Memória around pick C of `cfg-memoria`, whose
`custoHtml` is the number, "neste mês · N chamadas", the rows and where the money goes.

Hindsight 1.3.0 (the pinned image) records every model call it makes, LLM, embeddings, rerank and decision alike, in
`llm-requests`, with the tokens it counted, and keeps that record for one day by default
(`HINDSIGHT_API_LLM_TRACE_RETENTION_DAYS = 1`). It stores no cost figure there.

## Decision

1. **The usage is the server's own record, read live, and Brain asks the server to keep a month of it.**
   `Hindsight::Provider#usage(period:, setup:)` reads `GET …/llm-requests` for both banks, a page at a time, folds the
   calls by kind, operation and model with their tokens, and the Core's `Memory::CostMeter` computes each line's cost
   from those tokens and a `Price`. The server's `cost_usd` is never read (it is not even in 1.3's answer). No 1.3
   recording holds `llm-requests` yet (`docs/reports/hindsight.md` §3, the verified endpoints, has no row for it), so
   the shape Brain reads — `items`, `total`, `limit`, `offset`, `input_tokens`, `scope`, `retention_days` — comes from
   the 1.3.0 client's models, and a cassette must record the real answer on the next live run. Compose pins
   `HINDSIGHT_API_LLM_TRACE_RETENTION_DAYS: "35"` (a 31-day month, with margin for the daily sweep), so the meter can
   cover the month; the server's answer says how many days it keeps, and the meter says since when its reading covers
   when that is less than the month so far.
   - *Fallback:* Brain's own usage table, folded daily from the server before it deletes a day (P5-09b), which also
     takes the decider's tokens; with it the server's retention can go back to its default and the meter reads the
     table first.
2. **The prices are a measured catalog in the extension's code**, `Hindsight::Prices`: model → input and output per
   million tokens, or per request where the provider bills by the call (OpenRouter's reranker), with the provider's
   own pricing page and the day it was read (`MEASURED_ON`). Nothing is fetched (a provider is reached only with the
   owner's data behind its purpose) and nothing is typed; a model the table does not hold (Cohere's, Fireworks'
   reranker, ZeroEntropy's, `custom`'s) has no price, and its line says "custo não estimado". A model the `Setup` runs
   on this machine is `Price.local`: nothing to pay, whatever it recorded.
   - *Fallback:* an owner-edited price table with one editing surface, which the law's "never input" forbids today.
3. **The decider is counted from the egress register.** Brain calls the hosted or local decider itself
   (`Memory::Decider`, P5-08), so the memory server's record never holds it; the register holds every call, and no
   token. The meter counts the month's allowed `memory.decider` calls by place: a local one costs nothing, a hosted one
   is a line with "custo não estimado" and "só as chamadas ficam registradas", so the total says it is partial.
   - *Fallback:* P5-09b records each call's tokens (the OpenAI wire gives `usage`; the systemone shape is not pinned
     yet) and prices the hosted line.
4. **The month is the calendar month in the machine's zone** (B-14), sent to the server as instants; a call at 23:30
   on New Year's Eve in the UTC-3 zone is December there and January in UTC.
5. **A state never shows a number in place of one it could not read.** Memory off reads zero; a server that does not
   answer reads zero when nothing that runs can cost (a certainty) and no number when something can; a provider that
   records no usage reads no number. The meter is asked whenever memory runs, so a slot the owner turned cloud and
   back this month is still counted.
6. **The card loads on its own into Memória** (a Turbo Frame, read as the `memory.cost` command's HTML face), in the
   pick's `custoHtml` shape; P5-10 moves it under Servidor and adds the tile to the numbers bar. `memory.cost` is a
   read for every presence, Brain 2's `brain memory cost --json`.

## Consequences

- A server started before this change keeps one day of its record until it is recreated; the meter says so
  ("guarda 1 dia do registro") rather than under-reporting silently.
- A month with more calls than the meter reads at once (40 pages of 500) says its total covers the first ones.
- Brain 2's subscription case ("custo incluído no plano") waits for a subscription slot (P5-01); none is offered.
- The rebuild preview (P5-03) estimates at the LLM slot's measured price, and says "custo não estimado" without one.

## Amendment — P5-09b takes the fallback (2026-12-23)

Items 1 and 3's fallback is now the record. Brain folds the server's record of its model calls into its own
`memory_usages` table once a day (`Memory::UsageFold`, as the system, just after midnight), one row per day,
kind of call, operation and model, each row carrying the price snapshot it was priced at; and `Memory::Decider`
records each call it makes itself as one row, with the tokens the wire gave (the OpenAI wire gives `usage`; the
systemone shape stays unpinned, and a call that came back without a verdict is recorded as a call only). The
meter reads the table first and asks the server only for the days after the newest folded one.

With the table holding the month, Compose no longer pins `HINDSIGHT_API_LLM_TRACE_RETENTION_DAYS: "35"` — the
server keeps its default (one day), and the fold covers the days it still holds. The reading this amendment
names: the fold back-fills every complete day in the server's retention window, so Brain being off loses
nothing the server still holds; an absence longer than the window loses the days the server deleted, and the
meter's coverage line says where its reading reaches. A proof lives only as long as the window: once the
swept-since mark sits older than the window's begin, the server has deleted the days it named and their
emptiness answers no proof — a proven run lifts the mark to the window's begin, and never sinks it below —
so the meter says its reading is short instead of claiming the lost days whole. The egress register stops
feeding the meter (it stays the audit log of calls). Items 2 and 4–6 stand unchanged.

## Amendment — the `llm-requests` cassette pins the trim (2026-12-22, apps/brain #37)

Item 1's "no 1.3 recording holds `llm-requests` yet" is answered: `test/vcr_cassettes/hindsight/llm_requests.yml`
holds the endpoint's live answer at the pinned digest, and `docs/reports/hindsight.md` §3 is its row. The shape
Brain reads is the server's — `items`, `total`, `limit`, `offset` and `retention_days`, the integers as integers,
the list newest first, a page of 500 at most, and a 404 in the server's own words for a bank it does not hold. No
item could be recorded without loading a model in LM Studio, which is never an agent's act, so an item's fields
are cited there from the pinned image's source rather than from a recording.

What no recording could show on a fresh server and the server's source does: the record is deleted by an hourly
sweep, every call older than `retention_days` back from the sweep's own clock, and an answer counts the survivors
alone — a day the sweep trimmed at its head reads as complete with fewer rows, and a window wholly outside the
retention answers as empty, and as whole, as an empty day. So Brain's `complete` (every page read) is no proof of
a day, and the amendment above reads with this correction: a day whose first minutes fall before the line — the
window's begin day, at the 00:15 schedule under the one-day default — folds as read, **reaches, partially**, and
is no proof. `MemoryProvider::UsageLog` says so (`trimmed?`, `whole?`): the fold keeps what such a day still
holds and sets no mark over it, and the meter says its reading begins on the day the line falls on. The mark lifts
to the window's begin whenever a retention is named, proven run or not, so a capped or failing streak still
expires a poisoned mark. Items 2 and 4–6 stand unchanged.

## Amendment — a missed fold runs as soon as it can (2026-12-22, issue #83)

The P5-09b amendment's "just after midnight" is 00:15 in the machine's zone, and was not: Solid Queue read the schedule
in UTC, so in a UTC-3 zone the fold ran at 21:15, when the server's one day of record no longer held most of the day it was
to fold. `config.solid_queue.time_zone` is now the machine's zone. A run missed at 00:15 cannot wait for the next one
either, as the server goes on deleting: `Memory::UsageFold.catch_up` looks when Solid Queue starts and every 5 minutes,
and from 00:25 on runs the day's fold if no run the server answered is noted for that day. The note is a cache entry like
the swept-since mark (lost, the run only reads again), and a lock makes the second of two starters find the day done.

What the server deleted before the look is lost all the same: a computer that wakes at 08:00 saves yesterday from about
08:00 on.
- *Fallback:* ask the server to keep more than one day (item 1's Compose pin), which costs its database's space and
  makes a night asleep lose nothing.
