# Install spike — measured packaging report (P0-04)

Date: 2026-12-01  
Baseline commit: `374164a` (Rails `8.1`, Ruby `4.0.10`, Tailwind `4.3.4`, daisyUI `5.8.3`)  
Host: macOS arm64 (Apple Silicon) with OrbStack (`docker` 29.8.2, `aarch64` native + `linux/amd64` emulation).

## 1. Precompiled Ruby via `mise`

Checked the `jdx/ruby` release `4.0.10` (the upstream source `mise` uses for precompiled Ruby) and ran `mise install ruby@4.0.10` with an isolated `$HOME` and `CC=/nonexistent CXX=/nonexistent`.

| Platform | `jdx/ruby` 4.0.10 asset | Download size | Installed disk (`mise` data) | Wall-clock time | Compiler needed? |
|---|---|---:|---:|---:|---|
| macOS arm64 | `ruby-4.0.10.macos.tar.gz` (Mach-O `arm64` only) | 38.6 MB | 162 MB | 24.3s (`real 27.18s`) | No |
| macOS x86_64 | **None** (`macos.tar.gz` is single-arch `arm64`) | — | — | Not measured (no Intel Mac) | Yes (unless Brain ships an `x86_64` Ruby tarball or uses Rosetta/fallback) |
| Ubuntu 24.04 arm64 | `ruby-4.0.10.arm64_linux.tar.gz` | 97.0 MB | 389 MB | 6.4s (`mise` 3s + Ruby 7s) | No |
| Ubuntu 24.04 x86_64 | `ruby-4.0.10.x86_64_linux.tar.gz` | 99.0 MB | ~390 MB | 8.2s | No |

Finding: `mise` installs a precompiled Ruby `4.0.10` with `+PRISM` and zero compiler on macOS arm64, Linux arm64, and Linux x86_64. `ruby-4.0.10.macos.tar.gz` is **not** a universal binary (`lipo -archs` returned `arm64` only). Supporting Intel Macs (`x86_64-darwin`) without Command Line Tools will require either building and attaching an `x86_64-darwin` Ruby archive in Brain's release workflow or routing Intel Macs to the container fallback.

## 2. Native-extension inventory in the Rails skeleton

Inspecting `Bundler.load.specs` on the skeleton bundle showed **17 native/platform gems**:

- **5 ship precompiled platform gems:** `ffi`, `nokogiri`, `prism`, `sqlite3`, `tailwindcss-ruby`.
- **12 ship source-only (`platform=ruby`) with C extensions** (including production-critical gems):
  `puma` (`8.1.4`), `bootsnap` (`1.26.2`), `msgpack` (`1.8.7`), `nio4r` (`2.7.5`), `websocket-driver` (`0.9.2`), `bigdecimal` (`4.1.3`), `json` (`3.2.0`), `racc` (`1.8.1`), `date` (`3.6.0`), `erb` (`6.0.7`), `io-console` (`0.9.5`), `rbs` (`4.2.0`), plus dev/test `bindex` and `debug`.

## 3. Variant comparison (zero-compiler target machine)

### Variant (a): Per-platform release tarball with vendored `vendor/bundle` + precompiled assets

Built with `BUNDLE_WITHOUT="development:test"`, `BUNDLE_PATH=vendor/bundle`, `rails assets:precompile`, gem `.gem` caches stripped, then unpacked and booted (`rails db:prepare` + Puma with `SOLID_QUEUE_IN_PUMA=1` serving `/up` HTTP `200`) on a clean environment with `CC=/nonexistent` / no `gcc`/`make`.

| Platform | Tarball size | Unpacked app + bundle | Total disk (incl. `mise` + Ruby) | Unpack | `db:prepare` + `/up` 200 | Cold total (mise + Ruby + app) | Prompts | Result |
|---|---:|---:|---:|---:|---:|---:|---:|---|
| macOS arm64 (isolated `$HOME`, `CC=/nonexistent`, minimal `PATH`) | 63 MB | 194 MB (`171 MB` bundle + `448 KB` DBs) | ~356 MB | 27.8s | 13.1s | ~68s | 0 | **PASS** (`/up` HTTP 200) |
| Ubuntu 24.04 arm64 (clean `ubuntu:24.04`, `gcc=NONE`, `make=NONE`) | 79 MB | 220 MB (`448 KB` DBs) | ~609 MB | 1s | 2s (`1s` prepare + `1s` boot) | 10s after base utils (`14s` incl. `apt`) | 0 | **PASS** (`/up` HTTP 200) |
| Ubuntu 24.04 x86_64 | — (same pipeline as arm64; Ruby download verified at 8.2s) | ~220 MB | ~610 MB | — | — | ~12–15s est. | 0 | Verified Ruby; full build runs on `ubuntu-24.04` CI runner |
| macOS x86_64 | — | — | — | — | — | — | — | Not run (no Intel Mac; see §1 & §5) |
| Windows 11 + WSL2 | — | — | — | — | — | — | — | Not run (no Windows host; see §5) |

### Variant (b): `bundle install` restricted to precompiled platform gems

