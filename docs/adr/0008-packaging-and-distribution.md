# ADR-0008 — Packaging and distribution

## Context

Brain must install with one command on a non-developer's machine without Homebrew, Xcode Command Line Tools, `gcc`, or `make` (B-03, L-03). P0-04 measured the two candidate packaging variants on macOS arm64 and clean Ubuntu 24.04 (`docs/reports/install-spike.md`):

- **Ruby:** `mise` installs a precompiled Ruby `4.0.10` with zero compiler on macOS arm64 (24.3s, 38.6 MB), Linux arm64 (6.4s, 97.0 MB), and Linux x86_64 (8.2s, 99.0 MB). Upstream `jdx/ruby` does not publish a precompiled `x86_64` macOS binary (`ruby-4.0.10.macos.tar.gz` is arm64-only).
- **Variant (b) (`bundle install` with precompiled platform gems only):** failed on both Ubuntu 24.04 (`exit 5`, 8s) and macOS arm64 (`exit 1`, 18.5s). Twelve gems in the skeleton — including `puma`, `bootsnap`, `msgpack`, `nio4r`, and `websocket-driver` — ship source-only C extensions.
- **Variant (a) (per-platform release tarball with vendored `vendor/bundle` + precompiled assets):** succeeded with zero compiler on both macOS arm64 (63 MB tarball, ~68s cold boot to `/up` 200) and Ubuntu 24.04 arm64 (79 MB tarball, 10s after base utils to `/up` 200), provided the tarball is built with the exact same `mise` Ruby ABI used at runtime.
- **Fallback (container image):** `ruby:4.0.10-slim` is 297.5 MB before app code (~500 MB built) and forces a container runtime even for `memory: none`.

## Decision

1. **Ship Brain as per-platform release tarballs on GitHub Releases (Variant (a))** containing the application code, precompiled Propshaft/Tailwind assets, and a prebuilt `vendor/bundle` (`BUNDLE_WITHOUT="development:test"`, gem caches stripped), accompanied by a `SHA256SUMS` manifest.
2. **Build every release tarball with the exact `mise`-installed Ruby version** pinned in `mise.toml` on matching GitHub Actions runners (`macos-latest` arm64, `ubuntu-24.04` x86_64, `ubuntu-24.04-arm` arm64) so compiled extension directories match the runtime Ruby ABI identically.
3. **Install Ruby via `mise`** inside `script/install` into `~/.local/bin` and `~/.local/share/mise`, with zero `sudo` and zero compiler.
4. **Keep `config/database.yml` pointed at `BRAIN_DATA_DIR`** (separate from the unpacked release directory) so updates swap versions cleanly and roll back atomically (spec/08 §5). Include `tzinfo-data` as a fallback so minimal Linux/WSL2 environments without system `tzdata` still boot.
5. **Intel macOS (`x86_64-darwin`):** since `jdx/ruby` does not ship a precompiled `x86_64` macOS Ruby, either build and attach a precompiled `x86_64-darwin` Ruby archive in Brain's release workflow when an Intel runner is available, or route Intel macOS to the container fallback (`ruby:4.0.10-slim`).
6. **Container image stays a documented fallback**, never the default install path.

## Consequences

- Users never compile Ruby or C extensions and never see Homebrew or Command Line Tools prompts.
- Release CI must run a matrix of platform builders (one per supported OS/arch) and publish checksummed tarballs; each tarball is ~65–80 MB.
- Updating Ruby or native gems requires publishing a new release tarball built with that exact `mise` Ruby pin (already standard for GitHub Releases).
- The acceptance target in `docs/spec/08-install-and-operations.md` §1 is grounded in real measurements rather than guesses.

## Status

Accepted (interpretation of B-03, B-05, B-06, L-03; backed by P0-04 spike in `docs/reports/install-spike.md`).

## Amendment (P8-01): the first release ships three platforms; Intel macOS follows

P8-01 builds the release (`script/release`, `.github/workflows/release.yml`) for the three platforms that have a
precompiled mise Ruby, the ones [ADR-0009](0009-delivery-through-the-local-pipeline.md) and `testing.md` §8 list:
`macos-arm64`, `linux-x86_64` and `linux-arm64`. Decision 5 is not built yet:

