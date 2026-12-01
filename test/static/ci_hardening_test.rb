require "test_helper"
require "yaml"

class CiHardeningTest < ActiveSupport::TestCase
  WORKFLOWS_DIR = Rails.root.join(".github/workflows")
  STATUS_CONTEXT = "data-gate (status)"
  STATUS_CURL = 'curl -fsS -m 60 --retry 5 --retry-all-errors --retry-delay 5 -X POST "$GITHUB_API_URL/repos/$GITHUB_REPOSITORY/statuses/$TARGET_SHA"'
  SHA_PIN_RE = /\A[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+@[0-9a-f]{40}\z/

  def setup
    @ci_text = WORKFLOWS_DIR.join("ci.yml").read
    @gate_text = WORKFLOWS_DIR.join("data-gate.yml").read
    @ci = YAML.safe_load(@ci_text)
    @gate = YAML.safe_load(@gate_text)
  end

  test "separates data-gate and ci into distinct workflows with minimal top-level permissions" do
    assert_equal [ "data-gate" ], @gate.fetch("jobs").keys
    refute_includes @ci.fetch("jobs").keys, "data-gate"

    assert_equal({ "contents" => "read" }, @ci["permissions"])
    assert_equal({ "contents" => "read" }, @gate["permissions"])
  end

  test "never enables shell tracing or interpolates expressions inside run blocks" do
    { "ci.yml" => [ @ci_text, @ci ], "data-gate.yml" => [ @gate_text, @gate ] }.each do |name, (text, parsed)|
      refute_includes text, "set -x", "#{name} must not enable shell tracing"
      refute_match(/^\s*bash\s+-[a-zA-Z]*x/, text, "#{name} must not trace bash")

      parsed.fetch("jobs").each do |job_name, job|
        job.fetch("steps").each do |step|
          run_block = step["run"].to_s
          refute_includes run_block, "${{", "#{name} job #{job_name} step '#{step['name']}' interpolates expression in run:"
        end
      end
    end
  end

  test "pins every GitHub Action to a 40-char commit SHA and disables checkout credential persistence" do
    @ci.fetch("jobs").each do |job_name, job|
      job.fetch("steps").each do |step|
        next unless (uses = step["uses"])

        assert_match SHA_PIN_RE, uses, "ci.yml job #{job_name} uses unpinned action #{uses}"
        if uses.start_with?("actions/checkout@")
          assert_equal false, step.dig("with", "persist-credentials"), "ci.yml job #{job_name} must set persist-credentials: false"
        end
      end
    end
  end

  test "runs all jobs only on GitHub-hosted runners" do
    [ @ci_text, @gate_text ].each do |text|
      refute_includes text, "self-hosted"
      refute_includes text, "privileged"
    end
  end

  test "hardens data-gate.yml trigger, permissions, secret scoping, and status lifecycle" do
    on_block = @gate[true] || @gate["on"]
    assert_equal %w[pull_request_target push], on_block.keys
    assert_equal %w[opened synchronize reopened edited], on_block.dig("pull_request_target", "types")
    assert_equal %w[main], on_block.dig("push", "branches")
    assert_nil on_block.dig("pull_request_target", "paths")
    assert_nil on_block.dig("pull_request_target", "branches-ignore")

    job = @gate.dig("jobs", "data-gate")
    assert_nil job["if"], "data-gate job must never have an if: guard"
    assert_nil job["continue-on-error"]
    assert_equal({ "contents" => "read", "statuses" => "write" }, job["permissions"])
    assert_match(/\Aruby:4\.0\.\d+@sha256:[0-9a-f]{64}\z/, job.dig("container", "image"))

    steps = job.fetch("steps")
    assert steps.none? { |s| s.key?("uses") }, "data-gate.yml must not use third-party actions"

    # Secret reaches ONLY the gate step env, never job env or other steps
    refute_includes job.fetch("env", {}).to_s, "secrets."
    secret_steps = steps.select { |s| s.to_s.include?("secrets.") }
    assert_equal 1, secret_steps.size
    gate_step = secret_steps.first
    assert_equal "gate", gate_step["id"]
    assert_equal "${{ secrets.BRAIN_PRIVATE_TERMS }}", gate_step.dig("env", "BRAIN_PRIVATE_TERMS")
    assert_nil gate_step["if"]
    assert_includes gate_step["run"], "script/data-gate --ci"
    assert_includes gate_step["run"], 'export HOME="$PWD/.home-data-gate"'

    # Pending status is posted first before any checkout
    first_step = steps.first
    assert_equal "github.event_name == 'pull_request_target'", first_step["if"]
    assert_includes first_step["run"], STATUS_CURL
    assert_includes first_step["run"], '"state":"pending"'
    assert_includes first_step["run"], STATUS_CONTEXT
    refute_includes first_step["run"], "git "

    # Checkout unsets auth header right after fetch
    checkout_step = steps[1]
    assert_nil checkout_step["if"]
    assert_operator checkout_step["run"].index("git fetch"), :<, checkout_step["run"].index("git config --unset http.extraheader")

    # Final status runs always() and falls back to curl if main checkout failed
    last_step = steps.last
    assert_equal "always() && github.event_name == 'pull_request_target'", last_step["if"]
    assert_includes last_step["run"], "script/data-gate status"
    assert_includes last_step["run"], STATUS_CURL
    assert_includes last_step["run"], '"state":"error"'
  end

  test "never exposes secrets to ci.yml and requires aggregate ci job" do
    refute_includes @ci_text, "secrets."
    refute_includes @ci_text, "pull_request_target"

    ci_job = @ci.dig("jobs", "ci")
    assert_not_nil ci_job
    assert_equal %w[checks test system seeds], ci_job["needs"]
    assert_equal "always()", ci_job["if"]
  end
end
