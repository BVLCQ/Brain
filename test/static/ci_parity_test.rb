require "test_helper"
require "yaml"

# CI is bin/ci (workflow.md §5): the composite action the Forgejo jobs run holds the steps of config/ci.rb, in its
# order, and another the suite in its second zone, so a gate that is red on a PR is red on a developer's machine, and the reverse.
class CiParityTest < ActiveSupport::TestCase
  # Steps of config/ci.rb that have no place in the job container, each with the reason.
  LEFT_OUT = {
    "Setup" => "git hooks and a development database are not the job's business",
    "Security: Owner-data gate" => "it needs the private term list, so it is data-gate.yml, main's copy"
  }.freeze

  # How a config/ci.rb command reads in the action, where the action splits or prefixes it.
  EQUIVALENT = {
    "bin/rails test" => /\Abin\/rails (db:test:prepare )?test\z/,
    "PARALLEL_WORKERS=1 bin/rails test:system" => /\Abin\/rails test:system\z/,
    "env RAILS_ENV=test bin/rails db:seed:replant" => /\Abin\/rails db:seed:replant\z/
  }.freeze

  test "the action runs the steps of config/ci.rb, in order, and leaves out only what is declared" do
    ci_steps = Rails.root.join("config/ci.rb").read.scan(/^\s*step "([^"]+)", "((?:[^"\\]|\\.)*)"/).map { |name, cmd| [ name, cmd.gsub('\"', '"') ] }
    wanted = ci_steps.reject { |name, _| LEFT_OUT.key?(name) }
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

  test "the action sets the time zones and the serial system tests the gate names" do
    steps, second = %w[bin-ci suite-gmt3].map { |it| YAML.safe_load_file(Rails.root.join(".forgejo/actions/#{it}/action.yml")).dig("runs", "steps") }

    assert_equal %w[UTC], steps.filter_map { |s| s.dig("env", "TZ") }
    assert_equal [ [ "bundle install --jobs 4", nil ], [ "bin/rails db:test:prepare test", { "TZ" => "Etc/GMT+3" } ] ], second.map { |s| s.values_at("run", "env") }
    assert_equal "1", steps.find { |s| s["run"].to_s.include?("test:system") }.dig("env", "PARALLEL_WORKERS")
    assert_equal "test", steps.find { |s| s["run"].to_s.include?("db:seed:replant") }.dig("env", "RAILS_ENV")
  end

  private
    def action_commands
      YAML.safe_load_file(Rails.root.join(".forgejo/actions/bin-ci/action.yml")).dig("runs", "steps")
        .flat_map { |s| s["run"].to_s.lines.map(&:strip) }.reject(&:empty?)
    end
end
