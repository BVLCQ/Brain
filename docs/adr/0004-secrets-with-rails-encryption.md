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
