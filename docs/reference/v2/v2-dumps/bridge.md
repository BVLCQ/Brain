# v2 bridge (`brainlib/serve.py`) — routes and command allowlist (machine dump, Brain 2.63.4)

`/api/*` routes: **16**

- `/api/agent`
- `/api/agent/job/`
- `/api/cmd`
- `/api/data`
- `/api/file`
- `/api/inbox`
- `/api/inbox/remove`
- `/api/onboard/`
- `/api/onboard/job/`
- `/api/onboard/state`
- `/api/open`
- `/api/ping`
- `/api/portfolio`
- `/api/services`
- `/api/update`
- `/api/update/job/`

## `ALLOWED`

- `action`: ['close', 'drop', 'merge', 'open', 'reopen', 'update']
- `ask`: ['answer', 'drop']
- `focus`: ['apply', 'approve', 'plan', 'sync']
- `outbox`: ['approve', 'cancel', 'draft']
- `decision`: ['add', 'supersede']
- `delivery`: None
- `person`: ['add', 'alias', 'resolve', 'update']
- `process`: ['add', 'retire', 'update']
- `area`: ['add', 'update']
- `opportunity`: ['add', 'evidence', 'promote', 'score', 'status', 'update']
- `doc`: ['link', 'unlink']
- `watch`: ['add', 'edit', 'remove']
- `plan`: ['add-deliverable', 'add-goal', 'add-project', 'deliverable', 'edit', 'log']
- `progress`: None
- `publish`: ['approve', 'cancel', 'request']
- `share`: None
- `render`: None
- `search`: None
- `note`: ['add']
- `proposal`: ['accept', 'reject']
- `feedback`: ['add', 'push', 'retract', 'sync', 'withdraw']
- `files`: ['set']
- `doctor`: None

top-level entries: **23** · nested entries: **55**

## `ALLOWED_RULES`

- `doctor`: _rule_doctor
- `render`: _rule_render
- `search`: _rule_search
- `progress`: _rule_progress
- `delivery`: _rule_delivery
- `share`: _rule_share

top-level entries: **6** · nested entries: **0**

## `ICON_ROUTES`

- `/brain.svg`: ICON_SVG
- `/brain-mark.svg`: ICON_MARK
- `/brain-hero.svg`: ICON_HERO

top-level entries: **3** · nested entries: **0**
