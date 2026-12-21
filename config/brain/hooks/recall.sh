#!/bin/bash
# Brain's recall hook (spec/05 §5, H-05): what a coding agent runs on each of the owner's prompts. It posts the agent's
# own envelope, as the agent hands it on stdin, to this Brain and prints what comes back: the context Brain recalled,
# already sanitized and framed as untrusted data (Memory::Hook). Shell and curl only, so it runs wherever the agent does.
#
# Silent and fast whenever anything goes wrong, the app being down included: nothing is printed and the exit is 0, so the
# hook never blocks a prompt and never errors into it. A refusal or an empty answer is silence too.
#
# Conectar writes the entry that runs this script with, in its environment (spec/07 §6):
#   BRAIN_HOOK_URL          this Brain's address, on loopback
#   BRAIN_HOOK_TOKEN_FILE   the agent's token file (Harness::TokenFile), read here, never passed as an argument
#   BRAIN_HOOK_TIMEOUT      seconds the whole call may take (optional; 5)
set -u
umask 077

url="${BRAIN_HOOK_URL:-}"
token_file="${BRAIN_HOOK_TOKEN_FILE:-}"
timeout="${BRAIN_HOOK_TIMEOUT:-5}"

command -v curl >/dev/null 2>&1 || exit 0
[ -n "$url" ] && [ -r "$token_file" ] || exit 0

# The first line of the token file is the token. It reaches curl through a pipe, from a shell builtin, so it is in no
# argument and in no process list; the header file curl reads is never on disk.
token="$(head -n 1 "$token_file" 2>/dev/null | tr -d '\r\n')"
[ -n "$token" ] || exit 0

# stdin, the agent's envelope, goes to Brain as it came. curl prints nothing of a refusal (-f), waits at most the
# timeout (-m), and the answer is held before it is printed, so an oversized one is cut rather than streamed.
answer="$(curl -s -f -m "$timeout" \
  -H 'Content-Type: application/json' -H 'Accept: application/json' \
  -H @<(printf 'Authorization: Bearer %s' "$token") \
  --data-binary @- "$url/hooks/recall" 2>/dev/null)"
status=$?

[ "$status" -eq 0 ] && [ -n "$answer" ] || exit 0
[ "${#answer}" -le 8192 ] || exit 0

printf '%s\n' "$answer"
exit 0
