# 0019 — The readings of sources

**Status:** accepted (interpretation of G-03 as amended by N-02, G-04, spec/07 §7 and spec/03 §5, P4-07 part A).
The owner may overrule any item, and each one names its fallback.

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
   - *Fallback:* Brain 2's fixed window, `max(now - window, last - 2h)`, which reads the window again on every run.
2. **A quiet window is a good read.** `sem_novidade` moves the last read and clears the failures, as Brain 2's
   `--empty` did. Spec/07's "empty pulls" are a connector that returned nothing by error, which the agent reports as
   `falhou`, with the message.
   - *Fallback:* none needed; counting a quiet channel as a failure would put every quiet source on Saúde.
3. **Only a source that is read takes a report.** A source that is off, or whose extension is off, is not read (G-03,
   spec/11 §5.2), so a report for it is refused, as is a key not on Fontes. Until the source extensions land (P4-13),
   their kinds' sources are listed apart (`left_out`, `extensao_desligada`), as Fontes shows them off.
   - *Fallback:* read the kinds of extensions not installed yet as the Core's, until P4-13.
4. **A report is any presence's fact, never undone.** Recording what was read is the point of the unattended run; a
   report changes only the source's read history (last read, failures, error), never what is read or how, so it needs
   no owner. It is an event, sourced to the source's key, and the next read counts over it.
   - *Fallback:* an undo that restores the history as it was before the report.
5. **The error is untrusted text.** It is kept as one plain line: terminal escapes, controls and line breaks out, a
   credential inside an address (`https://user:token@host`) dropped (Brain 2's repos.py:42), at most 500 characters.
   - *Fallback:* none needed.
6. **Sensitive folders are the machine's own and the home's hidden ones.** Repositórios refuses `/etc`, `/usr`, `/bin`,
   `/sbin`, `/System`, `/dev`, `/proc`, `/sys` and `/boot`, and the home's hidden folders and `Library`, with anything
   inside them, read through their links: a repository there (`~/.password-store`, `~/.dotfiles`) holds settings or
   secrets, which a snapshot would copy into Brain. A clone is a `.git` folder with its `HEAD`; a worktree, a `.git` file
   that starts `gitdir:`.
   - *Fallback:* a list of named folders only (`~/.ssh`, `~/.gnupg`, `~/.config`).
