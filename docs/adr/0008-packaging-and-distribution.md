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
