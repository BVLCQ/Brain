require "test_helper"

# Memória's two questions (spec/08 §4, P8-04e): whether the step is done, and where the memory stands now, each read on its own
# for every choice and every end of its job, on a fake machine.
class Setup::MemoryChoiceTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, SetupMemory

  # The last job, whether this computer ever had the server, whether it answers => the standing, and whether the step is done.
  MATRIX = {
    [ nil, false, true ] => [ :waiting, false ],
    [ :queued, false, true ] => [ :under_way, false ],
    [ :failed, false, true ] => [ :failed, false ],
    [ :failed, true, true ] => [ :failed, false ],
    [ :canceled, true, true ] => [ :canceled, false ],
    [ :running, true, true ] => [ :interrupted, false ],
    [ :succeeded, true, true ] => [ :working, true ],
    [ :succeeded, true, false ] => [ :down, true ],
    [ :succeeded, false, true ] => [ :waiting, false ]
  }.freeze

  MATRIX.each do |(status, started, answers), (standing, settled)|
    test "with the last job #{status.inspect}, the server #{started ? "once" : "never"} here and #{answers ? "answering" : "silent"}, it is #{standing}" do
      choose "embed"
      memory_run(status) if status
      server_started if started
      @hindsight_up = answers

      assert_equal [ standing, settled ], [ choice.standing, choice.settled? ]
      choose_none_by_hand
      assert_equal status == :queued ? :under_way : :off, choice.standing, "with none, only a job at work is still told"
      assert_predicate choice, :settled?
      MemorySetup.delete_all
      assert_equal status == :queued ? :under_way : :unchosen, choice.standing, "the default is no choice of his"
      assert_not choice.settled?
    end
  end

  test "is under way while a process holds the job, and reads the last job that touches the server" do
    choose "embed"
    run = memory_run(:running)
    Run::Lock.hold(run) { assert_equal :under_way, choice.standing }
    run.update_columns(status: Run::STATUSES[:succeeded])
    server_started
    memory_run(:failed, kind: :memory_sync)
    assert_equal :working, choice.standing, "a sync says nothing of the install"
    memory_run(:failed, kind: :memory_apply)
    assert_equal :failed, choice.standing
  end

  test "stays ready after an update that failed, whose server went back to what it was" do
    choose "embed"
    memory_run(:succeeded)
    server_started
    memory_run(:failed, kind: :memory_update)
    assert_equal [ :working, true, false ], [ choice.standing, choice.settled?, choice.installable? ]
  end

  # What he may press after a failure: the job resumed at its step, for the same choice, and a new one, always but over a server of
  # another version, which only Atualizar moves, with a copy kept.
  test "offers a new install after any failure, and the failed job's own again only while his choice and what it needs stand" do
    choose "embed"
    %i[ memory_install memory_apply ].each do |kind|
      memory_run(:failed, kind:)
      assert_equal [ true, true, :runtime_stopped ], buttons, kind
    end
    %i[ runtime_missing lm_studio_missing ].each do |cause|
      memory_run(:failed, message: I18n.t("memory.runtime.failures.#{cause}"))
      assert_equal [ true, false, cause ], buttons
    end
    memory_run(:failed, message: "de outro")
    assert_equal [ true, true, :other ], buttons

    acting_as(:owner) { MemorySetup.current.configure(slots: { "embeddings" => { "provider" => "openai", "key" => "chave-errada-demo" } }) } # secret-scan: allow
    assert_equal [ true, false, :changed ], buttons
    memory_run(:failed)
    assert_equal [ true, true, :runtime_stopped ], buttons, "a job of the choice of now"
    acting_as(:owner) { MemorySetup.current.configure(slots: { "embeddings" => { "key" => "chave-certa-demo" } }) } # secret-scan: allow
    assert_equal [ true, false, :changed ], buttons, "a key alone is a change"

    Memory::Runtime.new.state.update(port: 8890, image: SweepMemoryRuns::OLDER_IMAGE)
    assert_equal [ false, false, :outdated ], buttons
    assert_match(/de outra versão/, refused)
    memory_run(:failed, kind: :memory_apply)
    assert_equal [ false, false, :outdated ], buttons, "the same choice too: the apply would move the server"
  end

  test "names another job at work, but not its own or one that stopped" do
    choose "embed"
    memory_run(:queued)
    assert_nil choice.other_job
    Run.update_all(status: Run::STATUSES[:succeeded])
    sync = memory_run(:queued, kind: :memory_sync)
    assert_equal sync, choice.other_job
    sync.update_columns(status: Run::STATUSES[:running])
    assert_nil choice.other_job
  end

  test "installs once, only what was chosen, and never over a job that is still ending" do
    assert_match(/Escolha antes/, refused)
    choose "none"
    assert_match(/Escolha antes/, refused)
    choose "embed"
    run = acting_as(:owner) { choice.install }
    assert_equal [ "memory_install", {} ], [ run.kind, run.arguments ]
    assert_match(/já está rodando/, refused)

    acting_as(:owner) { run.cancel }
    Run::Lock.hold(run) { assert_match(/ainda está terminando/, refused) }
    assert acting_as(:owner) { choice.install }
    assert_equal 2, Run.where(kind: "memory_install").count
  end

  test "is the owner's to install, never an agent's or an unattended run's" do
    choose "embed"
    %i[ agent unattended ].each { |who| assert_raises(Brain::Error) { acting_as(who) { choice.install } } }
    assert_empty Run.where(kind: "memory_install")
  end

  test "is a step only while a memory extension is on, in its place, and says when its job is under way" do
    line = -> { Setup.new.lines.find { it.step.key == "memoria" } }
    keys = Setup.new.steps.map(&:key)
    assert_equal "conectores", keys[keys.index("memoria") - 1]
    assert_equal :missing, line.call.standing
    choose "embed"
    memory_run(:queued)
    assert_equal :under_way, line.call.standing
    assert_not_equal "memoria", Setup.new.resume.key
    extensions(:hindsight).update!(enabled: false)
    assert_nil line.call
  end

  private
    def choice = Setup::MemoryChoice.new

    def buttons = choice.then { [ it.installable?, it.retryable?, it.advice ] }

    def choose_none_by_hand = MemorySetup.first.update_columns(mode: "none")

    def refused
      assert_raises(Brain::Error::Validation) { acting_as(:owner) { choice.install } }.message
    end
end
