# Lane plan: scope/macos-ci-core-constants (#162, #165)

Both issues are the same red post-merge "CI macOS" run on the public mirror (runs 49425428403 at dd3b746 and
49426674122 at be1c96b). One test fails on both:
`ExtensionsPublicApiTest#test_knows_the_Core's_constants_and_leaves_the_framework's_alone`
(test/static/extensions_public_api_test.rb:43), "Expected [... SolidCable, SolidQueue, SolidCache, ActiveStorage]
to not include SolidQueue".

## Cause

`core_constants` counts as Core every autoloaded path that starts with `Rails.root`. On the macOS runner
`ruby/setup-ruby` with `bundler-cache: true` installs gems into `<checkout>/vendor/bundle`, inside `Rails.root`, so the
gem engines (solid_queue, solid_cable, solid_cache, activestorage) are counted as Core. The Forgejo Linux image uses
system gems and stays green. Production is unaffected: only this test uses the prefix check.

## Scope

One PR, test-only, no migration, no auth/money/DB. Not a UI change; no board change.

## Fix (option A)

- Core = autoloaded paths under the application's own autoload / eager-load roots
  (`Rails.application.config` all autoload paths, `lib` via `autoload_lib`), minus `test/` and the official
  extensions. Keep the existing exclusions as a second guard.
- Extract the filter into a small private helper that takes `(cpaths, roots)` so a test can feed it synthetic paths.

## Tests

- New: feed the helper the real expected cpaths plus a synthetic
  `#{Rails.root}/vendor/bundle/ruby/<v>/gems/solid_queue-x/app/models/solid_queue/job.rb => SolidQueue::Job`
  and assert `SolidQueue` is not Core. Red on the old filter, green on the new one, on Linux.
- Keep the existing includes (`Task`, `Current`, `ApplicationRecord`), add `Brain` (lib) and `Eventable` (concern),
  and keep the intruder fixture list green.

## Commits

One fix commit, `Issue: #162`. The PR body closes #162 and #165 (same cause, one change).