1. **Intel macOS (`x86_64-darwin`) is a follow-up task (P8-11)**, not part of P8-01. Neither option of decision 5
   exists today: Brain has no `x86_64-darwin` Ruby archive of its own, and the container fallback has no installer
   path. Until P8-11 lands, `script/install` (P8-02) tells an Intel Mac that it is not supported yet, rather than
   compiling Ruby.
2. **Runners.** Decision 2 named `macos-latest`, `ubuntu-24.04` and `ubuntu-24.04-arm`. The release pins
   `macos-15` with `MACOSX_DEPLOYMENT_TARGET=14.0`, so the compiled gems load on macOS 14 (spec/08 §8) and the
   build does not move when `macos-latest` does, and `ubuntu-22.04` and `ubuntu-22.04-arm`, so glibc 2.35 is the
   baseline and Ubuntu 22.04 and Debian 12 run the tarball as well as 24.04.
3. **`tzinfo-data`** (decision 4) is an unconditional gem, so every tarball carries the zone data.

Everything else in the decision holds.

## Amendment (P8-02): how the installer lays the release out and starts it

`script/install` (spec/08 §2) consumes the P8-01 assets. Its readings of the decision:

1. **Two folders.** The data directory stays where spec/01 §3 puts it. The release goes to an app folder of its own,
   `${XDG_DATA_HOME:-~/.local/share}/brain-app/` (on macOS `~/.local/share/brain-app/`, beside mise and the CLI's
   `~/.local/bin`), as `versions/brain-<version>-<platform>/` with a `current` link, so decision 4's swap and switch-back
   (P8-05) move one link and the data directory never holds code. Uninstall removes the app folder and keeps the data.
2. **The instance's secrets** (ADR-0004): production reads `master.key` and `credentials.yml.enc` from
   `BRAIN_DATA_DIR` when it is set; without it, Rails' own paths hold. The release ships neither file.
3. **Plain HTTP on loopback.** Brain is served over plain HTTP on `127.0.0.1`, installed or previewed, so production
   neither assumes nor forces TLS; it does only with the preview switch (`BRAIN_PREVIEW=1`), for a preview put behind
   a TLS-terminating proxy. Bootsnap's cache and the server's pid file live under `<data>/tmp/`, so the release
   folder is not written to at run time by them.
4. **No service manager, no failure.** Where launchd's GUI domain or a systemd user session is not reachable (a
   container, WSL2 without `systemd=true`), Brain starts detached and the installer says so; the icon (P8-03) starts
   it later. Turning systemd on in WSL2 needs root, so the installer explains it instead of doing it.
5. **The ruby the service runs** is the absolute path `mise where ruby@<pin>` gives, written into the launchd agent or
   the systemd unit, so the running Brain never depends on mise's shims or on the owner's shell. An update that
   changes the Ruby pin rewrites the service (P8-05).
