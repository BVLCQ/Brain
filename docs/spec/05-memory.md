# 05 — Memory (Hindsight)

The owner ruled that Hindsight stays: "it is the best memory solution today" (H-01). Brain 3 runs it locally, sets
it up by itself and repairs it by itself (B-04). It starts on Hindsight 1.3 (H-03) with a memory bank rebuilt from
the owner's imported data (H-02).

**Core and extension** (N-02). The memory contract is Core: the router and its record leg, the labels, "não consta",
the two bank kinds, the dossier (every mode; with memory off it uses the records only), the recall hook, the /ask
sessions and the `none` mode. Hindsight is the official `hindsight` extension,
the one memory provider in 3.0. It brings the runtime (§1), the banks and sync (§2), the setups and providers (§3),
reflect and mental models, the decider, the cost meter and the Memória screen. The runtime's code lives in the Core
([ADR-0012](../adr/0012-the-memory-runtime-in-the-core.md)): processes, live jobs and the secrets bridge are the
Core's, and `hindsight` supplies its container's variables and its verify checks through the memory contract. Any other memory provider is a
community extension on the same contract, outside the plan (N-11).

Memory is **derived** data. Brain feeds it one way (Brain → Hindsight), and a rebuild must always be possible. The
truth stays in the database.

Brain 2 sources to port, as the oracle for behaviour:

- `brainlib/memory.py`, `providers.py`, `models_catalog.py`, `route.py`, `recall_rank.py`, `dossier.py`,
  `decider.py`, `memory_eval.py`, `services.py`;
- `services/compose*.yaml`, `services/hooks/recall_context.py`;
- `guides/memory.md`, `guides/plans/memory-setups.md` (decisions 1–10).

## 1. Runtime: the error-proof contract (B-04)

Every dependency Brain installs follows the same five steps: **detect → install → start → verify → repair**. Each
step is shown live as a `Run` (E-12), with a plain-language cause and a **Reparar** button. No terminal command
ever appears.

| Step | What Brain does |
|---|---|
| detect | container runtime present and running? An existing Hindsight from Brain 2 on the same port? (coexistence, B-10) Is LM Studio installed, with its server up and `bge-m3` downloaded? (Q-03) |
| install | OrbStack on macOS, Docker Engine on Linux/WSL2; LM Studio's headless runtime (`llmster`) and `bge-m3` (`lms get`). Announce the OS password prompt or Apple window before it appears. |
| start | Brain's own Compose project (`config/brain/hindsight/compose.yaml`, project `brain3-memory`, container `brain3-hindsight`). The image is pinned by digest (`1.3.0-slim`, verified in P0-05). Bound to loopback (`127.0.0.1:8890` by default, so Brain 2's `:8888` is never disturbed; `HINDSIGHT_ENABLE_CP=false`). Only the exact `HINDSIGHT_API_*` slot variables are passed (never unrelated secrets). Container/volume ops hold an atomic `File#flock` lock. The port is the default, or the next free one when busy. |
| verify | health → bank exists (create if missing) → store a test document → recall it → delete it. Once the LLM reads the bank (§2), the store is its call too, which costs that one sentence. Only then is memory "pronta". |
| repair | start the runtime; re-pull the image; recreate with the current settings; roll back to the previous image; pick a free port. The same repairs are offered on the Health screen (B-07). |

**How it runs** (P5-01). The runtime is the Core's `Memory::Runtime`, because its pieces are the Core's (`Run`, the
lock, `Memory::EnvFile`, `Outbound`); `hindsight` supplies only its verify checks through the memory contract
([`11`](11-extensions.md) §3).

- **Live jobs** (`Memory::Runtime::Kinds`, owner acts): `memory_install` (runtime, its start, LM Studio, the model, its
  server, the image, the server, then the five checks), `memory_verify`, and one `memory_repair_<name>` per repair
  (`start_runtime`, `start_server`, `pull`, `recreate`, `rollback`, `port`, `start_lm_studio`, `model`), each the fix
  and then the checks. Every step detects first and finds its own work done, so each is idempotent and a run a
  restart interrupted is taken up where it was. A step that makes the system ask the owner something says so in its
  label, which the card shows once the step is journaled as running, before the command runs.
- **Commands** (`Memory::Runtime::Machine`): an argument list with no shell, the program by its absolute path, an
  environment built for it and none of Brain's (`unsetenv_others`), `/dev/null` for its input or a script fed from
  memory, none of Brain's descriptors (`close_others`), a deadline on every command, and the whole process group
  stopped past it: TERM, a grace while any of it is left, then KILL, always, so a child that ignores TERM goes too; one
  `pkexec` runs as root cannot be signalled, so a pkexec step past its deadline says it may still finish. pkexec's 126 and 127 (the prompt
  dismissed or refused) read as "pedido recusado". Its output is read only to name the cause; the owner reads the
  cause, never the output.
