# 0019 — The readings of sources

**Status:** accepted (interpretation of G-03 as amended by N-02, G-04, spec/07 §7, spec/06 §7 and spec/03 §5; items 1–6
from P4-07 part A, items 7–13 from part B, items 14–20 from #71, items 21–25 from P4-13b, items
26–29 from P4-13c, items 30–34 from P4-13d, items 35–39 from P4-13f). The owner may overrule any item, and each one names its fallback.

## Context

Spec/07 §7 gives a source a window (`<n>[hdw]`; "first pull 7 days, at most 14 days, 2 h overlap"), counts its
consecutive failures, and warns on Saúde from two. Brain 2 had two kinds of window: a fixed one (`12h`, `1d`), read as
"now less the window" on every pull, and `auto`, read as "the last good pull less two hours, at most 14 days back; a
week on the first pull" (`watch since`, watch.py:162-185). Brain 3's Fontes takes only `<n>[hdw]`, with a week by
default (P3-13), and the prompts that shipped with P4-05 promise the agent "o início da leitura (desde a última
leitura): o Brain calcula, você não". Brain 2's agent reported a read through the snapshot it took (`--empty` for a
quiet window, `--fail` for an error); Brain 3's `snapshot_save` keeps only content (P4-06), so the report is its own
command.

## Decision

1. **The window is the first read's reach; later reads start at the last one.** The first read looks back over the
   window; every later one starts two hours before the last good read, whatever the window; none reaches past 14 days
   back, and none starts after now. This keeps the three numbers of spec/07 and Brain 2's `auto` behaviour (a missed or
   failed run widens the next read on its own), and gives the prompts' "desde a última leitura".
   - *Fallback:* Brain 2's fixed window: every read looks back the window from now (`now − window`), whatever the last
     read was, so a run missed for longer than the window leaves a gap, and a window longer than the gap reads some of it
     twice.
2. **A quiet window is a good read.** `sem_novidade` moves the last read and clears the failures, as Brain 2's
   `--empty` did. Spec/07's "empty pulls" are a connector that returned nothing by error, which the agent reports as
   `falhou`, with the message.
   - *Fallback:* none needed; counting a quiet channel as a failure would put every quiet source on Saúde.
3. **Only a source that is read takes a report.** A source that is off, or whose extension is off, is not read (G-03,
   spec/11 §5.2), so a report for it is refused, as is a key not on Fontes. Those sources
   are listed apart (`left_out`, `extensao_desligada`), as Fontes shows them off. `google` and `git_repos` register their
   kinds since P4-13b, and `slack`, `jira` and `granola` theirs since P4-13c.
   - *Fallback:* none needed now that every kind has its extension.
4. **A report is any presence's fact, never undone.** Recording what was read is the point of the unattended run; a
   report changes only the source's read history (last read, failures, error), never what is read or how, so it needs
   no owner. It is an event, sourced to the source's key, and the next read counts over it.
   - *Fallback:* an undo that restores the history as it was before the report.
5. **The error is untrusted text.** It is kept as one plain line: terminal escapes, controls and line breaks out, a
   credential inside an address (`https://user:token@host`) dropped (Brain 2's repos.py:42), at most 500 characters.
   - *Fallback:* none needed.
6. **Sensitive folders are the machine's own and the home's hidden ones.** Repositórios refuses `/etc`, `/usr`, `/bin`,
   `/sbin`, `/lib`, `/lib64`, `/run`, `/root`, `/System`, `/Library`, `/dev`, `/proc`, `/sys` and `/boot`, Windows'
   `Windows`, `Program Files`, `Program Files (x86)` and `ProgramData` on any drive (N-10), and the home's hidden folders,
   `Library` and `AppData`, with anything inside them, read through their links and in any case (macOS's and Windows'
   disks ignore it): a repository there (`~/.password-store`, `~/.dotfiles`) holds settings or secrets, which a snapshot
   would copy into Brain. A clone is a `.git` folder with its `HEAD`; a worktree, a `.git` file that starts `gitdir:`.
   - *Fallback:* a list of named folders only (`~/.ssh`, `~/.gnupg`, `~/.config`).
7. **The fetch is `git_repos`', and the Core runs it.** `brain_sources.repos_fetch` (`POST /fontes/repositorios/buscas`)
   is a Core command, as `sources` is the Core's area and an extension's own MCP group waits for P4-12. It runs the
   extension's `fetch` routine as the extension, inside the extension's command `git_repos.fetch` (R5,
   `Brain::Extensions.routine`), in any presence but a token that only reads; while the extension is off it is refused
   and nothing is fetched. Auto-sync's step 2 (P4-11) runs the same routine.
   - *Fallback:* the extension's own served command, in its own MCP group, once P4-12 builds extension groups.
8. **One branch, followed by its last commit.** A fetch reads the remote's default branch (`origin/HEAD`, most often
   `origin/main`), where merged work lands whatever branch the work tree sits on, so switching branches never changes
   what is new; then the current branch's upstream, then `HEAD`, for a repository whose remote names no default. The new
   commits are those reachable from its tip and not from the last commit seen (the one column `Repository` has); a first
   read, or one whose last commit is gone (a force-push) or is ahead of the tip (the branch went back), reads the whole
   repository: its tree, its documents (README first) and its history, with Brain 2's limits. A tip equal to the last
   commit seen writes nothing. The `repository_fetched` event lists the new commits (sha, subject, author, when; at most
   200, `more` when there were more), which is what P4-09 part B's watcher reads; a full read lists none, as none of it
   is new since a commit Brain saw. The snapshot's key is `git_repos-<name>`, so it never meets a Fontes source's key.
   - *Fallback:* Brain 2's set of tips (every head, remote branch and tag), which needs a column for the set.