6. **The instance name** in `app.brain3.<instance>` is `default` until a second instance on one machine is a need.
7. **What the installer trusts from the shell.** Nothing of Brain's own: `PORT`, `BINDING`, `BRAIN_PREVIEW`, Rails'
   and Bundler's variables are cleared, the detached start runs under `env -i` with the service's environment only,
   and everything it writes, the log included, is the owner's alone (`umask 077`). The service's own environment sets
   `BRAIN_PREVIEW` and `BRAIN_PREVIEW_HOSTS` empty, so a systemd user manager that imported them from a session
   passes nothing on (#223). It prefers its own mise in `~/.local/bin`, and takes that one or another from PATH only
   at the pinned version or newer; an older one is replaced by the pinned download. `current` moves only after the
   new version's Ruby is in place, the running Brain is stopped and the databases and the port are ready, just
   before the service is registered, so a failure before it leaves the old version beside the service that names its
   Ruby. A release folder must be `https://` or `file://`, and a redirect must stay on `https`.

The clean-install jobs build a release from the commit under test and install it through `BRAIN_RELEASE_URL`, so
neither waits on a published release; without that, the post-merge Install job would stay red until a release
existed, and `script/release` refuses to tag while Install is red.

## Amendment (P8-03): the icon, the command and the installable app

`brain open`, the icon and the PWA (spec/08 §3) sit on the P8-02 layout. Their readings of the decision and of B-10:

1. **Brain 3's names until the switch.** Spec/08 §3 says `Brain.app` and `brain`, but B-10 names the new app "Brain 3"
   while Brain 2 is installed, and Brain 2's own icon is `Brain.app` and its CLI is `~/.local/bin/brain`. So the icon is
   `~/Applications/Brain 3.app` (bundle ID `app.brain3.launcher`), `brain3.desktop` and a "Brain 3" Windows shortcut,
   the command is `~/.local/bin/brain3`, and `~/.local/bin/brain` is written only when it is absent or already Brain 3's
   and no other `brain` is on PATH, which it would shadow.
   Each carries a mark, and one without it is never written over. The switch (P9) renames them.
2. **The command is a script, not a link.** `~/.local/bin/brain3` sets `BRAIN_DATA_DIR` and `BRAIN_APP_DIR`, clears
   Ruby's and Bundler's variables, and runs `current/bin/brain` with the absolute Ruby the service runs, so it needs no
   Ruby on PATH and follows `current` across updates. An update that changes the Ruby pin rewrites it with the service
   (P8-05).
3. **One source for the service's environment.** The installer writes `service_environment` to `<data>/service.env`
   (0600); `brain open` replays it, with `HOME` only, when it must start Brain with no service manager, and so does the
   background update check.
4. **The launcher is plain Ruby in the release** (`lib/brain/launcher/`). Brain 2's art is `public/icon.png` (the one
   image path the owner-data gate allows outside the mockups), from which the macOS `.icns` is built at install, plus
   a prebuilt Windows `.ico` in `icons/`, which Zeitwerk ignores. It opens no connection: `bin/brain` asks `/up` and passes the answer in, so the library stays inside
   `OutboundOnlyTest`. Every tool it runs gets an argument list, never a shell, and whatever must stay out of a process
   list goes on stdin (osascript, PowerShell) or in the environment (`WSLENV`).
5. **The installable app's three files answer without a session** (spec/01 §8): `Rails::PwaController` sits outside
   `ApplicationController`, and `/parado` opens itself with `allow_unauthenticated_access`. None holds anything of the
   owner's.

## Amendment (P8-05): an update never touches the live databases

Decision 4 (the swap and the switch-back are atomic) is built as renames, after two review rounds showed that a boot-time
restore of a backup over live databases has to guess whether the updater is alive (a pid is recycled), whether the backup
is durable, whether anyone wrote since, and whether a file is busy. Every patch added another guess. The updater is
rebuilt around rules that need none (spec/08 §5 has them in full):

1. **Never migrate the live files.** The migration runs on a consistent copy (`VACUUM INTO`, no `-wal`) in
   `<data>/update/staging-<job>/`, with that folder as the release's `BRAIN_DATA_DIR`. A failed migration removes only the
   copy; the live data were never touched.
2. **Flush before going live**: every staged file and folder (`F_FULLFSYNC` on macOS), and every write of the journal.
3. **Go live by renames only**, journaled and flushed in order: `staged`, `storage_swapped`, `current_swapped`, `started`,
   `done`. The storage that was live is kept as `update/previous-<job>/storage`.
4. **Reconciliation at boot only renames.** It judges the updater by the lock the updater holds for its life (the boot id
   and the pid only before the updater takes the job over), never by a pid alone. Past the link swap, with the folders as
   the forward renames left them, it goes forward; before it, back by renames; never a copy, a delete, or a restored
   backup. The way back has its own state, `rolling_back`, written before its first rename, so a way back cut short (the
   updater's or reconciliation's own) is finished going back.
5. **A done job is final.** If the updater dies after the new version serves, the running app closes the job as done;
   what the owner wrote on the new version is never rolled back. A health failure inside the updater goes back by the
   same renames, keeps what the new version wrote in `update/failed-<job>/`, and ends the job before it starts the old
   version.
