require "test_helper"
require_relative "../../support/switching"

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
end

# This Brain's memory in the switch (P9-03d, H-02, ADR-0036 items 24 to 28), on the fake Hindsight in its worst case (`llm_reads`): it is fed from the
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
    assert_equal [ "feito", I18n.t("brain2_switch.memory.missing.kept", count: missing), 1 ], switched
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
    assert_match(/\AA memória espera o seu sim para o LLM ler \d+ documentos? \(custo estimado: .*US\$ \d/, message)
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
    assert_equal [ "feito", I18n.t("brain2_switch.memory.missing.read", count: 1), 1 ], switched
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
    official = Brain::Extensions.registry
    turn_off "hindsight"
    theirs = install_somebody_elses
    MemorySetup.current.update!(mode: "full")
    missing = Memory::Sync.new.report.pending
    assert_equal [ "feito", I18n.t("brain2_switch.memory.missing.kept", count: missing), 1 ], switched
    feed
    assert_equal missing, theirs.kept.size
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

  test "the way back leaves the memory as it is, says what goes on in it, and asks nothing of it" do
    import_brain2
    2.times { feed }
    switched
    assert_includes way_back, I18n.t("brain2_switch.way_back.memory")
    [ "memory_rebuilding", "memory_read" ].each { assert_not_includes way_back, I18n.t(it, scope: "brain2_switch.way_back") }
    queue("memory_rebuild") { assert_includes way_back, I18n.t("brain2_switch.way_back.memory_rebuilding") }
    full
    say_yes
    feed
    assert_includes way_back, I18n.t("brain2_switch.way_back.memory_read")

    before, read = @fake.banks["brain"][:documents].dup, @fake.llm_reads.dup
    clear_enqueued_jobs
    assert_equal "concluido", go_back!.status
    assert_no_enqueued_jobs only: Memory::SyncJob
    assert_equal [ before, read ], [ @fake.banks["brain"][:documents], @fake.llm_reads ]
  end

  private
    def install_somebody_elses
      Soro::Provider.kept.clear
      registry = Brain::Extensions::Registry.new.tap { Brain::Extensions::Loader.new(it).load(Rails.root.join(Brain::Extensions::OFFICIAL)) }
      manifest = Brain::Extensions::Manifest.parse("name" => "soro", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "capabilities" => [ "memory.recall" ])
      Brain::Extensions::Points.new(registry, registry.add(manifest)).memory_provider :soro, provider: "Soro::Provider"
      Brain::Extensions.registry = registry
      Extension.create!(name: "soro", version: "1.0.0", enabled: true)
      Soro::Provider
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
