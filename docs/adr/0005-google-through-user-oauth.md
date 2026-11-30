# 0005 — Google through the user's OAuth consent

**Status:** superseded by [0007](0007-google-through-the-agents-connector.md) on 2026-11-30. The owner chose the
agent's Google connector over an OAuth client that Brain owns (QUESTIONS Q-01). Kept for the record.

## Context

Brain writes to Google for focus blocks (Calendar), exports and backups (Drive), and opportunity one-pagers (Docs).
In Brain 2 the user had to set up a Google Cloud project and OAuth credentials, which is exactly what made the door
unusable for non-developers. The owner ruled: "We will write to Google, just not using GCP API keys. We will use
OAuth (user)", and "never ask for GCP setup."

## Decision

1. The Brain project owns **one OAuth client** of type *Desktop app*, created once by the maintainer. Its client ID
   ships with the app. Google treats a desktop client's secret as non-confidential, and PKCE protects the flow.
2. **Conectar Google** opens the system browser on Google's consent screen. The redirect goes to a loopback URL of
   the running Brain (`http://127.0.0.1:<port>/oauth/google/callback`), the authorization code is exchanged with
   PKCE, and the refresh token is stored as a `Credential` ([ADR-0004](0004-secrets-with-rails-encryption.md)).
3. Scopes are the narrowest that work:
   - `https://www.googleapis.com/auth/calendar.events.owned` for focus;
   - `https://www.googleapis.com/auth/drive.file` for exports, backups and one-pagers, meaning files Brain created
     or files the user picked for Brain.

   Folder choice uses the Google Picker, which grants `drive.file` access to the folder the user picks.
4. Every call leaves through `Outbound`, with purpose `door.google.*`, and is logged in the egress register.

## To prove in P0-07 before this becomes accepted

- The consent screen's publishing state and its cost. In "testing", Google expires refresh tokens after 7 days and
  limits use to listed test users. In "production", the sensitive scope `calendar.events.owned` needs app
  verification. Record what verification needs (homepage, privacy policy, demo video) and the time it takes. The
  P0-07 report may recommend one of three paths: (a) production with verification; (b) per-organisation Internal
  apps; (c) for Calendar only, ICS mode, which needs no scope.
- Whether Picker works from a localhost origin.
- That the Docs API cannot create *suggestions*. If confirmed, J-05's "suggestions" become Drive **comments**
  anchored to the text, which `drive.file` allows on files Brain created. Also verify that `brain:*` named ranges
  still drive the Resumo sync.
- Revocation and re-consent from Configurações › Conexões.