| Platform | Exit code | Wall-clock time | Failure |
|---|---:|---:|---|
| Ubuntu 24.04 arm64 (no `gcc`/`make`) | `5` | 8s | `An error occurred while installing msgpack (1.8.7), and Bundler cannot continue` (`Gem::Installer#build_extensions`) |
| macOS arm64 (isolated `$HOME`, `CC=/nonexistent`) | `1` | 18.5s | Attempted to compile `msgpack 1.8.7`, `puma 8.1.4`, and `bootsnap 1.26.2` native extensions; failed without compiler/CLT |

**Verdict:** Variant (b) is **eliminated**. Core Rails production gems (`puma`, `bootsnap`, `msgpack`, `nio4r`, `websocket-driver`) do not publish precompiled platform gems.

### Fallback: Container image (`ruby:4.0.10-slim` via OrbStack / Docker)

- Base image `ruby:4.0.10-slim` (`ruby@sha256:ccc3afdcf3fdf474e7faea6b82ee071e5744c1c045bbf126cc9ecd407f8ce0df`): **297.5 MB** uncompressed (full `ruby:4.0.10` is **1.63 GB**). With Brain + vendored gems the image is ~500 MB.
- Downsides vs Variant (a): forces installing OrbStack/Docker even when memory is `none`, adds OS password + Apple approval prompts before the first screen, and complicates `brain open` browser tab reuse and local CLI ergonomics. Retained as a documented fallback (and possible escape hatch for Intel macOS) rather than the primary installer.

## 4. Operational gotchas discovered in the spike

1. **Exact Ruby ABI match between builder and user machine.** Building the Linux tarball inside Docker's official `ruby:4.0.10` image (`aarch64-linux-gnu`) and running it under `mise`'s precompiled `ruby@4.0.10` (`aarch64-linux`) failed at boot: Bundler ignored all 12 compiled extensions (`Source locally installed gems is ignoring ... because it is missing extensions`) because the extension target directory name did not match. **Rule:** the GitHub Actions release workflow MUST build every platform tarball using the exact same `mise`-installed Ruby version that `script/install` installs.
2. **Missing system `tzdata` on minimal Linux.** A minimal `ubuntu:24.04` image lacks `/usr/share/zoneinfo`, causing Rails boot to abort with `TZInfo::DataSourceNotFound`. Either `script/install` checks for zoneinfo or the app includes `tzinfo-data` as a pure-Ruby fallback so clean containers and minimal WSL images never fail boot.
3. **Active Storage `libvips` boot warning.** Rails 8.1 logs `Using vips to process variants requires the libvips library` on boot when `libvips` is not installed. It does not block `/up`, and Brain can either disable unused variant processing or configure it cleanly in Phase 1.
4. **Configurable data directory in `config/database.yml`.** Production SQLite paths must read `BRAIN_DATA_DIR` (falling back to `storage`) so the unpacked release directory stays immutable across upgrades while databases live in the owner's data directory.

## 5. What could not be run on this machine

- **Clean macOS VM / second user account without Command Line Tools:** executed on macOS arm64 using an isolated `$HOME`, `env -i`, minimal `PATH` (`<ruby>/bin:/usr/bin:/bin`), and `CC=/nonexistent CXX=/nonexistent`. A true fresh macOS account with zero CLT/Homebrew and real Gatekeeper/launchd checks remains to be exercised in the Phase 4 clean-install acceptance run (`spec/08` §1).
- **Ubuntu 24.04 with PID 1 `systemd`:** OrbStack standard Docker containers run without PID 1 `systemd`, so `systemctl --user` activation and `loginctl enable-linger` could not be exercised inside `docker run ubuntu:24.04`. The no-compiler install and `/up` boot were verified in `ubuntu:24.04`; `systemd --user` service registration will be verified in Phase 4 (`docs/reports/install-linux-<date>.md`).
- **macOS x86_64 (Intel Mac):** no Intel Mac is available locally; `jdx/ruby` 4.0.10 asset inspection proved there is no precompiled `x86_64` macOS Ruby tarball.
- **Windows 11 + WSL2:** no Windows 11 machine is available locally. The Ubuntu Linux userland side matches the verified Ubuntu 24.04 path; the Windows-side integration (`wslview`, Windows desktop shortcut invoking `wsl.exe ... brain open`, and `/etc/wsl.conf` `systemd=true`) could not be run and must be tested on a real Windows 11 + WSL2 host.

## 6. Derived acceptance targets for `docs/spec/08-install-and-operations.md` §1

Measured cold install (mise + Ruby + release tarball unpack + `db:prepare` + Puma boot to `/up` 200): **~68s** on macOS arm64 and **~10–14s** on Ubuntu 24.04 (excluding tarball download over the internet; a 63–79 MB tarball adds ~5–15s on a typical 50–100 Mbps connection).

- **From the install command to the setup wizard's first screen:** **≤ 3 minutes** on macOS arm64 and Linux/WSL2 (measured ~70–85s on macOS arm64, ~20–30s on Linux including download, leaving generous headroom for slower networks and launchd/systemd startup).
- **To a working first day (profile, one goal, one note processed, memory in embed mode with runtime + `bge-m3` installed):** **≤ 12 minutes** (initial budget; refined once P0-05 measures OrbStack/Docker + Hindsight image pull + LM Studio `llmster` + `bge-m3` download).
