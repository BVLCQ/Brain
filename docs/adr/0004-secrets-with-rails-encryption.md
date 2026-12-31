# 0004 — Secrets with Rails' own encryption

**Status:** accepted (interpretation of M-05 and B-12).

## Context

M-05 says to save secrets in Rails credentials, for parity across every OS. B-12 says settings are screens that
agents can also change, and secrets never show up in views or logs. Rails credentials
(`config/credentials.yml.enc`) are edited by developers, not written by the running app every time a user pastes an
API key. So secrets need a store the app writes at runtime that still uses Rails' encryption and works the same on
macOS, Linux and WSL2, with no OS keychain.

## Decision

1. At install, each Brain instance generates its own `master.key` (mode 0600) in its data directory, never in the
   app directory. The instance's credentials file holds the Active Record encryption keys.
2. User secrets are rows of a `Credential` model, with `encrypts :value`. Examples: the LLM provider key, embedding
   keys, the GitHub token, the team hub token.
3. A secret is written through its settings screen, the CLI or MCP. It is **never read back** through any face.
   Screens show only "definida" or "ausente" and offer replace or delete. Logs filter it
   (`filter_parameters`), and jobs pass a credential id, never the value.
   *Amended by P4-15 (2026-12-31): for the one face that takes SQL, `brain_query`, the database itself refuses (below).*
4. The Hindsight container needs some keys as environment variables. Brain writes **only the exact `HINDSIGHT_API_*`
   slot variables** to a 0600 env file in the data directory just before it starts or recreates the container, and
   deletes that file once the container is up. Unrelated credentials (GitHub, team hub, etc.) are never mounted or
   written to container env files, and the file never sits in a world-readable place.
5. Backups include the encrypted rows, but not `master.key`. A restore on another machine asks for the backup's
   recovery key, which the setup wizard shows once, in its last step "Pronto", where the setup ends only after "Guardei" (P-16), and the owner saves.

## Consequences

- Identical behaviour on every platform, using only Rails built-ins.
- Losing `master.key` loses the secrets, not the data. The owner re-enters keys, and Health has a check for it.
- `master.key`, `.env` files and the data directory are never read, printed or committed by agents (AGENTS.md
  guardrail).

## Amendment (2026-12-23, P-20): no recovery key

Item 5's second sentence no longer holds. The owner answered Q-40 with D: a backup has no recovery key, and the setup shows
none. Backups still include the encrypted rows and never `master.key`. So a restore on the same computer opens them, and on
another one the owner pastes the providers' keys again, as he does whenever `master.key` is lost. Nothing else in a copy is
encrypted, so nothing else needs a key.

## Amendment (P9-02, interpretation of M-05, B-12, P-10, C-07): the keys of Brain 2

The owner can overrule each of these.

1. **They come after the import, by a press of their own.** The import never opens `config/.env`. On its page, once there is something here,
   one press reads the names and one yes stores the keys, at any time.
2. **An import never makes the memory send.** A key comes with its provider only to a slot today's mode does not run and whose provider he
   has not chosen. For any other slot he chooses the provider in Memória first (P-10), and the key then comes to it.
3. **A key that is here is never written over by one of Brain 2.** He replaces it in Memória, one by one, so nothing asks him to tick a box.
4. **There is no Desfazer.** A stored key is given back by no face (item 3), so undoing could not show what it takes away.
5. **A name that may be a value is not shown.** A key pasted alone in the file, whose end is `=`, reads as a name. Shown by name are only
   those Brain knows: the variables of the memory that Brain 2 wrote, Google's and GitHub's. The rest are counted.
6. **A key comes only when his two files say the same provider.** `brain.toml` has the choice, and `config/.env` may say another in the
   `HINDSIGHT_API_*_PROVIDER` and `*_BASE_URL` of the same part, which is where the key was really sent. The reader compares them with the
   provider's own name, wire and hosts, and only yes or no leaves it. Where they differ, where a line of them does not read, or where a name that
   providers share comes with no address, the key does not come and the gate says so. A file with none of those lines leaves the word to `brain.toml`,
   and the gate says so before his yes.

## Amendment (2026-12-31, P4-15): the database itself refuses to read a secret

`brain_query` takes a caller's SQL, and item 3 was held there by reading the text of the statement. That reading missed names in single
quotes (`FROM 'credentials'`), names after a quoted alias such as `"'"`, and `sqlite_dbpage`, which gives the raw pages of the file. What
could come back was a value encrypted at rest or a digest, never a key in clear, and item 3 forbids those too.

1. **SQLite judges what a statement reads**, through the authorizer of the connection that `brain_query` opens and closes for it
   (`Brain2::Index::Wall`). It is given the names SQLite resolved, so the spelling does not matter. The reading of the text stays in front,
   only to refuse a plain mention without running it.
2. **What may be read is a list, and not what may not.** A table that is on neither list is shut, and a test fails until it is put in one. A column
   whose name sounds like a secret, on a table that may be read, needs its reason written in that test.
3. **Shut are** `credentials`, `access_tokens` and `devices`, and every way SQLite has round a table: its raw pages, its statistics, the pragmas read
   as tables, and loading a library.
