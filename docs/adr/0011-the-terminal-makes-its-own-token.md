# 0011 — `brain auth login`: the terminal makes its own token

**Status:** accepted (interpretation of spec/03 §3, D-06, F-03, F-04 and L-02, P4-01). The owner may overrule it; the
server-minted flow below is the fallback for the login, and items 6–8 name their own.

## Context

spec/03 §3 says `brain auth login` "opens the browser, the owner clicks Autorizar, and the token comes back over a
loopback redirect". Read literally, the server mints the token and puts it in the redirect's address
(`http://127.0.0.1:<port>/callback?token=…`). A token in an address lands in the browser's history, in any extension
that reads the address bar, in a referrer, and in the logs of whatever listens on that port. Any local process can bind
a port and wait for it. OAuth's own answer for native apps (RFC 8252 with PKCE) avoids sending the secret through the
browser: only a one-time code travels, and the client proves it started the flow.

## Decision

1. **The terminal makes the token.** `brain auth login` draws 32 random bytes and keeps them. The address it opens
   (`/configuracoes/agentes/autorizar/confirmar`) carries only the token's SHA-256 digest, a one-time `state`, the
   ephemeral loopback port it listens on and an optional name. None of these is a secret.
2. **Autorizar issues by digest.** The owner's session, with CSRF and no token of any scope, issues the token as an
   owner's act (`AccessToken.issue(digest:)`). Brain stores the digest, exactly as it stores every token. A digest
   already issued issues nothing a second time.
3. **The way back carries the state alone.** The browser goes to `http://127.0.0.1:<port>/callback?state=…`. Brain builds
   that address from the checked port (1024–65535) and the checked state only, never from a URL the request names. The
   page's CSP `form-action` allows that one origin. The listener accepts only `GET /callback` with the same state
   (compared in constant time), and ignores everything else. Recusar sends `error=recusado`.
4. **A match code against forged links.** The page shows the digest's first eight characters as `XXXX-XXXX`, and the
   terminal prints the same code. A link someone else made shows a code that no terminal of the owner's printed.
5. **The token is tried once, then kept.** The terminal calls a read with the token. Only after a 200 does it write the
   CLI config (0600 in a 0700 folder, by rename). It never prints the token.

Three more readings of the spec ship with P4-01. Each is an interpretation the owner may overrule, and each names the
fallback Brain takes if he does:

6. **An Auto-sync run's token lives at most 4 hours** (`AccessToken::RUN_LIFETIME`), and the run's end revokes it sooner.
   spec/03 §3 and L-02 say a run gets its own token; they set no ceiling. The cap bounds what a run that never reports
   its end can leave behind. *Fallback:* the token is valid until the run ends, with no ceiling of its own.
7. **`via` is `cli` for any token call `/mcp` did not dispatch.** D-06 records `via: cli | mcp` without saying how Brain
   knows. Brain reads it from the transport: `mcp` when `/mcp` dispatched the call (a Rack env key no HTTP client can
   set), `cli` for every other bearer call on the JSON face, `ui` for the owner's session. A harness calling the JSON
   face straight from its own HTTP client is therefore recorded as `cli`. *Fallback:* the client names `via` in the
   request, and Brain records what it says.
8. **Relaying is on by default for every token the owner issues** (`AccessToken::DRAFT_SCOPES`, the owner's pick C of
   `cfg-agentes`, and the same tick on Autorizar). The base spec gave the `relay` scope "for the owner's own harnesses";
   every token the owner issues in person is read as one of his own harnesses' tokens, and he unticks relaying before he
   clicks when it is not. *Fallback:* relaying is off by default, and the owner ticks it per token.

## Consequences

- No token is ever in an address, a page, a log or the browser's history, and nothing that comes back to the listener
  can carry one. A process that races the listener for the callback learns nothing it can use.
- A forged link can still get a token issued if the owner clicks Autorizar without checking the code. The defaults
  limit what it gets: reading and relaying, never writing, until the owner turns writing on.
- A local process that reads another's command line (`ps` shows the address the terminal hands the browser, `state`
  included) can call the listener with that state before the owner clicks, and end the login early. It learns no token
  and gets none issued: the terminal tries a token Brain never issued, is refused, and saves nothing. It is a denial of
  service only, and the owner runs the command again.
- Configurações › Agentes issues the other way (the server mints, shows the token once, masked, with Copiar), because
  there the owner copies it into an agent's config himself.
