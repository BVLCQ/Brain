require "test_helper"
require "puma"

# Testar agora end to end (spec/07 §6 step 5, Harness::Probe): Conectar registers the real CLI in a fake home, and the
# probe starts it exactly as the registration names it, with the agent's environment only, against the app booted on a
# random port. It holds the fake machine's answers (FakeHarnessMachine::ANSWERED, UNAUTHORIZED) to what the bridge
# really prints, so the other tests' fake cannot drift from it.
class HarnessProbeTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  # The fake home, with a machine that runs programs for real, as Harness::Machine does.
  class RunningMachine < FakeHarnessMachine
    def command = Rails.root.join("bin/brain").to_s

    def environment = { "HOME" => root, "PATH" => ENV["PATH"].to_s, "LANG" => "C.UTF-8", "LC_ALL" => "C.UTF-8" }

    def run(argv, env:, timeout:, stdin: nil)
      super
      Memory::Runtime::Machine.new.run(argv, env:, timeout:, stdin:)
    end
  end

  setup do
    @harness_machine.remove
    Harness.machine = @harness_machine = RunningMachine.new.install("codex")
    CommandProbeStore.reset!
    BrainMcp::Endpoint.reset!
  end

  test "connects an agent and tests it through the CLI its registration names, against the running Brain" do
    with_server do |url|
      harness = Harness.of("codex")
      run = acting_as(:owner) { harness.connect(scopes: %w[ read relay ], url:) }
      perform_enqueued_jobs

      assert run.reload.succeeded?, run.steps.map(&:message).compact.join
      call = @harness_machine.calls.sole
      assert_equal [ Rails.root.join("bin/brain").to_s, "mcp", "--url", url ], call.argv.first(4)
      assert_includes @requests, "/mcp"

      token = AccessToken.authenticate(File.read(File.join(@harness_machine.root, ".config/brain/agents/codex.token")).chomp)
      acting_as(:owner) { token.revoke }
      test = acting_as(:owner) { harness.reload.start_test(url:) }
      perform_enqueued_jobs
      assert_equal I18n.t("harnesses.refusals.probe_unauthorized"), test.reload.steps.sole.message
    end
  end

  test "reads the bridge's own answer to brain_overview as the fake machine gives it" do
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }.token
    file = Harness::TokenFile.new(slug: "codex", home: @harness_machine.home)
    file.write(token)

    with_server do |url|
      server = Harness::Registration::Server.new(command: @harness_machine.command, url:, token_file: file.path)
      result = @harness_machine.run([ server.command, *server.args ], env: @harness_machine.environment, timeout: 30, stdin: Harness::Probe::INPUT)

      assert result.ok?, result.out
      answer = result.out.lines.map { JSON.parse(it) }.find { it["id"] == Harness::Probe::CALL_ID }
      fake = FakeHarnessMachine::ANSWERED.out.lines.map { JSON.parse(it) }.find { it["id"] == Harness::Probe::CALL_ID }
      assert_equal fake.dig("result", "content", 0).keys.sort, answer.dig("result", "content", 0).keys.sort
      overview = JSON.parse(answer.dig("result", "content", 0, "text"))
      assert_equal Current.today.to_s, overview["today"], "the overview answers bare, as Brain 2 did"
      assert_equal Counts::KEYS.map(&:to_s), overview["counts"].keys
      assert_nil Harness::Probe.judge(result)
    end
  end

  private
    def with_server
      @requests = []
      app = Rails.application
      recorder = ->(env) { @requests << env["PATH_INFO"]; app.call(env) }
      server = Puma::Server.new(recorder)
      server.add_tcp_listener("127.0.0.1", 0)
      server.run
      yield "http://127.0.0.1:#{server.connected_ports.first}"
    ensure
      server&.stop(true)
    end
end
