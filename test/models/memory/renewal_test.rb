require "test_helper"

# The way out of a memory server too old to start (#406, spec/05 §1), on the fake runtime machine and two fake Hindsights: the old one, which
# answers nothing, and the one that comes up, empty, on volumes of its own. No real old server was ever started here: what
# these tests hold is what Brain asks of Compose and what it keeps.
class Memory::RenewalTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  PINNED = Memory::Runtime::Compose::PINNED_IMAGE
  OLDER = SweepMemoryRuns::OLDER_IMAGE
  UNHEALTHY = %({"Service":"hindsight","Image":"#{OLDER}","State":"running","Health":"unhealthy"})
  OLD_VOLUMES = %w[ brain3-memory_brain3-hindsight-data brain3-memory_brain3-hindsight-auth ].freeze
  VOLUMES = %w[ BRAIN_HINDSIGHT_DATA_VOLUME BRAIN_HINDSIGHT_AUTH_VOLUME ].freeze
  # This server alone: the fake's own address is every port here, LM Studio's included.
  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}
  FRESH = Memory::Runtime::Compose::FRESH_FILE.to_s

  setup do
    @machine = FakeRuntimeMachine.new.installed!
    Memory::Runtime.machine = @machine
    extensions(:hindsight).update!(enabled: true)
    @lm_studio = [ Memory::Runtime::LmStudio::MODEL ]
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return { @lm_studio ? { body: { data: @lm_studio.map { { id: it } } }.to_json } : { status: 503 } }
    @old = FakeHindsight.new
    stub_request(:any, SERVER).to_rack(@old)
    state.update(port: 8890, image: OLDER, made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    acting_as(:owner) { Memory::Sync.new.run }
    @stored = Memory::Document.count
    @rows = rows
    stop_answering
  end

  teardown do
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(@machine.data_dir)
  end

  test "is due once Brain tried to start a server of another version and it did not come up" do
    assert_not Memory::Renewal.due?, "nobody tried yet"

    repair
    assert Memory::Renewal.due?
    acting_as(:owner) { Run.last.cancel }
    assert Memory::Renewal.due?, "the job he put away still says what it saw"

    state.update(image: PINNED)
    assert_not Memory::Renewal.due?, "of this version, only a repair helps"
  end

  test "is not due after a failure of something else, nor after a start that went well" do
    @machine.answer(/ info --format /, false)
    repair
    assert_equal I18n.t("memory.runtime.failures.runtime_stopped"), Run.last.steps.first.message
    assert_not Memory::Renewal.due?

    memory_run("falhou", kind: :memory_verify, step: "health")
    assert_not Memory::Renewal.due?, "a check starts nothing"
    memory_run("falhou", kind: :memory_apply, step: "recreate", message: I18n.t("memory.runtime.failures.disk_full"))
    assert_not Memory::Renewal.due?
    memory_run("falhou", kind: :memory_apply, step: "health")
    assert Memory::Renewal.due?
    memory_run("concluido", kind: :memory_apply)
    assert_not Memory::Renewal.due?
  end

  # Proven in review: in the default mode LM Studio off keeps any version from starting, and was taken for a version too old.
  test "names LM Studio off as the cause, starts it, and is not due, before it blames the version" do
    @lm_studio = nil
    @machine.answer(/lms server start/, false)
    assert_equal %w[ lm_studio_stopped start_lm_studio ], Memory::Runtime.new.diagnose.then { [ it.problem, it.repair ] }
    repair
    assert_equal I18n.t("memory.runtime.failures.lm_studio_stopped"), Run.last.steps.first.message
    assert_empty ups
    assert_not Memory::Renewal.due?

    acting_as(:owner) { Run.last.cancel }
    acting_as(:owner) { Run.start(:memory_repair_recreate) }.execute_now
    assert_equal I18n.t("memory.runtime.problems.lm_studio_stopped"), Run.last.steps.first.message, "a start that failed without it says so too"
    @lm_studio = [ Memory::Runtime::LmStudio::MODEL ]
    assert_not Memory::Renewal.due?, "that start said nothing of the version"

    @lm_studio = nil
    @machine.answer(/lms server start/, ->(_) { @lm_studio = [ Memory::Runtime::LmStudio::MODEL ] })
    @machine.answer(/ compose .* up /, ->(_) { @machine.answer(/ compose .* ps /, UNHEALTHY.sub("unhealthy", "healthy")); stub_request(:any, SERVER).to_rack(@old); true })
    acting_as(:owner) { Run.last.cancel }
    repair
    assert Run.last.succeeded?, words_of(Run.last)
    assert_nothing_changed
  end

  test "is not due while LM Studio is off, whatever an earlier start said" do
    repair
    assert Memory::Renewal.due?
    @lm_studio = nil
    assert_not Memory::Renewal.due?
    @lm_studio = [ "outro-modelo-demo" ]
    assert_not Memory::Renewal.due?

    MemorySetup.create!(mode: "embed", providers: { "embeddings" => "openai" })
    assert Memory::Renewal.due?, "vectors made outside do not need it"
  end

  test "stops at LM Studio, naming it, with nothing tried and nothing changed" do
    { nil => "failures.lm_studio_stopped", [ "outro-modelo-demo" ] => "problems.model_missing" }.each do |served, words|
      @lm_studio = served
      run = renew
      run.execute_now

      assert_equal [ "falhou", I18n.t("memory.runtime.#{words}") ], step(run, "lm_studio_start").then { [ it.state, it.message ] }
      assert_empty ups
      assert_nothing_changed
      acting_as(:owner) { run.cancel }
    end
  end

  test "starts this Brain's version with an empty memory in volumes of its own, and sends it everything again" do
    run = renew

    run.execute_now

    assert run.reload.succeeded?, words_of(run)
    assert_equal [ OLDER, PINNED ], ups.map { it.env["BRAIN_HINDSIGHT_IMAGE"] }, "the old one is tried once more, first"
    assert_equal [ nil, nil ], ups.first.env.values_at(*VOLUMES)
    assert_not_includes ups.first.argv, FRESH
    assert_equal volumes(state.volumes), ups.last.env.values_at(*VOLUMES)
    assert_includes ups.last.argv, FRESH
    assert_equal [ PINNED, nil, OLD_VOLUMES ], [ state.image, state.previous_image, state.left ]
    assert_equal @stored, Memory::Document.where(state: %w[ stored queued ]).count
    assert_equal @stored, @new.banks.fetch("brain")[:documents].size + @new.knowledge_banks.fetch("brain-knowledge").size
    assert_match(/#{OLD_VOLUMES.first}/, step(run, "server").message)
  end

  test "never names the old volumes to a command, and removes nothing" do
    renew.execute_now

    assert_empty @machine.calls.select { |call| (call.argv + call.env.values).any? { it.include?("brain3-memory_") } }
    assert_empty @machine.commands_matching(/ (down|rm|prune|remove)\b/)
  end

  test "changes nothing when the old server comes up on that last try" do
    run = renew
    @machine.answer(/ compose .* up /, true)

    run.execute_now

    assert_equal [ "falhou", I18n.t("runs.kinds.memory_renew.failures.came_back") ], [ run.reload.status, step(run, "old").message ]
    assert_nothing_changed
  end

  test "changes nothing when something else keeps the old server from being tried, or the new version does not download" do
    stopped = Memory::Runtime::Machine::Result.new(ok: false, out: "Cannot connect to the Docker daemon", code: 1, timed_out: false)
    { / compose .* up / => [ stopped, "old" ], / context inspect / => [ false, "old" ], / compose .* pull / => [ false, "pull" ] }.each do |command, (answer, at)|
      run = renew
      @machine.answer(command, answer)
      run.execute_now
      assert_equal "falhou", step(run, at).state, words_of(run)
      assert_nothing_changed
      @machine.answers.shift
    end
  end

  test "goes back to the old version and its volumes when the new one does not start, and uses the same new ones when tried again" do
    repair
    @machine.calls.clear
    run = renew
    @machine.answer(/ compose .* up /, false)
    run.execute_now

    assert_equal [ "falhou", I18n.t("runs.kinds.memory_renew.failures.went_back", why: I18n.t("memory.runtime.failures.server_unhealthy")) ],
      step(run, "server").then { [ it.state, it.message ] }
    assert_equal [ OLDER, PINNED, OLDER ], ups.map { it.env["BRAIN_HINDSIGHT_IMAGE"] }, "the old version is started again as it was"
    assert_equal [ nil, nil ], ups.last.env.values_at(*VOLUMES)
    assert_nothing_changed
    first = ups.second.env["BRAIN_HINDSIGHT_DATA_VOLUME"]
    acting_as(:owner) { assert_equal :renewal, Memory::SetupJobs.way_to_update }

    travel 1.hour
    @machine.answers.shift
    acting_as(:owner) { run.reload.retry }
    run.execute_now

    assert run.reload.succeeded?, words_of(run)
    assert_equal [ first, OLD_VOLUMES, {}, {} ], [ volumes(state.volumes).first, state.left, state.former, state.tried ]
  end

  test "says so when the old version comes up on the way back, and keeps the new volumes for another try" do
    run = renew
    olds = 0
    @machine.answer(/ compose .* up /, lambda do |_|
      next false unless @machine.calls.last.env["BRAIN_HINDSIGHT_IMAGE"] == OLDER && (olds += 1) == 2

      stub_request(:any, SERVER).to_rack(@old).then { true }
    end)
    run.execute_now

    assert_equal I18n.t("runs.kinds.memory_renew.failures.went_back_well", why: I18n.t("memory.runtime.failures.server_unhealthy")), step(run, "server").message
    assert_nothing_changed
    assert_equal ups.second.env["BRAIN_HINDSIGHT_DATA_VOLUME"], volumes(state.tried["volumes"]).first
  end

  test "does not use again the volumes of a try of another version, and names them among those left" do
    tried = "20260101000000"
    state.update(tried: { volumes: tried, image: "#{PINNED[/\A[^@]+/]}@sha256:#{"c" * 64}" })
    renew.execute_now

    assert Run.last.succeeded?, words_of(Run.last)
    assert_not_equal tried, state.volumes
    assert_equal [ *volumes(tried), *OLD_VOLUMES ], state.left
  end

  test "goes back too when the new version starts and fails a check, and starts it again on the next try" do
    run = renew
    failing = true
    Memory::Runtime.class_eval { alias_method :check_before_test, :check }
    Memory::Runtime.define_method(:check) { |name| failing && name.to_s == "recall" ? raise(Run::Failure, "não encontrou") : check_before_test(name) }
    run.execute_now
    assert_equal "não encontrou O Brain voltou para a versão antiga, com os arquivos dela como estavam. Tente de novo quando quiser.", step(run, "recall").message
    assert_nothing_changed

    failing = false
    stub_request(:any, SERVER).to_return(status: 503, body: "")
    acting_as(:owner) { run.reload.retry }
    run.execute_now
    assert run.reload.succeeded?, words_of(run)
    assert_equal PINNED, state.image
  ensure
    Memory::Runtime.class_eval { alias_method :check, :check_before_test; remove_method :check_before_test }
  end

  test "goes back after a cut, too: the job taken up again still knows what was here" do
    run = renew
    @machine.answer(/ compose .* up /, ->(_) { @machine.calls.last.env["BRAIN_HINDSIGHT_IMAGE"] == PINNED ? raise(Interrupt) : false })
    assert_raises(Interrupt) { run.execute_now }
    assert_equal [ PINNED, 0 ], [ state.image, Memory::Document.count ], "whoever starts it next starts the new one, which holds nothing"

    @machine.answers.shift
    @machine.answer(/ compose .* up /, false)
    assert_raises(Run::Failure) { acting_as(:owner) { Memory::Renewal.new(run).start } }
    assert_nothing_changed
  end

  test "leaves the old server alone when it answers again before the next try" do
    run = renew
    @machine.answer(/ compose .* up /, false)
    run.execute_now
    stub_request(:any, SERVER).to_rack(@old)
    @machine.calls.clear
    acting_as(:owner) { run.reload.retry }
    run.execute_now

    assert_equal I18n.t("runs.kinds.memory_renew.failures.came_back"), step(run, "server").message
    assert_empty ups
    assert_nothing_changed
  end

  test "names of the old volumes only those Docker still has, and the ones written down while it does not answer" do
    renew.execute_now
    @machine.answer(/ volume ls /, "#{OLD_VOLUMES.first}\nbrain3-memory-data-outro\n")
    assert_equal [ OLD_VOLUMES.first ], Memory::Runtime.new.left_volumes
    @machine.answer(/ volume ls /, "")
    assert_empty Memory::Runtime.new.left_volumes
    @machine.answer(/ volume ls /, false)
    assert_equal OLD_VOLUMES, Memory::Runtime.new.left_volumes
  end

  test "keeps the new volumes in every later start, and in a way back" do
    renew.execute_now
    fresh = volumes(state.volumes)
    @machine.calls.clear

    acting_as(:owner) { Run.start(:memory_repair_recreate) }.execute_now
    assert_raises(Run::Failure) { Memory::Runtime.new.start_server(rollback: true) }

    assert_equal [ fresh ], ups.map { it.env.values_at(*VOLUMES) }.uniq
  end

  # The pin over the first volumes would be a newer version over an old database with no copy (#392).
  test "finds the new volumes again when the state file is lost" do
    renew.execute_now
    fresh = state.volumes
    names = [ "20260101000000", fresh ].flat_map { volumes(it) }
    @machine.data_dir.join(Memory::Runtime::State::FILE_NAME).delete
    @machine.answer(/ volume ls /, "#{names.join("\n")}\nbrain3-memory-data-outro\n")
    @machine.answer(/ compose .* ps /, "")
    @machine.calls.clear

    Memory::Runtime.new.start_server

    assert_equal [ volumes(fresh), fresh ], [ ups.sole.env.values_at(*VOLUMES), state.volumes ]
  end

  test "starts nothing when the state file is lost and the volumes cannot be listed" do
    @machine.data_dir.join(Memory::Runtime::State::FILE_NAME).delete
    @machine.answer(/ compose .* ps /, "")
    @machine.answer(/ volume ls /, false)

    assert_raises(Run::Failure) { Memory::Runtime.new.start_server }

    assert_empty ups
  end

  # Proven in review: a plan that said "sem custo de LLM neste modo" sent every document to the LLM, once full mode was on.
  test "sends every text whole when the mode, or the LLM, is not the one of the plan he said yes to" do
    repair
    run = renew
    @machine.answer(/ compose .* pull /, false)
    run.execute_now
    full
    @machine.answer(/ compose .* pull /, true)
    acting_as(:owner) { run.retry }
    run.reload.execute_now

    assert run.reload.succeeded?, words_of(run)
    assert_empty @new.llm_reads
    assert_equal @stored, @new.banks["brain"][:documents].size + Memory::Document.where(bank: "knowledge", state: "stored").count
    assert_match I18n.t("memory.bank_reading.in_short.full"), step(run, "send").message, "and leads him to the gate"
    assert_equal I18n.t("memory.bank_reading.full", count: Memory::Document.where(bank: "memory").count), Memory::Reading.new.standing
  end

  test "sends every text whole when he changes the LLM while the renewal works" do
    full
    repair
    run = renew
    @machine.answer(/ compose .* pull /, ->(_) { full("openai").present? })
    run.execute_now

    assert run.reload.succeeded?, words_of(run)
    assert_empty @new.llm_reads
    assert_nil Memory::Agreement.current
  end

  test "sends everything to the LLM of the plan, once, and cut in the middle goes on from there" do
    full
    repair
    run = renew
    cut = true
    come_up_as = ->(env) { cut && env["REQUEST_METHOD"] == "POST" && env["PATH_INFO"].include?("knowledge-banks") && @new.banks["brain"][:documents].size > 2 ? raise(Errno::ECONNREFUSED) : @new.call(env) }
    @machine.answer(/ compose .* up /, ->(_) { @machine.calls.last.env["BRAIN_HINDSIGHT_IMAGE"] == PINNED && come_up && stub_request(:any, SERVER).to_rack(come_up_as) })
    run.execute_now
    ids = Memory::Corpus.new.documents.select { it.bank == "memory" }.map(&:id).sort
    assert_equal "falhou", step(run.reload, "send").state, words_of(run)
    assert_equal ids.index_with { 2 }, @new.llm_reads.tally.sort.to_h, "each extracted and consolidated"

    cut = false
    acting_as(:owner) { run.retry }
    run.reload.execute_now
    assert run.reload.succeeded?, words_of(run)
    assert_equal ids.index_with { 2 }, @new.llm_reads.tally.sort.to_h
    assert_equal @stored, Memory::Document.told.count
    assert_nil Memory::Reading.new.standing
  end

  test "brings his yes back with the old memory, when the new version does not hold" do
    full
    acting_as(:owner) { Memory::Agreement.give(run: 1) }
    repair
    @machine.answer(/ compose .* up /, false)
    renew.execute_now
    assert Memory::Agreement.current.stands?
  end

  test "is the owner's, never another voice's, in the job too" do
    run = renew
    %i[ agent unattended ].each do |who|
      refusal = assert_raises(Run::Failure, Brain::Error) { acting_as(who) { Memory::Renewal.new(run).start } }
      assert_not_empty refusal.message
    end
    assert_nothing_changed
  end

  private
    def state = Memory::Runtime.new.state

    def rows = Memory::Document.order(:id).pluck(:id, :state)

    def ups = @machine.commands_matching(/ compose .* up /)

    def step(run, key) = run.steps.find_by!(key:)

    def words_of(run) = run.steps.order(:position).map { [ it.key, it.state, it.message ] }.inspect

    def volumes(tag) = [ "brain3-memory-data-#{tag}", "brain3-memory-auth-#{tag}" ]

    def assert_nothing_changed
      assert_equal [ OLDER, nil, [] ], [ state.image, state.volumes, state.left ]
      assert_equal @rows, rows
    end

    # The old version never gets well; this Brain's, started on volumes of its own, is another server, empty.
    def stop_answering
      stub_request(:any, SERVER).to_return(status: 503, body: "")
      @machine.answer(/ compose .* ps /, UNHEALTHY)
      @machine.answer(/ compose .* up /, ->(_argv) { come_up if @machine.calls.last.env["BRAIN_HINDSIGHT_IMAGE"] == PINNED })
    end

    def come_up
      @new ||= FakeHindsight.new
      stub_request(:any, SERVER).to_rack(@new)
      true
    end

    def repair
      acting_as(:owner) { Run.start(:memory_repair) }.execute_now
    end

    def full(provider = "anthropic")
      acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => provider, "key" => "chave-demo-0513" } }) } # secret-scan: allow
    end

    def renew
      acting_as(:owner) { Memory::SetupJobs.update(way: :renewal) }
    end

    def memory_run(status, kind:, step: nil, message: "não respondeu")
      acting_as(:owner) { Run.start(kind) }.tap do |run|
        run.steps.find_by!(key: step).fail_with(message) if step
        run.update_columns(status:, finished_at: Time.current)
      end
    end
end
