require "test_helper"
require_relative "../../support/switching"
require_relative "../../support/renewal_world"

# A memory that keeps documents one way, as an extension that is not Brain's may.
module Soro
  class Provider
    class << self
      def kept = @kept ||= {}

      def store(documents, bank:)
        documents.each { kept[[ bank, it.id ]] = it.content }
        {}
      end

      def forget(id, bank:) = kept.delete([ bank, id ])
      def status(queued, bank:) = queued.transform_values { "done" }
      def recall(*, **) = []
    end
  end

  # One that loads and raises at whatever is asked of it.
  class Quebrado
    class << self
      def respond_to?(name, all = false) = name.to_sym.in?([ *Memory::Provider::QUESTIONS, *Memory::Provider::ACTS ]) ? raise("o provedor quebrou") : super
    end
  end
end

# This Brain's memory in the switch (P9-03d, H-02, ADR-0036 items 26 to 30), on the fake Hindsight in its worst case (`llm_reads`): it is fed from the
# records here alone, never twice, and by the LLM only after a yes to a cost that had them in it. No state of the memory stops the switch.
class Brain2::RememberingTest < ActiveSupport::TestCase
  include Switching

  RETAIN = "http://127.0.0.1:8890/v1/default/banks/brain/memories"
  STEP = "brain2_switch.memory.step"

  setup do
    acting_as(:owner) { Extension.turn_on("hindsight") }
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    MemorySetup.current.update!(mode: "embed")
  end

  test "asks for what the memory still lacks, and once it has all of it asks for nothing" do
    import_brain2
    missing = Memory::Sync.new.report.pending
    assert_operator missing, :>, 1
    assert_equal [ "feito", I18n.t("brain2_switch.memory.missing.sent", count: missing), 1 ], switched
    assert_empty @fake.banks, "the switch sends nothing itself"
    assert_nil on_page

    2.times { feed }
    before = @fake.banks["brain"][:documents].dup
    install_brain2
    assert_equal [ "feito", I18n.t("kept", scope: STEP), 0 ], switched
    feed
    assert_equal before, @fake.banks["brain"][:documents]
  end

  test "a yes given before the import does not cover what the import brings: the LLM reads none of it until he sees the cost" do
    full
    say_yes
    assert_equal "full", Memory::Reading.new.current
    assert_includes import_gate, I18n.t("imports.found.llm")

    import_brain2
    2.times { feed }
    assert_empty @fake.llm_reads
    state, message, asked = switched
    assert_equal [ "aviso", 0 ], [ state, asked ]
    assert_match(/\AA memória espera o seu sim para o modelo de IA ler \d+ documentos? \(custo estimado: .*US\$ \d/, message)
    feed
    assert_empty @fake.llm_reads, "nor by the switch"
    assert_equal [ :waits, I18n.t("brain2_switch.memory.page.waits") ], on_page

    say_yes
    feed
    read = @fake.llm_reads.sort
    assert_equal Memory::Document.told.where(bank: "memory").pluck(:document_id).sort, read.uniq, "all of it, by that yes"
    assert_nil on_page
    install_brain2
    assert_equal [ "feito", I18n.t("read", scope: STEP), 0 ], switched
    feed
    assert_equal read, @fake.llm_reads.sort
  end

  test "with no yes at all, or one for another LLM, it waits as well" do
    import_brain2
    full
    assert_equal "aviso", switched.first
    say_yes
    assert_nil on_page
    MemorySetup.current.update!(providers: { "llm" => "openai" })
    assert_equal :waits, on_page.first
  end

  test "a yes given after the import covers what he wrote since, and the step says that the LLM reads it" do
    import_brain2
    full
    say_yes
    feed
    acting_as(:owner) { Decision.create!(code: "DEC-0900", title: "Assar o pão às cinco", decided_on: Date.new(2026, 12, 1)) }
    assert_equal [ "feito", missing_words(1, by_llm: 1), 1 ], switched
  end

  test "the step counts only what is still to be there, and says the LLM's part of the memory bank's alone" do
    import_brain2
    full
    say_yes
    2.times { feed }
    leaving = Memory::Document.create!(bank: "memory", document_id: "DEC-0999", signature: Memory::Reading.sign("x", "full"), state: "stored", stored_at: Time.current)
    install_brain2
    assert_equal [ "feito", I18n.t("read", scope: STEP), 1 ], switched, "one that is only to leave is asked for, and is not missing"
    leaving.destroy!

    Original.first.then { |original| Original.where(id: original.id).update_all(reference: true) }
    assert_equal({ "knowledge" => 1 }, Memory::Sync.new.missing)
    install_brain2
    assert_equal [ "feito", missing_words(1), 1 ], switched
    acting_as(:owner) { Decision.create!(code: "DEC-0900", title: "Assar o pão às cinco", decided_on: Date.new(2026, 12, 1)) }
    install_brain2
    assert_equal [ "feito", missing_words(2, by_llm: 1), 1 ], switched
  end

  test "each state of the memory has its words in the gate, in the step and on the page, and none stops the switch" do
    import_brain2
    2.times { feed }
    rebuild = -> { Run.create!(kind: "memory_rebuild", status: Run::STATUSES[:queued], presence: "owner", actor_kind: "owner", arguments: {}) }
    {
      off: [ "pulado", -> { MemorySetup.current.update!(mode: "none") }, -> { MemorySetup.current.update!(mode: "embed") } ],
      unprovided: [ "pulado", -> { turn_off "hindsight" }, -> { acting_as(:owner) { Extension.turn_on("hindsight") } } ],
      rebuilding: [ "feito", rebuild, -> { Run.where(kind: "memory_rebuild").delete_all } ],
      untold: [ "aviso", -> { Memory::Document.lose_track }, -> { Memory::Document.where(Memory::Document::UNTOLD).delete_all } ]
    }.each do |state, (outcome, before, after)|
      install_brain2
      before.call
      assert_includes gate, I18n.t(state, scope: "brain2_switch.memory.gate")
      assert_equal [ outcome, I18n.t(state, scope: STEP), 0 ], switched, state
      assert_equal [ state, I18n.t(state, scope: "brain2_switch.memory.page") ], on_page
      after.call
    end
  end

  test "what keeps the server from taking documents is said, what is missing waits for it, and the switch goes on" do
    import_brain2
    %w[ server_missing server_stopped server_unhealthy runtime_stopped lm_studio_stopped model_missing settings_unknown ].each do |problem|
      install_brain2
      Memory::Runtime.new.state.update(watch: { "checked_at" => Time.current.iso8601, "problem" => problem })
      state, message, asked = switched
      held = I18n.t("brain2_switch.memory.held", problem: I18n.t(problem, scope: "memory.runtime.problems"))
      assert_equal [ "aviso", 1 ], [ state, asked ], problem
      assert message.match?(/\A\d+ documentos ainda não estão na memória/) && message.end_with?(held), message
      assert_equal [ :kept, held ], on_page
    end

    full
    longest = I18n.t("memory.runtime.problems").except(*%i[ decider_missing decider_stopped decider_still_running decider_port_moved ]).max_by { it.last.size }.first
    install_brain2
    Memory::Runtime.new.state.update(watch: { "checked_at" => Time.current.iso8601, "problem" => longest.to_s })
    assert_operator switched[1].size, :<, Run::Step::MESSAGE_LIMIT, "nothing is cut off its end"
  end

  test "a server created for another choice of his, and a computer that cannot make the vectors, are said before the watch looks" do
    import_brain2
    MemorySetup.current.update!(mode: "full", providers: { "llm" => "openai" })
    Memory::Runtime.new.state.update(made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    MemorySetup.current.update!(mode: "embed", providers: {})
    said = ->(key) { I18n.t("brain2_switch.memory.held", problem: I18n.t(key, scope: "memory.runtime.problems")) }
    assert_equal said.(:settings_stale), Brain2::Switch::Remembering.new.standing
    ActiveSupport::IsolatedExecutionState[:brain_platform] = Brain::Platform.new("intel_mac")
    assert_equal said.(:embeddings_unsupported), Brain2::Switch::Remembering.new.standing
  ensure
    ActiveSupport::IsolatedExecutionState[:brain_platform] = nil
  end

  test "neither the decider's trouble nor one from before the memory was on is the memory's" do
    import_brain2
    2.times { feed }
    [ { "problem" => "decider_stopped" }, { "problem" => "server_stopped", "off" => true } ].each do |watch|
      Memory::Runtime.new.state.update(watch:)
      assert_nil Brain2::Switch::Remembering.new.problem
    end
    turn_off "hindsight"
    Memory::Runtime.new.state.update(watch: { "problem" => "server_stopped" })
    assert_nil Brain2::Switch::Remembering.new.problem, "nor is one last seen before he turned it off"
  end

  # `Soro::Sumiu` is a class that is not there.
  %w[ Soro::Quebrado Soro::Sumiu ].each do |name|
    test "an extension whose provider does not work leaves the memory unseen, and stops neither the switch nor the way back: #{name}" do
      import_brain2
      official = use_memory_of(name)
      now = Brain2::Switch::Remembering.new
      assert_equal [ :unseen, nil, true, false, page_words(:unseen) ], [ now.state, now.problem, now.his?, !!now.read_on?, now.standing ]
      assert_equal I18n.t("brain2_switch.memory.unseen"), assert_raises(Run::Warning) { now.ask }.message

      assert_includes gate, I18n.t("brain2_switch.memory.gate.unseen")
      assert_equal [ "aviso", I18n.t("brain2_switch.memory.unseen"), 0 ], switched
      assert_equal [ :unseen, page_words(:unseen) ], on_page
      assert_includes way_back, I18n.t("brain2_switch.way_back.memory_unseen")
      assert_equal "concluido", go_back!.status
    ensure
      Brain::Extensions.registry = official
    end
  end

  test "a memory that cannot even be looked at does not stop the switch" do
    import_brain2
    Memory::Sync.store = Class.new(ActiveSupport::Cache::MemoryStore) { def write(*, **) = raise(SQLite3::BusyException, "locked") }.new
    assert_equal [ "aviso", I18n.t("brain2_switch.memory.unseen"), 0 ], switched
  ensure
    Memory::Sync.store = nil
  end

  test "a memory of somebody else's extension is asked the same way, by its own provider, with no word of an LLM of Brain's" do
    import_brain2
    official = use_memory_of("Soro::Provider")
    Soro::Provider.kept.clear
    MemorySetup.current.update!(mode: "full")
    missing = Memory::Sync.new.report.pending
    assert_equal [ "feito", I18n.t("brain2_switch.memory.missing.sent", count: missing), 1 ], switched
    feed
    assert_equal missing, Soro::Provider.kept.size
    install_brain2
    assert_equal [ "feito", I18n.t("kept", scope: STEP), 0 ], switched
    assert_empty @fake.banks
  ensure
    Brain::Extensions.registry = official
  end

  test "taken up twice, the step leaves one sync to run, and nothing is sent twice" do
    import_brain2
    full
    say_yes
    acting_as(:owner) { Decision.create!(code: "DEC-0900", title: "Assar o pão às cinco", decided_on: Date.new(2026, 12, 1)) }
    feed
    clear_enqueued_jobs
    stores = -> { WebMock::RequestRegistry.instance.times_executed(a_request(:post, RETAIN).with { |sent| sent.body.include?("DEC-0900") }) }
    2.times { Brain2::Switch::Remembering.new.ask }
    enqueued_jobs.select { it["job_class"] == "Memory::SyncJob" }.tap { assert_equal 2, it.size }.each { Memory::SyncJob.perform_now(*it["arguments"]) }
    assert_equal 1, stores.call, "the first of the two finds itself replaced"
    feed
    assert_equal 1, stores.call
  end

  test "an import and a memory being sent again never work side by side, whichever came first" do
    look = acting_as(:owner) { Brain2::Import.look(@brain2.to_s) }
    %w[ memory_rebuild memory_renew ].each do |kind|
      queue(kind) { assert_equal I18n.t("imports.refusals.remaking"), refused { Brain2::Import.start(**look.symbolize_keys) } }
      queue(Brain2::Import::KIND) { assert_equal I18n.t("memory.rebuild.importing"), refused { Run.start(kind) } }
    end
    queue(Brain2::Import::KIND) { assert_nothing_raised { acting_as(:owner) { Run.start(:memory_sync) } } }
  end

  test "neither of them, cut before the import and gone on with after it, buys what the import brought" do
    Memory::Runtime.machine = machine = FakeRuntimeMachine.new.installed!
    full
    terms = Memory::Agreement.terms
    renewal = Run.create!(kind: "memory_renew", status: Run::STATUSES[:canceled], presence: "owner", actor_kind: "owner", arguments: { "agreed" => terms }, created_at: 1.hour.ago)
    rebuild = 7_001
    acting_as(:owner) { Memory::Sync.new.then { it.rebuild(digest: it.preview.digest, run: rebuild) } }
    import_brain2
    assert_not Memory::Agreement.current

    acting_as(:owner) { Memory::Renewal.new(renewal).send_all }
    refused { Memory::Sync.new.then { it.rebuild(digest: it.preview.digest, run: rebuild) } }
    assert_empty @fake.llm_reads

    after = Run.create!(kind: "memory_renew", status: Run::STATUSES[:canceled], presence: "owner", actor_kind: "owner", arguments: { "agreed" => terms }, created_at: 1.minute.from_now)
    acting_as(:owner) { Memory::Renewal.new(after).send_all }
    assert_not_empty @fake.llm_reads, "one whose plan had the import in it reads"
  ensure
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(machine.data_dir)
  end

  # He has a yes on an almost empty Brain and a server too old to start. The renewal is cut, he imports, and the server comes back by the watch
  # or the job is taken up: Brain's account of the server comes back with it, and the yes that ended does not.
  %i[ docker_stops restarts ].product([ [ "server", :before ], [ "server", :written ], [ "server", :created ], [ "store", :asked ] ], %i[ watch again ]).each do |kind, (step, at), how|
    test "a renewal cut before the import brings no yes back after it: #{kind} #{at} #{step}, #{how}" do
      with_an_old_server do |world|
        run = acting_as(:owner) { Run.start(:memory_renew, arguments: { "agreed" => Memory::Agreement.terms }) }
        world.trouble = { kind:, step:, at: }
        execute run
        assert_nil world.trouble, "it struck"
        travel 1.minute
        import_brain2

        world.docker = true
        if how == :watch
          world.old_starts = true
          acting_as(:system) { Services::Watch.run }
        else
          acting_as(:owner) { run.interrupted? ? run.resume : run.retry }
          execute run
          assert run.succeeded?, run.steps.filter_map(&:message).to_s
        end
        assert_not Memory::Agreement.current
        3.times { feed }
        assert_empty world.llm_reads
        assert_equal :waits, Brain2::Switch::Remembering.new.state
      end
    end
  end

  test "with no import between, the old server that comes back has his yes as it was" do
    with_an_old_server do |world|
      run = acting_as(:owner) { Run.start(:memory_renew, arguments: { "agreed" => Memory::Agreement.terms }) }
      world.trouble = { kind: :docker_stops, step: "server", at: :written }
      execute run
      world.docker = world.old_starts = true
      acting_as(:system) { Services::Watch.run }
      assert_empty Memory::Runtime.new.state.former
      assert Memory::Agreement.current
    end
  end

  test "a sync that was marking the yes when the import ended it does not bring it back" do
    full
    acting_as(:owner) { Memory::Agreement.give(run: 7) }
    read_before = Memory::Agreement.current
    import_brain2
    read_before.consolidating!
    assert_not Memory::Agreement.current
    2.times { feed }
    assert_empty @fake.llm_reads
  end

  test "an import cut before it compared, and gone on with later, ends no yes given in between" do
    run = acting_as(:owner) { Brain2::Import.look(@brain2.to_s).then { Brain2::Import.start(**it.symbolize_keys) } }
    just_before(Brain2::Import::Copy, :make) { raise Switching::Cut }
    assert_raises(Switching::Cut) { run.execute_now }
    brought = Time.current
    travel 1.minute
    between = Time.current
    travel 1.minute
    acting_as(:owner) { run.reload.interrupted? ? run.resume : run.retry }
    run.execute_now
    assert run.reload.succeeded?
    assert run.updated_at.after?(between)
    assert_equal [ true, false ], [ Brain2::Import.since?(brought - 1.minute), Brain2::Import.since?(between) ]

    run.update_columns(arguments: run.arguments.merge("report" => run.arguments["report"].except("brought_at")))
    assert Brain2::Import.since?(between), "a report from before the moment was kept has only the run's own"
  end

  test "the way back leaves the memory as it is, says what goes on in it, and asks nothing of it" do
    import_brain2
    2.times { feed }
    switched
    assert_includes way_back, I18n.t("brain2_switch.way_back.memory")
    [ "memory_rebuilding", "memory_read" ].each { assert_not_includes way_back, I18n.t(it, scope: "brain2_switch.way_back") }
    queue("memory_rebuild") { assert_equal %w[ memory memory_rebuilding ], memory_told }
    full
    assert_equal %w[ memory ], memory_told
    say_yes
    feed
    assert_equal %w[ memory memory_read ], memory_told
    queue("memory_rebuild") { assert_equal %w[ memory memory_rebuilding memory_read ], memory_told }

    before, read = @fake.banks["brain"][:documents].dup, @fake.llm_reads.dup
    clear_enqueued_jobs
    assert_equal "concluido", go_back!.status
    assert_no_enqueued_jobs only: Memory::SyncJob
    assert_equal [ before, read ], [ @fake.banks["brain"][:documents], @fake.llm_reads ]
  end

  private
    # The LLM's yes on a server of an older version, that a start was seen to fail on (Memory::Renewal).
    def with_an_old_server
      world = RenewalWorld.new
      Memory::Runtime.machine = world.machine
      full
      stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return { world.models }
      stub_request(:any, RenewalWorld::SERVER).to_rack(world)
      Memory::Runtime.new.state.update(port: 8890, image: RenewalWorld::OLDER, made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
      say_yes
      assert Memory::Agreement.current
      world.old_starts = false
      acting_as(:owner) { Run.start(:memory_repair_recreate) }.execute_now
      yield world
    ensure
      Memory::Runtime.machine = RefusingRuntimeMachine.new
      FileUtils.rm_rf(world.machine.data_dir)
    end

    # Brain may end in the middle of it.
    def execute(run)
      begin
        run.execute_now
      rescue Interrupt
        nil
      end
      run.reload
    end

    def missing_words(count, by_llm: nil) = [ I18n.t("brain2_switch.memory.missing.sent", count:), (I18n.t("brain2_switch.memory.missing.read", count: by_llm) if by_llm) ].compact.join(" ")
    def page_words(state) = I18n.t(state, scope: "brain2_switch.memory.page")

    # Which of the way back's lines of the memory he reads, by their keys.
    def memory_told
      words = way_back
      %w[ memory memory_rebuilding memory_read memory_unseen ].select { words.include?(I18n.t(it, scope: "brain2_switch.way_back")) }
    end

    # The memory's own sync, as its job runs it.
    def feed = Current.set(presence: "system") { Memory::Sync.new.run }

    def full
      MemorySetup.current.update!(mode: "full", providers: { "llm" => "anthropic" })
      Credential.find_or_create_by!(key: "memory.llm") { it.value = "chave-demo-0903" } # secret-scan: allow
    end

    # His yes to the cost he read on Memória.
    def say_yes = acting_as(:owner) { Memory::Sync.new.then { it.rebuild(digest: it.preview.digest) } }

    # The switch's step of the memory: how it ended, what it says and how many syncs it asked for.
    def switched
      run = start_switch.tap { skip_the_copy(it) }
      clear_enqueued_jobs
      switch!(run)
      assert_equal "concluido", run.status
      run.steps.find_by!(key: "memory").then { [ it.state, it.message, enqueued_jobs.count { |job| job["job_class"] == "Memory::SyncJob" } ] }
    end

    def on_page = on_a_mac { Brain2::Switch::Standing.new.then { |now| now.memory&.then { [ now.memory_state, it ] } } }
    def gate = on_a_mac { acting_as(:owner) { Brain2::Switch.plan.lines.map(&:to_s) } }
    def way_back = on_a_mac { acting_as(:owner) { Brain2::Switch.way_back.lines.map(&:to_s) } }
    def import_gate = acting_as(:owner) { Brain2::Import::Found.new(**Brain2::Import.look(@brain2.to_s).symbolize_keys).lines.map(&:to_s) }
    def refused(&) = acting_as(:owner) { assert_raises(Brain::Error::Validation, &).message }
end
