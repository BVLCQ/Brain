require "test_helper"
require "yaml"

# CI is bin/ci (workflow.md §5): the composite actions the Forgejo jobs run hold the steps of config/ci.rb, in its order,
# the browser's in one of their own (A-20), so a gate that is red on a PR is red on a developer's machine, and the reverse.
class CiParityTest < ActiveSupport::TestCase
  # Steps of config/ci.rb that have no place in the job container, each with the reason.
  LEFT_OUT = {
    "Setup" => "git hooks and a development database are not the job's business",
    "Security: Owner-data gate" => "it needs the private term list, so it is data-gate.yml, main's copy"
  }.freeze

  # How a config/ci.rb command reads in the action, where the action splits or prefixes it.
  EQUIVALENT = {
    "bin/rails test" => /\Abin\/rails (db:test:prepare )?test\z/,
    "env RAILS_ENV=test bin/rails db:seed:replant" => /\Abin\/rails db:seed:replant\z/
  }.freeze

  BROWSER = "Tests: System"

  test "the action runs the steps of config/ci.rb, in order, and leaves out only what is declared" do
    ci_steps = Rails.root.join("config/ci.rb").read.scan(/^\s*step "([^"]+)", "((?:[^"\\]|\\.)*)"/).map { |name, cmd| [ name, cmd.gsub('\"', '"') ] }
    wanted = ci_steps.reject { |name, _| LEFT_OUT.key?(name) || name == BROWSER }
    assert_equal LEFT_OUT.keys.sort, (ci_steps.map(&:first) & LEFT_OUT.keys).sort, "a declared omission no longer exists in config/ci.rb"

    lines = action_commands
    cursor = 0
    wanted.each do |name, command|
      matcher = EQUIVALENT[command] || command
      found = lines.each_with_index.find { |line, i| i >= cursor && (matcher.is_a?(Regexp) ? matcher.match?(line) : line == matcher) }
      assert found, "the action does not run #{name} (`#{command}`) after step #{cursor}"
      cursor = found.last + 1
    end
  end

  test "the browser's step is the other action's, in as many processes as bin/ci" do
    workers = Rails.root.join("config/ci.rb").read[/^\s*step "#{BROWSER}", "PARALLEL_WORKERS=(\d+) bin\/rails test:system"$/, 1]
    tests = steps("system-tests").find { |s| s["name"] == BROWSER }

    assert workers
    assert_equal({ "PARALLEL_WORKERS" => workers }, tests["env"])
    assert_equal "bin/rails test:system", tests["run"].lines.last.strip
    assert_no_match(/test:system/, action_commands.join("\n"))
  end

  # A day read from the server's clock passes for the machine's day in UTC, and only there (review-pitfalls.md).
  test "the suite runs once, in the owner's offset" do
    assert_equal [ [ "bin/rails db:test:prepare test", "Etc/GMT+3" ] ], steps("bin-ci").filter_map { |s| [ s["run"], s.dig("env", "TZ") ] if s.dig("env", "TZ") }
    assert_equal "6", steps("bin-ci").find { |s| s.dig("env", "TZ") }.dig("env", "PARALLEL_WORKERS"), "the machine cannot hold more beside the browser's job"
    assert_equal "test", steps("bin-ci").find { |s| s["run"].to_s.include?("db:seed:replant") }.dig("env", "RAILS_ENV")
  end

  private
    def action_commands
      steps("bin-ci").flat_map { |s| s["run"].to_s.lines.map(&:strip) }.reject(&:empty?)
    end

    def steps(action) = YAML.safe_load_file(Rails.root.join(".forgejo/actions/#{action}/action.yml")).dig("runs", "steps")
end
