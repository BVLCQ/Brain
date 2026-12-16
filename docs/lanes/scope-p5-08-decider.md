# Lane scope/p5-08-decider: P5-08 the decider, part 1

Issue #87 (P5-08). Option B on the issue: part 1 ships now; part 2 (the local MLX decider installed, started,
verified and repaired as live jobs, L-15, plus the manual Apple Silicon run) waits on P5-01 (#80) and P3-06 (#54),
which are still open. The PR says `Refs #87` and leaves the issue open.

Rulings: G-08, H-07, L-15, N-10, N-11. spec/05 §3: P-10 does not cover the decider; the hosted decider keeps its
typed consent. No schema change: `memory_setups` slots are JSON columns keyed by slot.

## Calls (on the issue, veto any)

- Hosted providers: Brain 2's `hindsight` (inference.hindsight.vectorize.io, `/v1/systemone`), `openai` and
  `typesafe` (api.typesafe.ai, `/v1/systemone`): two wires.
- Decider values: `off`, `local` (Apple Silicon only, and refused until part 2 can install it, with a clear
  pt-BR reason), `hindsight`, `openai`, `typesafe`. Default `off`.
- An agent's merge passes Autonomy only with a decider verdict attached. Decider off, declined or unavailable:
  the agent's merge opens an `unificar-acao` proposal in Revisão; an error is visible (event and refusal text).
- The decider does not drive Hindsight's own System-1 decisions here.

## Build

The name `Decider` is taken (`app/models/decider.rb`, a person who decided). Use `Memory::Decider`.

1. Platform: `lib/brain/platform.rb` (Apple Silicon Mac, Intel Mac, Linux, WSL2), injectable in tests.
2. Setup: `MemorySetup::Catalog` gets the decider vendors and hosts; `MemorySetup` accepts the `decider` slot
   (replace the half of the test at `test/models/memory_setup_test.rb` that refuses it; keep the unknown-slot
   refusal); `local` is refused off Apple Silicon and, for now, everywhere with "decisor local chega com o
   instalador (P5-01)". `MemorySetup::Configurable` takes a `consent:` text for a hosted decider: the typed `ok`
   is recorded as `memory_setup_consented` (slot, provider, hosts, `typed: true`) before the setup is saved; a
   missing or wrong `ok` saves nothing and records nothing. Switching provider clears the old key. No key in any
   event. The decider key never opens full mode.
3. Outbound: `Outbound::Policy` opens `memory.decider` only with that hosted consent and only to the chosen
   provider's hosts, over `https`.
4. Key seam: `Brain::Extensions.request(..., secret: <slot>)`; the Core resolves the slot's `Credential` into the
   `Authorization` header. The extension never reads the value (R8). No key in the URL or argv.
5. Contract: `Brain::Extensions::MemoryProvider` gains `decide(question)` returning a `Verdict` (answer, reason,
   provider, model), capability `memory.decide`. The `hindsight` extension implements it in `hindsight/decider.rb`
   (the systemone wire and the openai wire), declares `memory.decider` in `extension.yml` `outbound`, pt-BR strings
   in its locale.
6. Core facade `app/models/memory/decider.rb`: `available?`, `same_task?(a, b)`; sends only codes, titles and
   people slugs.
7. Merges: `Task::Duplicable` keeps `merge` for the owner; the agent path (`merge_or_propose` or the existing entry
   point the agent uses) merges on yes (`task_merged` carries the verdict; one-step undo still works), refuses on
   no with the decider's reason (nothing written), opens one `unificar-acao` proposal when off or down (deduped
   per pair). `Autonomy::Policy` gets the owner-act × agent cell allowed only with an attached verdict, for verbs
   that declare it. Unattended merges stay refused.
8. Docs: spec/05 §3 and §6 (wire, hosts, data sent), spec/02 Duplicates, the P5-08 checklist in the phase file
   with "Left to part 2". `docs/board/board.json`: rules on `cfg-memoria`, `revisao`, `cfg-privacidade`, and the
   `duplicata` flow steps (agent merges with the decider; no decider: proposal in Revisão).

## Tests (red before, green after)

- `memory_setup_test.rb`: decider slot accepted; `local` refused on Linux, WSL2 and Intel Mac; the consent-order
  test (`consented` before `changed`; nothing persists without `ok`); key cleared on switch; no key in events.
- `outbound/policy_test.rb`: decider open only with hosted consent and only to its hosts.
- `privacy/memory_modes_test.rb`: decider egress per mode (`none` sends nothing).
- `extensions/hindsight/test/.../decider_test.rb`: a fake `/v1/systemone` server (yes, no, malformed, down) and a
  fake openai response; no key in URL or argv.
- A `Brain::Extensions` request test: the secret is injected and the extension cannot read it.
- `task/duplicable_test.rb`: Brain 2's owner merge cases still pass; agent + yes merged with verdict then undo;
  agent + no refused; agent + off proposal; agent + down proposal plus visible error; unattended refused.

## Left to part 2

MLX runtime as live jobs on P3-06's `Run` (hash-locked venv, pinned model revision, key in a 0600 env file, repair
steps, `Services::Watch`); the manual MLX run on Apple Silicon; the recorded hosted run on Linux.
