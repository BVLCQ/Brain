# 0016 — The readings of connecting agents

**Status:** accepted (interpretation of F-09, U4 and spec/07 §6, P4-08). The owner may overrule any item, and each one
names its fallback.

## Context

Conectar writes into files that belong to the owner's agents: their MCP config, a skill folder, and later a hook. These
files sit in his home, next to his other servers and Brain 2's own entries. Spec/07 §6 lets Brain register over HTTP with
a header, or over `brain mcp` on stdio. It asks for a marked block where the format allows one, and it forbids writing
the token into a file the agent syncs to a cloud. The agents matrix (P0-06) shows that all four agents can run a stdio
server. Brain 2 registered Claude Code and Hermes by running their own `mcp add`, and wrote Codex and Cursor files
directly.

## Decision

1. **Stdio, with a token file, for every agent.**
   - The registration is the `brain3` wrapper, by its absolute path, run as `mcp --url <this Brain> --token-file
     <file>`.
   - The token lives in `~/.config/brain/agents/<harness>.token`, 0600, in a 0700 folder, next to the CLI's own config.
     No agent config, and nothing a dotfiles folder might push, ever holds a token.
   - *Fallback:* HTTP with an `Authorization` header in the agent's config, for an agent the owner names, accepting the
     token in that file.
2. **Brain edits the config file itself, for all four agents.** It does not run the agent's own `mcp add`.
   - One code path, with no agent program to run, and testable against a fake home with no binaries.
   - The cost is a race: an agent that is open can rewrite its file. Brain re-reads the file just before the rename,
     and writes nothing if it changed. An agent that later overwrites Brain's entry from its memory shows as drift in
     Testar agora and in Saúde's daily check.
   - *Fallback:* `claude mcp add-json --scope user` and `hermes mcp add`, run with the registration's config folder.
3. **The marked block, where the format has comments.**
   - Codex's TOML and Hermes's YAML get a block between Brain 3's own marks. These marks differ from Brain 2's, so
     neither removes the other's block.
   - JSON (Claude Code, Cursor) has no comments. There the `brain3` entry is the mark, and Brain treats it as its own
     only when the entry reads this harness's token file.
   - A `brain3` server that is not Brain's is never overwritten.
   - A JSON file keeps its content as it parses, in its order, but it is written back indented by two spaces, as the
     agents write it. A hand-formatted `mcp.json`, minified or indented by four, comes back reformatted.
   - *Fallback:* a key of Brain's own inside the JSON entry, if an agent turns out to keep unknown keys. For the
     formatting, the entry spliced into the original text.
4. **Codex's TOML is read line by line.** Ruby ships no TOML parser, and no gem is added for one file.
   - Brain refuses a root `mcp_servers` value, whether an inline table or dotted keys, because a table of Brain's there
     would make the file invalid.
   - It appends its table at the end of the file, and keeps everything outside its block byte for byte.
   - *Fallback:* a TOML gem, if a real config shows a shape the line reader misjudges.
5. **Hermes's YAML is never rewritten through Psych**, which would drop the comments.
   - The block goes under the root `mcp_servers:`, at the indent of its servers. When there is none, the block brings
     its own `mcp_servers:` at the end.
   - Any other shape (`mcp_servers: {}`, a flow mapping) is left for the owner to edit.
   - Psych only reads. The new file must parse as the old one plus Brain's server, or nothing is written.
   - *Fallback:* rewrite a `mcp_servers: {}` line into a block, keeping a way back.
6. **Cursor has no config folder.** With `CURSOR_CONFIG_DIR` set it still loaded the home's servers (the matrix, §3.3), so
   a registration of Cursor that names a folder is refused. Claude Code (`CLAUDE_CONFIG_DIR`), Codex (`CODEX_HOME`) and
   Hermes (`HERMES_HOME`) take one, and the skill follows it (`<folder>/skills/brain3`). *Fallback:* none until Cursor
   isolates its servers.
7. **The config folder must be a folder the owner already has**, inside his home and not the home itself. It may not be,
   hold, or sit inside Brain's data folder or Brain's tokens folder. Brain never creates it. *Fallback:* create a missing
   folder on Salvar, 0700.
8. **"CLI on PATH" never edits a shell profile.** The registration calls the wrapper by its absolute path, so the agent
   needs no PATH. Conectar's CLI step reports whether the wrapper is there and whether the PATH holds its folder.
   *Fallback:* a marked block in the shell profile, if an agent's skill needs the bare command.
9. **Desconectar removes what Brain wrote, and leaves the rest:**
   - only Brain's own server;
   - the token file;
   - the skill files that are still as Brain wrote them, with their folders once they are empty;
   - a config file that ends up empty.

   It leaves an agent's own folder, a skill file the owner changed, and anything that is not Brain's.

## Consequences

- Connecting and disconnecting leave every other byte of the agent's files as it was (the per-agent tests in
  `test/models/harness/connection_test.rb`).
- The bridge (`brain mcp`) must be installed for an agent to reach Brain. That is the installer's wrapper, or a
  checkout's `bin/brain` in development.
- Conectar's job (P4-08c) and Saúde's drift check (P4-08d) word every refusal for the owner, by its reason.
