# Brain

A personal second brain for professional work. It runs on your computer and keeps what you must do, what others owe
you, the decisions you made and why, your goals and how far along they are, the processes you could improve, and
the meetings, notes and documents all of it came from. Your coding agents (Claude Code, Codex, Cursor, Hermes and
others) use the same actions through a CLI and an MCP server.

Brain observes and organises. It never writes in your name anywhere else, except through a few narrow, approved,
undoable doors: focus blocks in your calendar, exports to a folder or Drive, an opportunity's folder and documents in
Drive, and backups.

## Status

**Brain 3 is built and in its last phase**, a Rails application. What is left is in
[`docs/plan/ROADMAP-TASKS.md`](docs/plan/ROADMAP-TASKS.md). It replaces Brain 2, a Python CLI with a terminal UI and
an HTML panel.

## Stack

Ruby 4.0 · Rails 8.1 (omakase) · SQLite (WAL; primary, queue, cache and cable) · Hotwire (Turbo + Stimulus) ·
importmap (no Node in the app) · Tailwind v4 + daisyUI 5 · Solid Queue, Cache and Cable · Active Storage · the `mcp`
gem · Hindsight (memory, in a container) · Minitest, with Playwright for live evidence.

## Development

```bash
bin/setup      # bundle, databases, demo data, git hooks
bin/dev        # web + jobs + CSS watcher on 127.0.0.1:3000
bin/ci         # the whole gate: style, security, owner-data gate, tests, system tests
```

[`AGENTS.md`](AGENTS.md) covers the full process: workflow, testing, live evidence, merge rule.
[`STYLE.md`](STYLE.md) covers how the code reads.

## Documentation

- [`docs/guia/`](docs/guia/README.md): the user guide, in Brazilian Portuguese, for who uses Brain
- [`docs/product/brain.md`](docs/product/brain.md): what Brain is, and the glossary
- [`docs/product/decisions.md`](docs/product/decisions.md): the owner's rulings, which win every conflict
- [`docs/spec/`](docs/spec/): the functional spec
- [`docs/design/`](docs/design/): UI style (Tailwind + daisyUI) and the keyboard contract
- [`docs/adr/`](docs/adr/): architecture decisions
- [`docs/MASTER-PROMPT.md`](docs/MASTER-PROMPT.md): where the building agent starts
- [`docs/plan/`](docs/plan/README.md): roadmap, phases, open questions and Jira cards
- [`docs/engineering/`](docs/engineering/): stack, reference apps, workflow, testing, live testing

## Privacy

Everything stays on your machine. What Brain sends goes through one gateway that logs every request: memory
providers you consented to, and GitHub for updates and the extension catalog. Google is reached only by your own agent, with
its own connector, for the doors you approve. Every example in this repository uses a fictional bakery, never
real people or companies.

## License

MIT. See [`LICENSE`](LICENSE).
