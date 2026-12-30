require "test_helper"

# What the memory server on this computer was created with, against what he chooses after (issue 407): the runtime keeps it as it
# starts the server, and until the server is created again every sentence says who still gets the text, Reparar sees the
# difference, and the sync, the questions and the reflections hand it nothing of his.
class Memory::ServerSetupTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, SetupMemory

  UNTIL = "O servidor de memória deste computador ainda está configurado para mandar texto para openai, e só deixa de mandar quando for recriado. " \
    "Até lá, o Brain não entrega a ele nem documentos nem perguntas. Para recriá-lo: “Reparar”, em Configurações › Memória."
  UNKNOWN = "O Brain não sabe com que provedores o servidor de memória deste computador foi criado, se houver um: ele pode mandar texto para fora desta máquina. " \
    "Para recriá-lo com o que você escolheu: “Reparar”, em Configurações › Memória."

  test "keeps, with the server, each part's provider and the hosts outside, and never a key or an address" do
    chosen "full", "embeddings" => "openai", "reranker" => "custom", "llm" => "custom", "decider" => "typesafe"
    MemorySetup.current.update!(base_urls: { "reranker" => "http://nas-demo.local:1234/v1", "llm" => "http://localhost:1234/v1" }, slot_models: { "reranker" => "modelo-demo" },
      models: { "default" => "modelo-demo" })
    Credential.create!(key: MemorySetup.credential_key("embeddings"), value: "chave-demo-0407")
    runtime.start_server

    kept = @memory_machine.data_dir.join(Memory::Runtime::State::FILE_NAME).read
    assert_equal [ { "llm" => { "provider" => "custom", "hosts" => [], "network" => false, "models" => { "retain" => "modelo-demo", "consolidation" => "modelo-demo" } },
      "embeddings" => { "provider" => "openai", "hosts" => [ "api.openai.com" ], "network" => false },
      "reranker" => { "provider" => "custom", "hosts" => [ "nas-demo.local" ], "network" => true } } ], JSON.parse(kept)["made_with"]
    assert_no_match(/chave-demo|1234/, kept)
  end

  # Proven in review: he goes back to this machine with Docker off, and the apply stops before it touches the container.
  test "says it still goes to the old provider while an apply never reached the server, and nothing once it is created again" do
    made_outside
    choose_here
    @memory_machine.answer(/ context inspect /, false)
    assert_raises(Run::Failure) { runtime.repair("recreate") }

    assert_equal UNTIL, leaving.to_s
    assert_equal UNTIL, leaving.description
    assert_not leaving.nothing?
    assert_equal UNTIL, MemorySetup.current.leaving(mode: "embed").server
    assert_nil MemorySetup.current.leaving(mode: "full").server, "another mode is applied by creating the server again"

    @memory_machine.answer(/ context inspect /, "unix:///var/run/docker.sock")
    runtime.repair("recreate")
    assert_equal "Nada sai desta máquina.", leaving.to_s
    assert leaving.nothing?
  end

  test "holds both, the old settings and the new, while a start that met the container did not end well" do
    made_outside
    choose_here
    @memory_machine.answer(/ compose .* up /, false)
    assert_raises(Run::Failure) { runtime.repair("recreate") }

    assert_equal 2, runtime.state.made_with.size
    assert_equal UNTIL, leaving.to_s
  end

  test "names what he chose beside what the server still does" do
    made_outside
    chosen "embed", "embeddings" => "cohere"

    assert_equal "Sai texto desta máquina para cohere. #{UNTIL}", leaving.to_s
  end

  test "says it does not know, and never that nothing leaves, for a server created before Brain kept this" do
    chosen "embed"
    runtime.state.update(port: 8890, image: IMAGE)

    assert_equal UNKNOWN, leaving.to_s
    assert_equal UNKNOWN, leaving.description
    assert_not leaving.nothing?
    assert_equal %w[ settings_unknown recreate ], diagnosis
    assert_not Memory.withheld?, "what it does not know, it does not hold"
  end

  test "says it does not know with the state file lost, by the documents and the jobs Brain remembers" do
    chosen "embed"
    assert_equal "Nada sai desta máquina.", leaving.to_s, "no server was ever started here"

    memory_run(:succeeded)
    assert_equal UNKNOWN, leaving.to_s
    Run.where(kind: "memory_install").update_all(status: Run::STATUSES[:failed])
    assert_equal "Nada sai desta máquina.", leaving.to_s, "a job that never got there leaves no server"
    Memory::Document.create!(bank: "memory", document_id: "SRC-0901", signature: "a", state: "stored")
    assert_equal UNKNOWN, leaving.to_s

    runtime.state.update(watch: { "problem" => "server_missing" })
    assert_equal "Nada sai desta máquina.", leaving.to_s, "the watch looked, and there is none here"
  end

  test "reads a damaged record as one it does not know" do
    chosen "embed"
    [ "openai", [], [ "openai" ], [ { "embeddings" => "openai" } ], [ { "embeddings" => { "provider" => "openai" } } ] ].each do |damaged|
      runtime.state.update(port: 8890, image: IMAGE, made_with: damaged)
      assert_equal UNKNOWN, leaving.to_s, damaged.inspect
    end
  end

  test "says of a server still running what it can still send, with memory in none or its extension off" do
    made_outside
    off = "O servidor de memória deste computador continua configurado para mandar texto para openai. O Brain não entrega mais nada a ele, mas o que ele já recebeu e " \
      "ainda tem na fila pode sair. Para recriá-lo sem isso, ligue a memória com provedores desta máquina."

    assert_equal off, MemorySetup.current.leaving(mode: "none").description, "the card of the mode he may choose"
    MemorySetup.current.update!(mode: "none")
    assert_equal [ off, off ], [ leaving.to_s, leaving.description ]

    MemorySetup.current.update!(mode: "embed")
    extensions(:hindsight).update!(enabled: false)
    assert_equal "Com a extensão de memória ligada, sai texto desta máquina para openai. #{off}", leaving.to_s

    runtime.state.update(made_with: nil)
    assert_match(/\ACom a extensão .* O Brain não sabe com que provedores .* ligue a memória com provedores desta máquina\.\z/, leaving.to_s)
  end

  test "finds the difference as a problem Reparar mends, by creating the server again" do
    made_outside
    assert_equal [ nil, nil ], diagnosis
    choose_here
    assert_equal %w[ settings_stale recreate ], diagnosis

    @memory_machine.calls.clear
    run = acting_as(:owner) { Memory::SetupJobs.repair }
    perform_enqueued_jobs
    assert run.reload.succeeded?, run.steps.map(&:message).inspect
    assert_equal 1, @memory_machine.commands_matching(/ up .*--force-recreate/).size
    assert_equal [ nil, nil ], diagnosis
  end

  test "creates the server again when a start finds other settings, with nobody asking for it" do
    made_outside
    choose_here
    @memory_machine.calls.clear
    runtime.start_server

    assert_equal 1, @memory_machine.commands_matching(/ up .*--force-recreate/).size
    @memory_machine.calls.clear
    runtime.start_server
    assert_empty @memory_machine.commands_matching(/--force-recreate/)
  end

  test "starts LM Studio and then creates the server again, in one Reparar" do
    made_outside
    choose_here
    up = false
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return { up ? { status: 200, body: { data: [ { id: Memory::Runtime::LmStudio::MODEL } ] }.to_json } : { status: 503 } }
    @memory_machine.answer(/lms server start/, ->(_) { up = true })
    @memory_machine.calls.clear

    words = Memory::SetupJobs.repair_diagnosed

    assert_match "LM Studio", words
    assert_equal 1, @memory_machine.commands_matching(/ up .*--force-recreate/).size
    assert_equal [ nil, nil ], diagnosis
  end

  test "hands no document to a server that would send it where he refused, says so, and sends all once it is created again" do
    made_outside
    choose_here

    report = Memory::Sync.new.run
    assert_equal [ 0, true ], [ report.sent, report.held ]
    assert_equal Memory::Corpus.new.documents.size, report.pending
    assert_empty Memory::Document.all
    assert_match(/\A#{report.pending} documentos esperam, e não foram enviados: .* “Reparar”/, Memory::SetupJobs.sync_report(report))

    assert_enqueued_with(job: Memory::SyncJob) { runtime.repair("recreate") }
    report = Memory::Sync.new.run
    assert_equal [ Memory::Corpus.new.documents.size, false ], [ report.sent, report.held ]
  end

  test "stops between two batches when he refuses a provider while a sync is at work" do
    made_outside
    batches = 0
    sync = Memory::Sync.new
    sync.define_singleton_method(:send_batch) { |bank, documents| batches += 1; MemorySetup.current.update!(providers: {}); super(bank, documents) }

    assert sync.run.held
    assert_equal 1, batches
  end

  test "refuses a rebuild before it clears a bank it could not fill again" do
    made_outside
    Memory::Sync.new.run
    held = Memory::Document.count
    choose_here

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Memory::Sync.new.rebuild(digest: Memory::Corpus.new.digest) } }
    assert_equal I18n.t("memory.withheld"), error.message
    assert_equal held, Memory::Document.count
  end

  test "asks such a server no question: the recall and the dossier answer from the records and say why" do
    made_outside
    choose_here
    WebMock.reset_executed_requests!

    legs = Memory::Router.new.recall("quando o forno a lenha foi conferido pela equipe?").legs
    dossier = Memory::Dossier.new("PROJ-91")

    assert_equal({ "memory" => "held", "knowledge" => "held" }, legs.slice("memory", "knowledge"))
    assert_equal "held", dossier.memory
    assert_not_requested :any, SERVER
  end

  test "asks it for no reflection and no mental model either" do
    chosen "full", "llm" => "openai"
    runtime.start_server
    MemorySetup.current.update!(providers: { "llm" => "custom" }, base_urls: { "llm" => "http://localhost:1234/v1" }, models: { "default" => "modelo-demo" }, mental_models: true)
    WebMock.reset_executed_requests!

    reflection = Memory::Reflection.new("onde estamos com a reforma?")
    assert_equal "held", reflection.state
    assert_equal I18n.t("memory.reflection.held"), reflection.as_json["note"]
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Memory::MentalModels.new.refresh } }
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Memory::MentalModels.new.sync } }
    assert_not_requested :any, SERVER
  end

  private
    def runtime = Memory::Runtime.new

    def leaving = MemorySetup.current.leaving

    def diagnosis = runtime.diagnose.then { [ it.problem, it.repair ] }

    def chosen(mode, providers = {})
      MemorySetup.delete_all
      MemorySetup.new(mode:, providers:).tap { it.save!(validate: false) }
    end

    # A server created here while the vectors were openai's.
    def made_outside
      chosen "embed", "embeddings" => "openai"
      runtime.start_server
    end

    def choose_here
      acting_as(:owner) { MemorySetup.current.configure(slots: { "embeddings" => { "provider" => "local" } }) }
    end
end