9. **Git's own connection.** `git fetch` reaches each repository's own remotes, with the owner's own git settings and
   credentials, as G-04 orders; it is the one connection outside `Outbound`, and Brain sends nothing of the owner's
   through it (git asks the remote for what it lacks). It is not in the egress register, and the manifest declares no
   host. Every call runs `git` itself, never a shell, with no prompt, no pager, no hooks, no optional locks and a deadline
   that kills its process group, and never pulls, merges, checks out or pushes.
   - *Fallback:* list each fetch in the egress register under a purpose of its own, with the remote's host.
10. **The folders are judged again at every fetch.** Before fetching, the work tree, its git folder and a worktree's
    common git folder, as `git rev-parse` resolves them, are held to item 6, so a `.git` that points into a hidden folder,
    or a row added before the rule, is refused at the fetch. A refused or vanished repository is a failure in the
    answer, and its row stays: taking it off is the owner's.
    - *Fallback:* take a refused repository off Repositórios, with the owner's undo.
11. **`Repository` stays in the Core for now.** Moving it into `git_repos` (spec/02 §7) renames its table and needs a
    record type without a code, as the Core's events name it `Repository`; that is its own migration and its own PR. Until
    then the extension reaches it only through `Brain::Extensions::Repositories`: it lists them, asks whether a folder is
    forbidden, and records a fetch, only as `git_repos` inside its own command.
    - *Fallback:* move it now, with the migration first.
12. **The opportunity door lists its own sources as a fact.** While the door is open, its extension lists the root folder
    (`drive`) and each one-pager (`drive-doc`) through `Brain::Extensions::Sources.list_for_door`, in any presence: the
    event is `source_listed`, provenance `sistema`, sourced to the door, and the owner's undo takes it off. A source
    already on Fontes under that kind and key is answered as it is, never re-pointed or turned back on.
    - *Fallback:* the door's first listing waits for the owner, as an owner act.
13. **Repositórios is the list `git_repos` reads.** Each repository was put there by the owner, so it is a listed source
    (G-03): a fetch needs no `github` row on Fontes, and moves none. Its outcome is the command's answer, not a Fontes
    failure count. Fontes says so beside its list. (G-03 itself says only that Fontes replaces `watch.toml`; spec/07's
    "never pulled, without exception" is read as "nothing the owner did not list", and he lists repositories here.)
    - *Fallback:* fetch only while an enabled `github` source is on Fontes, and report the fetch on it.

## Amendment: the source of a watched document link (#71, interpretation, 2026-12-22)

`DocLink` listed a source with no event and no voice asked, and dropped any source no link watched, the owner's own
included. `docs.link` and `docs.unlink` (P3-11c) would have served both to an agent. The readings, which the owner can
overrule:

14. **Watching is listing a source, so it takes the owner's voice.** An agent alone is refused (`gate_required`) and told
    to link the document unwatched or to bring his words. No proposal is opened: no kind of proposal lists a source
    today, and the refusal is the smaller of the two.
    - *Fallback:* a proposal kind of its own, which his yes turns into the watched link.