6. **A refused boot exits 0**, so the service managers do not loop, and the icon says why in PT-BR.

The pre-update copy stays as `update/backup-<job>/`, flushed, restored by nothing; the newest two of each kind of an earlier
update's folders are kept after a later success, and an update that ended refused keeps all of its folders. The updater has no gems: the copy and the post-migration check run
through the new release's own bundle (`lib/brain/updater/snapshot.rb`).

## Amendment (#383, interpretation, 2026-12-26): one login service per data folder

Item 6 of the P8-02 amendment left the instance name at `default` until a second Brain on one machine was a need. It is: with one name, the
Brain installed last took the other's service, and one loaded with its file gone could not be told apart.

1. **The standard data folder keeps `app.brain3.default`; any other has `app.brain3.<12 hex digits>`**, the start of the SHA-256 of
   its resolved address. The usual install sees no change at all, not even in its files. *Fallback:* every folder gets a name of its own,
   and every installed Brain moves once.
2. **Only the installer gives a name.** It records it in `<data>/service.env`, and the launcher reads it there rather than working it out again,
   so one place decides. Of the recorded name and the default, the launcher goes by the one whose file names its folder; so an update inside Brain, its way
   back and an install cut short all find the service that is there. *Fallback:* the update moves it too, from a program that runs
   with Brain stopped.
3. **Another folder's service is never taken, not even for the default name.** The standard folder then gets a name from its address, and goes back to the
   default at an install after the other moved. *Fallback:* the installer takes it with a warning, as before.
4. **The old file goes before the new one comes.** Both there at a login would be two Brains on the same databases; neither
   there is a Brain that opens by the icon. *Fallback:* the other order, with the launcher removing what is left.
5. **What nothing tells is refused**: the default name loaded with its file gone, or with one that names no folder, for a folder outside the standard one that was installed before the
   names. `launchctl print` and `systemctl show` do say the environment of a loaded service, but launchd's is no format to rely on. *Fallback:* read
   it there. The refusal says what ends it: a restart, and before it the file to delete, when there is one.
6. **A version that knows only the default name** (asked for by `BRAIN_VERSION`) is told by its own launcher's code, and gets the default name, or no service where
   another folder has it; the service this folder had by its own name goes, since that launcher cannot stop it. *Fallback:* the installer refuses to put it beside another Brain.

## Amendment (P8-03b, interpretation, 2026-12-29): the installed window starts a stopped Brain

The owner ruled that one icon is enough, and that the window must start a stopped Brain too (B-19). The window is the browser's, and with
Brain stopped it has one page, from the worker's cache.

1. **An address the system hands to a program**, pressed by a plain link. *Not taken:*
   - *Socket activation* (launchd's `Sockets`, systemd's `.socket`), where the first connection would start Brain with no press. A stopped Brain
     could not stay stopped: an open tab, the window's own refresh, an agent or `/up` would wake it, against his "Iniciar com o sistema" off
     and under an update, a restore or Desinstalar, all of which count on a closed port. It also needs launchd's C call to take the socket,
     and does nothing for WSL2 without systemd. *Fallback:* none.
   - *A small program that is always up and starts the other*: one more service to install, update and stop, with the same question of who
     starts it.
   - *A browser extension with native messaging*: an install per browser, and Safari's is an app of its own.
2. **On macOS a second app, not the icon's.** Both are shell scripts in a bundle. Launch Services starts such a bundle for an address and sends the
   address in an Apple Event, which a shell script never receives: it simply opens. So the icon's app could not tell a press in the window from a
   click on the icon, and would open a tab and mint a code. For the same reason nothing of the address can reach Brain there. This is a reading,
   not seen on a Mac yet: the clean-install job (P8-03c) is the first to call it. *Fallback:* an
   AppleScript applet with `on open location`, which receives the address and must be told to forget it.
3. **The program behind the address ignores its arguments** on every system, since it cannot count on receiving none: the `%u` that
   openers look for hands the address over, and GLib appends it to a command with no place for it (`gdesktopappinfo.c`).
