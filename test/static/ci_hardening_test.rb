require "test_helper"
require "yaml"

# The CI and the gate hold only if their workflow files do (A-07, A-12, ADR-0009). Ported from Brain 2's
# test_ci_hardening.py: the gate's trigger, where the secrets reach, the permissions and the pins, for both
# workflow folders.
class CiHardeningTest < ActiveSupport::TestCase
  FORGEJO_DIR = Rails.root.join(".forgejo/workflows")
  GITHUB_DIR = Rails.root.join(".github/workflows")
  ACTIONS_DIR = Rails.root.join(".forgejo/actions")

  # No mirror.yml: the platform's host deployer publishes to GitHub after the data gate (Q-24 B, ADR-0009).
  FORGEJO_FILES = %w[ci data-gate import install intake deps].freeze
  GITHUB_FILES = %w[ci-macos data-gate import install release].freeze

  SHA_PIN = /\A(?:https:\/\/data\.forgejo\.org\/)?[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_.\/-]+)?@\h{40}\z/
  DIGEST_PIN = /@sha256:\h{64}\z/
  # The one secret a job that runs PR code may name: the credential that pulls the job image.
  IMAGE_PULL_SECRET = "REGISTRY_TOKEN"

  test "each folder holds exactly the workflows A-12 names, and Dependabot is gone" do
    assert_equal FORGEJO_FILES.sort, FORGEJO_DIR.glob("*.yml").map { |f| f.basename(".yml").to_s }.sort
    assert_equal GITHUB_FILES.sort, GITHUB_DIR.glob("*.yml").map { |f| f.basename(".yml").to_s }.sort
    refute Rails.root.join(".github/dependabot.yml").exist?, "Dependabot cannot open Forgejo PRs (ADR-0009 §9)"
  end

  test "every workflow has read-only top-level permissions and never traces the shell" do
    each_workflow do |name, text, doc|
      assert doc.key?("permissions"), "#{name} sets no top-level permissions"
      assert_equal "read", doc["permissions"]["contents"], "#{name} may write the repository"
      refute_includes text, "set -x", "#{name} enables shell tracing"
      refute_match(/^\s*bash\s+-[a-zA-Z]*x/, text, "#{name} traces bash")
    end
  end

  test "no expression is interpolated inside a run block: values reach a step through env" do
    each_workflow do |name, _text, doc|
      each_step(doc) do |job, step|
        refute_includes step["run"].to_s, "${{", "#{name} job #{job} step '#{step['name']}' interpolates an expression in run:"
      end
    end
  end

  test "every action is pinned to a full commit SHA, and checkout keeps no credentials" do
    each_workflow do |name, _text, doc|
      each_step(doc) do |job, step|
        next unless (uses = step["uses"])
        next if uses.start_with?("./")

        assert_match SHA_PIN, uses, "#{name} job #{job} uses unpinned action #{uses}"
        if uses.include?("/checkout@")
          assert_equal false, step.dig("with", "persist-credentials"), "#{name} job #{job}: checkout must set persist-credentials: false"
        end
      end
    end
    ACTIONS_DIR.glob("*/action.yml").each do |path|
      YAML.safe_load_file(path).dig("runs", "steps").each do |step|
        next unless step["uses"] && !step["uses"].start_with?("./")

        assert_match SHA_PIN, step["uses"], "#{path} uses unpinned action #{step['uses']}"
      end
    end
  end

  test "a job image is the repository's variable or a public image pinned by digest" do
    each_workflow do |name, _text, doc|
      doc["jobs"].each do |job_name, job|
        image = job["container"].is_a?(Hash) ? job["container"]["image"] : job["container"]
        next unless image

        assert(image == "${{ vars.CI_IMAGE }}" || image.match?(DIGEST_PIN), "#{name} job #{job_name} image #{image} is neither vars.CI_IMAGE nor pinned by digest")
      end
    end
  end

  test "every job container drops all capabilities and gains no privilege, so a PR's code runs with the least" do
    offenders = []
    each_workflow do |name, _text, doc|
      next unless name.start_with?("forgejo/")

      doc["jobs"].each do |job_name, job|
        next unless job["container"].is_a?(Hash)

        options = job["container"]["options"].to_s
        offenders << "#{name} job #{job_name}" unless options.include?("--cap-drop=ALL") && options.include?("--security-opt=no-new-privileges")
      end
    end

    assert_empty offenders
  end

  test "the data gate checks that its image is pinned by digest before it does anything else" do
    gate = YAML.safe_load_file(Rails.root.join(".forgejo/workflows/data-gate.yml")).dig("jobs", "data-gate")
    first = gate["steps"].first

    assert_equal "${{ vars.CI_IMAGE }}", first.dig("env", "IMAGE")
    assert_includes first["run"], "@sha256:"
  end

  test "secrets reach a step only through its env, never the job's env, a run, a with or a condition" do
    each_workflow do |name, _text, doc|
      doc["jobs"].each do |job_name, job|
        refute_includes job.fetch("env", {}).to_s, "secrets.", "#{name} job #{job_name} puts a secret in the job's env"
        credentials = job["container"].is_a?(Hash) ? job["container"].fetch("credentials", {}) : {}
        assert_equal "${{ secrets.#{IMAGE_PULL_SECRET} }}", credentials["password"], "#{name} job #{job_name}" if credentials.any?
        Array(job["steps"]).each do |step|
          %w[run with if name].each do |key|
            refute_includes step[key].to_s, "secrets.", "#{name} job #{job_name} step '#{step['name']}' reads a secret in #{key}:"
          end
        end
      end
    end
  end

  test "workflows that run a PR's code hold no secret but the image pull credential" do
    %w[ci import install].each do |file|
      secrets = FORGEJO_DIR.join("#{file}.yml").read.scan(/secrets\.([A-Z_]+)/).flatten.uniq

      assert_empty secrets - [ IMAGE_PULL_SECRET ], "forgejo/#{file}.yml runs on a PR and may use only the image pull credential"
    end
    refute_includes ACTIONS_DIR.glob("*/action.yml").map(&:read).join, "secrets."
  end

  test "pull_request_target belongs to the Forgejo data gate alone" do
    each_workflow do |name, _text, doc|
      next if name == "forgejo/data-gate"

      refute_includes triggers(doc).keys, "pull_request_target", "#{name} runs on pull_request_target"
    end
  end

  test "the Forgejo data gate runs main's copy, has no if, and keeps the term list in one step's env" do
    doc = YAML.safe_load_file(FORGEJO_DIR.join("data-gate.yml"))

    assert_equal %w[pull_request_target push], triggers(doc).keys
    assert_equal %w[opened synchronize reopened edited], triggers(doc).dig("pull_request_target", "types")
    assert_equal %w[main], triggers(doc).dig("push", "branches")
    assert_nil triggers(doc).dig("pull_request_target", "paths"), "a paths filter lets a PR skip the gate"
    assert_equal [ "data-gate" ], doc["jobs"].keys

    job = doc.dig("jobs", "data-gate")
    assert_nil job["if"], "the gate job must never have an if:"
    assert_nil job["continue-on-error"]
    assert job["steps"].none? { |s| s.key?("uses") }, "the gate uses no third-party action"
    assert_equal "${{ vars.CI_IMAGE }}", job.dig("container", "image")

    secret_steps = job["steps"].select { |s| s.to_s.include?("secrets.BRAIN_PRIVATE_TERMS") }
    assert_equal 1, secret_steps.size
    gate = secret_steps.first
    assert_equal "${{ secrets.BRAIN_PRIVATE_TERMS }}", gate.dig("env", "BRAIN_PRIVATE_TERMS")
    assert_nil gate["if"]
    assert_includes gate["run"], "script/data-gate --ci"
    assert_includes gate["run"], 'export HOME="$PWD/.home-data-gate"'

    fetch = job["steps"].find { |s| s["name"].to_s.start_with?("Fetch main") }
    assert_operator fetch["run"].index("git fetch"), :<, fetch["run"].index("git config --unset http.extraheader"), "the token header must be unset after the fetch"
    assert_includes fetch["run"], "git checkout -q --force origin/main", "the gate runs main's checkout, never the PR's"
  end

  # A run that could be cut by one of another commit would leave its own unscanned, and one of main its range.
  test "the Forgejo data gate is cut only by a newer run of the same PR and head, and never on main" do
    concurrency = YAML.safe_load_file(FORGEJO_DIR.join("data-gate.yml")).fetch("concurrency")

    assert_equal({ "group" => "brain-data-gate-${{ github.event.pull_request.number || 'main' }}-${{ github.event.pull_request.head.sha || github.sha }}",
      "cancel-in-progress" => "${{ github.event_name == 'pull_request_target' }}" }, concurrency)
    each_workflow { |name, text, _doc| assert_no_match(/group: brain-data-gate/, text, name) unless name == "forgejo/data-gate" }
  end

  test "the GitHub data gate is the backstop: pushes to main only, pinned image, one secret step" do
    doc = YAML.safe_load_file(GITHUB_DIR.join("data-gate.yml"))

    assert_equal %w[push], triggers(doc).keys
    assert_equal %w[main], triggers(doc).dig("push", "branches")
    job = doc.dig("jobs", "data-gate")
    assert_nil job["if"]
    assert_match(/\Aruby:4\.0\.\d+@sha256:\h{64}\z/, job.dig("container", "image"))
    assert job["steps"].none? { |s| s.key?("uses") }
    assert_equal 1, job["steps"].count { |s| s.to_s.include?("secrets.") }
    assert_includes GITHUB_DIR.join("data-gate.yml").read, "script/data-gate --ci"
  end

  test "GitHub's jobs are post-merge or scheduled only, never a PR gate" do
    GITHUB_DIR.glob("*.yml").each do |path|
      on = triggers(YAML.safe_load_file(path))

      refute_includes on.keys, "pull_request", "#{path.basename} would gate a PR on GitHub, where no PR lives (A-12)"
    end
  end

  test "CI names its jobs for the platform's merge check and runs the whole gate once" do
    doc = YAML.safe_load_file(FORGEJO_DIR.join("ci.yml"))

    pull = "github.event_name == 'pull_request'"
    main = "(github.event_name == 'push' || github.event_name == 'workflow_dispatch') && github.ref == 'refs/heads/main'"
    assert_equal({ "system" => pull, "test" => pull, "test-main" => main }, doc["jobs"].transform_values { it["if"] })
    assert_equal "system", doc["jobs"].keys.first, "test waits for system, so the queue must start system first"
    # A run of main the runner cut at its 60 minutes is started again by hand, on main alone and never for a PR's check.
    assert_equal %w[pull_request push workflow_dispatch], triggers(doc).keys
    assert_equal %w[main], triggers(doc).dig("push", "branches")
    assert_equal %w[ci], doc["jobs"].values.map { it["runs-on"] }.uniq

    used = doc["jobs"].transform_values { |job| job["steps"].filter_map { it["uses"]&.then { |uses| uses[%r{\A\./\.forgejo/actions/(.+)\z}, 1] } } }
    assert_equal({ "system" => %w[system-tests], "test" => %w[bin-ci], "test-main" => %w[bin-ci system-tests] }, used)
  end

  # A step that is skipped, or red and forgiven, leaves its job green. Main's two gates alone may be, and only by the word
  # of script/ci-tested that this very commit passed them (A-20).
  test "no step of the gate can be switched off or forgiven, but main's on a commit already tested" do
    ci = YAML.safe_load_file(FORGEJO_DIR.join("ci.yml"))
    jobs = ci["jobs"].values
    actions = %w[bin-ci system-tests].map { YAML.safe_load_file(ACTIONS_DIR.join(it, "action.yml"))["runs"] }
    conditional = (jobs + actions).flat_map { it["steps"] }.select { it.key?("if") }

    assert_empty [ ci, *jobs ].select { it.key?("continue-on-error") || it.key?("defaults") }
    assert_empty (jobs + actions).flat_map { it["steps"] }.select { it.key?("continue-on-error") }
    assert_equal ci["jobs"]["test-main"]["steps"].last(2), conditional
    assert_equal [ "steps.tested.outputs.tested != 'true'" ], conditional.map { it["if"] }.uniq
    assert_equal 'script/ci-tested | tee -a "$GITHUB_OUTPUT"', ci["jobs"]["test-main"]["steps"].find { it["id"] == "tested" }["run"]
    assert_equal [ nil ], jobs.flat_map { it["steps"] }.map { it["shell"] }.uniq
    assert_equal %w[bash], actions.flat_map { it["steps"] }.map { it["shell"] }.uniq
  end

  # The merge check reads `test` alone, so `test` is red unless `system` passed (test/lib/ci_beside_test.rb).
  test "a PR's test ends by asking whether the system tests beside it passed, on the PR's head" do
    step = YAML.safe_load_file(FORGEJO_DIR.join("ci.yml")).dig("jobs", "test", "steps").last

    assert_equal 'script/ci-beside "CI / system (pull_request)"', step["run"]
    assert_equal "${{ github.event.pull_request.head.sha }}", step.dig("env", "HEAD_SHA")
    assert_equal %w[FORGEJO_URL GIT_TOKEN HEAD_SHA], step["env"].keys.sort
  end

  test "every dependent job waits with always() && !failure() plus its own conditions" do
    offenders = []
    each_workflow do |name, _text, doc|
      doc["jobs"].each do |job_name, job|
        offenders << "#{name} job #{job_name}" if job["needs"] && !job["if"].to_s.include?("always() && !failure()")
      end
    end

    assert_empty offenders, "a dependent job without always() && !failure() runs, or is skipped, when its needs failed"
  end

  test "the intake stays off until the owner switches it on, and reads GitHub only through the App" do
    text = FORGEJO_DIR.join("intake.yml").read
    doc = YAML.safe_load(text)

    assert_equal "vars.INTAKE_ENABLED == 'on'", doc.dig("jobs", "intake", "if")
    assert_includes text, "secrets.BRAIN_APP_PRIVATE_KEY"
    refute_match(/GH_TOKEN|GITHUB_PAT|personal access/i, text.lines.reject { |l| l.strip.start_with?("#") }.join)
  end

  # In one job, both zones and the matrix were cut at its time limit; asked for together, GitHub often gave one Mac and
  # cancelled the other two; and each merge cancelled the run of the one before (2026-12-29).
  test "runs the whole suite in both zones, and the extension matrix, on one Mac at a time, and ends the run it began" do
    workflow = YAML.safe_load_file(Rails.root.join(".github/workflows/ci-macos.yml"))
    job = workflow.dig("jobs", "test-macos")
    parts, steps = job.dig("strategy", "matrix", "include"), job["steps"].last(2)

    assert_equal [ %w[ UTC UTC ], %w[ GMT+3 Etc/GMT+3 ], %w[ extensions UTC ] ], parts.map(&:values)
    assert_equal [ false, "${{ matrix.zone }}" ], [ job.dig("strategy", "fail-fast"), job.dig("env", "TZ") ]
    assert_equal [ 1, false ], [ job.dig("strategy", "max-parallel"), workflow.dig("concurrency", "cancel-in-progress") ]
    assert_equal [ "matrix.part != 'extensions'", "matrix.part == 'extensions'" ], steps.pluck("if")
    assert_equal [ "bin/rails db:test:prepare test", "bin/rails db:test:prepare tailwindcss:build && script/extension-matrix" ], steps.pluck("run")
  end

  private
    def each_workflow
      FORGEJO_DIR.glob("*.yml").each { |p| yield "forgejo/#{p.basename('.yml')}", p.read, YAML.safe_load(p.read) }
      GITHUB_DIR.glob("*.yml").each { |p| yield "github/#{p.basename('.yml')}", p.read, YAML.safe_load(p.read) }
    end

    def each_step(doc)
      doc["jobs"].each { |job_name, job| Array(job["steps"]).each { |step| yield job_name, step } }
    end

    # YAML 1.1 reads the key `on` as true.
    def triggers(doc)
      on = doc[true] || doc["on"]
      on.is_a?(Hash) ? on : on.to_s.split.to_h { |t| [ t, nil ] }
    end
end