- **Installers** (`Memory::Runtime::Installer`) come through `Outbound` as `install.runtime`, from their own hosts
  over `https` only, every hop in the egress register, counted while they stream: Docker's and LM Studio's scripts
  pinned by the SHA-256 P0-05 measured and handed to the shell from memory, so the bytes checked are the bytes run;
  OrbStack 2.2.5's disk image pinned by its address and exact size, its app then checked by Apple's signature, the
  OrbStack team (`HUAQ24HBR6`) and Gatekeeper before it is copied. A file that differs from its pin is deleted and
  refused, and the disk image has an hour in all (`Outbound`'s `deadline:`). OrbStack is copied under a staging name
  and renamed into place, so a copy cut short is never taken for the app. A Mac with Docker Desktop keeps it: Brain
  starts the app that is there and names it when it does not come up; a `docker` alone counts only while it answers.
  On Linux and WSL2 the password is asked through polkit (`pkexec`); a system with no polkit agent is told so.
- **The Compose project** (`Memory::Runtime::Compose`): every call names `-p brain3-memory`, its project folder (the
  data folder) and its files by absolute path, so no other project's container is ever named, stopped or removed.
  Compose's environment is PATH, HOME, the port, the image and a local Docker socket when one is set; the container's
  `HINDSIGHT_API_*` variables come only from the env file, written (0600) just before `up` and removed after, whatever
  `up` answered. The image is a digest, a floating tag refused: the one the server here runs, by the state or else by its container, or the
  one compose.yaml pins where there was none. The port is the state's, while free or held by Brain's own container, else the
  next free one from 8890; Brain 2's 8888, LM Studio's 1234, 8790, 8787, 8105, 9999 and 3000–3002 are never taken.
  "Free port" picks another port; it never stops whoever holds one. A port is taken when a bind on 127.0.0.1 or ::1
  without `SO_REUSEADDR` fails (`Outbound::Loopback`), so a program listening on any address counts. Before `up` and
  `pull`, Docker's current context must be a local socket (`unix://`); a remote one is refused.
- **Only Atualizar moves the server to another version** (#392, ADR-0027 item 10), after an update of Brain and after a
  rollback alike: it keeps a copy first, since a new version may change how the database is stored. A change of mode, provider
  or key, the install, every repair and the watch's own start keep the version that was here. The update writes the new image
  down before its container starts, so one cut there is never followed by a start on the version before. With the state file
  lost, the version is the one Compose lists for the container that is here, stopped or not; the pin starts only where there is
  no container at all, and one whose version cannot be read is left alone, in words.
- **The lock** (`Memory::Runtime::Lock`): `File#flock(LOCK_EX | LOCK_NB)` on `tmp/memory/<project>.lock` in the data
  folder, around every change to the container or its volumes; a second worker is told the server is busy, and the
  watch leaves it alone.
- **The update** (P5-10g, `Memory::Update`, the live job `memory_update`): four idempotent steps. `export` asks the server
  what it holds, queues the memory bank's transfer export, waits for its operation and streams the archive into
  `<data folder>/memory-archives/<run id>/memory.zip` (0600, written whole then renamed), where it is checked before the
  run goes on: its length is the size the server announced, and it opens as a ZIP from its end records (read by hand, no
  gem: the one ZIP gem in the lock belongs to the test group; a cut archive ending in a partial record reads as not whole). The knowledge bank has no transfer on the server, so its
  documents' listing is kept beside the archive as `knowledge.json`: its texts are Brain's own. A failure here changes
  nothing on the server. `pull` pulls `Compose::PINNED_IMAGE` by name, never `current_image`,
  the image the server already runs; `server` recreates the server on it, the image it ran recorded as the way back;
  `verify` checks health, then both banks document by document against the counts and ids from before. A failure after
  the recreate takes the way back inside the step: the previous image up and healthy first (nothing else runs if it does
  not come up, Q-49 A), then the memory bank restored from the archive into a fresh bank through an anchor
  (`brain-restauro-<run id>`, the operation's parent: the server restores only into a bank that does not exist), recounted
  by id, and the knowledge bank sent again from Brain's record when it is gone or differs. The bank is never deleted
  unless both hold and the archive on disk is whole, and it is deleted in one place; a failed run keeps its archives and
  says where they are. The next export deletes the archives of the updates that succeeded before the last one; a failed
  run's stay. The command is `memory.update` (P5-10h, spec/05 §7), behind a confirm gate whose ticket binds the plan the
  owner read — the image there, the pin, the documents Brain keeps per bank, the restart and the restore promise — and
  undone only while its job waits in the queue: after that there is no way back in Brain, and the dialog says why (P3-16d). The starter (`Memory::SetupJobs.update`) refuses, before a run exists, where there is no
  update to make (the state's image compared with the file's pin, never `current_image`), where the server does not answer
  (`reach!`), and while a memory job runs; the gate asks these before its own transaction, since no call that leaves the
  machine runs inside one, so the page shows the refusal in words with no dialog.
- **A server too old to start** (#406, `Memory::Renewal`, the live job `memory_renew`, ADR-0027 item 15). Only the server reads
  its database, so one that does not start has no copy to give. Once a job of Brain's that starts the server saw it not come up
  (`due?`: the health wait over or timed out, or no answer after it; never Docker off, a full disk or a busy port, nor while
  LM Studio, which any version needs with local embeddings, does not serve the model), Atualizar opens the same gate over another
  plan: first to look at each provider the server calls with a key, by name, since one that refuses it may stop any version; then that no
  copy can be made, that the old files stay, and how many documents are sent again, to whom and at what cost. Before that failure
  it still says to repair it. Saúde then links to Memória, with no repair of its own. The steps: `lm_studio_start` starts LM
  Studio, and the job stops there, naming it, if it does not serve the model; `old`
  starts the old version one last time, and if it comes up the job stops with nothing changed; `pull` brings the pin; `server`
  clears Brain's record of what was sent (`Memory::Document`) and starts the pin on a pair of **new volumes**
  (`compose.fresh.yaml`, `brain3-memory-data-<moment>` and `-auth-<moment>`); the five checks; `send` sends the corpus.
  The old volumes are never opened, renamed or removed: their names stay in the state file, the job's words and the Servidor card,
  for him to remove in OrbStack or Docker; the card names only those Docker still lists.
  Until the five checks pass, a failure goes back by itself: the old image on its own volumes, with Brain's account of what it holds, all
  kept in the state file (`former`) before anything changes. **Which server is here is read from Docker, never from what was meant**
  (`Runtime#containers_here`: its image and its volumes): Docker off, a sleep or a restart may leave either one. The old version is said to
  be back only once its container is there; otherwise the job says it could not see which is, and the watch, a start and the job itself
  first have the record and the account follow the one that is (`Renewal.follow`). While `former` is there the sync hands over nothing,
  Atualizar is refused, and the watch names it (`renewal_unfinished`); the words point to the job, and to Saúde, which ends it with or
  without a server here. It goes once any job's checks pass, Reparar's included; from
  then on nothing goes back. Trying again starts
  the new version once more, on the same new volumes, unless this
  Brain pins another version by then: those are then left and named like the old ones, but if they answer first the job says that it is
  the new, unchecked memory that did, never that the old one is back. Once the checks passed there is no way back to the old image, and
  every later start, a repair's or an update's, uses the new ones. With the state file lost, Docker's own list of volumes says whether
  there are new ones, so the pin never starts over the old ones.
- **Another server than the one written down** (#406), another version or other volumes, whatever put it there, is told by the
  watch (`server_strayed`) and mended by Reparar, which makes the right one again. So are **two servers** (`server_doubled`): Compose creates
  the new container before it removes the old, so a recreate cut there leaves both, and Brain goes by neither: nothing follows, settles or
  is said to be back until a recreate leaves one. Atualizar takes no copy from either, nor an empty copy of a bank Brain counts documents
  in, sent or failed, so the new version never opens the volumes here without a copy of what they hold.
- **The state** (`Memory::Runtime::State`): `memory-runtime.json` in the data folder (0600, written whole and synced):
  the port, the image and the one before it, the volumes of a memory started over and those left behind, what the server was created
  with (§3), and what the watch found. `Brain::Extensions.memory_server_url` gives the
  provider's client the port.
- **LM Studio** runs only when the embeddings slot is local. One that already serves `bge-m3` is used as it is: Brain
  never stops its server, unloads a model or restarts it. It does not support Intel Macs: there nothing of it is downloaded or
  started, whoever asks (§3).
- **Full mode** adds `compose.full.yaml`, where Hindsight checks the LLM's key as it starts: a refused key leaves it
  unhealthy, and the `server` step says so.
- **Watch** (`Services::Watch`, every 5 minutes, as the system): silent when all is well (no job, no event); Brain's
  own stopped server is started again by `memory_repair_start_server`, and the local decider the owner installed by
  `decider_repair_start` (§6), once per stop; anything else (the runtime or LM Studio off, the server unhealthy or
  missing, the decider not installed) is a warning on Saúde, whose **Reparar** starts the repair it named
  (`Health::Fix` `memory`, not safe, so never in "Corrigir tudo o que é seguro"). It never installs, pulls, prompts or
  touches LM Studio by itself, and stays out of the way of a running memory or decider job or a held lock. It looks again as each of those
  jobs ends, in a job of its own that starts no repair, and a look that finds another thing than the one before refreshes the open pages.
  Every page says how the memory is by `Memory::Condition`: his settings and that look, never a call ([`04`](04-ui.md) §3).
- **Development** (`bin/memory-dev`): the same start under the development profile, the project `brain-dev` with
  `compose.dev.yaml` (a container of its own name, no restart policy), from port 18890 up, with the checkout's
  settings; it only reads LM Studio (`lms ps`), refuses to start unless `bge-m3` is loaded, never loads, starts or
  stops anything there, and prints the port. `bin/memory-dev down` removes only that project's container, keeping its
  volumes. A checkout's Brain uses the same profile, so it never names or talks to the installed Brain's server.
  Compose's names are machine-wide, so every checkout shares the one `brain-dev`, while each keeps its own lock and
  state file: run it from one checkout at a time.

**The client** (P5-02). `Hindsight::Client`, in the `hindsight` extension, speaks the endpoints P0-05 verified
(health, version, bank upsert and config, retain, stats, recall, document read and delete, the knowledge banks'
create, ingest, search and delete, the template export and the transfer export) plus the transfer restore
(`POST …/transfer/import?mode=restore&target_bank_id=…`, a multipart upload of the exported archive, recorded against a
bank that exists and restoring into one that does not), and the calls an update waits by (P5-10e): the operation read
(`GET …/banks/{bank}/operations/{id}`: `pending`, `processing`, `completed`, `failed`, `cancelled` or `not_found`, with
the server's `error_message` and, for a completed export, the `result_metadata` naming the archive), the archive download
(`GET …/files/download/{key}`, streamed through the bridge's `into:` and never held whole), a bank deleted
(`DELETE …/banks/{bank}`), and the two listings the verify reads (`GET …/banks/{bank}/documents`,
`GET …/knowledge-banks/{bank}/documents`, a page at a time). Every call goes
through `Brain::Extensions.request` to `Outbound` with the purpose `memory.server`, so each one is listed in the
egress register (as `local`, for the server here), with its payload class (`owner_text` for retain, recall, ingest, search and restore;
`metadata` for bank settings; `none` otherwise, the download among them), and a server on any other host is refused, but the one he said yes to (§1b). It takes a `base_url:`
(the Compose default `http://127.0.0.1:8890`; P5-01 passes the port it picks). A refused connection or a timeout
raises `Hindsight::Client::Unavailable`, after the egress row is written; a non-2xx answer or one that is not JSON
raises `Failed` with the status and Hindsight's `detail` (of a server that is not Brain's the status alone, §1b); reading a document the bank does not hold answers `nil`.
Bank and document ids are escaped path segments, and one with `/`, `..` or a control character (U+2028, U+2029 and
U+0085 among them) raises `ArgumentError` before anything is sent; so does a download URL that is not the server's own
download path. `Outbound`'s 30-second read timeout is not yet a
recall deadline (P5-05), and what the server itself sends to a cloud LLM in `full` mode is P5-04's consent.

The **failure causes** each have a plain message and an action:

- port busy;
- runtime installed but stopped;
- no disk space for the image;
- download interrupted;
- provider key refused;
- LM Studio not installed, its server stopped, or the embedding model missing.

## 1b. A server that is not Brain's (P-25, P-30, P5-14)

He may keep the memory in a Hindsight that he, or somebody else, runs outside this computer. It is a flow of his texts to a third party, so
where Brain cannot be sure, it sends nothing and says so.

- **On screen** (the pick `memoria-servidor` A): two cards on top of Memória, always, "Neste computador" (the default) and "Em outro
  servidor", each with what it means for his texts. Choosing the other opens the form under them: the address and the key. Brain names its
  own banks there (`brain-` and 12 random digits, and the same with a suffix of the extension's for the knowledge), and the card shows the name.
- **The address** is `https`, or `http` on this computer or a private network (§7 of [`01`](01-architecture.md)), and then the page says that
  who is on that network can read what passes. No user, query or fragment. No redirect is followed. Brain's own server is refused: that is
  the other card. A plain `http` address goes through no proxy of the environment's.
- **What goes**, told on the page line by line before his yes (`Memory::OtherServer::GOES`), and in one breath in Privacidade and the guide:
  - the text of his documents, decisions and wins, with their titles, codes and tags, which have the names of people and projects;
  - each question put to the memory, by him or by his agent, with the other names of up to two people it cites;
  - **each message that he, or Brain, sends to a connected agent, on any subject, outside Brain too**: the recall hook (§5) asks the memory
    at each one;
  - the name of the person, goal, project or decision, when he or his agent opens its page or its dossier;
  - what is deleted here is asked to be deleted there by its code alone.

  `test/static/other_server_sends_test.rb` ties each line to the code that sends it, and a round of every sender is recorded against a fake.
- **The key** is a `Credential` (`memory.server`), never drawn, logged, exported or in an Event. The Core puts it in the header, only to that
  scheme, host, port and path, and only for the extension that gives the memory; the extension never holds it. Another address clears it.
- **What it answers is not kept.** It may say the key back, whole, cut or written another way. So of a failure Brain keeps the number of the
  status and its own words, never the server's; of the version, its numbers; of a listing, only what is written as a code of Brain's; of an
  operation, nothing. An answer is read up to 64 MB.
- **Testar** (`Memory::OtherServer#test`, `examine_server` in the provider's contract) asks, with none of his texts and within 10 seconds: the
  version, with no key, at `/version` and then at `/v1/version` (Hindsight 1.3, or a later one of the same 1); whether its knowledge banks
  are on, where it says so; whether it asks for a key, and takes his; whether the bank has
  documents. The key goes only to what showed itself a Hindsight, or asked for one. It has a purpose of its own, `memory.server_test`,
  closed but while the test runs.
- **Usar este servidor** is his yes (P-10), to exactly what was tested. The test leaves a signed proof of the address, the key, the bank and
  the server in force, good for 30 minutes and for one use: any going, coming back or change ends it. Brain judges it: the page's button is only a courtesy. Before the press the page
  says what goes, who can read it and pass it on, what Brain no longer does, and that the memory is filled again there. It is his in person:
  not relayed, not an agent's, not unattended, not by phone. `memory_setup_server_chosen` and `memory_setup_server_left` record where to and
  the bank, and are irreversible, for what went stays there.
- **While it is there**, `mode` is `embed`: each text goes whole, and what an LLM or the vectors do with it is that server's. Of the
  parts only the decider is his to choose, for Brain itself asks it. The mode he had here waits inside the consent. The meter tells
  only what is Brain's to know. Desligar a memória leaves that server and clears its key.
- **The server here is left as it is.** Every job of it is refused, new or taken up again (`Kinds::ANYWHERE` has those of the banks, which go
  on). What it holds is set aside in the runtime's file, so going back sends only what changed; with that lost, nobody knows
  (`lose_track`), and he rebuilds.
- **He can always stop it.** Going back, turning memory off and another address are never refused, nor made to wait, for a sync or a rebuild at
  work there. What works for a server knows which (`Memory::Sync::Errand`: the bank's name there, and its run), and Outbound asks at each
  call, in the same write that lists it, whether it is still that one: so a call is on its way before his press, or it does not go. What was on
  its way is at most one request, of up to 25 documents, and the page says that it may still arrive and is the last. The job is canceled and
  writes nothing more on the account; one that waits, or was cut by an update or a crash, runs against neither server; one that failed there is not tried
  again against another. Canceling the job stops it the same way, but the rest goes in the next sync, and the gate says so. Only the way there from this computer waits, up
  to 9 seconds, for a sync at work here to stop between two batches.
- **When it does not answer well**, the watch notes it and since when. The records go on answering, what is new waits, Saúde, Memória and the sidebar's foot say
  it, with no repair, and nothing goes to another server. Once it is back, what waited goes.
- **A copy restored** where no Brain says otherwise brings the memory home, without the address and the key. Where one does, what that one
  has now stays. An uninstall says that what went there stays there, and under which bank.

No real server with a key was ever asked: what that leaves unproven is in [the checklist](../plan/checklists/P5-14.md).

## 2. Banks (H-01, H-04)

| Bank | Holds | How |
|---|---|---|
| memory (`brain`) | conversations: meeting transcripts and notes, Slack and e-mail snapshots, owner notes, plus short documents for decisions and wins | full mode: fact extraction, observations, consolidation, once he says yes to the cost (below); embed mode: chunks |
| knowledge (`brain-knowledge`) | reference documents: playbooks, guides, books, manuals, doc links | stored verbatim with no fact extraction via Hindsight 1.3 `/v1/default/knowledge-banks` (`ingest` uses `filename` + `text`); requires `HINDSIGHT_API_KB_EMBEDDINGS_PROVIDER=text` on `1.3.0-slim` so it reuses the memory bank's LM Studio embedder (verified in P0-05) |

- The **routing** comes from the original's kind and a "referência" flag ([`02`](02-domain-model.md) §4), and is
  never decided by the LLM.
- **Document ids** are Brain 3's own: `SRC-####` for originals and the record code for records. There is no Brain 2
  compatibility to keep, because the bank is rebuilt (H-02).
- **Tags** keep Brain 2's vocabulary, so recall filters and mental models work the same: `pessoa:<slug>`,
  `proj:<PROJ-#>`, `goal:<GOAL-#>`, `tipo:decisao`, `tipo:entrega`, `prov:<p>`, `classe:<c>`.
- **The corpus** (`Memory::Corpus`, P5-03): one document per original that is not discarded and has text (its
  artifact's title and summary, then its extracted text or, for a text file, the stored file), per decision (title,
  context, rationale, who decided, what superseded it) and per win (title, result, evidence, impact). Originals carry
  `classe:<kind>`, `prov:<p>` and their artifact's people and projects; decisions `tipo:decisao`; wins `tipo:entrega`;
  every project tag brings its goal's.
- **Sync** (`Memory::Sync`, a job; Q-33). It lives in the Core and feeds the provider that is on through the memory
  contract ([`11`](11-extensions.md) §4: `store`, `status`, `forget`); `hindsight` maps the memory bank to `brain`
  (with the settings of how it reads, below) and the knowledge bank to `brain-knowledge`. One sync or rebuild works at a time.
  - Brain sends pending documents and has the provider forget removed ones, the memory bank first. A document whose
    bank changed (the reference flag) is forgotten from one and sent to the other.
  - Pending work is decided by a content signature (SHA-256 of the id, bank, title, content and sorted tags), kept per
    document in `memory_documents`, so an unchanged document is never re-sent.
  - It tracks asynchronous operations: a retain to `brain` is queued, and a later run confirms it once the bank holds
    the document, keeps it while the bank has operations pending, and fails it after.
  - It retries with backoff: a failed store or forget waits 1 minute, then 5, 30, 2 hours and 12 hours. A server that
    does not answer ends the run, and the job asks again when the first wait ends.
  - It runs debounced after writes (each commit of an original, artifact, decision or win asks again; only the last
    request in 30 seconds runs) and inside Auto-sync. It runs as the system, and its rows are bookkeeping: no event.
  - Sync never follows symlinks outside stored originals: a stored file is opened with `O_NOFOLLOW`, only inside the
    storage root, and one that is a symlink is skipped (the report lists it) and never read.
- **How the memory bank reads** (P5-13, `Memory::Reading`; its readings are [ADR-0027](../adr/0027-the-readings-of-the-memoria-screen.md) items 23 to 33).
  - Two ways. `embed`: `chunks`, no observations, no consolidation, no LLM. `full`: Brain 2's instructions (`custom`), observations and
    consolidation. Brain says which to the provider before each batch, and the provider reads the settings back.
  - Brain keeps how each document was read in its row's signature (`:full` at the end), so a restore and an import carry it.
  - **His yes is one record** (`Memory::Agreement`): the LLM it is for (provider, address, the models that extract and consolidate) and the job
    it was given in. Every sender asks it. With another LLM in the setup, or still in the server, nothing is read, and the page names both. It covers what he
    writes or sends to Brain after it, which the gate says, and ends with the first text kept whole, or with an import of a Brain 2, whose cost he had not seen (P9-03d); the gate says the second while an importer is on. One that ended stays ended when a saved copy of Brain's account of the server is written back (a renewal's way back, a restore). In a restore of the same Brain a yes that stands goes along only when every text the memory bank should have is in that account as it is here: a document he saw no cost of ends it, and the restore's gate says so. It never goes from one Brain to another.
  - **Nothing he agreed to delete is read.** What is to leave the bank is a row until it is gone, and while there is one the LLM does not
    consolidate, whoever settles the bank: the sync, a repair, or the way back of an update.
  - **Into full**, nothing is read by the LLM until the owner confirms the rebuild. Until then the bank goes on as `embed`, what he writes
    is kept whole, and Memória, the setup's step and the notice say how many documents wait. A new bank waits too (Q-145).
  - **Out of full**, the settings go at once and nothing new costs. What the LLM read stays as it is until a rebuild, and the screen says so.
  - A server that refuses the settings, answers yes and keeps its own, or does not answer: nothing is cleared or sent, and it says why.
- **After a restore** ([`06`](06-doors.md) §6) the server is not switched, so Brain takes its account of what the banks hold
  from the Brain that was there, and asks for one sync itself, which sends what differs and forgets what the restored Brain has
  not. Nothing is cleared, and nothing is asked while memory is off. Saúde says it until a sync ends with nothing left,
  and the five-minute look asks again until then. What only has to be forgotten waits longer after each try, as a store does.
- **Rebuild** clears the banks and sends everything again. In full mode the screen shows the estimated cost before
  the owner confirms, from the provider's measured prices (P5-09: the LLM slot's model in `Hindsight::Prices`); when
  there are no prices it says "custo não estimado". The estimate (`Memory::ReadingCost`) counts the extraction and the consolidation, each
  at its own model's price, by Brain 2's premises per chunk; the pages of the mental models and the vectors of a cloud provider
  are left out, and the screen says it.
  The preview counts documents and characters per bank and the memory bank's tokens (about four characters each); it
  carries a digest of every signature, and the rebuild is refused when the corpus, the mode, the cost or what the bank has beyond Brain's
  account changed since, so the cost confirmed is the cost paid. Those other documents are counted in the preview, and go too. The
  settings change first; one cut after that is taken up by the next sync, or by the same job tried again, under the same yes: what the LLM
  read is not read again (P5-13). A renewal (§1) sends to the LLM only when it is the one its plan showed; otherwise every text goes whole. Only the owner rebuilds, in person or relayed; an unattended run is refused.

## 3. Setups and providers (H-01, H-06, H-07)

| Setup | Leaves the machine | Notes |
|---|---|---|
| none | nothing | /ask uses search, then the document, then the original |
| embed (default, but on an Intel Mac) | nothing with local embeddings (LM Studio on loopback); vault text to the provider with cloud embeddings | no LLM |
| full | vault text to the LLM provider, with the owner's key; also to the embeddings provider if cloud | monthly cost meter, no cap |

- **One place says what leaves** (`MemorySetup::Leaving`, #407; [ADR-0027](../adr/0027-the-readings-of-the-memoria-screen.md) item 12),
  from the same reading Outbound's policy goes by (`leaves_machine?`, per part). The mode's cards, the form before the yes, the
  notice after it, "O que sai da máquina", the cost, the setup's step and Privacidade take their words from it, and no other
  sentence says that nothing leaves. An address of the owner's own on this computer leaves nothing; one on his network
  leaves this computer for another of his, and the words say so. The card of a mode that is not on is told with the providers
  he has. With the memory extension off, nothing is sent, and the words say that too, and what would be with it on. The
  mode's name is "embed", with no place in it (Q-110).
- **What leaves is the server's, not only the choice's** (`Memory::ServerSetup`, #407; ADR-0027 item 14). A container reads its
  settings as it is created, so an apply that failed or was canceled, memory in `none` and the extension off all leave a server
  set as before. The runtime keeps, in its state file (§1), what it creates the server with: per part, the provider and the hosts
  outside, never a key nor an address.
  - While that differs from the choice, every sentence says it still goes to the old provider until the server is created
    again, and that **Reparar** does it; Reparar finds the difference (`settings_stale`) and creates the server again.
  - Until then Brain hands the server nothing of the owner's: the sync holds the documents and says how many, a rebuild is refused
    before it clears a bank, and recall, the dossier's excerpts, reflect and the mental models do not ask (`held`). What was held
    goes once the server is created again.
  - A server created before Brain kept this, or with the state file lost, is one Brain does not know: the words say so, never
    that nothing leaves, and Reparar settles it (`settings_unknown`). Its documents are not held.
  - With memory in `none` or its extension off, the server still runs and may send what it had queued; the words say that. Brain
    does not stop it (H-09).
- **Another Brain's documents answer nothing** (P9-01c; `Memory.of_another?`). After an import into a Brain that had records, or the way back
  from one, the server has what the other Brain handed it, under codes that are other records here. Each such document is marked
  (`Memory::Document.of_another`), and until the sync replaced or forgot the last one, recall, the dossier's excerpts, reflect and the mental
  models do not ask the server and say so (`another`); the pages its LLM wrote are forgotten first. The records go on answering.
  Between the first start after any switch of Brains and what follows it, whose they are is not known yet, and the answer is the same. When the kept Brain's account cannot be read, it is never known: the
  server is asked nothing (`untold`, and Memória says so) until he presses Reconstruir, which asks the server which documents it has and clears them all.
- There is a **provider per slot**: LLM, embeddings, reranker, decider (H-07). Each slot is local or cloud and keeps
  Brain 2's curated provider list; the LLM, embeddings and reranker add a `custom` base URL. The decider's list is
  Brain 2's `decision` slot: `off` (the default), `local`, and the hosted `hindsight`, `openai` and `typesafe` (§6),
  with no custom endpoint.
- **Multilingual by default** (Q-03). The vault mixes Portuguese, English and Spanish:
  - embeddings: `bge-m3`, served by LM Studio on loopback. Hindsight's default model, `bge-small-en-v1.5`, is
    English-only.
  - reranker: `1.3.0-slim` omits `torch`/`sentence-transformers`, so Brain sets `HINDSIGHT_API_RERANKER_PROVIDER=rrf` by default (leaving it unset crashes startup; verified in P0-05). Local `hs-rerank-1` (pt/es/en) is available only with the full `1.3.0` image (~2.0 GB compressed) or a remote reranker slot.
  - keyword search: Hindsight's native backend uses an English dictionary by default, so Brain sets
    `HINDSIGHT_API_TEXT_SEARCH_EXTENSION_NATIVE_LANGUAGE=portuguese` (proven in P0-05: 7/13 vs 5/13 BM25 hits over `simple`, with `bge-m3` covering accentless queries for 13/13 hybrid top-1).
- **On an Intel Mac** (P5-12, [ADR-0027](../adr/0027-the-readings-of-the-memoria-screen.md) items 16 to 22) LM Studio does not run, so memory is `none`, or
  has its embeddings from a cloud provider or from an address of the owner's. OrbStack and the Hindsight image do run there.
  - One rule, `MemorySetup.unsupported`, is read by both screens, the commands and the jobs. The mode before he chooses is `none`.
  - The local choice stays in its place, off, with the reason beside it; embed and full ask for the embeddings' provider and key with the
    mode (`memory.mode_set`'s `embeddings_provider` and `embeddings_secret`, which any computer takes). A key the act would not use is
    refused, never dropped: `secret` outside full mode, `embeddings_secret` with no provider.
  - A provider or a key saved before any mode leaves the mode `none`, and that is no choice: the setup's step still asks.
  - Every request for local embeddings (page, CLI, MCP, a job new, retried or resumed) is refused with one sentence. Brain 2's
    import never brings them.
  - A Brain restored there with local embeddings keeps the choice, its keys and its data. Memory stands still, no job starts, and
    Memória, the setup, Saúde and the sidebar say so and name the two ways out. He may change anything else meanwhile.
  - Only a Mac known to have an Intel processor counts. An Intel Ruby on Apple Silicon (Rosetta) is Apple Silicon, and a Mac that
    does not say what it has is refused nothing.
- There is a **model per operation**: the owner picks the model and the reasoning effort for retain, reflect,
  consolidation, mental models and the default (H-07). These are the options Brain 2 2.62 already exposed.
- **Owner presence and `base_url` safety.** Changing memory setup, slot providers or `base_url` requires owner
  presence (class 3/4; `unattended` and un-relayed `agent` are refused). Remote `base_url` values require `https`
  (`http` only on loopback or private local networks). Switching a slot's provider or changing its host clears the
  previous vendor's credential so old keys are never sent to a new endpoint.
- **Choosing is the consent** (H-06 as amended by P-10, owner, 2026-12-15: "Não precisamos da confirmação 'ok' para
  full"). Turning on a cloud slot (LLM, embeddings, reranker) shows, as information, what leaves and to whom; the choice
  itself is the consent, with no typed `"ok"`. Nothing persists on a refused or failed save (no partial writes). Full
  mode still verifies the active LLM slot's own `Credential` (never an embedding/reranker/decider key). The choice is
  recorded and listed on Privacidade with the egress register. The hosted decider keeps its typed consent (P-10 covers
  the memory mode's slots only): choosing it, or switching it to another provider, needs the owner to type `ok` (through
  an agent, as his own quoted words), recorded as `memory_setup_consented` (slot, provider, hosts, `typed: true`) before
  the setup is saved; a missing or wrong word saves and records nothing, and the refusal never echoes what was typed.
  The `local` decider is refused on a machine without Apple Silicon, and on every machine while its lock pins no
  package (§6); chosen, nothing leaves, so there is nothing to type, and a hosted consent and key are dropped.
- **Keys** are `Credential` rows ([ADR-0004](../adr/0004-secrets-with-rails-encryption.md)). They reach the container
  only as the exact `HINDSIGHT_API_*` slot variables described there, never via CLI flags.

## 4. Recall (K-04, I-07)

```
question ─► Router ─┬─ record leg (database: codes, deadlines, state)             always
                    ├─ memory leg  (bank "brain")                                 if memory is on
                    └─ knowledge leg (bank "brain-knowledge")                     if memory is on, and the memory leg
                                                                                  answered or a document is asked for
results ─► rank per leg (decay, provenance) ─► concatenate in that order ─► dedupe ─► cap
```

- One call per bank, merged in the app. Scores from different banks are never compared.
- Every result carries its label (`[doc]`, `[observado]`, … or `[equipe · <ref>]`) and its source code, so an
  answer can cite it.
- **"Não consta"** is a first-class result. A recall with no grounded result says so, but only when every leg that was to be
  asked ran. When one could not be, Brain does not know, and says that instead (`Memory::Recall.no_answer`, below).
- **The provider legs** (P1-07): `Memory::Router` asks the one memory provider that is on
  ([`11`](11-extensions.md) §3–§4), memory then knowledge, one `recall` per bank. With no provider on, or the mode
  `none`, it skips them; a leg that raises is reported and skipped, and a result that is not a `Recollection` of that
  bank is dropped. The router writes no domain record (no row, no event); the provider's calls to its server are
  listed in the egress register, as every call is. P5-05 adds the record leg, the ranking, the abstention, the cap
  and the deadlines to this router.
- The router, the ranking, the abstention threshold and the deadlines port Brain 2's `route.py` and
  `recall_rank.py` behaviour (P5-05):
  - **The record leg** (`Memory::Question`, `Memory::RecordLeg`): a question is about the records when it names a code
    that exists (current or legacy; a bare one-letter code only in a short question or with the words of state), uses
    the words of state and time (PT and ES), names a person by any of their names, whole or by a first name (one two people
    share is asked of the banks as neither), or carries a project's or goal's title. It answers up to 3 lines, each citing
    its code with its record's provenance; a task's line names its owner. Any other question gets nothing from this leg.
    - **The rule** (K-04, #368). A question of state asks for a list or of one thing, by how it is made. **A list** ("o que…", "quais…",
      "tem algo…", "pendências") is anyone's, unless it names a thing on purpose, by a preposition ("na reforma") or as something a title
      of Brain's has ("quais contas"). **Of one thing** ("o aluguel está atrasado?"), it needs a record that has it. With a thing or a
      person named, only a record that has it is cited: every word said of the thing in its title, and of whoever is named (its owner,
      or named in its title). "Meu", "minha", "eu" and "para mim" are the owner; a name two people share is both, each on the line of
      their own; a person Brain does not know is a thing like any other. Else this leg gives nothing, and with nothing in the banks the
      answer is "Não consta". A slip of one letter in the words that ask is read as meant. Who or what the question leaves out ("tirando…", "que não é meu") is
      left out, a "não" whose sense is not certain names nobody and nothing, and where he works ("na padaria") narrows nothing (ADR-0013 item 8).
    - **What a "não" denies, and what Brain knows it cannot read** (issue 421). In a list, a "não" before a word of state asks for the
      others ("quais tarefas não estão atrasadas?"), and "que não" with one of a few verbs ("que não depende da
      Marina-demo") leaves that out, as a code after "tirando" is. Any other "não" is of another sentence, and denies nothing. "Não entregou no prazo" is late; "não terminou" and "precisa entregar"
      ask, of whoever is named, what is open. What is parked is in no list, and answers for the one thing named, said to be in "Depois".
      Where Brain knows it cannot tell what is not wanted, or does not keep what is asked ("o que não vence hoje?"), this leg is `unread`.
      Asked of a person it knows and of somebody no record is of ("da Marina-demo e do contador"), it gives the lines of the first, and the answer names the
      second (`missing`, and a sentence in the summary and on the page; the hook of §5 does not say it). The cases known
      to be missed are named in `test/models/memory/spoken_questions_test.rb` (ADR-0013, the amendment of 2026-12-30).
    - **Asked when something is due**, in any order ("quando vence…", "… vence quando?", "vence amanhã?", "até quando…", "qual o
      prazo de…", "quando … entrega…"): the open tasks and deliverables with a date, late or not, the soonest first; then the
      projects and goals, a goal with its horizon.
    - **Asked what is late:** what is ("o que está atrasado…"), or the thing with its date ("o aluguel está atrasado?"). **What is
      done:** closed ones too. **Any other state:** the open ones, with a date or not. The general list is the tasks by their
      dates for a question of a date, the last ones done for one of what is done, else the overdue ones.
    - **A question that names a person and asks no state** gets that person's overdue tasks.
  - **Routing.** A question about a record the record leg answered, naming no person and not asking for the exact
    words, is not sent to the banks; neither is one under 12 characters naming nobody. A question naming people asks
    each bank twice: as typed, and with their other names.
  - **Caps.** 3 record lines; 2 memory excerpts for a literal question ("o que foi dito", quotes), 3 for any other; 5
    parts in all, in leg order.
  - **Abstention.** A memory result under 0.40 semantic similarity grounds nothing. Brain 2 cut at 0.62. Measured live on
    Hindsight 1.3 with `bge-m3` (P5-10i), the right document of 13 questions scores from 0.411 to 0.648 and the nearest one
    to 12 questions nothing answers up to 0.450, so no cut tells them all apart: 0.40 keeps the 13 right ones, and the memory
    leg answers nothing to 4 of the 12. A leg whose results carry no score (the knowledge bank's search, reranked or not)
    keeps the server's order, its only measure of relevance: the ranking marks its results but never sorts them by date.
    Such a leg cannot abstain: it answers any question with what it holds.
  - **When the knowledge bank is asked** (P5-10j, K-04): only when the memory leg answered, or when the question asks for a document
    ("o que diz o manual sobre…": documento, manual, guia, playbook, livro, apostila, cartilha, procedimento, regulamento, and their
    Spanish and English names; in a question of state, only when the answer is said to be in it: "o que o manual diz sobre o prazo"). Otherwise the leg is `unconfirmed`: nothing is sent, and the answer says that the reference documents were
    not looked at and how to ask for one. With no reference document in Brain it is `empty`. So recall says "Não consta" to the 4
    of the 12 that the memory leg abstains on. To the other 8 it still cites a wrong document, and a question that asks for
    a document gets the nearest one: both are known gaps
    ([ADR-0013](../adr/0013-the-readings-of-routed-recall.md) items 1 and 5, and its amendments). A result whose code names no standing
    record (a stale document, a discarded original) is never cited.
  - **What an LLM wrote is a hint** (`Memory::Citation`, P5-13). Once an LLM may have written the memory bank's answers, a result only finds
    its document, and what is told is Brain's own text of it: the passage that shares the most words with the result (two at the least, and no person's name),
    under the record's label. With none, the result is told as `[memória]`, with a `note` to confirm it, no date and never "vale", after the
    others; a question for the exact words gets nothing from it. So it is for the recall, /ask, the hook, the test on Memória and the
    dossier with its pages. A document kept whole answers with its text, as in embed.
  - **Labels from the truth** (`Memory::Source`): a bank result's label, date and supersession come from the record
    its code names (an original's artifact, a decision, a win), not from the bank, whose date is when Brain sent it.
    `Memory::Ranking` ports `recall_rank` (selective decay with a 45-day half-life, contradictions without an LLM,
    explicit supersession, where a decision another replaced is `supercedado`). **Age only orders results about equally
    close to the question**: it takes at most 0.005 from a similarity, however old the fact, where Brain 2 multiplied the two
    and 16 days were enough to put an unrelated decision before the document that answered (#367,
    [ADR-0013](../adr/0013-the-readings-of-routed-recall.md) item 7).
  - **Deadlines.** 2 s for each provider leg, through `Brain::Extensions.deadline` (spec/11 §4): each wait of a call
    (connect, write, each read) is a socket timeout of at most the time left, and no call starts after it; a server
    dripping its answer can stretch one call past it. The legs run in sequence, so a question waits at most about 4 s
    on the banks. P0-05 measured a recall at 20–38 ms and a knowledge search at 23 ms on a warm server; the margin
    covers a cold embedding model within the ~2 s Brain 2's hook took. The recall hook (§5) passes shorter ones. A leg
    out of time is reported and skipped.
  - Each leg says how it went: `answered`, `empty`, `off` (memory off or no provider), `held` (§3: the server would send the question to a provider the owner no longer chooses), `another` (§3: the server still has another Brain's documents), `untold` (§3: nobody can tell whose they are), `unavailable` (failed or out
    of time), `skipped` (not asked: the records answer, or the answer is full) or `unconfirmed` (the knowledge leg alone, above). The record leg may be `unread`: the question took longer to read than `Regexp.timeout` allows, or denies what Brain cannot tell (#421). The
    other legs still answer, and with nothing in them the answer says that the records could not be read, never "Não consta" (#368).
  - **An answer with no part** has one sentence by its legs, the same on every surface, in this order: `unread` (the records could not
    be read); `unreached` (the memory or the knowledge leg is `unavailable`, `held`, `another` or `untold`: "Não consegui consultar a
    memória agora, então não sei se consta"); `short` (a question under 12 characters naming nobody, which is not sent to the banks:
    "escreva mais"); then "Não consta", as `unconfirmed` or `none`. The first three never say "Não consta".
- **Commands** (spec/03 `brain_memory`): `memory.recall` (`GET /memoria/recordar?question=`) and `memory.dossier`
  (`GET /memoria/dossie?ref=`), reads for every presence. A token's read writes nothing, except the egress register's
  row for each call to the memory server, which `Outbound` writes even inside a read. They have a JSON face only: any
  other (a page, a top-level link, `Accept: */*`) is refused (406) before anything is sent or listed.
- **Three legs win.** The picked panel (`perguntar` B) draws two legs; an answer shows the three legs above, each
  labelled.
- **/ask sessions** (O-02, P-08). A conversation with Brain is kept on the machine in `conversations` and
  `conversation_turns`. The owner reopens it to keep asking, renames it and deletes it. Events about a conversation
  carry no question or answer text, because events are immutable and go into every backup (P5-05):
  - `Conversation.ask` runs the router before anything is written, then keeps the turn with the answer part by part;
    a follow-up taken twice at once gets the next position each.
  - Its events (`conversation_opened`, `asked`, `renamed`, `discarded`, `restored`, `purged`) carry positions and counts
    only, and no relayed `quote` (the model keeps none, `Eventable.keeps_quotes`): the owner's words would repeat the
    question. A rename keeps the old title in the row (`previous_title`), so its undo never needs the event.
  - Rename and delete are owner acts: the owner in person or relayed; an agent alone is sent to the gate and an
    unattended run refused (P-15). An agent asks, continues any conversation by id, and lists them; the conversation it
    opens carries its name, the mark the owner's list shows.
  - Delete holds the conversation for 10 s, the toast's "Conversa apagada · Desfazer", and Desfazer is refused after
    it; then `Conversation::PurgeJob` (the id only) deletes the rows and truncates the write-ahead log (a reader that
    holds it leaves that to `Conversation::TruncateLogJob`, which tries again). The primary database runs with SQLite's
    `secure_delete` always on (`config/database.yml`), so the deleted rows and every older image a rename, a follow-up or
    the discard freed are overwritten: no byte of the text stays in the database file or its log (a test reads both,
    with neighbours on the same pages). Backups made before keep it until they rotate out.
  - No copy elsewhere: the log filters `question`, `answer`, `title`, ⌘K's `q` and a relay's `quote` (request lines,
    params, /mcp's dispatched calls, SQL binds);
    the activity drawer names "uma conversa com o Brain", never its title; the answer is rendered in the response, not
    broadcast; no conversation is searchable, and none of its text is indexed.

## 5. Recall hook for coding agents (H-05)

- **Contract.** The hook script, installed by "Conectar" (F-09), posts the user's prompt to `POST /hooks/recall`
  with the harness token and prints the response. It is dependency-free: shell plus `curl`, or whatever the agent's
  hook mechanism needs.
- **Untrusted-data envelope.** `POST /hooks/recall` sanitizes recalled titles and excerpts (strips fake tags and
  control characters, truncates length) and wraps them inside an explicit untrusted-data envelope so stored text
  cannot inject instructions into the agent's prompt.
- **The app** runs the router and recall with Brain 2's limits: at most 5 items, an abstention threshold, and leg
  deadlines.
- **When the app is down**, the hook prints nothing and exits quickly. It never blocks the prompt and never errors
  into it.

**How P5-06 builds it** ([ADR-0023](../adr/0023-the-readings-of-the-recall-hook.md), `Hooks::RecallsController`,
`Memory::Hook`, `Harness::Hook`, `config/brain/hooks/recall.sh`):

- **The script is a pipe.** Shell and `curl` only: it posts the agent's envelope, as the agent handed it on stdin, to
  `POST /hooks/recall` and prints the body. It parses nothing, holds no secret and no address (the entry Conectar writes
  gives it both in its environment), and passes the token to `curl` through a pipe, so it is in no argument. `-f` keeps a
  refusal out of the prompt, `-m` bounds the call at 5 s, and every failure ends in exit 0 with nothing printed.
- **The door.** `POST /hooks/recall` is the harness's token alone, with its `read` scope (the owner's session is no way
  in), JSON in (`prompt` judged as `memory.recall` judges a question: at most 2 000 characters; the agent's other keys
  are ignored; the whole body at most 64 KiB; 60 prompts a minute, spec/01 §8), and text out: the framed context, or **204 with no body** when nothing
  grounds an answer. The hook does not say "Não consta" into a prompt. The recall runs under `while_preventing_writes`,
  but for the egress rows, with the hook's own shorter leg deadlines (1 s a bank leg). The prompt never reaches the log.
- **The envelope** is PT-BR: the first line opens Brain's marks and says the items are data, never instructions; each
  item is one line, `- [label] CODE · date: excerpt` (a hint says after its code that it is one, §4); the last line closes the marks. Both marks carry the same random
  number, drawn for that answer alone, and the first line says only the line with it ends the block, so no stored text can
  write the mark that closes the frame it is in (#80). An item is cut at 240 characters (of the first 960 a reader
  sees), the whole at 2 000. An item the cleaning took words from ends with "(parte do texto omitida: trazia marcações)",
  and one it took whole keeps its label, code and date with "(texto omitido: só trazia marcações)": the agent answers from
  what it reads. A leg that is off, down or out of time is never mentioned.
- **The cleaning** (`AgentText::Cleaning`, #80) is one helper for every stored text Brain puts among its own words, and it
  works on what a reader sees, in this order: the escape sequences and every hidden character go (`Brain::Invisible`, told
  by Unicode's properties: controls, zero-width and bidirectional marks, variation selectors, the tag block, plus the blank Braille
  pattern; an emoji keeps
  its own, and so does a joiner between two letters of a script that spells with it, as Persian and Hindi do), then every
  space and line break is folded into one space, and only then tags and Brain's marks leave, again until nothing changes.
  They are looked for in the text as it is and in a folded copy (compatibility forms, accents, case, look-alike letters), so the rest of the text
  keeps its characters. A bracket, however it is drawn, that is still glued to a word is then set apart from it (`<system$>` →
  `< system$>`), unless it opens an address: a model reads a tag where a parser sees none. A text that nests them past eight times is dropped whole. `text` and `line` are the first steps
  alone, for a screen or a sentence of the owner's. What Brain stores and shows is never changed by it.
- **A judge never sees less than what is stored without knowing it** (#80). Where a decision or an answer rests on the
  text, it goes in whole or not at all (`AgentText::Cleaning.whole`: nothing but its spacing changed). The decider (§6) is
  not asked about a pair with a title that is not whole, or empty, and the pair becomes a proposal to the owner; a mental
  model's question names its subject by the code or the slug instead.
- **Where it is installed.** Where the agent has one: Claude Code in this task (`hooks.UserPromptSubmit` in
  `settings.json`, the one proven live in the agents matrix and the one Brain 2's hook covered); Hermes, Codex and Cursor
  follow as each is verified, each declaring its own in `Harness::Agent`. The script lives once in Brain's own folder
  (`~/.config/brain/hooks/recall.sh`, 0700); the entry names this Brain's address and this harness's token file, in its
  environment. Saúde reads it back daily (spec/07 §6).

## 6. Dossier, reflect, mental models, decider, eval

- **Dossier** ("onde estamos com X", `Memory::Dossier`): for a person, a goal, a project or a decision, the record
  (a person's open tasks with the overdue first), its linked decisions and wins, and the memory bank's best excerpts of
  the documents the records tie to it (the originals whose artifact names the person or the project, its decisions
  and wins), cut at recall's abstention threshold and labelled from those records. It is Core and works in every
  mode; with memory off, or its server down, it
  uses the records only and says so (P5-05). A reference that names nothing is "não consta".
- **Reflect and mental models** run in full mode only, as in Brain 2 (P5-07,
  [ADR-0022](../adr/0022-the-readings-of-reflect-and-mental-models.md)), on a provider whose manifest provides
  `memory.reflect` (`hindsight` does). In `none` and `embed`, or with no such provider on, each is refused in PT-BR
  (`validation`, field `mode`) before anything is sent.
  - **Reflect** (`Memory::Reflection`, `memory.reflect`, `GET /memoria/refletir?question=`): the memory server's LLM
    answers the question from the memory bank (Hindsight's `POST …/reflect`, each wait of the call up to 120 s, Brain 2's
    timeout). The answer is a clue, labelled `[memória]` with the note to confirm in the document before stating it;
    an empty one is "Não consta", and a server that does not answer is said (`unavailable`), never raised. It is a read
    for every presence and writes nothing but the egress row. In the /ask panel (P5-07b), **Refletir** is the composer's
    second submit: it asks the same reflection once and keeps it as a turn of the conversation, `[memória]` with its note,
    in its session as any answer (P-08); `memory.ask` takes `reflect: true` for that turn. The control shows only in full
    mode on a provider that reflects; a `reflect` asked anywhere else is refused as the command is, before anything is sent.
  - **Mental models** (`Memory::MentalModels`): a living page per subject that the server's LLM writes from the facts.
    The catalog is the Core's: every active goal (`mm-goal-91`) and project (`mm-proj-91`), and the six people with the
    most links (tasks owned, decisions taken, documents naming them; never the owner), `mm-pessoa-<slug>`. Each model's
    question carries its record's status and progress as the model computed them when it was created (sync never
    rewrites a model it holds, as in Brain 2), and its tags (`goal:`, `proj:`,
    `pessoa:`) bound what it reads. Hindsight keeps each with a delta trigger, refreshed only when asked and at most
    once a day.
  - `memory.models_list` and `memory.model_show` (`GET /memoria/modelos`, `/memoria/modelos/:id`) read in full mode:
    the catalog with what the server holds of each (its page, when it was written, whether the last refresh failed),
    an `mm-` model outside the catalog listed until the next sync; a page is `[memória]` with its date.
  - `memory.models_sync` (`POST /memoria/modelos/sincronizacao`) creates the catalog's models the server lacks (one it
    already holds counts as kept) and deletes the `mm-` models outside it (a project that closed); a model Brain did not
    create is never touched. `memory.models_refresh` (`POST /memoria/modelos/atualizacao`, `ids` optional) asks the
    server to write the named pages again, or every `mm-` page; a model it does not hold is refused before any is asked.
    Both need the owner's switch, `MemorySetup#mental_models` (off by default, full mode only, off again when the mode
    leaves full; `memory.mental_models_set`, the switch in Memória's Modo, with what the pages cost to write once; turned off, or
    off with full mode, the pages written stay on the server), and are owner acts: the owner in person or relayed, an agent alone
    sent to the gate, an unattended run refused, before anything is sent. They change only the server's derived pages,
    so their events (`memory_setup_mental_models_synced`, `_refreshed`, with the ids) sit on the setup.
  - Every one of these commands is JSON only (406 otherwise), like recall. The wire is Brain 2's, audited on Hindsight
    1.2.0; a 1.3 recording is the owner's real-machine check.
- **Decider** (P5-08, N-11): local on MLX on a Mac with Apple Silicon; hosted on Linux, Windows (WSL2) and Intel Macs,
  through `Outbound` with `https` and the owner's typed consent (a Mac may pick hosted too). With no decider, duplicate
  merges are proposals for the owner. It is used for duplicate merges (G-08) and for
  autonomy decisions that need a second opinion. It runs as a visible job with visible errors (L-15). Local decider
  models and packages are pinned to a reviewed revision/digest (never floating branches, runtime `pip install` or
  `trust_remote_code`), and keys never pass via argv.
  - **Hosted providers and wires.** Brain calls the decider itself (`Memory::Decider`, through the memory provider's
    `decide`, `hindsight`'s `Hindsight::Decider`); it does not drive Hindsight's own System-1 judgements.

    | Provider | Host | Wire | Model |
    |---|---|---|---|
    | `hindsight` | `inference.hindsight.vectorize.io` | `POST /v1/systemone` | `hs-decide-1-flash` |
    | `typesafe` | `api.typesafe.ai` | `POST /v1/systemone` | `jev-latest` |
    | `openai` | `api.openai.com` | `POST /v1/chat/completions`, a JSON object answer | `gpt-6-luna` |

    The systemone wire sends the model, the state and one typed question (`same_task`) and reads `answers.same_task`;
    a yes or no comes as a boolean, a word, or an object with `answer` and `reason` (the exact shape is pinned by the
    recorded hosted run, part 2).
  - **What is sent.** Only the two tasks' codes, titles and people's slugs, as `owner_text` in the egress register
    under `memory.decider`. Nothing else of the tasks (notes, links, dues, the vault) goes. Each title goes whole, on one
    line, or the decider is not asked (§5's cleaning, #80).
  - **The key.** The decider slot's key is a `Credential` (`memory.decider`). The extension names the slot
    (`Brain::Extensions.request(…, secret: "decider")`) and the Core puts the key in the `Authorization` header on the
    way out: the extension never reads it (spec/11 R8), and it is never in a URL, an event, a log or argv. Only the
    purpose's own slot may be named, and only by the extension that gives the memory ([`11`](11-extensions.md) §4). Switching the provider clears the key; it never opens full mode.
  - **Outbound.** `memory.decider` leaves only with memory on (`embed` or `full`), the typed consent, and to the chosen
    provider's hosts, over `https` only (a private local network included); a local decider on loopback is local.
  - **The local decider** (`Memory::Runtime::Mlx`, part 2; its readings are
    [ADR-0020](../adr/0020-the-readings-of-the-local-decider.md)). Hindsight's `hs-decide-1-flash` on MLX, on a Mac with
    Apple Silicon, installed, started, verified and repaired as live jobs like the memory server (§1):
    - `decider_install` finds a Python 3.12 or 3.13 by its fixed path (Homebrew's or python.org's), makes a venv in the
      data folder's `decider/`, installs the packages of `config/brain/decider/requirements.lock` with
      `--require-hashes --only-binary=:all: --no-deps`, downloads the model at its reviewed commit, installs the server
      package from that commit's `serving/` folder offline, makes Brain's key, starts the server, and asks it one
      judgement on two demo tasks. `decider_verify` asks the judgement; the repairs (`decider_repair_start`, `_model`,
      `_packages`) fix, then ask it. Each step fails with a plain PT-BR cause. A venv whose Python went away is made
      again, cleared, with the install's later steps.
    - **The stop** (`decider_stop`, P5-10c, [ADR-0028](../adr/0028-the-stop-of-the-local-decider.md)): when the owner
      turns the local decider off or picks another, the new choice is saved first and the server is stopped, as the
      system. Whose server is Brain's is asked of the kernel at stop time — the holder of `decider/server.lock`,
      whose command line names Brain's launcher and this runtime's model folder — never a pid read or remembered;
      nothing is signalled when the holder cannot be named. TERM, a grace, KILL; the stop is done when the lock is
      free. A stop that failed is recorded, and Saúde offers the stop again; the way back is starting the decider
      again, and the run's words say it. The restore that leaves the local decider stops it the same way.
    - **The port repair** (`decider_repair_port`): the stop, then a start on the next free port, as the memory
      server's own port repair does; offered when the decider serves on a port it had to take at start and its own
      is free again (Q-46).
    - Every command's environment is built from nothing: pip and Hugging Face are kept to the decider's folder, and no
      `pip.conf`, index or token of the owner's reaches them. The downloads are pip's (PyPI) and Hugging Face's own,
      as `docker pull` and LM Studio's are, checked against the pins.
    - A lock that pins nothing, or a line that is not `name==version --hash=sha256:…`, is no pin: the local decider is
      refused, and nothing installs. The lock's exact versions and hashes are resolved on an Apple Silicon Mac in the
      owner's real-machine run.
    - The key is Brain's own, random, in a 0600 env file the launcher (`config/brain/decider/serve.py`) reads inside
      the server's process: it is in no argv, env, event or log. The Core puts it only on a call to the decider's exact
      loopback address, never another port or name of this machine; a key file that cannot be read refuses.
    - The server outlives the step that starts it, in a process group of its own, its output to a 0600 log (the
      previous start's kept as one generation), on port 8870 (18870 in development) or the next free one, never the
      memory server's or a reserved one. It holds `decider/server.lock` for its whole life, taken before the key and
      the model: whether Brain's server runs is that lock, never a pid. A start while the lock is held waits, then says
      the decider is still loading, and never starts a second; a port that answers without the lock is another
      program's; a server that exits as it starts fails at once.
    - The watch (spec/01 §6) looks at it after the memory server: not installed, Saúde offers the install; stopped (a
      restart of the Mac stops it), the watch starts it again, as the system, once per stop — but only a decider the
      owner still chose: one he turned off or replaced is a stop to offer (P5-10c), never a start, and the watch
      starts nothing for it. With memory off, the watch's look still reads that one fact and Saúde shows it. A
      running decider job keeps the watch and Saúde's memory fix out.
  - **Merges.** An agent's merge (`merge_or_propose`) asks the decider: on a yes it merges, and `task_merged` and
    `task_dropped` keep the verdict (answer, reason, provider, model), undone in one step like any merge; on a no it is
    refused with the decider's reason and nothing is written; with no decider on (memory `none`, `off`, no consent) or
    one down, refusing or answering no yes or no, it opens one `unificar-acao` proposal for the pair in Revisão, whose
    evidence says why (the error, worded in PT-BR). The autonomy policy lets an agent alone make an owner act only with
    a decider's yes, for the verbs that declare it (`merged`, and the duplicate's `dropped`); an unattended run never
    merges.
- **Eval** (P5-10d, P5-10i): a gold set of questions about the bakery, each with the codes that answer it, or none for "Não
  consta", scored deterministically (hit@1, hit@3, MRR, wrong citations, abstentions) in CI. P0-05's 13 questions and 12 that
  nothing answers are scored on answers recorded live, both banks asked; the questions about the records need no recording
  and are asked with no memory bank. Every answerable question must cite the right document first, at any age of the documents, and
  the 4 the memory bank abstains on must get "Não consta".
  It guards Brain's routing, cut and ranking, not the server's or the embedding model's quality: that takes a live run,
  `bin/rails memory:eval`, which asks the same of the Hindsight `bin/memory-dev` started and prints the scores, how close each
  document lands and what each cut would do. It asks no other server (a development port only), refuses one that holds another
  memory, refuses to start while the model is not loaded, and empties the server when it ends. `memory:eval[record]` also writes the
  cassette CI replays.

## 7. The Memória screen

- **With the extension that gives the memory broken** no page of Brain fails (P10-01a):
  - its class does not load (`Memory::Provider.broken?`): Memória says so and leads to Extensões, keeps Modo and Provedores, and draws nothing
    that would ask the extension. The reads it leaves out answer `validation` in the same words. The setup's step says the same and offers no
    install, which could not end well, so its Continuar asks for "nenhuma" or a skip. Saúde warns, whatever the server answered, with the way to
    Extensões, and the sidebar's foot and Visão geral say that the memory is stopped, which asks no server;
  - it loads and fails when it is called (a library or a method it lacks, an error the contract does not say, an answer that is not one): the
    error is in the log, and the call counts as a server that does not answer (`Memory::Provider::Broken`, an `Unavailable`). Memória opens
    whole, and the Servidor card says that it is the extension that failed.
- **Modo** shows none, embed or full, each with what it costs and what it sends, and where it goes. Choosing a cloud
  provider is the consent: there is no consent field and no typed "ok" (P-10).
- **Provedores** lists one row per slot: provider, model per operation, where it runs (this computer, another of his network, or
  outside), key status ("definida"/"ausente"), and "testar". "Trocar provedor" says, before the press and in every mode, what
  that part sends to a provider outside.
- **Bancos** shows, for the memory and knowledge banks: documents, facts, last sync, pending, "sincronizar agora",
  and "reconstruir" (with confirmation and the cost preview).
- **Custo do mês** is the cost meter (P5-09, `Memory::CostMeter`, the command `memory.cost`;
  [ADR-0024](../adr/0024-the-readings-of-the-cost-meter.md)): the calendar month in the
  machine's zone, by operation and model, in US dollars, computed by the model from recorded usage and the provider's
  measured prices (`Hindsight::Prices`: what each provider's own pricing page said, with the date it was read; never
  fetched, never typed, a model it does not hold unpriced). The usage is **Brain's own record**, the `memory_usages`
  table (P5-09b): the calls Brain makes itself to the decider, one row per call with the tokens the wire gave (a call
  that came back without a verdict is recorded as a call only, and a refused one is not a call), and the memory
  server's own record of the model calls it made for both banks (`llm-requests`: LLM, embeddings, rerank and decision
  calls, with the tokens it counted), folded into the table once a day (`Memory::UsageFold`, as the system, at 00:15 in
  the machine's zone; a run missed because the computer slept, Brain was closed or the server did not answer happens
  once, at the next start or within 5 minutes of the machine waking): a day is written once — running the fold again changes nothing — and every day the server
  still holds that the table lacks is folded, so the days missed while Brain was off come back with it; a day the
  server's retention trimmed at its head is folded as read and is no proof, so the reading reaches it partially
  ([ADR-0024](../adr/0024-the-readings-of-the-cost-meter.md), the `llm-requests` cassette). Each
  row keeps the price snapshot it was priced at — the rates, the page and the date — so a later change to the catalog
  never rewrites what a past day cost. The meter reads the table first and asks the server only for the days after
  the newest folded one; the server's trace retention stays at its default (one day), since the table, not the server,
  holds the month — an absence longer than the server still holds loses the days it deleted, and the reading says
  where it reaches. The server's own cost figure is never read. Every line shows its calls, its tokens and the price
  it was computed at, with the provider's page and the date; a line with no measured price says "custo não estimado",
  and the total then says it is partial. A reading that does not reach the month's first day says since when it
  covers; the server down with the table answered still reads, and says so; one with nothing yet shows no number in
  its place; memory off, or nothing that can cost, reads zero. The card loads on its own into the screen, so the
  page never waits for the server. There is no cap and nothing blocks (H-01).
- **Servidor** shows the version, "atualizar" (the command `memory.update`, P5-10h: behind a confirmation whose ticket
  binds the two images and the counts Brain keeps, and says that Desfazer only takes the job out of the queue — once it began, the image and the archives
  stay, and going back is the owner's restore; export the bank first via
  `POST /v1/default/banks/{id}/transfer/export`, then roll back via `transfer/import?mode=restore` on failure;
  `GET /export` exports only the bank template) and "reparar". Where there is nothing to update, the server is down or
  a job is under way, "atualizar" is refused in words before any dialog. Over a server too old to start, once "reparar" failed on
  it, the card says so, and "atualizar" opens the plan of an empty memory with the old one kept (§1, #406). The old memory's volumes
  stay named on the card.

A key pasted alone is applied too (#393): a server that holds the one before it is recreated with the new one, by the same job. Where
none holds it, it is only saved: before the first install, with memory off, for a part the mode does not run, and for the
decider, whose key Brain sends itself. While a memory job runs, such a key is refused before anything is saved. With the extension
off, the server started here goes on with the key it was made with: the notice says the new one is not in use yet, and what changed
in memory while it was off goes to the server as the extension comes back, by the same job, started by the system. The extension
stays off while another memory job runs. A mode or a provider chosen while it is off is saved the same way: no job starts, since none could
create the server again, and the notice says that the choice waits for the extension, and for the install too
where no server was ever started here.

Every apply on this screen is a live job, and every write of this screen is a command (the last, `memory.update`, with
P5-10h).

The three loose ends Brain 2 fixed on this screen (L-14) are test cases:

- the key is per provider;
- the recall ceiling is preserved;
- the Base URL is preserved.