4. **The address has letters alone.** xdg-open 1.1.3, which Ubuntu 22.04 and 24.04 have, takes `brain3-…:` for a file's name when no desktop is
   around it (its test for a scheme knows no digits), and stops at an `Exec` whose program is between quotes. Both were seen in an `ubuntu:24.04`
   container. So the address begins with `brain-`, which takes nothing of Brain 2's (B-10), as it registered none, and has nothing to rename at the
   switch; and a path with nothing to escape goes bare in `Exec`.
5. **One address per data folder, made from its place**, not from the login service's name: a folder that was only updated still has the default
   name (#383), and two could share it. Windows is one for all its distributions, so there the distribution's name goes in too.
6. **Registered at every start of the installed Brain**, not only by the installer: the updater that brings an older install to this version is
   the old version's own, and runs no step of the installer. It is the same act each time, so it repairs too. *Fallback:* the updater
   does it, from the version after this one.
7. **What browsers do with it.** Chromium asks before it opens a program, and does nothing at all with an address the system does not know
   (seen: a line in the console). Firefox has an error page for one (not seen here). Chromium keeps its question open while the page
   refreshes, and accepting it brings the window back: the review of P8-03b saw it in a real Chromium 156. Firefox keeps its own open by its
   source (`ContentDispatchChooser`), which was not seen. A press in the page itself ends the page's refresh in Chromium, which was
   measured, so it goes to a hidden frame, where Firefox's error should stay as well (not seen). A snap browser's request passes snapd's own
   check, which lets through any address that `xdg-mime` has a program for. Safari's question, and what a refresh does to it, was not seen.
8. **Silent.** It shows no dialog when it fails, since any site may call it: the page has the words, and the icon says why.
9. **A reinstall holds the starts back by the same lock**, and not by a mark. `script/install` is no job of the updater's, so nothing told the icon or
   the window that it had stopped Brain. *Not taken:* removing the address' record at the stop, which leaves the icon's click with the
   same hole, and the window with no way to start Brain after an installer that died; and a file that says "installing", which outlives a killed
   installer. The shell opens the file and a line of the pinned Ruby locks its descriptor, since macOS has no `flock` command. What the installer leaves
   running (Brain with no service manager, the browser) is not given the descriptor. The icon of a version from before this one takes no lock, so the
   install that brings this version cannot hold that one back; every later one does. *Fallback:* the record's removal.

## Amendment (P8-11, interpretation, 2026-12-29): Intel macOS gets a Ruby that Brain builds

Decision 5 left two ways: Brain's own Ruby archive, or the container. The first is built. What was read that day, and where:

- **Runners.** GitHub offers `macos-15-intel` and `macos-26-intel` as standard runners, free on public repositories (docs.github.com,
  "GitHub-hosted runners reference"; `actions/runner-images`, README). **The macOS 15 images, Intel's with them, end on 2027-11-29**, with days off
  from 2027-11-01 (`actions/runner-images` #15456). GitHub also wrote, on 2025-09-19, that it stops supporting Intel on macOS when macOS 15's image
  goes; `macos-26-intel` came later and has no published end.
- **Ruby.** `jdx/ruby`, where mise's Rubies come from, has none for Intel (4.0.10's files; its maintainer declined one in #56: "I don't maintain intel
  macos stuff anymore"), and mise 2026.10.8 asks for none there. `ruby/ruby-builder` has a `darwin-x64` one, made for GitHub's runners alone, as its
  README says. Homebrew's portable Ruby stops at 3.4.6.
- **Gems.** Each gem in `Gemfile.lock` with a build for Apple Silicon has one for Intel. The rest are compiled in the workflow, as on the other platforms.

1. **The same recipes as the other platforms' Ruby.** `script/release-ruby` runs `jdx/ruby`'s own build, taken by commit, on the Intel runner. The recipes
   hold the SHA-256 of each source they download. *Not taken:* ruby-builder's, which is made for a runner and not for a person's Mac; recipes
   of our own, which would be a second set to keep. *Fallback:* the container.
2. **No JIT in it.** YJIT needs Rust, which the recipes fetch through rustup with no pinned hash. Brain is slower on an Intel Mac than it could be, and works
   the same. *Fallback:* a pinned Rust in `script/release-ruby`.
3. **`macos-15-intel`**, as Apple Silicon's is `macos-15`: `macos-26-intel` had jobs that froze in December 2026 (#15596).
4. **The archive is an asset of each release**, `ruby-<pin>-macos-x86_64.tar.gz`, in `SHA256SUMS`, so what vouches for the package vouches for it (B-18). The
   installer unpacks it into `<app folder>/ruby/<pin>/`, outside `versions/`, which updates prune, and Desinstalar removes it with the app folder. One in
   place with the same pin is kept, as mise does. *Not taken:* inside the package, where the login service's path to Ruby would change at each update; mise with
   a `precompiled_url`, which checks no hash. So an Intel Mac gets no mise at all: Ruby is all it is there for. The archive hands on
   Ruby, OpenSSL, libffi, zlib, libyaml and pieces of the recipes, so it carries the licence of each in `share/licenses/`, and is not made without one.
5. **An update asks for `macos-x86_64`** and brings no Ruby, as on every platform: a release that pins another Ruby goes through the installer.
6. **What compiled code may load is checked when it is packed** (`script/release links`), on both Macs. On Intel, Homebrew's libraries are in `/usr/local`, where
   the compiler looks by itself, so a tarball could start on the runner and on no other Mac. A file that loads a library outside macOS's own, or needs a macOS
   newer than 14, fails the build.
7. **The processor decides, not the shell.** On Apple Silicon a shell under Rosetta still installs `macos-arm64`, and an Intel mise found there (an old Homebrew's) is
   left alone. An Intel Mac older than macOS 14 is refused in plain words, since those programs would not load.
8. **When GitHub's Intel runners end** is the owner's ([Q-147](../plan/QUESTIONS.md)). Until he answers, Intel is one of the four platforms, and a release waits for it.

## Amendment (P8-12a, interpretation, 2026-12-30): how a release is signed, and how its key is made

B-18 decides that GitHub Actions signs. The readings:

1. **A job of its own.** `sign` holds the key and only reads the repository; `publish` writes and holds no key. `sign` takes its Ruby from an image pinned by digest,
   not from mise-action, since an action that runs earlier in a job can change what its later steps run. For the same
   reason what `assets` hands over is unpacked in a folder of its own, never over the checkout. The key is in one step's `env`, in a file only its user reads, and that
   file goes when the step ends, whatever its end. *Fallback:* signing in `publish`.
2. **The tree decides which key is right.** `script/release sign` refuses a key that is not the pair of `config/release_signing_key.pem` in the tag's own tree, or a tree without it, so no
   release goes out that the next one could not follow.
3. **A repository secret, not an environment's.** An environment could hold the key for tags alone, but it is one more thing for the owner to set up on GitHub, and no
   workflow of the mirror runs for a pull request. *Fallback:* an environment `release`, limited to `v*` tags.
4. **`security` gets the key through its own prompt.** `security add-generic-password -w <key>` would show it to every program of the Mac, and `-w` alone asks a person to type it.
   `security -i` reads the whole command from a pipe (read in Apple's published source, `SecurityTool/macOS/security.c`: a line of up to 4,096 bytes, quotes understood, the
   command's own exit code). The item trusts no program (`-T ""`), so macOS asks the owner at each read; by default whatever runs in his account could
   read it through `security` with no question. *Fallback:* the default trust.

## Amendment (P8-21, interpretation, 2026-12-31): how trust passes from one signing key to another

An installed Brain judges an update with the code it already has, so the way from one key to the next has to be in the first public release. The readings:

1. **A paper signed once by the old key, in every release from then on.** *Not taken:* one release that carries both halves, which strands whoever missed it; two signatures on each release
   for some months, which leaves two keys in GitHub. *Fallback:* each person installs again.
2. **A text of its own, with one way to be written**: a first line that names what it is and its version, both keys whole, the signature, and nothing else in the file. The key also signs `SHA256SUMS`,
   which a job with a third-party action writes, so `script/release sign` signs only lines that are checksums: otherwise whoever took that job over could have a paper to a key of their own signed.
3. **One line of papers, not a graph.** Each begins where the last ended, and no key is named twice. Two ways out of one key would let a reader choose.
4. **The memory is the version's own files.** A release's papers must begin with the installed Brain's, and its package must hold the key and the papers that led to it. *Not taken:* a file in the data folder
   with the last key reached, which would outlive the version that reached it: after an update that goes back, or a restored backup, it would disagree with what runs, and it is one more file that decides whom to trust. The
   price: a version that was put back holds its old key again, as every Brain that never updated does. *Fallback:* that file.
5. **The tags say what is out there.** `sign` asks, for each `v*` tag, whether a Brain at that version would follow, from the key and papers in its tree. `KEYS_SINCE` in `lib/brain/updater/passages.rb` says where the line of
   keys begins; it moves only after a key was lost or stolen, in a commit that says so. *Not taken:* asking the last release alone, which forgets who missed it.
6. **`publish` has the check written again**, in its step, since it takes no code from the checkout beside the token that writes. The tests give both the same list of bad papers.
7. **Each key has its own item in the Keychain**, and a change deletes none. What is there says where a change stopped. The number alone does not: after a key was lost or stolen the count begins again, and
   the stolen key could be taken for a change half made. So an item holds, with the key, the line it was made for and the paper that leads to it, and `continuar` takes it up only when that paper leads from the project's own
   key. *Not taken:* one item written over, which has a moment with neither key; the number alone, which signed the way to a stolen key in the review's trial.
8. **A key that was left is still dangerous while some Brain holds it**: whoever has it can sign another way out for that Brain. So the old item can go from the Keychain as soon as a
   version signed by the new key is out, and a stolen key has no safe passage.

## Amendment (P8-22, interpretation, 2026-12-31): an update brings the files that start Brain

The checklist's option A: the update he approved writes them between the switch and the start, and puts the old ones back if the version fails. The readings
([spec/08](../spec/08-install-and-operations.md) §5 has the rules and the interface):

1. **The version that comes says the text, and the version that leaves moves it.** The updater is the old version's, and the first release's will meet versions of years from
   now, so all it knows is one program call with six facts. *Not taken:* loading a file of the new release into the updater (its code would have to fit this one's), a template in the release (each new
   placeholder would need an updater that knows it), and the new version writing the file itself, which would leave the way back to the code that failed.
2. **`script/install` asks the same program**, so there is one text and no copy of it in shell. An installer newer than a release that lacks the program refuses it; none was ever published.
3. **Bytes say whose the file is**, not a mark or a digest kept somewhere: a mark survives his change, and a digest is missing in the copies installed before it. The three settings the file gained
   before this amendment are listed in the code, so those copies count as Brain's. The price: Brain's own file that an update could not replace is a version behind at the next one, and is then taken
   for one he changed, until Brain is installed again; so no sentence says that he changed it, only that it is not as this version writes it. *Fallback:* a digest in the data folder.
4. **A file closed to changes is his**, whatever closes it, though a rename would go past its mode: closing it is how a person keeps a program out. The updater does not guess from a list of locks: it tries the rename on a
   second name of the same file while Brain still runs. *Fallback:* replacing what a rename can.
5. **A file that stays does not stop the update.** Any version starts under any version's file, by the promise. Only a full or failing disk does, since nothing after it would fare better. *Fallback:* refusing the update until he installs again.
6. **The sentence before the press comes from digests in `SIZES.json`**, an asset `SHA256SUMS` already covers, since the package is only downloaded after the press: one for each file on each system, compared
   for the file that counts here, so a change in `service.env` alone says nothing where a service manager starts Brain. It compares with the version that runs, so versions he skipped count. It looks at the file and tries
   nothing, so a lock that only the trial meets is told in the outcome. *Fallback:* a line in the changelog, which nothing would check.
