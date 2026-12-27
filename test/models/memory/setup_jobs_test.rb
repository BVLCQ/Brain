require "test_helper"

# The applies of the Memória screen as live jobs (P5-10a, spec/05 §7): the starter refuses a slot the mode does not
# run and a second memory job, and the kinds' steps do the probe each slot really has — the server's health and the
# check that exercises the slot, or, for the decider, one judgement — each finding its own work done.
class Memory::SetupJobsTest < ActiveSupport::TestCase
  include DeciderLock

  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}
  SYSTEMONE = "https://inference.hindsight.vectorize.io/v1/systemone"

  setup do
    extensions(:hindsight).update!(enabled: true)
    MemorySetup.create!(mode: "embed")
    stub_request(:any, SERVER).to_rack(FakeHindsight.new)
  end

  test "starts the apply for the owner, and refuses when memory is off, where nothing applies" do
    run = acting_as(:owner) { Memory::SetupJobs.apply }

    assert_equal "memory_apply", run.kind
    assert_equal %w[ recreate health bank store recall forget ], run.steps.order(:position).map(&:key)
    assert_equal "Aplicar a memória", run.title

    MemorySetup.current.update!(mode: "none")
    assert_raises(Brain::Error::Validation, "nothing to apply when memory is off") do
      acting_as(:owner) { Memory::SetupJobs.apply }
    end
  end

  test "refuses a slot the mode does not run, and a second memory job while one runs" do
    assert_raises(Brain::Error::Validation, "the LLM runs in full mode only") do
      acting_as(:owner) { Memory::SetupJobs.start_slot_test("llm") }
    end
    acting_as(:owner) { Memory::SetupJobs.start_slot_test("embeddings") }
    assert_raises(Brain::Error::Validation, "one memory job at a time") do
      acting_as(:owner) { Memory::SetupJobs.start_slot_test("reranker") }
    end
  end

  # P5-10c: the stop of the local decider's server, as the system, one decider job at a time.
  test "starts the decider's stop as the system, and refuses a second while a decider job runs" do
    MemorySetup.current.update!(providers: { "decider" => "local" })

    run = acting_as(:system) { Memory::SetupJobs.stop_decider }

    assert_equal [ "decider_stop", "system" ], [ run.kind, run.presence ]
    assert_equal %w[ stop ], run.steps.order(:position).map(&:key)
    assert_equal I18n.t("runs.kinds.decider_stop.title"), run.title

    assert_raises(Brain::Error::Validation, "one decider job at a time") do
      acting_as(:owner) { Memory::SetupJobs.stop_decider }
    end
  end

  test "probes the vectors through the server's own checks, and forgets the probe again" do
    acting_as(:owner) { Memory::SetupJobs.start_slot_test("embeddings") }
    run = Run.order(:id).last

    assert_equal "memory_slot_test", run.kind
    run.execute_now

    server = run.steps.find_by(key: "server")
    probe = run.steps.find_by(key: "probe")
    assert_equal "feito", server.state
    assert_equal I18n.t("runs.kinds.memory_slot_test.results.server"), server.message
    assert_equal "feito", probe.state
    assert_equal I18n.t("runs.kinds.memory_slot_test.results.bank"), probe.message
    assert_equal "concluido", run.reload.status
  end

  test "skips the server step for the decider, whose probe is its own judgement" do
    MemorySetup.current.update!(providers: { "decider" => "hindsight" }, consents: { "decider" => "2026-12-14T10:00:00-03:00" })
    Credential.create!(key: "memory.decider", value: "chave-decisor-demo-0003")
    stub_request(:post, SYSTEMONE).to_return(body: JSON.generate(answers: { same_task: { answer: "yes", reason: "mesma vistoria" } }))

    acting_as(:owner) { Memory::SetupJobs.start_slot_test("decider") }
    Run.order(:id).last.execute_now

    steps = Run.order(:id).last.steps.index_by(&:key)
    assert_equal "pulado", steps.fetch("server").state
    assert_equal I18n.t("runs.kinds.memory_slot_test.skips.server"), steps.fetch("server").message
    assert_equal "feito", steps.fetch("probe").state
    assert_equal I18n.t("runs.kinds.memory_slot_test.results.decider"), steps.fetch("probe").message
  end

  test "fails the probe with the cause in the owner's words when the server does not answer" do
    stub_request(:any, SERVER).to_raise(Errno::ECONNREFUSED)
    acting_as(:owner) { Memory::SetupJobs.start_slot_test("embeddings") }
    run = Run.order(:id).last
    run.execute_now

    assert_equal "falhou", run.reload.status
    assert_equal "falhou", run.steps.find_by(key: "server").state
    assert_predicate run.steps.find_by(key: "probe"), :pending?
  end

  # P5-10b: the banks' and the server's own jobs — the sync asked now, the rebuild the dialog confirmed, the repair
  # the diagnose names — each one owner act, one memory job at a time.
  test "starts the banks' sync now, and refuses memory off and a second memory job" do
    run = acting_as(:owner) { Memory::SetupJobs.sync_now }

    assert_equal [ "memory_sync", %w[ sync ], "Sincronizar os bancos" ], [ run.kind, run.steps.order(:position).map(&:key), run.title ]

    assert_raises(Brain::Error::Validation, "one memory job at a time") do
      acting_as(:owner) { Memory::SetupJobs.sync_now }
    end
    acting_as(:owner) { run.cancel }

    MemorySetup.current.update!(mode: "none")
    assert_raises(Brain::Error::Validation, "nothing to feed when memory is off") do
      acting_as(:owner) { Memory::SetupJobs.sync_now }
    end
    assert_equal 1, Run.where(kind: "memory_sync").count
  end

  test "starts the rebuild with the digest the owner confirmed, and refuses memory off" do
    digest = Memory::Sync.new.preview.digest

    run = acting_as(:owner) { Memory::SetupJobs.rebuild(digest) }
    assert_equal [ "memory_rebuild", digest ], [ run.kind, run.arguments["digest"] ]
    assert_equal %w[ rebuild ], run.steps.order(:position).map(&:key)
    acting_as(:owner) { run.cancel }

    MemorySetup.current.update!(mode: "none")
    assert_raises(Brain::Error::Validation, "nothing to rebuild when memory is off") do
      acting_as(:owner) { Memory::SetupJobs.rebuild(digest) }
    end
    assert_equal 1, Run.where(kind: "memory_rebuild").count
  end

  test "runs the sync's step and answers with the report's numbers" do
    acting_as(:owner) { Memory::SetupJobs.sync_now }
    Run.order(:id).last.execute_now
    step = Run.order(:id).last.steps.find_by(key: "sync")

    assert_equal "feito", step.state
    assert_match(/Bancos sincronizados|Nada a enviar/, step.message, "the report's numbers, in the screen's words")
  end

  test "runs the rebuild's step, and refuses a corpus that changed since the preview, wiping nothing" do
    digest = Memory::Sync.new.preview.digest

    acting_as(:owner) { Memory::SetupJobs.rebuild(digest) }
    Run.order(:id).last.execute_now
    assert_equal "concluido", Run.order(:id).last.reload.status
    rows = Memory::Document.count

    acting_as(:owner) { Memory::SetupJobs.rebuild("0#{digest}") }
    Run.order(:id).last.execute_now
    run = Run.order(:id).last

    assert_equal "falhou", run.reload.status
    assert_includes run.steps.find_by(key: "rebuild").message, I18n.t("memory.rebuild.stale")
    assert_equal rows, Memory::Document.count, "a stale rebuild wipes nothing"
  end

  test "runs the repair's step over what the diagnose names, and never installs" do
    machine = FakeRuntimeMachine.new.installed!.answer(/ compose .* ps /, %({"Service":"hindsight","Image":"#{Memory::Runtime::Compose::PINNED_IMAGE}","State":"running","Health":"healthy"}))
    Memory::Runtime.machine = machine
    Memory::Runtime.new.state.update(made_with: [ Memory::ServerSetup.record(MemorySetup.current) ])
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json)

    acting_as(:owner) { Memory::SetupJobs.repair }
    Run.order(:id).last.execute_now
    run = Run.order(:id).last.reload

    assert_equal "concluido", run.status
    assert_equal I18n.t("runs.kinds.memory_repair.skips.nothing"), run.steps.find_by(key: "repair").message
    assert_equal "feito", run.steps.find_by(key: "health").state, "the repair's verify sequence ran"

    bare = FakeRuntimeMachine.new
    Memory::Runtime.machine = bare
    acting_as(:owner) { Memory::SetupJobs.repair }
    Run.order(:id).last.execute_now
    run = Run.order(:id).last.reload

    assert_equal "concluido", run.status
    assert_equal I18n.t("runs.kinds.memory_repair.skips.runtime_missing"), run.steps.find_by(key: "repair").message
    assert_empty bare.calls.grep_v(/which|ps\b/), "a Reparar press never installs"
  ensure
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(machine.data_dir)
    FileUtils.rm_rf(bare.data_dir) if bare
  end

  # P5-10g: the update's starter, where there is one to make and where there is none, each in words; the machine is
  # never asked, so a queued job performs nothing on a test's machine.
  test "starts the update only where there is one, and refuses in words: the server never started, nothing to update, the server down, a job under way, memory off" do
    machine = FakeRuntimeMachine.new.installed!
    Memory::Runtime.machine = machine
    runtime = Memory::Runtime.new
    version = "1.3.0"
    stub_request(:get, "http://127.0.0.1:8890/version").to_return(body: { api_version: version }.to_json)
    never = I18n.t("configurations.memory_setup_jobs.server_never_started")
    pinned = I18n.t("configurations.memory_setup_jobs.already_pinned", version: version)
    down = I18n.t("configurations.memory_setup_jobs.server_down")

    assert_equal never, refused { acting_as(:owner) { Memory::SetupJobs.update } }

    runtime.state.update(port: 8890, image: Memory::Runtime::Compose::PINNED_IMAGE)
    assert_equal pinned, refused { acting_as(:owner) { Memory::SetupJobs.update } }

    runtime.state.update(image: "ghcr.io/vectorize-io/hindsight@sha256:#{("b" * 64)}")
    stub_request(:get, "http://127.0.0.1:8890/health").to_return(status: 503, body: "")
    assert_equal down, refused { acting_as(:owner) { Memory::SetupJobs.update } }, "a server of another version has an update to make: the file's pin is what counts, not current_image"

    stub_request(:get, "http://127.0.0.1:8890/health").to_return(body: { status: "healthy", database: "connected" }.to_json)
    run = acting_as(:owner) { Memory::SetupJobs.update }
    assert_equal [ "memory_update", %w[ export pull server verify ], "Atualizar o servidor de memória" ], [ run.kind, run.steps.order(:position).map(&:key), run.title ]

    assert_raises(Brain::Error::Validation, "one memory job at a time") { acting_as(:owner) { Memory::SetupJobs.update } }
    acting_as(:owner) { run.cancel }

    MemorySetup.current.update!(mode: "none")
    assert_equal I18n.t("configurations.memory_setup_jobs.nothing_to_update"), refused { acting_as(:owner) { Memory::SetupJobs.update } }
    assert_equal 1, Run.where(kind: "memory_update").count
    assert_equal [ "ps" ], machine.calls.map { it.argv.second }.uniq, "the starter only asks Docker which server is here (#406)"
  ensure
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(machine&.data_dir)
  end

  test "refuses an agent alone and an unattended run before the update's run exists, in the catalog's refusals" do
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Memory::SetupJobs.update } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { Memory::SetupJobs.update } }
    assert_equal 0, Run.where(kind: "memory_update").count
  end

  private
    def refused(&)
      error = assert_raises(Brain::Error::Validation, &)
      error.message
    end
end