15. **The events say whose a source is; there is no column for it, and in doubt it is the owner's.** Each listing is an
    event and events are never changed, so every `source_added`, `source_listed` and `source_removed` of the document's
    source is read, whichever row held it: a link's listing names its record (`link`). A link's source goes with the last
    link only when every listing it ever had was a link's. One the owner or a door ever listed, one he ever asked back,
    or one no event explains (an import's) stays (`DocLink::OwnerWord.link_made?`).
    - *Fallback:* an `origin` column on `sources`, filled from the same events.
16. **A source comes back on its own row, as it last stood** (off stays off). When a link's undo brings it, it is whose
    it was. When the owner asks for the source itself, by undoing its own event or with the toast's Desfazer after Tirar,
    it is his from then on, whoever had made it, and no unlink takes it.
    - *Fallback:* one a link had made stays the link's, and goes with the next unlink.
17. **Tirar on Fontes works on a watched source.** Its links stay, watching nothing, each with its own event, and the
    toast's Desfazer puts source and links back together. Before, the database refused the act.
    - *Fallback:* refuse Tirar while a link watches the source, and name the record.
18. **The rule, in one sentence** (`DocLink::OwnerWord`): what the owner last said of a document on a record stands until
    he says otherwise, and a source he ever put, or asked back, on Fontes is his, so nobody else's act changes the one
    and no link's act takes the other. His last word is the last event in *his* voice, never the newest event; a Brain 2
    event speaks in the voice it had there (`by`). A link no event explains counts as his.
    - *Fallback:* a link no event explains may be changed by an agent, as one of its own.
19. **Whether two refs are one document is two questions, with opposite safe sides** (`DocLink::Ref`), and each caller
    picks one. The link keeps the ref as it was written.
    - *Does this link take that one's place?* (`certainly_same?`) In doubt they are two, and both stay on the page. The
      same: an original's code in any spelling or as its page's address on this machine; a Drive document's id from the
      addresses that carry it, straight or through Google's redirectors; and a page's address with nothing changed but
      what RFC 3986 §6.2 says changes nothing. Another fragment, `http`, a last slash or a campaign's mark is a second
      link. A Drive document's tab or heading is still that document. A link that does take a place names what left, in
      the toast and in the answer (`replaced`).
    - *May this be what the owner took off?* (`possibly_same?`) In doubt it is, and an agent alone asks. Any fragment of
      a page counts as the page, as do `www.`, `http` or no scheme, a last slash, the query's order, `utm_*` and the
      other click marks, any escaping, a code on any host's `/documentos/`, and any address that carries a Drive
      document's.
    - Gmail, Google Chat, Keep and Outlook keep many documents under one address, so there the message's, space's or
      note's id is compared, wherever it is filed (`MAILBOXES`, a short list in one place). Each entry holds every host
      and path the same item opens under (`outlook.office.com`, `office365.com`, `live.com`, `cloud.microsoft`), and an
      address that carries one of those, as a mail filter writes it, counts as the one it carries. Only ids of one form are
      compared: Gmail writes a message in several ways, and Brain cannot turn one into another, so across forms, or with no
      id it can read, it is in doubt. So is a Gmail window opened apart with no thread in its address.
    - Text that is no address, a bare Drive id included, is compared without its case.
    - A link that stands is asked about by the first question alone: that he took off one that looks like it neither
      closes it nor is given as the reason.
    - What Brain cannot know without asking the outside is another document by both questions: a shortener or another
      site's redirector, a Drive shortcut, a copy, a Gmail message against its conversation when both ids are of one form,
      a company's own Outlook server, and a host in punycode against the same one in Unicode.
    - *Fallback:* without the list, every fragment of those four is the same page to the second question, and an agent
      asks before linking another email of a record the owner took one off.
20. **An imported watched link is read by the source Brain 2 pointed at it.** Brain 2 kept one source for a record's
    watched links of one kind (`playbook-proc-0003`), so the newest is tied to it. An older one keeps `watch`, as Brain 2
    had it, with no source, as it had none there, and the page does not call it `vigiado`. Watching a document looks for
    the source that already reads it, under whatever key, before listing another.
    - *Fallback:* the import lists a source for each older one, which would start reads Brain 2 did not make.
21. **A kind's default tools are worked out when an agent asks, never copied into the source** (P4-13b). The row keeps only
    what the owner named, and a blank list means the kind's own for the agent that asks. A connector's renamed tool is then
    fixed in the extension, for every source at once. The agent is known by its token: its harness, or, for a round's token,
    the agent of that round.
    - *Fallback:* copy the default into the row when the source is listed, as P4-12 did.
22. **A new source of a kind whose extension is off is refused**, not only left out of Nova fonte, on every face, and the
    refusal names the extension to turn on. A source that is already there, one brought back by an undo, a door's own and a
    watched document are not new requests of the owner's on Fontes, and are not held to it. With none of these extensions on,
    Nova fonte offers no kind, and the refusal says that one has to be turned on first.
    - *Fallback:* take it, and show it stopped.
23. **A source whose kind nothing here reads is kept as it is.** Its kind and window are judged when they are given, not again
    on a row that has them, so it can be switched off, taken off and brought back. It is listed apart with a reason of its
    own (`sem_extensao`), because turning an extension on would not make it read.
    - *Fallback:* call it `extensao_desligada`, like the others.
24. **What a read tool may be is judged by its name, and what the name does not tell is refused**
    (`Brain::Extensions::ReadTool`; P4-13e is to use the same judgement). For every agent, the load asks for the whole form,
    `mcp__<server>__<tool>`: a bare name is one of the agent's own tools (`Bash`, `Read`, `web_search`), and a server alone is
    every tool it has. The tool's words must hold one that reads, and none that does anything else, wherever it stands
    (`get_and_label`, `run_query`). A noun that is also a verb is refused with it (`get_draft`). The server's own name is not
    judged. The form is proven for Claude Code and Hermes (P0-06); Codex and Cursor name no tools until theirs is. This is a
    guard against a slip; it does not prove what a tool does.
    - *Fallback:* a closed list of the read tools of each connector.
25. **The Core still names two kinds**: `drive-doc`, which a watched document link is read by (#71), and `drive` and
    `drive-doc`, which the opportunity door lists (spec/06 §7). Both are the Core's own features asking for a kind, not a
    list of the kinds there are. The class a snapshot is filed under (`Original::Classifiable::SNAPSHOT_PREFIXES`) goes by
    the start of its key, as in Brain 2, and says nothing of what can be read, so it stays the Core's with any extension off.
    - *Fallback:* the extension declares which of its kinds a watched document uses.
26. **`slack`, `jira` and `granola` ship no read tool, for any agent** (P4-13c). A name ships only when the repository records
    it as seen working. The plan's names for these three come from catalogues and vendors' pages, and Q-70 says so. Until the
    owner names a source's tools, the agent's list gives none and the agent leaves the source; Fontes says it on the source,
    and Saúde and Visão geral ask him for them. A round does not count it as unread, since running again would not read it.
    A name he types is the whole one (`mcp__<server>__<tool>`), and any other text is refused, so that a source does not look
    ready with one that no agent has. Whether his tool only reads is not judged here (P4-13e), and the names a source already
    has stay, through an edit and an undo. The names go into the extension once a run has shown them, and every source
    without a list of its own has them at once (item 21).
    Since P8-04d the same is said of a kind that ships names, when it ships none for any agent that reaches Brain: a Gmail
    source with only a Codex connected. While no agent does, a kind that ships names for some agent waits for none.
    - *Fallback:* ship the plan's names. A wrong one is refused by the agent, and the source shows as not read.
27. **The upgrade turns no extension on.** A Slack, Jira or Granola source listed before these extensions existed was never
    read (item 3) and was shown stopped. It stays whole, valid and by the same name, still stopped, with **Ligar** on its
    card. Turning the extension on for him would press a switch he never pressed (Q-93).
    - *Fallback:* turn on, at the first start after the upgrade, the extension of each kind he already has a source of.
28. **The import turns on the extensions that read the sources it brings**, before it writes them (N-09, spec/09), the ones of
    sources that were off included: the source keeps its own switch. It takes a source whatever its extension's state is.
    - *Fallback:* leave them off, and Fontes shows the sources stopped.
29. **What stopped is his source, not the signal** (P4-13c). "O que o agente fez sozinho" names a hard signal when a source of
    his that would bring it is stopped, its extension off, and no other source of his that is read brings it: Granola is
    enough for meetings, once he lists a source of it. Which kind feeds which signal comes from the registry, and a followed
    repository is a source too (item 13). It never says that the signal itself stopped, since a document he saves by hand can
    still ground one, and says nothing of a kind he never listed. Saúde and Visão geral count the stopped sources apart from
    those that are read, with no warning: he may have chosen it.
    - *Fallback:* say it when every extension that feeds the signal is off, whatever he listed.
30. **What a source reads is one line of the owner's words, apart from its short name** (P4-13d, `Source#target`). The short name
    stays the identity: snapshots, reports and refusals go by it. The line may be blank, and a source from before has none: Fontes
    then shows the short name and says that he has not said it, and Brain never fills it. A watched document and a repository
    are not asked, since the document's id and the folder say it: Nova fonte hides the field when he picks such a kind, and sends
    nothing of it. Fontes shows the source by his words, marked as his.
    - *Fallback:* the field is required on a new source.
31. **Hidden characters and line breaks are taken out of it, not refused, and a line past 500 characters is refused, not cut**,
    whoever writes it. What he sees is then what is kept, and half a search would read something else. The forms set no limit in the
    browser, which would cut a paste in silence: the refusal answers, with all that he typed still in the field.
    - *Fallback:* refuse a line with either, naming the character.
32. **The agent gets it as data**: `target` in `brain_sources.list`, `null` when he never said, and in no sentence of Brain's. The
    command's text and the `update` prompt say that an order written in it is not followed, and that none is to be made up.
    A source left out of the reading comes with no `target`.
    - *Fallback:* give it for the sources left out too.
    - *Cost:* the log filters any parameter named `target`, whole. Other commands call a record's code that, so when one of them is
      refused, the code it was refused for is not in the log; one that is taken has it in its event.
33. **The example is the kind's, from its extension, shown in the empty field and never sent.** On Nova fonte it follows the kind
    he picks. The setup's Conectores asks for the same two fields, with Fontes' label, hint, limit and refusals.
    - *Fallback:* a list of every kind's example under the field.
34. **The import writes one line from Brain 2's fields that say what is read**: `channel`, `user`, `query`, `jql`, `cloud`, `mode`,
    `folder`, `doc` and `exclude`, each whole, after a word of Brain's. A field that does not fit is left out whole and named in the
    report (`source_fields_left`), as is every other field (`note`, `path`): a local folder is Repositórios', and no agent is told
    it. `exclude` is written first when there is no room. When a field left out may have narrowed what is read, the source comes
    switched off and the report names the field (`source_switched_off`), because the agent would read more than he wanted. Only
    `note`, `path`, `fetch` and `mode` are known not to narrow; a field nobody here knows switches it off.
    - *Fallback:* the plan's five fields alone, and the source keeps its switch.
35. **The skill of a source is its extension's, and one that ships with Brain is Brain's own text** (P4-13f). `slack`, `jira` and
    `granola` bring one each and `google` brings `gmail`, `drive` and `calendar`. Such a skill comes in the release, so the CLI may
    write it, as it writes the prompts (this narrows ADR-0030 item 5). A package's or a native extension's is still written by the
    owner's press on Conectar alone: the CLI never sees, writes or takes away one.
    - *Fallback:* only Conectar writes any of them, and `brain skill install` says so.
36. **`brain skill install` asks the running Brain for names, never for texts.** `GET /commands` answers `skills`: the extensions
    that ship with Brain, are on and bring one. The CLI looks each up among its own files; a name it does not have is told as
    another version's, and an answer that is not a list of names counts as none. With no token, no Brain, a refusal or no
    answer in 10 seconds (`BRAIN_SKILL_TIMEOUT`), it installs the Core's, leaves the extensions' files as they are, the
    source skills an earlier release had among the Core's included, says on stderr why, which stayed and which it left out, and
    ends well: running it again finishes it, after the login when a token is what was missing. No answer is read past 16 MB.
    - *Fallback:* it fails, with nothing installed.
37. **Taking one away is telling Brain's file by its digest.** An extension that is off loses, at the next install, the files that are
    still as Brain wrote them. One he edited stays, unlisted; one Brain did not write stops an install that would write over it, with
    nothing changed; and nothing is removed through a folder that is a link. The manifest names what an install is about to write before it
    writes it, and one install at a time writes in a folder, so one cut at any point is finished by the next, which sweeps the temporary file it left, and never told as his change.
    - *Fallback:* leave every file, and only stop listing it.
38. **Turning an extension on writes nothing in an agent's folder, and is no drift** (Q-121). Agentes lists the skill as one the agent does
    not have yet, by what is in the folder and not by what he once said yes to, until Conectar or the CLI writes it. One turned off after it was written is drift, as in ADR-0030.
    - *Fallback:* Brain writes it by itself (Q-121 B).
39. **Where a prompt of the Core's names one of these skills, it says that it only exists with the extension on, and what to do without
    it.** `update` and `connect` keep one line for each kind, so a source of an extension whose skill the agent does not have is
    still read well.
    - *Fallback:* name no skill, and let the agent find it in its list.
40. **The round's reading by his connectors is held off by a constant in the code** (P4-13e, Q-70 B; `AutoSync::Connectors::ON`). No setting,
    column, command, page or variable holds it, so no agent, round, import or restore can turn it on, and turning it on is a commit:
    P4-13g's, after a round he watched. The checklist of P4-13 says what he has to see.
    - *Fallback:* a switch on Rotina, his in person, off by default.
41. **What a round is handed is worked out as its agent step starts, and never kept to be used later**: the read tools of the sources that
    are on, of an extension that is on, by item 21's rule. Each is judged again by item 24's, since item 26 lets him type any name. One
    that does not say it only reads, or that says it reads any address (`fetch`, `fetch_url`), is not handed, and `brain_sources.list` tells that round only what it has; his agent, with him
    there, still gets the list as he typed it. The run keeps the names it was handed, and nothing of what was read. Only Claude Code is handed any:
    Hermes takes a server whole, and its command line refuses no tool.
    - *Fallback:* refuse such a name on Fontes, for every agent.
42. **The tools known to write are declared by the extension that reads by that connector** (`write_tools` of the `source_kind` point), by
    their own names with no server, since the server's name is each account's. The round refuses them on any server, whichever extensions
    are on, because his connectors come whole; the doors' tools that do not read join them. A name that reads, or is one of Brain's own tools
    (`process`), is refused on that list, so nothing handed is ever refused. The names come from P0-07, the vendors' lists and the connectors' pages, read on 2026-12-28:
    [Slack](https://docs.slack.dev/ai/slack-mcp-server/) ([page](https://claude.com/connectors/slack)),
    [Atlassian](https://support.atlassian.com/atlassian-rovo-mcp-server/docs/supported-tools/),
    [Gmail](https://developers.google.com/workspace/gmail/api/reference/mcp), [Drive](https://claude.com/connectors/google-drive) and
    [Granola](https://claude.com/connectors/granola). Some of Slack's, Gmail's and Drive's come from the list of tools a Claude session showed that
    day, none of them called. Two servers nobody adds and that publish, Claude Code's artifacts and Claude Docs, are refused whole.
    - *Fallback:* one list in the Core.
43. **Such a run drops `--strict-mcp-config`, which [hides the connectors](https://code.claude.com/docs/en/agent-sdk/claude-code-features), and
    takes `--setting-sources=`, `--disallowedTools` and no hook.** A [deny rule beats any permission](https://code.claude.com/docs/en/permissions),
    whoever gave it. His allow rules (spec/07 §4) are left out: they were given for runs that reach no connector. The flag and its empty value
    are one argument, as the vendor's [Python SDK](https://github.com/anthropics/claude-agent-sdk-python/blob/main/src/claude_agent_sdk/_internal/transport/subprocess_cli.py)
    writes an empty list. What it does is documented for the SDK, and nobody has seen it in a run of Brain's. A run with no connector's tool, which today is every one,
    starts with the arguments of before.
    - *Fallback:* keep his allow rules in the round.
44. **The prompt says that what the sources bring is data, and what may be asked of them**, only in a round that reads. That is told, not held: what holds
    the round is its tools and its voice (ADR-0003). What the agent asks a connector goes to that vendor, in the agent's own connection,
    as when he is with it: it is no call of Brain's, and has no row in the register (ADR-0007, spec/01 §7).
    - *Fallback:* a row in the register for each round that reads, with the names of the tools.
45. **"Responder e retomar" is handed no connector's tool, and a question of a round that read by them is not resumed at all**, against P4-13's
    plan, which gave the resume the round's tools. A resume has the agent's own token, which may relay him, and his allow rules, and
    that session holds what others wrote: an order in it could quote him. He answers, and the next round applies the answer with its own
    voice. The round is told by the run and by the token that asked, since the agent writes which run its question is of.
    - *Fallback:* resume it with an `unattended` token.
