# 0012 — The memory runtime lives in the Core

**Status:** accepted (interpretation of B-04, N-02, spec/05 §1 and spec/11 §2, P5-01). The owner may overrule it.

## Context

spec/05 and spec/11 list "the runtime" among what the official `hindsight` extension brings: OrbStack or Docker
Engine, LM Studio and `bge-m3`, the Compose project, the verify sequence and the repairs (B-04). But an official
extension reaches the Core only through the public extension API (N-02), which a static test keeps
(`test/static/extensions_public_api_test.rb`). The runtime needs what that API does not give: live jobs (`Run`),
processes started on the owner's machine, the Core's secrets bridge (`Memory::EnvFile`, ADR-0004 §4), the installers'
downloads through `Outbound`, a lock on the data folder, and Saúde. Opening all of that to extensions would put process
spawning and root prompts into the public API, which every community memory provider would then reach.

## Decision

1. The runtime is the Core's: `Memory::Runtime` and its parts (`Machine`, `Compose`, `Lock`, `State`, `Installer`,
   `OrbStack`, `DockerEngine`, `LmStudio`, `Kinds`), `Services::Watch`, and Saúde's `memory` check and fix.
2. The extension supplies only what is Hindsight's own, through the memory contract (spec/11 §3): the container's
   variables (`environment`, P5-04) and the verify checks (`check(name, server:)`, `MemoryProvider::CHECKS`). The Core
   gives its client the server's address (`Brain::Extensions.memory_server_url`).
3. The runtime runs Hindsight's Compose files in `config/brain/hindsight/`; a provider whose server is not Hindsight
   would need its own runtime in the Core, decided when one exists (N-11).

## Consequences

- Process handling, the root prompts and the lock are reviewed in one place, under the Core's rules (argv only, an
  environment built for each command, deadlines, `Outbound` for every download).
- The extension stays small and passes the public-API test unchanged. Turning `hindsight` off turns the runtime's
  watch off (no provider, nothing to watch); its jobs answer that memory is off.
- spec/05's intro and spec/11's table still say the extension brings the runtime's *behaviour* (what Hindsight needs);
  they now point here for where its code lives.
