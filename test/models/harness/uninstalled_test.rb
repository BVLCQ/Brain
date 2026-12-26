require "test_helper"

# An agent uninstalled between the page and the press, or while its job runs (#384): Brain looks again right before each
# write, never makes the agent's folder again, and never says it is connected. In a fake home, never the machine's.
class Harness::UninstalledTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  URL = FakeHarnessMachine::URL
  KINDS = Harness::Agent.all.map(&:kind).freeze

  setup do
    @machine = @harness_machine.install_cli
    @before = @machine.tree
    harnesses(:claude_code).update!(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
  end

  test "refuses to connect an agent that left since the page was drawn, and writes nothing" do
    KINDS.each do |kind|
      @machine.install(kind)
      assert Harness::Roster.new[kind].detected
      uninstall(kind)

      refused = assert_raises(Harness::Refused, kind) { acting_as(:owner) { Harness.of(kind).connect(scopes: %w[ read ], url: URL) } }
      assert_equal :agent_gone, refused.reason
      assert_equal @before, @machine.tree, kind
    end
    assert_empty Run.where(kind: Harness::Connectable::RUN_KINDS)
  end

  test "keeps every other voice out before it looks" do
    %i[ agent relay unattended ].each do |who|
      assert_raises(Brain::Error) { acting_as(who) { Harness.of("codex").connect(scopes: %w[ read ], url: URL) } }
    end
  end

  test "stops at the next step when the agent leaves in the middle, with no folder made again and nothing connected" do
    KINDS.product(%i[ token mcp skill hook ]).each do |kind, step|
      @machine.install(kind)
      harness = Harness.of(kind)
      run = acting_as(:owner) { harness.connect(scopes: %w[ read ], url: URL) }
      steps = run.definition.steps
      acting_as(:owner) do
        steps.take_while { it.key != step.to_s }.each { it.work.call(run) }
        uninstall(kind)

        failure = assert_raises(Run::Failure, "#{kind} #{step}") { run.definition[step].work.call(run) }
        assert_equal I18n.t("harnesses.refusals.agent_gone"), failure.message
      end

      assert_not File.exist?(folder(kind)), "#{kind}: made again by #{step}"
      assert_not harness.reload.connected?, "#{kind} #{step}"
      acting_as(:owner) { run.cancel }
    end
  end

  test "still connects an agent whose program is here and that never made its folder" do
    @machine.install_program("codex")
    acting_as(:owner) { Harness.of("codex").connect(scopes: %w[ read ], url: URL) }
    perform_enqueued_jobs

    assert Harness.of("codex").connected?
  end

  test "connects no agent that Agentes says is absent, though its own config folder is still here" do
    %w[ claude-code codex hermes ].each do |kind|
      @machine.install(kind)
      work = File.join(@machine.root, "#{kind}-trabalho").tap { |path| Dir.mkdir(path) }
      harness = Harness.of(kind)
      acting_as(:owner) { harness.change_config_folder(work, url: URL) }
      uninstall(kind)
      before = @machine.tree

      assert_not Harness::Roster.new[kind].detected
      assert_equal :agent_gone, assert_raises(Harness::Refused, kind) { acting_as(:owner) { harness.connect(scopes: %w[ read ], url: URL) } }.reason
      assert_equal [ before, false ], [ @machine.tree, harness.reload.connected? ]
    end
  end

  test "never makes again a config folder that is gone, and moves nothing back to the folder of an agent that is" do
    @machine.install("codex")
    work = File.join(@machine.root, "codex-trabalho").tap { |path| Dir.mkdir(path) }
    harness = Harness.of("codex")
    acting_as(:owner) { harness.change_config_folder(work, url: URL) }
    FileUtils.rm_rf(work)
    assert_equal :config_folder_missing, assert_raises(Harness::Refused) { acting_as(:owner) { harness.connect(scopes: %w[ read ], url: URL) } }.reason
    assert_not File.exist?(work)

    Dir.mkdir(work)
    acting_as(:owner) { harness.connect(scopes: %w[ read ], url: URL) }
    perform_enqueued_jobs
    assert harness.reload.connected?
    uninstall("codex")
    before = @machine.tree
    assert_equal :agent_gone, assert_raises(Harness::Refused) { acting_as(:owner) { harness.change_config_folder("", url: URL) } }.reason
    assert_equal [ before, work ], [ @machine.tree, harness.reload.config_dir ]
  end

  private
    def folder(kind) = File.join(@machine.root, Harness::Agent.fetch(kind).folder)
    def uninstall(kind) = FileUtils.rm_rf(folder(kind))
end
