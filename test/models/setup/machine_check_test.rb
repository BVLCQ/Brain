require "test_helper"
require_relative "../../support/fake_runtime_machine"

# "Conferir a máquina" (P8-04f): a live job of Saúde's own checks and the memory's container, which changes nothing.
class Setup::MachineCheckTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  test "says each finding in its words, and goes on past one to look at" do
    @health_machine.service, @health_machine.free_bytes = :off, 1.gigabyte
    run = check

    assert_equal %w[ service container disk clock ], run.steps.map(&:key)
    assert_equal %w[ feito pulado aviso feito ], run.steps.map(&:state)
    assert_predicate run, :succeeded?
    assert_match(/como você escolheu/, run.steps.first.message)
    assert_equal I18n.t("setup.machine.container.unneeded"), run.steps.second.message
    assert_equal Health::Checks.disk.cause, run.steps.third.message
    assert_equal [ 0, [], [] ], [ @health_machine.enabled, @health_machine.reindexed, @health_machine.copies ]
  end

  test "asks for the container only while the memory is on, and starts nothing" do
    Extension.find_or_create_by!(name: "hindsight") { it.version = "1.0.0" }.update!(enabled: true)
    stopped = FakeRuntimeMachine.new.installed!.answer(/docker info/, false)

    { missing: FakeRuntimeMachine.new, stopped:, running: FakeRuntimeMachine.new.installed! }.each do |state, machine|
      Memory::Runtime.machine = machine
      step = check.steps.second
      assert_equal [ state == :running ? "feito" : "aviso", I18n.t(state, scope: "setup.machine.container") ], [ step.state, step.message ]
      assert_empty machine.calls.map(&:line).grep_v(/docker info/), state
    end
  end

  test "starts one at a time, for the owner in person alone" do
    acting_as(:owner) do
      assert Setup::MachineCheck.start
      assert_nil Setup::MachineCheck.start
      Setup::MachineCheck.last.cancel
      assert Setup::MachineCheck.start
      Setup::MachineCheck.last.cancel
    end
    %i[ relay agent unattended ].each { |who| assert_raises(Brain::Error, who.to_s) { acting_as(who) { Setup::MachineCheck.start } } }
    assert_equal 2, Run.where(kind: Setup::MachineCheck::KIND).count
  end

  test "gives up a check that failed or was cut short for the new one, and says so of no other" do
    acting_as(:owner) do
      { failed: { status: "falhou" }, interrupted: { status: "rodando" } }.each do |how, state|
        Setup::MachineCheck.start
        old = Setup::MachineCheck.last.tap { it.update!(state) }
        assert_not Setup::MachineCheck.under_way?(old), how
        assert Setup::MachineCheck.start, how
        assert_predicate old.reload, :canceled?, how
        Setup::MachineCheck.last.cancel
      end
    end
  end

  private
    def check
      acting_as(:owner) { Setup::MachineCheck.start }
      perform_enqueued_jobs
      Setup::MachineCheck.last
    end
end
