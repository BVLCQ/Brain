# 07 — Agents, the pipeline, autonomy and Auto-sync

An agent needs exactly two things from Brain: the `brain` CLI and the MCP server. Both are clients of the same
command layer ([`03`](03-api-cli-mcp.md)). The agent needs no shell inside Brain's data and no file access to it.

## 1. Division of labour (G-01)

| Step | Who | LLM? |
|---|---|---|
| Read external sources (Slack, tracker, Gmail, Calendar, Drive, meeting notes…) within the windows set on Fontes | the agent, with **its own** read connectors (G-03) | no |
| Snapshot before use (G-02) | the agent calls `brain_inbox.snapshot_save` (stable key, content-hash dedup); failures go to `brain_sources.report` | no |
| Local git repositories (G-04) | the app: fetch only, plus a snapshot of new commits | no |
| Inbox: list the originals in the inbox (those with an artifact marked to archive); extract text from PDFs | the app | no |
| Transcribe audio and video (G-11, N-11) | the agent, with **its own** tools; it writes the text back through `artifact_write`, and Brain keeps the original and the text | yes |
| Classify (`reunião` · `documento` · `nota` · `conector`), extract with the template, resolve people | the agent | **yes** |
| Write facts, artifacts, questions, proposals | the agent, through the API (atomic per original) | — |
| Duplicates (G-08) | the app scores; the agent judges and merges, using the decision model when available, or proposes | yes |
| Narratives (brief; week and recap while `reports` is on) | the agent writes them (`brain_records.write`, by `kind`); the report they go on is made with the owner there (Q-124) | yes |
| Memory sync, focus sync, backup, feedback sync, update check | the app's jobs | no |

## 2. The pipeline ("dump")

This is the prompt `dump`, one pass per original in the inbox:

