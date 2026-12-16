# Lane scope/release-build: P8-01 Release build

Issue #107 (P8-01), from `docs/plan/phases/phase-8-install.md`. Ruling B-08; ADR-0008 (P0-04) is the packaging
decision. One PR titled `P8-01 Release build`, one commit with trailer `Task: P8-01`. No migration, no data-model
change, no UI change, no `docs/board/board.json` change. Security-sensitive: the repository's first job with
`contents: write`, and it publishes downloadable release assets built from gated `main`.

Option B (posted on the issue): a stdlib-Ruby `script/release` with build, checksum and size subcommands, called
by a thin `release.yml`. Testable offline with Minitest like `script/deps-report`, reproducible locally.

## Calls (veto any)

- Q1 Intel macOS: ship the three platforms ADR-0009 and testing.md list (arm64 macOS, x86_64 Linux, arm64 Linux)
  now; Intel is a follow-up named in the PR body. Append an amendment to ADR-0008 (append-only) saying so.
- Q8 glibc: build Linux on `ubuntu-22.04` and `ubuntu-22.04-arm` so Ubuntu 22.04 and Debian 12 (spec/08 §8) run
  the binaries.
- Q2 sizes: release body, `$GITHUB_STEP_SUMMARY` and a `SIZES.json` asset.
- Q3 green main: `script/release` reads Forgejo's combined status for `main`'s SHA (token from an environment
  variable, never printed) plus GitHub's public CI macOS and Install runs for that SHA.
- Q4 proof of "builds every platform": after merge, `workflow_dispatch` (build, smoke, checksums and sizes, no
  publish), tracked as P8-12 in the phase file. The PR carries local evidence; its body says `Closes #107`.
- Review of a8cb99b: `publish` (the `contents: write` job) ran `jdx/mise-action`, which receives the job's token.
  The checksums and sizes moved to a read-only `assets` job; `publish` runs only `actions/download-artifact` and
  `gh`. mise is pinned by `version:`. Intel macOS is P8-11.
- Q5 signing: SHA-256 only (`SHA256SUMS`); signatures are P8-05.
- Q6 `tzinfo-data` unconditional in the Gemfile, in this commit (it defines the tarball's contents).
- Q7 release notes: `gh release create --generate-notes` until P8-05 brings the CHANGELOG convention.

## Build

1. `script/release` (new, Ruby stdlib only, one `module Release`, loadable by tests the way `script/deps-report`
   is). Subcommands:
   - `<version>`: refuse with one clear line when the shape is not `3.MINOR.PATCH` (ASCII digits only), it differs
     from `Brain::Constants::VERSION`, the tag exists (Forgejo or GitHub), or `main` is not green (Q3). Otherwise
     tag `main` on Forgejo and wait (injected clock and probe, timeout with a retry line) until the mirror shows
     the tag on GitHub. Never echo the token.
   - `build --platform P --out D`: tarball `brain-<version>-<os>-<arch>.tar.gz` with one top-level directory;
     includes `app/ bin/ config/ db/ lib/ public/assets vendor/bundle .bundle/config Gemfile*`; excludes `test/
     docs/ .git* .github .forgejo script/evidence storage/* tmp/* log/* config/*.key
     config/credentials.yml.enc .env*`, gem `cache/`, `gem_make.out`, `mkmf.log`. Unknown platform refused.
   - `checksums D`: `SHA256SUMS` that `shasum -a 256 -c` accepts.
   - `sizes D`: compressed and unpacked size per platform as `SIZES.json` and a Markdown table.
2. `.github/workflows/release.yml` (new). Triggers exactly `push: tags: [v*]` and `workflow_dispatch`.
   Top-level `permissions: contents: read`. `build` matrix (macos arm64 pinned runner with
   `MACOSX_DEPLOYMENT_TARGET=14.0`, `ubuntu-22.04`, `ubuntu-22.04-arm`): `jdx/mise-action` pinned by SHA with
   precompiled Ruby forced (no `ruby/setup-ruby`: the ABI rule, spike gotcha 1); `script/release build`; smoke
   step with `CC=/nonexistent`, `BRAIN_DATA_DIR=$RUNNER_TEMP/...`, `db:prepare`, Puma, `/up` 200, started through
   `bin/rails`/`ruby -S bundle exec` (never `vendor/bundle/bin/*`); upload-artifact pinned by SHA. `publish` job:
   `needs: build`, `if: always() && !failure() && startsWith(github.ref, 'refs/tags/v')`, job-level
   `contents: write`, `GH_TOKEN` only in the step's `env`, `gh release create --draft --generate-notes`, upload
   every asset plus `SHA256SUMS` and `SIZES.json`, then `gh release edit --draft=false`. No cache of any kind
   (zizmor cache-poisoning in tag workflows).
3. Tests (each fails before, passes after):
   - `test/cli/release_script_test.rb`: version shape; version equals the constant; existing tag refused (fake git
     runner); main not green refused (WebMock pending/failure/success); GitHub CI macOS or Install red refused;
     mirror wait and timeout line (injected clock); token never echoed; packaged paths include/exclude lists;
     three artifact names and unknown platform refused; `SHA256SUMS` verifies and a tampered file fails; sizes
     JSON and table.
   - `test/static/release_workflow_test.rb`: triggers; matrix equals the decided runners; no `ruby/setup-ruby`,
     mise with precompiled forced; no `actions/cache` and no `cache:`; only `publish` has `contents: write` and
     runs only on `refs/tags/v*`; smoke sets `CC=/nonexistent` and checks `/up`; draft made public only after
     `SHA256SUMS` is uploaded.
   - `test/static/ci_hardening_test.rb`: add `release` to `GITHUB_FILES` so the existing pin, permission,
     secrets-through-env and `always() && !failure()` assertions cover it.
4. `Gemfile` / `Gemfile.lock`: `tzinfo-data` unconditional.
5. Docs: `docs/spec/08-install-and-operations.md` §2.3 (artifact names, top-level directory, `.bundle/config`,
   `SHA256SUMS`, `SIZES.json`) and §8 (three platforms, Intel follow-up, glibc 2.35 baseline);
   `docs/engineering/testing.md` (line ~178: `script/install` is P8-02; line ~186: release arrives with dispatch);
   `docs/engineering/workflow.md` §9 (exact `script/release` behaviour); comment-only fix in both
   `install.yml` files (`script/install` arrives with P8-02); tick P8-01 in `docs/plan/phases/phase-8-install.md`;
   ADR-0008 amendment section for Q1.

Notes for P8-02, not built here: `BOOTSNAP_CACHE_DIR` into the data directory; `assume_ssl`/`force_ssl` on
loopback.

Evidence: a local `script/release build` on macOS arm64, a smoke run with `CC=/nonexistent`, and the tarball
size, in the PR body.
