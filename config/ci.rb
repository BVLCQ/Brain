# Run using bin/ci

CI.run do
  step "Setup", "bin/setup --skip-server"

  step "Docs: agent instructions", "script/check_agents_docs"
  step "Style: Ruby", "bin/rubocop"

  step "Security: Gem audit", "bin/bundler-audit check --update"
  step "Security: Importmap audit", "bin/importmap audit"
  step "Security: Brakeman audit", "bin/brakeman --quiet --no-pager --exit-on-warn --exit-on-error"
  step "Security: Gitleaks audit", "bin/gitleaks-audit"
  step "Security: Owner-data gate", "script/data-gate --all"
  step "Security: Actions lint", "actionlint .github/workflows/*.yml .forgejo/workflows/*.yml"
  step "Security: Actions audit", "zizmor --offline .github/workflows/*.yml .forgejo/workflows/*.yml .forgejo/actions/*/action.yml"

  step "Tests: Rails", "bin/rails test"
  step "Tests: Extension matrix", "script/extension-matrix"
  step "Tests: System", "PARALLEL_WORKERS=1 bin/rails test:system"
  step "Tests: Seeds", "env RAILS_ENV=test bin/rails db:seed:replant"

  if success?
    echo "Signoff: All systems go. Ready for merge.", type: :success
  else
    failure "Signoff: CI failed. Do not merge.", "Fix the issues and try again."
  end
end