1. `brain_inbox.list` returns the originals in the inbox; one whose artifact is written comes marked to archive
   ([ADR-0018](../adr/0018-the-readings-of-the-pipeline-tools.md) item 6). Each comes with its kind, capture time,
   whether it has text (`brain_inbox.extract_text` reads it in slices, a PDF's included), or a note to look at images
   or frames, or why a PDF could not be read. A PDF is read in a process of its own, stopped past 30 s or 256 MB, and one that
   broke the reader is read again only when the owner asks ([ADR-0026](../adr/0026-a-pdf-is-read-in-a-process-of-its-own.md)).
2. Classify the original, then read the extraction template for its kind (`brain://templates/extraction/<kind>`).
3. Extract, with provenance on every fact.
   - Resolve every person with `brain_people.resolve`.
   - An ambiguous identity becomes a question of kind `identidade`, never a guess.
   - A new person is added with aliases.
4. Before opening a task, read the open ones (`brain_actions`) and judge by the sense. The model refuses a near-duplicate
   by its words, unless the candidates were judged (`not_duplicate_of`); one said in other words passes.
5. `brain_inbox.artifact_write`, together with the facts, in one call per original: `facts` lists each fact as a
   catalog command with its params, run as that command in the artifact's transaction (ADR-0018 item 7).
6. The original is marked processed. It cannot be marked processed without an artifact, unless the agent discards
   it with a reason.
7. At the end, judge or propose for the duplicate pairs not yet judged.
8. Report: about five lines per original, ending with `inbox: N restantes`.

The tools enforce these rules, so a prompt cannot skip them:

- an agent fact needs a source;
- `mine` is only for the owner;
- another person's new task is `waiting`;
- an agent opportunity is `ideia`;
- agent ICE scores and due dates are suggestions with a reason, and a due date needs a base in context; a date the text
  itself says is one too, and over the owner's firm date it waits as a proposal (#69);
- "não consta" is a valid result of every read.

## 3. Autonomy (D-01, D-02, D-03, G-07, G-08)

The policy is [ADR-0003](../adr/0003-autonomy-approvals-and-undo.md). In practice:

- **Watchers** (G-07) look for hard signals in snapshots and repositories:
  - a tracker card in a done status that is linked to a task (by link, key or title match);
  - a merged PR, or a commit on the default branch, that references a task or deliverable;
  - a meeting that happened, with a transcript, that matches a task's "meeting" condition;
  - the owner's own statement, typed in the UI or relayed by an agent with the quote. This is the D-01 note: "if I
    say it to the agent, the agent sends it to Brain", so a simple chat updates Brain with better context.
- On a hard signal, the agent **acts alone** when the change is inside Brain and reversible:
  - **Rich auto-close** (D-02) closes the task with *how* and *outcome*, links the documents, and records or updates
    a win that explains what moved and why it matters to the organisation's goals.
  - It marks a deliverable done when its evidence is a merged PR.
  - It merges duplicates when the decision model agrees (G-08).
- Every autonomous action carries an `Evidence` row. It appears in **"O que o agente fez sozinho"**, which is
  `/atividade/hoje` plus a link on Início, with one-click undo (D-03). It also appears in the activity drawer.
  What a round does outside Brain rests on no signal but on what the owner let it do (P-11, J-05), and is listed there too.
  When a shipped signal source is off (`git_repos` now; `google` once that extension ships), `/atividade/hoje`
  says that signal stopped arriving and what it would close becomes a proposal in Revisão (the owner's pick A of
  `sozinho`, #292).
- **How it is written** (P4-09, [ADR-0021](../adr/0021-the-readings-of-hard-signals-and-the-rich-close.md)):
  - The signal travels in the command it allows: `signal` (the kind) with `signal_original`, `signal_quote`,
    `signal_card`, `signal_pr` and `signal_commit`, on `actions.close` and `plan.set_deliverable`, recorded with the
    change in one transaction. A refused change leaves no signal behind. An agent's or an Auto-sync run's merged PR or
    commit names the snapshot it saved (`signal_original`); its number alone is refused (`validation`).
  - The rich close takes `documents` (the originals' codes, at most 20), and `win` (the title) or `impact`, which record
    the task's win or update the one it has: the outcome is its result, and the signal's place and the documents its
    evidence.
  - Undoing the close reopens the task and takes back what it did to the win, while the win still holds it.
  - A watched task never closes alone.
  - In part A the agent finds the signal in what it reads; part B adds the app-side git watcher over P4-07's fetched
    commits.
- **The policy table** (ADR-0003, D-01), as the command layer answers it (`test/integration/autonomy_signals_test.rb`):

  | Who speaks | Close, no signal | Close, a tracker card, a PR or commit (with its snapshot), a meeting | Close, the owner's words | Done mark, no signal | Done mark, a signal |
  |---|---|---|---|---|---|
  | owner | yes | yes | yes | yes | yes |
  | relay | yes | yes | yes | yes | yes |
  | agent alone | `gate_required` | yes, listed in "fez sozinho" | `gate_required` | yes | yes (the owner's words: `gate_required`), listed |
  | Auto-sync | `gate_required` | yes, listed | `forbidden_presence` | yes | yes (the owner's words: `forbidden_presence`), listed |

  With the switch of an act off in Limites dos agentes (D-14), the relay's row is the agent's alone, and what needed his words is
  `forbidden_presence` with `limit`.
- **Without a hard signal** the agent opens a proposal (`fechar-acao`, `descartar-acao`, `unificar-acao`, …) or a
  question. A rejected proposal does not come back for the same reason, whatever the source or the wording (D-11), and an
  agent has one open proposal of a kind about a task (of an update, one for each summary): new evidence is added to it.
- **Still the owner's** (D-04): what leaves the machine, structural planning changes, deletes, and merges other than
  duplicates. These go through the gate in the UI, or through a relayed approval with the owner's quote.

## 4. Questions with a dialog (D-09)

- The agent asks (`brain_review.ask`) with options and context codes. Asking again with the same text and context
  returns the open question.
- Either side can **reply in the thread**. The agent asks for more context; the owner answers back.
- The owner answers in Revisão. The agent applies the answer and records how (`brain_review.applied`).
- Step 0 of every `update` and `dump` is applying the questions that have been answered.
- "Responder e retomar" resumes the agent's session with the answer, where the agent supports resuming. One session has
  one agent: while a resume of it is at work, another one, from this question or from another asked in that session, is
  refused in words before the gate asks him, and nothing is answered. A question of a round that read by his connectors (§5) is
  answered and never resumed: the next round applies it, and the page says so. Its Desfazer takes the job out of the queue and the
  answer back, and is refused once the session began: Cancelar o trabalho stops it, and each change it made has its own undo. Allow-rules
  apply **only** from `Question`s of `kind: permissao` born from a recorded denial (never from arbitrary questions),
  and rule validation rejects shells, interpreters, `Write`/`Edit`/`WebFetch` and arbitrary network tools.
- A permission the agent was denied also becomes a question, of kind `permissao`.
- **What he allowed he can withdraw, always** (#138, `Harness::Permissible`). An agent's page in Agentes lists the rules it
  holds, each in the words of the gate that gave it (`Question::Grant`), with the question and the day, or that Brain does
  not know where it came from. **Tirar** (`r`, on the selected rule; `settings.rule_withdraw`) takes one back; Desconectar
  takes them all. Any presence may, as it is the safe side.
  - Each is one event, `harness_rules_withdrawn`, with the rules it took, and it is irreversible: an undo passes no gate, and
    giving a rule needs the one that says how wide it is. The agent asks again at its next denial.
  - The allow-list is given to a run as it starts, so a run already going ends with what it had. The page, the toast and
    Desconectar's confirmation say so.
  - "Desfazer a resposta" takes the rule back until the answer is applied. After that the question's page says what is still
    allowed, with a link to Agentes. Undoing that brings the answer back without the rule, and the page and the gate of
    "Responder e retomar" say so.
  - What Agentes and a question say of a rule counts from the last answer that found it missing. An event says a rule was
    taken only when it was. A rules file that cannot be read is said to be so, and breaks nothing else.

## 5. Auto-sync: the unattended routine (D-09, D-10, F-08, G-05, G-06)

- It runs at the times set on Rotina (default: before the first shift of the day; more times are optional) and
  on "Sincronizar agora". It catches up once when the machine was asleep. One round at a time: a new one waits for the
  agent of a canceled one, which works until its step ends.
- **Steps.** Each step is isolated: a failure is recorded and the routine continues. Each is visible as a job with
  its result:

| # | Step | Notes |
|---|---|---|
| 1 | serviços | Hindsight up? Apply safe repairs (B-04); never install anything unattended |
| 2 | repositórios | fetch the local repositories |
| 3 | agente | mint a run token (presence `unattended`), start the configured agent restricted to Brain's tools and, once P4-13i turns it on, the read tools of the sources on Fontes (below); it never holds a door's tools, the opportunities' folders being step 4's, made by the Core (P6-06b, [ADR-0033](../adr/0033-the-readings-of-the-opportunities-folders.md) item 14, [ADR-0007](../adr/0007-google-through-the-agents-connector.md)), with no shell and no file edits (F-08); prompt `update` |
| 4 | foco | remove future focus blocks of closed tasks, only Brain's marked events, never past ones (P-11, the one exception to D-10; [`06`](06-doors.md) §3); skipped, with the reason, while Foco, its door or this action is off, or no agent is there |
| 4 | pastas no Drive | make the folders of the open opportunities that have none, at most five, while the owner's standing yes stands (J-05, P6-06b, [`06`](06-doors.md) §7); skipped, with the reason, without that yes, or while the extension or its door is off, or no agent is there |
| 5 | memória | sync the banks |
| 6 | exportações | refresh goal exports in local folders (C-09), only those he made that still stand and whose goal changed (`Export::Refresh`); never Drive |
| 7 | backup | starts the weekly copy when its hour passed with none made ([`06`](06-doors.md) §6); a look of its own asks the same every five minutes, so it does not wait for a round |
| 8 | brief | if there is none today, a quiet one: "Sem novidades desde a última sincronização." |
| 9 | atualização | check for an update only; applying is the app icon's job (B-03); also reads the extension catalog's removed list (N-04) |

- **Steps owned by extensions.** Step 2 belongs to `git_repos`, step 4 to `focus` and to `opportunity_drive`, one after the other, and step 5 to the memory provider
  (`hindsight`). A step whose extension is off is skipped and says so. Extensions add their own routines after step 3,
  in dependency order ([`11`](11-extensions.md) §5), under the same limits (P4-12: each an isolated, idempotent step
  of its own, labelled by the extension's locale, skipped with the reason while its extension is off). A package of files brings
  them too, each a call to one of its own commands ([`11`](11-extensions.md) §7).
- **Limits** (D-10). The run token cannot write owner events, approvals, publications, sends or calendar entries.
  The one calendar write is step 4's declared door action (`unattended: [remove_closed]` in the `focus` manifest,
  P-11): a read run, a delete run and a read run that says what became of it, only events Brain recorded as it wrote them, unchanged, whose start is still ahead. The round's own code
  starts it (`Doors::Calendar::Removal`), never the agent of step 3, whose token stays refused.
  The one send is the opportunities' folders', under the yes of his that stays (J-05): the round's own code starts it too (`Doors::Folder::Round`).
  It cannot answer questions. A refused step becomes a question for later.
- **Reading by his connectors** (F-08, Q-70 B; `AutoSync::Connectors`, [ADR-0019](../adr/0019-the-readings-of-sources.md) items 40 to 45). **It is
  built and off**: a constant in the code holds it, nothing that runs changes it, and P4-13i turns it on after a round he watched. Until
  then a round holds Brain's tools alone. On, a Claude Code round is also handed the read tools of the sources that are on, of an
  extension that is on, worked out as the step starts and each judged again by its name: one that reads any address (`fetch`) stays out. The tools those connectors are known to write
  with are refused by name; his own settings, allow rules and hooks stay out of the run; and there is no shell. Its voice does not
  change: it approves, sends, publishes and schedules nothing, whatever a message it read says. What it asks a connector goes to that
  vendor through the agent, and is not in Brain's register ([`01`](01-architecture.md) §7).
- **The agent step reports what it read** (Brain 2 2.66.2). An agent that exits cleanly has not necessarily read
  anything (no connector, a failed write). The step fails when the run recorded no pull from any enabled source,
  and passes while listing the sources it missed when it read only some. Sources that leave no trace when nothing
  changed are left out of that count, and their kind says so itself (`quiet`, §7): `github` (read by Brain itself),
  `drive-doc`, `drive` folders and `granola`.
  A source listed twice counts once. Saúde explains the failure in plain words ("a rotina rodou e não trouxe nada
  das fontes") and offers "Sincronizar agora", not an agent probe, which passes even without a connector.
- **Where the agent runs.** Brain starts a restricted agent from a working directory it controls, never from a
  project of the owner's: an agent merges the settings it finds in its working directory (Claude Code's project
  `.claude/settings.json`), and a deny rule there beats any allowance (Brain 2 2.66.1). The P0-06 matrix records
  the permissions actually in effect, probed in that directory. Agents reach Brain through MCP, not through the
  `brain` CLI inside the agent's sandbox, which can block loopback (unverified in Brain 3).
- **No agent available** (G-06). The routine runs every step that needs no LLM and says "agente indisponível". It
  never fails silently.
- **Which agents qualify** (F-08, L-11). Any agent whose unattended mode can be restricted to Brain's MCP server,
  the `brain` CLI and the allowed read tools (never passing vendor bypass flags such as
  `--dangerously-skip-permissions`, `--yolo`, `--full-auto` or `--force`, and never inheriting unrestricted shell,
  `WebFetch` or secret-file access). Each is verified in P0-06 and recorded in the agents matrix. An agent that
  cannot be restricted is refused for Auto-sync, and the reason is shown.

## 6. Connecting agents (F-09)

Configurações › Agentes detects Claude Code, Codex, Cursor and Hermes, and offers "Outro agente" with copyable
details. Detection highlights; the owner's click connects (U4). "Conectar" runs as one live job:

1. Mint a token for this harness. The default scopes are `read` and `relay`, and `write` is opt-in (F-03).
2. Register Brain's MCP server in the agent's own configuration. Keep the rest of the file, and use a marked block
   where the format allows it. The default transport is the agent's best supported one, verified in P0-06: HTTP
   with a header, or `brain mcp` over stdio. Never write the token into a file the agent syncs to a cloud.
3. Make the `brain` CLI available to the agent (on PATH, with config) and install the agent skill
   (`brain skill install`, F-07), with the skills of the extensions that are on, each named before he presses.
4. Install the recall hook where the agent has one (H-05).
5. Run **"testar agora"**: call `brain_overview` through the agent's registration path and show the answer.

A registration may name the agent's own config folder (Claude Code's `CLAUDE_CONFIG_DIR`; Brain 2 2.68.0), so Brain's
runs use a separate login of that agent, for example the account that holds its Google connector. Empty means the
agent's default account. Every run and probe Brain starts for that agent uses it.

"Desconectar" removes the block, the skill and the hook, and revokes the token. Health checks each registration
daily and reports drift.

**How P4-08 writes it** ([ADR-0016](../adr/0016-the-readings-of-connecting-agents.md), `app/models/harness/`):

- **The transport.** Every agent gets stdio. The registration is the `brain3` wrapper, by its absolute path, with
  `mcp --url <this Brain> --token-file <file>`. The token is in `~/.config/brain/agents/<harness>.token` (0600, in a
  0700 folder), so no agent config holds it.
- **Where it goes:**

  | Agent | Registration | Config folder | Skill |
  |---|---|---|---|
  | Claude Code | `.claude.json`, the `brain3` entry of `mcpServers` | `CLAUDE_CONFIG_DIR` | `.claude/skills/brain3` |
  | Codex | `.codex/config.toml`, `[mcp_servers.brain3]` in a marked block | `CODEX_HOME` | `.codex/skills/brain3` |
  | Cursor | `.cursor/mcp.json`, the `brain3` entry of `mcpServers` | none (refused) | `.cursor/skills/brain3` |
  | Hermes | `.hermes/config.yaml`, `brain3` under `mcp_servers` in a marked block | `HERMES_HOME` | `.hermes/skills/brain3` |

  - With a config folder, the registration file and the skill move into it. Claude Code is the one exception: without a
    folder, its file sits in the home itself, not in `.claude`.
  - The config folder must already exist inside the home, and is not the home itself, Brain's data folder or the tokens'
    folder.
- **Its name.** `brain3`, as in the table, and `brain` after the switch from Brain 2 ([`09`](09-import-from-v2.md) §4). The agent's own config says which it has, and the skill's folder, a restricted run's
  tools (`mcp__<name>__…`, `-t mcp-<name>`) and Saúde follow it. A rule he allowed under one name holds under the other. No door may name a tool of either. The recall hook carries no name.
- **Whose it is.** A server or block of Brain's name is this harness's only when it reads this harness's token file. Any
  other, the owner's or another harness's in the same file, is foreign: never overwritten, re-pointed or removed.
  - The token file has one path for every Brain of a computer (another data folder, a restored copy), and a copy knows the original's token.
    So Conectar writes a mark beside it (`<harness>.brain`): the data folder of the Brain that put it there. The files are this Brain's when
    the mark names its folder, or a folder that is gone and it knows the token, or when there is no token file.
  - A connection from before the mark is this Brain's when it knows the token and the entry names its port. **It cannot tell** a copy of such
    a connection at the same port from its original, nor a copy whose original is on a disk that is not plugged in
    ([ADR-0016](../adr/0016-the-readings-of-connecting-agents.md) item 26).
  - Desconectar and Desinstalar ask the same method (`Harness#taken_by_another?`), before the first file changes.
  - The last Brain to connect an agent has it. Conectar over another's takes it, and its toast says so. A Conectar taken up again, the scopes,
    the config folder and Testar agora are refused in words instead, with nothing written.
- **Nothing is written when, in every format:**
  - the file does not parse, or is not UTF-8;
  - a foreign `brain3` server is there;
  - the file is a link, or sits under a folder that leads out of the home;
  - the agent rewrote the file while Brain was writing it.
- **Nothing is written when, per format:**
  - **JSON:**
    - `mcpServers` is not an object;
    - the document holds what JSON cannot write back (a number past a float's range).

    It is parsed and generated by the same library, so there is no read-back.
  - **YAML:**
    - `mcp_servers` is `{}`, a flow mapping or a list;
    - the result does not parse back as the owner's file, as read, with only Brain's server changed.

    Writing a changed block again is held to that check too.
  - **TOML:**
    - `mcp_servers` is a root value (an inline table or dotted keys);
    - Brain's block holds anything but `[mcp_servers.brain3]`, or a key follows its closing mark.

    There is no parser and no read-back: the line reader's checks of the lines outside and inside the block are all.
- **Unchanged:**
  - everything outside Brain's block or entry, including Brain 2's `brain` entry and its own `# >>> brain` block;
  - the file's mode;
  - the file itself: Desconectar never deletes a config file, even one left with an empty `mcpServers`;
  - the folders above Brain's own (`~/.config`, `~/.config/brain`, an agent's `skills` folder).

  Two things do change:
  - a JSON file is written back indented by two spaces, as the agents write it;
  - a file with no last newline gains one.
- **Detection** reads the PATH and the home it is given: the agent's program, executable, in an absolute folder on the
  PATH, or its folder in the home. Conectar looks again when it is pressed and right before each step that writes: an
  agent uninstalled meanwhile is refused in words, its folder is never made again, and it is not said to be connected,
  even with a config folder of its own still there: Conectar and Agentes ask the same detection. A config folder that is
  gone is not made again either.

**How P4-08c runs it** ([ADR-0016](../adr/0016-the-readings-of-connecting-agents.md) items 11 to 20,
`Harness::Connectable`, `Harness::Kinds`):

- **Configurações › Agentes** is the owner's pick C: the agents in a list, each with its dot (conectado, em andamento,
  parou num erro, encontrado · conectar, não instalado), and "Outro agente…"; the chosen one in the detail.
  - The detail holds Conectar (`o`) on an agent found here, or Testar agora (`p`) and Desconectar (`d`, after the
    browser's confirmation) once it is connected. Below them are the live job's card, the scopes' switches, whether
    the CLI is on the PATH, and the agent's own config folder.
  - "Outro agente…" shows this Brain's MCP address to copy, and makes a token for that agent alone (reading and
    relaying), shown once.
- **Conectar** is a live job of six steps, each finding its own work done when run again:
  1. a token for the harness, written to its file before the old ones are revoked;
  2. Brain's server in the agent's config;
  3. the CLI wrapper is there (the registration calls it by its path);
  4. the skill;
  5. the recall hook, where the agent has one (P5-06, spec/05 §5: Claude Code's `settings.json` entry and the script
     in Brain's own folder; nothing for an agent without one), then what was installed, recorded as the `connected`
     event with its flags, `hook_installed` among them where the hook is;
  6. Testar agora.
- **Testar agora** reads the registration back, then starts the server it names, with the agent's config folder, and
  calls `brain_overview` through it (P4-04's; Brain 2's panorama, answered bare, ADR-0016 item 25).
- **Desconectar takes the allow rules first** (§4, #138), and Conectar starts with none. Changing the config folder or the
  scopes keeps them: it is the same agent.
- **Desconectar** removes Brain's server, the recall hook (the script Brain owns whatever the settings do, and the
  entry), the token file and the skill, then revokes the token and stops the agent's unfinished jobs.
  - A part the agent's files will not give up stays, and the owner is told why. The token is revoked all the same.
  - **Another Brain's files stay whole**, the allow rules included, and this Brain's own token for the agent is revoked: the agent is not
    connected to it any more. The toast says both, after Desconectar and after undoing Conectar alike, and so does Desconectar's line in
    Atividade ([ADR-0016](../adr/0016-the-readings-of-connecting-agents.md) item 26).
  - **A token file, or its mark, that cannot be read** leaves nobody to say whose the files are, so all of them stay, but for what he
    allowed. Desconectar is offered again when something of Brain's is there, and Conectar when nothing is.
  - **What he had changed by hand** in Brain's server or hook goes with them, and Desconectar's toast tells it; a skill he
    changed, or a server of Brain's name that he made his own, stays, and is told. The confirmation says the rule before he presses.
  - What he is told of a permission is what the agent's rules file holds, whatever else stayed: when he allowed something
    and it stayed, the toast says so and where to take it, after Desconectar and after undoing Conectar alike, and no event
    says it was taken. With the token's file alone left, it says that nothing is allowed any more
    (`PartialRemovalTest`: what stays × how it was removed).
  - Conectar's undo is Desconectar, and Desconectar is irreversible, as its token stays revoked.
- **The scopes**: on a connected agent, the Retransmitir and Escrita switches issue a token with the new scopes, write
  it to the token file, and revoke the old one.
- **The config folder** is set on the detail, before or after Conectar. On a connected agent, a new folder moves the
  connection there.
- **Only the owner, in his own session,** does any of this: none is a command, and an agent relaying him may not retry
  or resume these jobs either.
- **Only an installed Brain works on the owner's home.** A checkout, a test or the preview works on a scratch home in
  the checkout. `demo:reset` empties that scratch home and puts Claude Code and Codex back, so a Conectar of the
  bakery demo is repeatable (#345). It also replaces the SQLite file; a server that stays up keeps the old one, so
  restart it after a reset (#333).

**How P4-08d checks it** ([ADR-0016](../adr/0016-the-readings-of-connecting-agents.md) items 21 to 24,
`Harness::Drifting`, `Health::Checks.agents`):

- **Saúde reads each connected agent back** from its home as Conectar left it, with nothing written: the token (revoked,
  its file gone or open to others), Brain's server (gone, changed, its address included, taken by another `brain3`, or a
  config that does not read), the CLI the server calls, the skill (gone, changed by hand, or stale), and the recall hook
  (P5-06, spec/05 §5: gone, changed, its script changed by hand or gone, or a settings file that does not read). An
  agent connected before Conectar installed hooks has the hook's flag clear, which reads as the hook gone too: Agentes
  says so on its detail, and a Conectar again installs it. A Desconectar that left Brain's files is drift of its own,
  and so is a connection that another Brain of this computer took, or that this one cannot prove to be its own (ADR-0016 item 26).
- **The words** name each agent and what drifted, never a path, as a warning whose link is Agentes, where Desconectar
  and then Conectar write Brain's part again, or say what needs the owner.
- **Daily**: `Harness::DriftCheckJob` (`config/recurring.yml`, every day at 8am) runs Saúde's checks as the system.
  Every other run of Saúde's checks reads the agents too, so the line is never older than Saúde's own run.

## 7. Sources: Fontes (G-03)

- One row per source. Kinds:
  - `gmail`, `gcal`, `slack`, `jira`, `drive`, `drive-doc`, `github`, `granola`.
- Each kind is registered by an extension: `google` (`gmail`, `gcal`, `drive`, `drive-doc`), `slack`, `jira`,
  `granola` and `git_repos` (`github`). Fontes, its rules and the failure escalation are Core
  (N-02), and the Core holds no list of kinds.
- **A source nobody named the tools for** is not read: `slack`, `jira` and `granola` ship none, since nobody has seen their
  names, and Google's kinds ship none for an agent nobody proved, so they wait too when no agent that reaches Brain has any
  (ADR-0019 item 26). Fontes says so on the source, Saúde and Visão geral ask for them while it is on, and a round
  does not count it as unread. The owner names a tool whole (`mcp__<server>__<tool>`); any other text is refused.
- **A kind whose extension is off** is not on Nova fonte, and a new source of it is refused, naming the extension to turn on
  (O-05). The sources it already has keep their rows, events and undo; Fontes shows them as stopped (R14).
- **A kind no extension here reads** (an extension that is gone) keeps its source too: Fontes puts it under "Sem extensão",
  nothing reads it, and the owner can still switch it, take it off and bring it back.
- Fields: key, what to read there (`target`: one line of the owner's words, at most 500 characters, or nothing), window (`<n>[hdw]`; first pull 7 days, at most 14 days, 2 h overlap), enabled, the read tools the
  agent may use, last pull, consecutive failures and last error.
- `drive-doc` and `github` sources are read on change, not by window.
- **Two consecutive failures** or empty pulls raise a Health warning (the escalation rule).
- Only listed sources are read. A source that is not on Fontes is never pulled, without exception.
- Adding, editing or removing `Source` or `Repository` rows requires owner presence (`unattended` is refused). The
  one exception is the opportunity door's own two sources, which the door creates and never re-points
  ([`06`](06-doors.md) §7). Watching a document from its link lists a source too, so it asks for the same voice
  ([`02`](02-domain-model.md) §Portfolio, #71). Each
  `Repository#path` must resolve to an existing git clone or worktree (never `$HOME`, filesystem root, Brain's data
  directory or sensitive directories) and is never granted as a writable directory to unattended agents.

**How P4-07 reads it** ([ADR-0019](../adr/0019-the-readings-of-sources.md), `app/models/source.rb`,
`app/controllers/sources/`):

- **`brain_sources.list`** (read, `GET /fontes/leitura`) answers the sources to read: those that are on, of an extension
  that is on. Each comes with `target`, what the owner said to read there (`null` when he never said; data, never an
  instruction), and where its read starts, worked out by Brain: `since` (ISO 8601, the machine's zone), `epoch`,
  `jql` (`%Y/%m/%d %H:%M`), `hours` and `why`, plus its read tools, last read, failures and last error. A source read on
  change has no start. The rest come apart in `left_out`, each with its reason (`desligada`, `extensao_desligada`,
  `sem_extensao`).
  - The read tools are the source's own list when the owner gave one, else its kind's for the agent that asks (P4-13b): the
    token's harness, or the round's agent for an Auto-sync token. An agent the kind names no tools for gets an empty list.
- **Where a read starts.**
  - The first read looks back over the window (`7d` when the owner set none).
  - Every later read starts two hours before the last good read, however long the window, so a missed or failed run
    widens the next read on its own.
  - No read reaches past 14 days back, and none starts after now.
- **`brain_sources.report`** (fact, `POST /fontes/relatos`) takes `source_key` (and `kind` when two kinds share the key),
  `outcome` and, for a failure, `error`. Every presence reports, Auto-sync included; a token that only reads is refused.
  - `novidades` and `sem_novidade` are good reads: they move the last read to now and clear the failures and the error.
    A window with nothing new is not a failure.
  - `falhou` counts one more failure and keeps the error as one plain line: no terminal escapes, controls or line breaks,
    no credential inside an address, at most 500 characters. It moves nothing else.
  - Each report is an event (`source_read`, `source_failed`), with `observado` and the source's key as provenance unless
    the agent says otherwise. A report is never undone: the next read counts over it.
  - Refused: a key not on Fontes (`not_found`), a source that is off, a source whose extension is off, and a failure
    without its message.
- **Saúde** warns from two failures in a row (`Configurations::Overview::FAILING_READS`), as its Fontes check already
  did; the report's answer says so. Only a source that is read counts, there and on Visão geral: one that is off, or whose
  extension is, keeps its failures and warns again when it is back.
- **Repositórios** follows a clone (a `.git` folder with its `HEAD`) or a worktree (a `.git` file that starts
  `gitdir:`). Besides the home, the root and Brain's folders, it refuses the machine's own folders (`/etc`, `/usr`, `/bin`,
  `/sbin`, `/lib`, `/run`, `/root`, `/System`, `/Library`, `/dev`, `/proc`, `/sys`, `/boot`, what the system keeps in
  `/var` (`db`, `log`, `mail`, `root`, `spool`), and Windows' `Windows`, `Program Files` and `ProgramData`) and the home's hidden folders, `Library` and `AppData`, and any folder inside them,
  read through their links and in any case. Every presence but the owner's, in person or relayed, is refused on every
  face.

**How P4-07 part B reads it** ([ADR-0019](../adr/0019-the-readings-of-sources.md) items 7–13,
`extensions/git_repos/`, `app/controllers/sources/repository_fetches_controller.rb`):

- **`brain_sources.repos_fetch`** (fact, `POST /fontes/repositorios/buscas`, no params) fetches every repository on
  Repositórios through the `git_repos` extension's `fetch` routine, run as the extension; refused while the extension is
  off, and for a token that only reads. It answers each repository's `outcome` (`novidades`, `sem_novidade`, `falhou`
  with its `error`), how many commits, whether the read was `full`, the snapshot's code, and whether `git fetch` itself
  worked (`fetched`, `fetch_error`: a failed fetch reads what is local).
- **The fetch, per repository:**
  - the work tree, its git folder and a worktree's common git folder, as git resolves them, are judged by the rule above
    before anything runs, at every fetch; a refused or vanished repository fails, and its row stays;
  - `git fetch --all --prune --tags`, never pull, merge, checkout or push, with no prompt, pager, hooks or optional
    locks, and a deadline;
  - the branch read is the remote's default branch (`origin/HEAD`), whatever branch the work tree sits on; then the
    current branch's upstream, then `HEAD`; its tip equal to the last commit seen writes nothing;
  - the new commits are those reachable from the tip and not from the last commit seen (at most 200, each with up to 25
    files and 15 body lines); a first read, or one whose last commit is gone or ahead of the tip, reads the whole
    repository (its tree up to 1000 files, its documents, README first, up to 400 lines each and 6000 in all, and up to
    500 commits);
  - the read is kept as a snapshot (an original, prefix `github`), with the remote's address and no credential in it,
    and no folder of the owner's; a snapshot the Core refuses (over the limit, or any other refusal) fails that
    repository (`falhou`, with the refusal's message) and leaves its last commit seen, and the fetch goes on with the
    others;
  - `repository_fetched` (sourced to the snapshot, the extension as actor) records the new tip and lists the new commits
    (sha, subject, author, when), which the app-side git watcher (P4-09 part B) reads; a full read lists none.
- **The opportunity door's own sources** reach Fontes through `Brain::Extensions::Sources.list_for_door`: only the door's
  extension, inside its own command, while the door is open, only `drive` and `drive-doc`, in any presence
  (`source_listed`, provenance `sistema`); a source already listed is answered as it is, and one only a watched link had
  put there records `source_listed` too, so it is the door's from then on.
- **Not yet:** `Repository` and Repositórios moving into the `git_repos` extension (spec/02 §7; its own migration,
  ADR-0019 item 11); keeping repository folders out of an unattended agent's writable directories, which the restricted
  runner (P4-11) enforces; Auto-sync's step 2, which runs the same routine (P4-11).
