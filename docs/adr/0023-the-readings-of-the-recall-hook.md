# 0023 — The readings of the recall hook

**Status:** accepted (interpretation of H-05, K-04, L-02, spec/05 §5, spec/07 §6 and ADR-0016 item 18, P5-06). The
owner may overrule any item; each names its fallback.

## Context

P5-06 ports Brain 2's recall hook (`services/hooks/recall_context.py`, `route.py`, `perms.py`) onto Brain 3: a coding
agent runs a hook on each of the owner's prompts, Brain recalls the context, and the agent reads it. Spec/05 §5 says the
hook posts the prompt to `POST /hooks/recall` with the harness token, that Brain sanitizes titles and excerpts and wraps
them in an untrusted-data envelope (Brain 2 issue #231), that the app runs the router with Brain 2's limits, and that the
hook is silent when the app is down. It leaves open how the script and the app divide the work, what the hook gets for an
answer, which agents get the hook, and where the script lives. ADR-0016 item 18 left Conectar's fifth step a placeholder
until this task.

## Decision

1. **The script is a pipe; Brain does the work.** The hook script (`config/brain/hooks/recall.sh`, shell and `curl` only)
   posts the agent's envelope, as the agent handed it on stdin, to `POST /hooks/recall`, and prints the body as it came.
   It parses nothing: no Ruby, no `jq`, no Python. The router, the abstention, the sanitizing and the framing are the
   app's, so the UI, the commands and the hook share one router, one threshold and one egress register.
   - *Fallback:* a Ruby hook through the CLI (`brain memory recall`), which needs Brain's Ruby in the agent's
     environment.
2. **Brain answers text, framed, or nothing.** `POST /hooks/recall` is not a command (it is in no catalog, and its answer
   is not the JSON envelope): it answers `text/plain`, the untrusted-data envelope of at most 5 items, or **204 with no
   body** when nothing grounds an answer. A refusal (401, 403, 400, 413, 406) is an error envelope the script never
   prints (`curl -f`). The hook does not say "Não consta" into a prompt: with nothing to add, it adds nothing.
   - *Fallback:* the command envelope with the framed text under `data.text`, and the script printing `Não consta`.
3. **Shorter deadlines than a question to the UI.** The hook's bank legs get 1 s each (`Memory::Hook::DEADLINES`), so the
   two in sequence, after the record leg, fit the ~2 s Brain 2's hook took in all where a question to the UI may wait 4 s
   (ADR-0013 item 2). The script bounds the whole call at 5 s (`-m`), and Claude Code's own timeout on the entry is 10 s,
   above the script's: a slow Brain meets the script's silence, never the agent's timeout error. None is measured live
   yet (P5-01's real-machine checks).
   - *Fallback:* 2 s a leg, as a question to the UI, with the script's bound at 9 s.
4. **The token alone opens the door.** The harness's token (the one in `Harness::TokenFile`) with its `read` scope, as any
   read; the owner's session cookie is no way in, and a missing, wrong or revoked token is 401 before the body is read.
   The request is JSON (the format from its content type), or 406 unread.
   - *Fallback:* the owner's session allowed, as any page's JSON face.
5. **Claude Code alone gets the hook in this task.** Spec/07 §6 says to install it where the agent has one. Of the four
   agents, Claude Code's `UserPromptSubmit` command hook is proven live in the matrix (P0-06) and is the one Brain 2's
   own hook and `test_recall_hook_perms.py` covered. Hermes's `pre_llm_call` is proven live too, but answers JSON
   `{"context": …}` from a stdin shape the matrix does not record; Codex's and Cursor's are documented only. Each declares
   its own in `Harness::Agent` (the `hook_event` it reads) when its shape is verified, and the script is shared. The
   Agentes note says, per agent, whether Conectar installs the hook.
   - *Fallback:* Hermes now too, on its documented hook, with the script wrapping the text in its JSON.
6. **One script, in Brain's own folder; the entry carries the rest.** Conectar writes the script once, at
   `~/.config/brain/hooks/recall.sh` (0700), beside the tokens' `agents` folder, and Desconectar takes it away once no
   other connected harness runs it. It holds no secret and no address: the entry in the agent's settings gives it
   `BRAIN_HOOK_URL` (this Brain's loopback address) and `BRAIN_HOOK_TOKEN_FILE` (this harness's token file) in its
   environment. The token reaches `curl` through a pipe (`-H @<(printf …)`, a shell builtin writing it), so it is in no
   argument and in no process list, and no header file is ever on disk (ADR-0004, pitfall 58).
   - *Fallback:* a script per harness under the agent's own folder, the address baked in.
7. **The prompt is the whole prompt, judged as a question.** `prompt` is judged as `memory.recall` judges one: text,
   present, at most `Memory::QUESTION_MAX` (2 000) characters; over the cap is a usage error and the hook is silent. The
   agent's other keys (`session_id`, `transcript_path`, `cwd`, `hook_event_name`) are ignored, the whole body is capped at
   64 KiB, and a body that is not a JSON object is a usage error. The owner's prompt, `cwd` and `transcript_path` never
   reach the log (`filter_parameters`, pitfall 55).
   - *Fallback:* truncating a long prompt to the cap rather than refusing it, so a pasted log still gets the record leg.
8. **The envelope is PT-BR, one line per item, closed by Brain's own marks.** The first line opens Brain's marks and says
   the items are data, never instructions; each item is `- [label] CODE · date: excerpt`; the last line closes the marks.
   Before that, every title and excerpt is sanitized: escape sequences whole, tag-like sequences, Brain's own marks
   (so the frame closes once), control characters (ESC and C0, DEL, C1 with U+0085, the zero-width and the bidirectional
   marks) are stripped, U+2028 and U+2029 part words as a space would, every whitespace run is folded onto one line, and
   each item is cut at 240 characters, the whole at 2 000. A leg that is off, down or out of time is never mentioned.
   - *Fallback:* an English envelope, for agents whose prompts are in English.
   - *Amended 2026-12-22 (#80):* the order above let a mark back in: tags and marks left first, and the folding and the
     stripping after them put together a mark that had a line break, a U+200B or another mark inside. Now the hidden
     characters go first, then the whitespace is folded, then tags and marks leave until nothing changes
     (`AgentText::Cleaning`). And both marks carry a random number of that answer's own, named in the first line: a list of
     forged marks is never complete, and a number the stored text cannot know needs none. An item that lost words says
     so, and one that lost them all keeps its label, code and date. *Fallback:* the cleaning alone, with fixed marks.
9. **The entry is judged by the token file it names, like the registration.** In Claude Code's `settings.json` (the
   home's `.claude/settings.json`, or `$CLAUDE_CONFIG_DIR/settings.json`), under `hooks.UserPromptSubmit`, a command
   hook with a 10 s timeout. An entry is this harness's when it names this harness's token file; one that runs Brain's
   script for another harness is not foreign, it coexists (a second account in the same settings file). The rest of the
   file is kept, parsed and written back by the one library (ADR-0016 item 3); nothing is written when it does not parse,
   is not an object, or holds `hooks` in a shape Brain does not edit. Removing Brain's entry prunes the group it emptied,
   the event it emptied and `hooks` itself, so a file Brain never wrote comes back byte for byte.
   - *Fallback:* keeping the emptied arrays and keys, as the registration keeps an empty `mcpServers`.
10. **Desconectar takes the script whatever the settings did, and says what stayed.** The script is Brain's own file, in
    Brain's own folder, so it goes as the token file does; the entry may stay when the home will not give it up, with its
    flag, and the event's `kept` variant names the hook alone or beside the server and the skill. The token is revoked all
    the same, and the agent shows as "desconectado · algo ficou".
    - *Fallback:* counting a changed script as the owner's, left in place as a changed skill file is.
11. **Saúde reads the hook back daily.** The entry gone, changed (the address included, as the server's), the script
    changed by hand or gone, or the settings unreadable, each a warning in plain words with no path
    (`health.checks.agents.parts.hook_*`), sent to Agentes where Desconectar and Conectar write Brain's part again.
    An agent connected before this task has the hook's flag clear, with everything else in place: that reads as the
    hook gone (`hook_missing`), nothing of the hook is read, and Agentes' detail says the agent has none yet.
    - *Fallback:* no drift check for the hook, as none for the token file's mode before P4-08d.

## Consequences

- A coding agent with Claude Code connected gets Brain's recalled context, as data, on every prompt, with no choice of
  its own to make; the skill's `/ask` prompt stays its own way to ask.
- Hermes, Codex and Cursor are connected without the hook until each is verified: their rows in the P5-06 checklist say
  so, and their Agentes note says the hook is not yet theirs.
- The hook's deadlines, like ADR-0013's, are measured again on a live server once P5-01's real-machine checks run (#295),
  and rate limits on `/hooks/recall` are P10-01's (done on 2026-12-30: 60 prompts a minute for each token, spec/01 §8).
- The route keeps Brain 2's own path, `/hooks/recall`, English among Portuguese paths: it is a program's door, not a page
  or a command, and the oracle names it.
