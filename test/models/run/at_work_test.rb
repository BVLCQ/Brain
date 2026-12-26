require "test_helper"

# A canceled run's step goes on until it ends, holding the run's lock (#382). Whoever starts a run beside it waits for it: two
# agents, two copies or two hands in the same agent's home would work at once. One matrix over every start that looks first.
class Run::AtWorkTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, BackupWorkspace

  URL = FakeHarnessMachine::URL
  MONDAY = Time.utc(2026, 12, 21, 7, 40)

  test "every start waits for the canceled run whose step is still at work, and goes ahead once it ends" do
    settings = AutoSync::Settings.new({ "enabled" => true, "times" => %w[ 07:40 ], "catch_up" => true })
    codex = Harness.of("codex")
    @harness_machine.install_cli.install("codex")
    acting_as(:owner) { codex.save! }

    {
      "Sincronizar agora" => [ "auto_sync", {}, -> { AutoSync.start_now } ],
      "the routine's look" => [ "auto_sync", {}, -> { AutoSync::Schedule.tick(now: MONDAY.in_time_zone(Current.zone), settings:, shifts: []) } ],
      "Fazer backup agora" => [ "backup", {}, -> { Backup.start_now } ],
      "Sondar" => [ "connection_probe", { connection: "google" }, -> { Connections::Kinds.start_probe } ],
      "Conferir a máquina" => [ "setup_machine_check", {}, -> { Setup::MachineCheck.start } ],
      "Conectar" => [ "harness_connect", { harness: codex.id }, -> { codex.connect(scopes: %w[ read ], url: URL, skills: Extension::Skills.offered.map(&:token)) } ],
      "a memory job" => [ "memory_sync", {}, -> { Memory::SetupJobs.repair } ]
    }.each do |name, (kind, arguments, start)|
      ending = acting_as(:owner) { Run.start(kind, arguments:).tap(&:cancel) }

      with_zone("UTC") do
        Run::Lock.hold(ending) { assert_no_difference(-> { Run.count }, name) { attempt(start) } }
        assert_difference(-> { Run.count }, 1, "#{name}: once it ended") { attempt(start) }
      end
      Run.find_each { |run| run.update!(status: Run::STATUSES[:succeeded]) }
    end
  end

  test "Desconectar waits too, so a canceled Conectar writes nothing in a home already cleaned" do
    harness = harnesses(:claude_code)
    ending = acting_as(:owner) { Run.start(:harness_connect, arguments: { harness: harness.id, scopes: %w[ read ], url: URL, skills: [] }).tap(&:cancel) }

    Run::Lock.hold(ending) do
      refused = assert_raises(Brain::Error::Validation) { acting_as(:owner) { harness.disconnect } }
      assert_equal I18n.t("harnesses.refusals.running", agent: harness.name), refused.message
    end
    assert_empty harness.events.where(action: "harness_disconnected")
  end

  test "a memory job he canceled is only awaited, never offered to be canceled again" do
    refused = -> { assert_raises(Brain::Error::Validation) { acting_as(:owner) { Memory::SetupJobs.repair } }.message }

    %w[ memory_sync decider_install ].each do |kind|
      run = acting_as(:owner) { Run.start(kind) }
      assert_equal I18n.t("configurations.memory_setup_jobs.busy"), refused.call
      acting_as(:owner) { run.cancel }
      Run::Lock.hold(run) { assert_equal I18n.t("configurations.memory_setup_jobs.ending"), refused.call }
    end
  end

  private
    def attempt(start)
      acting_as(:owner) { start.call }
    rescue Brain::Error::Validation
      nil
    end

    def with_zone(zone)
      previous, ENV["TZ"] = ENV["TZ"], zone
      Current.reset
      yield
    ensure
      ENV["TZ"] = previous
      Current.reset
    end
end
