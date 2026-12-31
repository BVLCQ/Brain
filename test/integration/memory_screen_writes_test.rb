require "test_helper"

# The Memória screen's writes and reads (P5-10a, spec/05 §7), on both faces and for every presence: the mode and a
# slot's provider are the owner's acts (an agent alone and an unattended run refused, on the page and on the JSON),
# each apply a live job — none when memory is off —, a slot's test started and refused by the mode, the tiles read in
# their frame, and the recall test answering as the command answers, "Não consta" included, with the question filtered
# from the log. Since P5-10f the three are commands (`memory.mode_set`, `memory.provider_set`, `memory.slot_test`):
# an agent relaying the owner's literal words gets through each on the JSON, the same token without them does not,
# and a pasted key never reaches a run's arguments.
class MemoryScreenWritesTest < ActionDispatch::IntegrationTest
  include SweepMemoryRuns

  setup :let_agents_bring_all

  SERVER = %r{\Ahttp://127\.0\.0\.1:8890/}
  TOKENS = {
    "escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] },
    "noturno" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  setup do
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, SERVER).to_rack(FakeHindsight.new)
  end

  test "changes the mode with one act and starts the apply, saying what to expect" do
    sign_in_as_owner
    patch settings_memory_mode_path, params: { mode: "embed" }

    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Memória no modo embed. Nada sai desta máquina.", response.body
    assert_equal "embed", MemorySetup.current.mode
    assert_equal "memory_apply", Run.order(:id).last.kind
  end

  test "takes full mode with the provider and its key, and records the choice as the consent (P-10)" do
    sign_in_as_owner
    patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: "chave-nova-demo-0009" } # secret-scan: allow

    assert_redirected_to settings_memory_path
    setup = MemorySetup.current
    assert_equal "full", setup.mode
    assert_equal "anthropic", setup.provider_of("llm")
    assert setup.consents["llm"].present?, "choosing the cloud provider is the consent"
    assert_equal "chave-nova-demo-0009", Credential.find_by!(key: "memory.llm").value
    assert_no_match "chave-nova-demo-0009", response.body
    assert_match "memory_setup_consented", setup.events.order(:id).last(2).first.action
  end

  # On any computer (P5-12): the page asks it only where the vectors cannot be made here, and an agent may name it anywhere.
  test "takes the vectors' provider and its key with the mode, and keeps the one he has when it is left out" do
    sign_in_as_owner
    log = capture_log { patch settings_memory_mode_path, params: { mode: "embed", embeddings_provider: "cohere", embeddings_secret: "chave-vetores-demo-0010" } } # secret-scan: allow
    assert_equal [ "embed", "cohere" ], MemorySetup.current.then { [ it.mode, it.provider_of("embeddings") ] }
    assert MemorySetup.current.consents["embeddings"].present?
    assert_equal "chave-vetores-demo-0010", Credential.find_by!(key: "memory.embeddings").value
    assert_no_match "chave-vetores-demo-0010", [ log, response.body, *Event.last(3).map { it.particulars.to_json }, Run.last.arguments.to_json ].join

    patch settings_memory_mode_path, params: { mode: "none" }
    assert_equal [ "none", "cohere" ], MemorySetup.current.then { [ it.mode, it.provider_of("embeddings") ] }
    assert Credential.exists?(key: "memory.embeddings")
  end

  test "refuses a key that the mode would not use, or that is of no provider, and saves nothing" do
    sign_in_as_owner
    { { mode: "embed", secret: "chave-solta-demo-0111" } => /só entra no modo completo/, # secret-scan: allow
      { mode: "none", secret: "chave-solta-demo-0111" } => /só entra no modo completo/, # secret-scan: allow
      { mode: "embed", embeddings_secret: "chave-solta-demo-0111" } => /de que provedor é a chave dos vetores/, # secret-scan: allow
      { mode: "full", provider: "openai", secret: "chave-solta-demo-0111", embeddings_secret: "chave-solta-demo-0112" } => /de que provedor é a chave dos vetores/ }.each do |asked, words| # secret-scan: allow
      patch settings_memory_mode_path, params: asked
      assert_response :see_other
      assert_match words, flash[:alert]

      patch settings_memory_mode_path(format: :json), params: asked.to_json, headers: { "Content-Type" => "application/json" }
      assert_response :unprocessable_entity
      assert_match words, response.parsed_body.dig("error", "message")
    end
    assert_equal 0, Credential.where("key LIKE 'memory.%'").count
    assert_empty Run.where(kind: "memory_apply")

    patch settings_memory_mode_path, params: { mode: "embed", secret: " ", embeddings_secret: "" }
    assert_redirected_to settings_memory_path, "an empty field is no key"
  end

  test "keeps each of full mode's two keys for its own part" do
    sign_in_as_owner
    patch settings_memory_mode_path, params: { mode: "full", provider: "openai", secret: "chave-llm-demo-0113", embeddings_provider: "openai", embeddings_secret: "chave-vetores-demo-0114" } # secret-scan: allow
    assert_redirected_to settings_memory_path
    assert_equal({ "memory.embeddings" => "chave-vetores-demo-0114", "memory.llm" => "chave-llm-demo-0113" }, Credential.where("key LIKE 'memory.%'").to_h { [ it.key, it.value ] })
  end

  test "says memory is off with mode none, and starts no job where nothing applies" do
    choose_hosted_llm
    sign_in_as_owner
    assert_difference -> { Run.count }, 0 do
      patch settings_memory_mode_path, params: { mode: "none" }
    end

    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Memória no modo nenhuma", response.body
    assert_equal "none", MemorySetup.current.mode
  end

  test "answers a full mode without the LLM's key on the page, in the model's words, saving nothing" do
    sign_in_as_owner
    patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: "" }

    assert_redirected_to settings_path, status: :see_other
    follow_redirect!
    assert_match "precisa", response.body
    assert_not_equal "full", MemorySetup.current.mode, "a refusal saves nothing"
  end

  test "changes a slot's provider, clearing the key that belonged to the previous one (H-06)" do
    choose_hosted_llm
    sign_in_as_owner
    patch settings_memory_provider_path, params: { slot: "llm", provider: "openai", secret: "chave-openai-demo-0010" } # secret-scan: allow

    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Modelo de IA: provedor openai", response.body
    assert_equal "chave-openai-demo-0010", Credential.find_by!(key: "memory.llm").value
    assert_match %r{keys_cleared}, MemorySetup.current.events.where(action: "memory_setup_changed").order(:id).last.particulars.to_json
    assert_equal "memory_apply", Run.order(:id).last.kind
  end

  test "synchronizes the banks now, as a live job, and refuses what has nothing to feed" do
    sign_in_as_owner
    post settings_memory_syncs_path

    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Sincronizando os bancos", response.body
    assert_equal "memory_sync", Run.order(:id).last.kind

    post settings_memory_syncs_path
    assert_redirected_to settings_path, status: :see_other
    follow_redirect!
    assert_match "Um trabalho da memória já está rodando", response.body

    acting_as(:owner) { Run.order(:id).last.cancel }
    MemorySetup.create!(mode: "none")
    post settings_memory_syncs_path
    assert_redirected_to settings_path, status: :see_other
    follow_redirect!
    assert_match "nada a sincronizar", response.body
    assert_equal 1, Run.where(kind: "memory_sync").count, "memory off starts nothing"
  end

  test "shows what a rebuild sends, and starts it only with the digest the owner confirmed" do
    sign_in_as_owner
    get settings_memory_rebuild_path

    assert_response :success
    assert_select "form[action=?][method=post]", settings_memory_rebuild_path
    assert_select "form[data-turbo-frame=_top] input[name=digest][value=?]", Memory::Corpus.new.digest
    assert_select "p", text: /Custo do modelo de IA: sem custo neste modo/

    post settings_memory_rebuild_path, params: { digest: Memory::Corpus.new.digest }
    assert_response :unprocessable_content
    assert_match %r{data-gate="confirm"}, response.body
    assert_select "p", text: /Apaga os bancos e manda tudo de novo/, count: 0

    post settings_memory_rebuild_path, params: { digest: Memory::Corpus.new.digest,
      gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] } }
    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Reconstruindo os bancos", response.body
    rebuild = Run.order(:id).last
    assert_equal "memory_rebuild", rebuild.kind
    assert_equal Memory::Corpus.new.digest, rebuild.arguments["digest"]
  end

  test "refuses a rebuild whose corpus changed since the preview, wiping nothing" do
    sign_in_as_owner
    acting_as(:owner) { decisions(:forno_lenha).update!(context: "A reforma da loja troca a cozinha: mudou depois da prévia.") }
    rows = Memory::Document.count
    stale = "f#{Memory::Corpus.new.digest[1..]}"

    post settings_memory_rebuild_path, params: { digest: stale }
    assert_response :unprocessable_content
    post settings_memory_rebuild_path, params: { digest: stale, gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] } }
    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Reconstruindo os bancos", response.body
    run = Run.order(:id).last
    assert_equal stale, run.arguments["digest"], "the digest posted rides the run"
    assert_equal rows, Memory::Document.count, "nothing wiped before the job refuses"

    # the queued job never performs in a request: performed here, it refuses in its own words, wiping nothing
    acting_as(:owner) { run.execute_now }
    assert_equal "falhou", run.reload.status
    assert_match I18n.t("memory.rebuild.stale"), run.steps.find_by(key: "rebuild").message
    assert_equal rows, Memory::Document.count
  end

  test "repairs what the diagnose names, and never starts a second memory job" do
    sign_in_as_owner
    post settings_memory_repairs_path

    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Reparando a memória", response.body
    assert_equal "memory_repair", Run.order(:id).last.kind

    post settings_memory_repairs_path
    assert_redirected_to settings_path, status: :see_other
    follow_redirect!
    assert_match "Um trabalho da memória já está rodando", response.body
  end

  # A Turbo form submit from a page of Brain's, as the owner's browser sends one (GatesTest's).
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/configuracoes/memoria" }.freeze

  # Atualizar (P5-10h, Q-47 A): the gate's plan is what the owner read — the two images, the counts, the restart and
  # the restore promise, and why there is no way back — and the ticket binds it: an image that changed since the
  # dialog (a rollback, a Brain that moved on) is refused with the new plan shown, and nothing starts. On the refusing
  # machine, which raises if anything is asked of it.
  test "starts the update through its gate with the plan the owner read, and refuses one whose image changed since the dialog" do
    an_update_to_make
    older = Memory::Runtime.short_image(SweepMemoryRuns::OLDER_IMAGE)
    pin = Memory::Runtime.short_image(Memory::Runtime::Compose::PINNED_IMAGE)
    stored = Memory::Document.where(bank: "memory", state: "stored").count
    sign_in_as_owner

    post settings_memory_update_path, headers: PAGE
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=confirm][data-gate-command='memory.update']" do
      assert_select "[data-gate-act]", text: I18n.t("gates.acts.memory.update")
      assert_select "[data-gate-when]", text: /O servidor de memória desta máquina reinicia/
      assert_select "[data-gate-preview] li", text: /\AServidor de memória agora: #{older}\z/
      assert_select "[data-gate-preview] li", text: /\AVersão fixada desta versão do Brain: #{pin}\z/
      assert_select "[data-gate-preview] li", text: /O banco de memória é exportado antes \(#{stored} documentos\)/
      assert_select "[data-gate-preview] li", text: /\AO servidor reinicia: a memória fica fora do ar por alguns minutos\.\z/
      assert_select "[data-gate-preview] li", text: /\ASe a atualização falhar, o Brain volta à versão anterior e restaura/
      assert_select "[data-gate-warning]", text: /\A#{Regexp.escape(I18n.t("configurations.memory_updates.gates.no_way_back"))}\z/
      assert_select "[data-command=gate-submit][aria-keyshortcuts=a]"
    end
    assert_select "[data-gate-error]", { count: 0 }, "the first dialog shows no refusal"
    assert_empty Run.where(kind: "memory_update")
    ticket = ticket_in

    Memory::Runtime.new.state.update(image: "ghcr.io/vectorize-io/hindsight@sha256:#{"c" * 64}")
    post settings_memory_update_path, params: { gate: { ticket: } }, headers: PAGE
    assert_response :unprocessable_content
    assert_match(/o conteúdo mudou/, response.body)
    assert_select "[data-gate-preview] li", { text: /\AServidor de memória agora: #{"c" * 12}\z/ }, "the dialog shows the new plan"
    assert_no_match(/Servidor de memória agora: #{older}/, response.body, "the old image is gone from the plan")
    assert_empty Run.where(kind: "memory_update"), "a ticket for a plan nobody saw starts nothing"

    post settings_memory_update_path, params: { gate: { ticket: ticket_in } }, headers: PAGE
    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Atualizando o servidor de memória: o banco de memória é exportado antes.", response.body
    run = Run.order(:id).last
    assert_equal [ "memory_update", "owner" ], [ run.kind, run.presence ]
    approval = Approval.last
    assert_equal [ "owner", "ui", "memory.update", "run_launched", run.id ], [ approval.presence, approval.via, approval.command, approval.approvable.action, approval.approvable.eventable_id ]
    assert approval.nonce.present?
    acting_as(:owner) { run.cancel }
  end

  # The refusal before the gate (ADR-0003 #60 item 3): where there is nothing to update, the starter's own words are
  # said on the page as a toast and no dialog opens; the JSON face answers the refusal's code. The machine is never
  # asked, and nothing starts.
  test "refuses Atualizar in words before any dialog where there is nothing to update, on both faces" do
    an_update_to_make
    version = "1.3.0"
    stub_request(:get, "http://127.0.0.1:8890/version").to_return(body: { api_version: version }.to_json)
    state = Memory::Runtime.new.state
    sign_in_as_owner

    state.update(image: Memory::Runtime::Compose::PINNED_IMAGE)
    post settings_memory_update_path, headers: PAGE
    assert_redirected_to settings_memory_path, status: :see_other
    follow_redirect!
    assert_match "já está na versão fixada desta versão do Brain (#{version}). Nada a atualizar.", response.body
    assert_select "dialog#gate-dialog", count: 0

    stub_request(:get, "http://127.0.0.1:8890/health").to_return(status: 503, body: "")
    state.update(image: SweepMemoryRuns::OLDER_IMAGE)
    post settings_memory_update_path, headers: PAGE
    assert_redirected_to settings_memory_path, status: :see_other
    follow_redirect!
    assert_match "O servidor de memória não está no ar: repare-o antes de atualizar.", response.body
    assert_select "dialog#gate-dialog", count: 0

    post "#{settings_memory_update_path}.json", params: {}.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :unprocessable_content
    assert_equal [ "validation", "server", I18n.t("configurations.memory_setup_jobs.server_down") ], response.parsed_body["error"].values_at("code", "field", "message")
    assert_empty Run.where(kind: "memory_update")

    # While a job runs, a second press is refused at once, before any dialog: the owner does not read a plan to be refused after it.
    stub_request(:get, "http://127.0.0.1:8890/health").to_return(body: { status: "healthy", database: "connected" }.to_json)
    acting_as(:owner) { Memory::SetupJobs.update }
    post settings_memory_update_path, headers: PAGE
    assert_redirected_to settings_memory_path, status: :see_other
    follow_redirect!
    assert_match "Um trabalho da memória já está rodando", response.body
    assert_select "dialog#gate-dialog", count: 0
    assert_equal 1, Run.where(kind: "memory_update").count
  end

  # The Servidor card names the two versions when the image the server runs is not the one this Brain pins (P5-10h),
  # as short digests of Brain's own record, and nothing when they are the same or the state names none.
  test "answers the Servidor card with both versions when they differ, on both faces" do
    sign_in_as_owner
    versions = { "now" => Memory::Runtime.short_image(SweepMemoryRuns::OLDER_IMAGE), "pinned" => Memory::Runtime.short_image(Memory::Runtime::Compose::PINNED_IMAGE) }
    get settings_memory_server_path
    assert_select "[data-memory-servidor-versions]", count: 0

    an_update_to_make
    get settings_memory_server_path
    assert_select "turbo-frame#memory_servidor [data-memory-servidor-versions]", text: /\Aagora #{versions["now"]} · fixada nesta versão do Brain #{versions["pinned"]}\z/

    get settings_memory_server_path(format: :json)
    assert_equal versions, response.parsed_body["data"]["versions"]

    Memory::Runtime.new.state.update(image: Memory::Runtime::Compose::PINNED_IMAGE)
    get settings_memory_server_path
    assert_select "[data-memory-servidor-versions]", count: 0
    get settings_memory_server_path(format: :json)
    assert_nil response.parsed_body["data"]["versions"]
  end

  test "keeps the writes the owner's: an agent alone and an unattended run are refused on both faces" do
    [ "escrita", "noturno", "leitura" ].each do |token|
      as_token(token, :patch, settings_memory_mode_path(format: :json), { mode: "none" })
      assert_response :forbidden, token

      as_token(token, :patch, settings_memory_provider_path(format: :json), { slot: "llm", provider: "zai" })
      assert_response :forbidden, token

      as_token(token, :post, settings_memory_slot_test_path(format: :json), { slot: "embeddings" })
      assert_response :forbidden, token

      as_token(token, :post, settings_memory_syncs_path(format: :json), {})
      assert_response :forbidden, token

      as_token(token, :post, settings_memory_rebuild_path(format: :json), { digest: "x" })
      assert_response :forbidden, token

      as_token(token, :post, settings_memory_repairs_path(format: :json), {})
      assert_response :forbidden, token

      as_token(token, :post, settings_memory_update_path(format: :json), {})
      assert_response :forbidden, token
    end

    assert_equal "embed", MemorySetup.current.mode, "nothing the refusals could have written"
    assert_empty Run.where(kind: Memory::SetupJobs::KINDS)
  end

  # A relay through the update's gate (P5-10h): the relay scope alone is an agent alone, and words that are not the
  # owner's literal yes are refused with no run; his literal "ok" starts the update, recorded as the agent's with his
  # words. The world is one with an update to make (SweepMemoryRuns).
  test "lets a relay through the update's gate only with the owner's literal words" do
    an_update_to_make
    started = Run.maximum(:id).to_i

    as_token("relay", :post, settings_memory_update_path(format: :json), {})
    assert_response :forbidden
    assert_equal "gate_required", response.parsed_body.dig("error", "code")

    as_token("relay", :post, settings_memory_update_path(format: :json), quote: "pode atualizar: eu pedi")
    assert_response :forbidden
    assert_equal "gate_required", response.parsed_body.dig("error", "code")
    assert_empty Run.where(kind: "memory_update")

    as_token("relay", :post, settings_memory_update_path(format: :json), quote: "ok")
    assert_response :success, response.body
    assert_equal true, response.parsed_body["ok"]
    run = Run.find(response.parsed_body.dig("data", "run"))
    assert_equal [ "memory_update", "agent", "ok" ], [ run.kind, run.presence, run.quote ]
    assert_equal [ "agent", "cli", "ok", nil ], Approval.last.then { [ it.presence, it.via, it.quote, it.nonce ] }
    drain_memory_runs(started)
  end

  test "starts a slot's test the owner asked for, and refuses a slot the mode does not run" do
    sign_in_as_owner
    post settings_memory_slot_test_path, params: { slot: "embeddings" }

    assert_redirected_to settings_memory_path
    follow_redirect!
    assert_match "Testando os vetores", response.body
    assert_equal "memory_slot_test", Run.order(:id).last.kind

    post settings_memory_slot_test_path, params: { slot: "llm" }
    assert_redirected_to settings_path, status: :see_other
    follow_redirect!
    assert_match "Este modo não usa", response.body
    assert_equal 1, Run.where(kind: "memory_slot_test").count
  end

  test "answers the tiles that would wait for the server, on both faces, without a page of their own" do
    sign_in_as_owner
    get settings_memory_status_path

    assert_response :success
    assert_select "turbo-frame#memory_status_tiles"
    assert_select "[data-memory-tile=server] .stat-value", "no ar"

    get settings_memory_status_path(format: :json)
    assert_response :success
    assert_equal %w[ cost documents server ], response.parsed_body["data"].keys.sort
    assert_equal "no ar", response.parsed_body.dig("data", "server", "value")
  end

  # The Servidor card reads the provider once. A frame a page asks for late can outlive the moment an extension was
  # switched off (in the suite, the rollback of the test before): the first read saw a provider, the second none, and
  # the card answered an error where its words belong. Only the reads made from the card's own `version` are counted:
  # the rest of the request may read the provider as it pleases.
  test "the Servidor card reads the provider once, so one switched off between two reads is no error" do
    sign_in_as_owner
    original = Memory.method(:provider)
    provider = original.call
    reads = 0
    Memory.define_singleton_method(:provider) do |**|
      from_version = caller_locations.find { |it| !it.path.end_with?("memory_screen_writes_test.rb") }
                   &.then { |it| it.path.end_with?("memory_servers_controller.rb") && it.base_label == "version" }
      next provider unless from_version

      reads += 1
      provider if reads == 1
    end

    get settings_memory_server_path

    assert_response :success
    assert_equal 1, reads, "the card asked for the provider once"
  ensure
    Memory.define_singleton_method(:provider, original) if original
  end

  test "answers the Bancos and Servidor cards in their frames, on both faces, saying what a missing server means" do
    sign_in_as_owner
    acting_as(:owner) do
      Memory::Document.create!(bank: "memory", document_id: "SRC-0901", signature: "assinatura-demo", state: "stored", stored_at: Time.current)
    end

    get settings_memory_banks_path
    assert_response :success
    assert_select "turbo-frame#memory_bancos [data-memory-bank=memory]", text: /1 documento/
    assert_select "turbo-frame#memory_bancos [data-memory-bank=knowledge]", text: /nunca/

    get settings_memory_banks_path(format: :json)
    assert_response :success
    assert_equal %w[ banks facts reading ], response.parsed_body["data"].keys.sort
    assert_nil response.parsed_body.dig("data", "reading"), "the bank is as embed reads it"

    get settings_memory_server_path
    assert_response :success
    assert_select "turbo-frame#memory_servidor [data-memory-servidor-state=up]"
    assert_select "turbo-frame#memory_servidor", text: /Hindsight 1\.3\.0/

    acting_as(:owner) { Memory::Runtime.new.state.update(port: 8890) }
    get settings_memory_server_path
    assert_select "turbo-frame#memory_servidor code", text: /127\.0\.0\.1:8890/
    assert_select "turbo-frame#memory_servidor", text: /só nesta máquina/

    stub_request(:any, SERVER).to_raise(Errno::ECONNREFUSED)
    get settings_memory_server_path(format: :json)
    assert_response :success
    assert_nil response.parsed_body.dig("data", "version"), "a server that does not answer leaves the version out"

    extensions(:hindsight).update!(enabled: false)
    get settings_memory_banks_path
    assert_response :success
    assert_select "turbo-frame#memory_bancos", text: /o servidor não disse/
  end

  test "says Não consta with the banks empty, and answers with a part per leg once they hold documents" do
    sign_in_as_owner
    get settings_memory_recall_test_path, params: { pergunta: "qual a cor preferida do gato do vizinho?" }

    assert_response :success
    assert_select "[data-recall-none]", /Não consta\..*#{Regexp.escape I18n.t("conversations.answer.details.unconfirmed")}/m
    assert_select "[data-recall-parts]", false
    get settings_memory_recall_test_path(format: :json), params: { pergunta: "qual a cor preferida do gato do vizinho?" }
    assert_match I18n.t("memory.recall.unconfirmed"), response.parsed_body["summary"]

    Original.where(reference: true).update_all(reference: false)
    get settings_memory_recall_test_path, params: { pergunta: "qual a cor preferida do gato do vizinho?" }
    assert_select "[data-recall-none]", /Nada nos registros nem nos bancos responde a isso/
    Original.where(code: "SRC-0905").update_all(reference: true)

    memory_server_with("SRC-0901" => "heitor-demo conferiu o forno a lenha às 5h", "SRC-0905" => "forno a lenha: varrer as brasas antes de assar")
    get settings_memory_recall_test_path, params: { pergunta: "o forno a lenha, as brasas e o que dizer do forno a lenha conferido às 5h?" }

    assert_response :success
    assert_select "turbo-frame#memory_recall_test"
    assert_select "[data-recall-parts] [data-leg=memory] [data-part=SRC-0901]"
    assert_select "[data-recall-parts] [data-leg=knowledge] [data-part=SRC-0905]"
    assert_select "turbo-frame#memory_recall_test a[data-turbo-frame=_top]", minimum: 1

    get settings_memory_recall_test_path(format: :json), params: { pergunta: "forno a lenha conferido às 5h, e o que mais?" }
    assert_response :success
    assert_equal [ "knowledge", "memory" ], response.parsed_body["data"]["parts"].map { it["leg"] }.uniq.sort
  end

  test "refuses a blank and an over-long question on the page and in the envelope, and answers the separators whole" do
    sign_in_as_owner
    get settings_memory_recall_test_path, params: { pergunta: "   " }
    assert_response :unprocessable_content
    assert_select "[data-recall-refusal]", text: /Escreva uma pergunta/

    get settings_memory_recall_test_path(format: :json), params: { pergunta: "   " }
    assert_response :unprocessable_content
    assert_equal "usage", response.parsed_body.dig("error", "code")

    get settings_memory_recall_test_path, params: { pergunta: "p" * (Memory::QUESTION_MAX + 1) }
    assert_response :unprocessable_content
    assert_select "[data-recall-refusal]", text: /encurte/

    get settings_memory_recall_test_path, params: { pergunta: "pergunta com quebra de linha\u2028 aqui, separador\u2029 e um\u0085" }
    assert_response :success
    assert_select "turbo-frame#memory_recall_test"
  end

  test "answers a bare GET as the card's resting state, on both faces, in every sweep" do
    sign_in_as_owner
    get settings_memory_recall_test_path

    assert_response :success
    assert_select "turbo-frame#memory_recall_test form input[name=pergunta]"
    assert_select "[data-recall-parts]", false
    assert_select "[data-recall-none]", false

    get settings_memory_recall_test_path(format: :json)
    assert_response :success
    assert_equal "Nenhuma pergunta feita ainda.", response.parsed_body["summary"]
  end

  test "says the truth before the question: memory off, no provider, the server down, and nothing when it answers" do
    sign_in_as_owner

    MemorySetup.create!(mode: "none")
    get settings_memory_path
    assert_select "[data-recall-banner=off]", text: /A memória está desligada/
    get settings_memory_recall_test_path(format: :json)
    summary = response.parsed_body["summary"]
    assert_match "A memória está desligada", summary
    assert_match "Nenhuma pergunta feita ainda", summary

    extensions(:hindsight).update!(enabled: false)
    MemorySetup.delete_all
    get settings_memory_path
    assert_select "[data-recall-banner=unprovided]", text: /Sem provedor de memória no ar/

    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, SERVER).to_raise(Errno::ECONNREFUSED)
    get settings_memory_path
    assert_select "[data-recall-banner=down]", text: /Sem servidor no ar/
    get settings_memory_recall_test_path(format: :json)
    assert_match "Sem servidor no ar", response.parsed_body["summary"]

    stub_request(:any, SERVER).to_rack(FakeHindsight.new)
    get settings_memory_path
    # the server answered: the legs say theirs, and the card says nothing
    assert_select "[data-recall-banner]", count: 0

    Memory::Document.create!(bank: "memory", document_id: "TASK-0001", signature: "?", state: "stored", stored_at: Memory::Document::ANOTHERS)
    get settings_memory_path
    assert_select "[data-recall-banner=another]", text: /ainda tem o que era de outro Brain/
    Memory::Document.lose_track
    get settings_memory_recall_test_path(format: :json)
    assert_match "até você apertar “Reconstruir…”", response.parsed_body["summary"]
  end

  test "gives every id on the page its own name, in every state the screen has" do
    acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => "chave-ids-demo-0012" } }) }

    [ "fresh", "full" ].each do |state|
      MemorySetup.delete_all if state == "fresh"
      sign_in_as_owner
      get settings_memory_path
      assert_response :success
      ids = response.body.scan(/id="([^"]+)"/).flatten
      assert_equal ids.size, ids.uniq.size, "repeated ids in the #{state} state: #{ids.group_by { it }.select { |_, v| v.size > 1 }.keys.inspect}"
    end
  end

  test "keeps the owner's question and every pasted key out of the log" do
    sign_in_as_owner
    log = capture_log do
      get settings_memory_recall_test_path, params: { pergunta: "o segredo do forno é este?" }
      patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: "chave-secreta-demo-0011" } # secret-scan: allow
      patch settings_memory_provider_path, params: { slot: "llm", provider: "openai", secret: "chave-secreta-demo-0013" } # secret-scan: allow
    end

    assert_no_match "o segredo do forno é este?", log
    assert_match("pergunta=[FILTERED]", log, "the GET's query is filtered, in the Started line too")
    assert_no_match "chave-secreta-demo-0011", log
    assert_no_match "chave-secreta-demo-0013", log
  end

  # The three as commands (P5-10f): each answers on the JSON face as the owner, and for a token with the relay scope
  # only when it carries the owner's words — the scope alone is an agent alone. The applies the first two start are
  # drained between calls, as the sweeps do (SweepMemoryRuns), so the next is not refused busy.
  test "answers each of the three on the JSON face as the owner, and lets a relay through only with the owner's words" do
    choose_hosted_llm
    [
      [ :patch, settings_memory_mode_path(format: :json), { mode: "embed" }, "mode" ],
      [ :patch, settings_memory_provider_path(format: :json), { slot: "llm", provider: "openai", secret: "chave-repasse-demo-0016" }, "provider" ], # secret-scan: allow
      [ :post, settings_memory_slot_test_path(format: :json), { slot: "embeddings" }, "run" ]
    ].each do |verb, path, body, key|
      get dev_session_path # as_token resets the session: the owner signs in again
      started = Run.maximum(:id).to_i
      public_send(verb, path, params: body.to_json, headers: { "Content-Type" => "application/json" })
      assert_response :success, "#{path}: #{response.body}"
      assert_equal true, response.parsed_body["ok"], path
      assert response.parsed_body["data"][key], "#{path}: the answer names what changed"
      assert_no_match "chave-repasse-demo-0016", response.body
      drain_memory_runs(started)

      as_token("relay", verb, path, body)
      assert_response :forbidden, "#{path}: the relay scope without the owner's words"

      as_token("relay", verb, path, body.merge(quote: "pode aplicar: eu pedi esta mudança"))
      assert_response :success, "#{path}: #{response.body}"
      assert_equal true, response.parsed_body["ok"], path
      assert_no_match "chave-repasse-demo-0016", response.body
      # what the relay's run records: an agent, with the owner's words, and no argument the command did not name
      relayed = Run.find(response.parsed_body["data"]["job"] || response.parsed_body["data"]["run"])
      assert_equal "agent", relayed.presence, "#{path}: the run records an agent, not the owner"
      assert_equal "pode aplicar: eu pedi esta mudança", relayed.quote, "#{path}: and the owner's words"
      assert_no_match(/chave-repasse-demo-0016|secret|"key"/, relayed.arguments.to_json, "#{path}: no key, no secret")
      assert_equal({}, relayed.arguments, "#{path}: an apply's run carries no arguments") if key != "run"
      drain_memory_runs(started)
    end

    assert_equal "openai", MemorySetup.current.provider_of("llm")
    assert_equal "chave-repasse-demo-0016", Credential.find_by!(key: "memory.llm").value
    assert_equal "embed", MemorySetup.current.mode, "the mode the relay last set stands"
  end

  # H-06 in the two irreversible reasons (P5-10f): `MemorySetup#configure` replaces or clears a key when the slot's
  # provider changes, when its own address changes (a custom endpoint's host) and when another key is pasted — the
  # reason names the three, in the screen's words, so an edit cannot drop one.
  test "names in the two irreversible reasons the three changes that replace a key" do
    %w[ memory.mode_set memory.provider_set ].each do |name|
      reason = Brain::Commands::Catalog.find(name).irreversible
      assert_match(/provedor/, reason, name)
      assert_match(/chave/, reason, name)
      assert_match(/endereço próprio/, reason, "#{name}: a custom endpoint's own address clears the key too")
      assert_match(/não volta/, reason, name)
    end
    assert_nil Brain::Commands::Catalog.find("memory.slot_test").irreversible, "the test's undo is the job's"
  end

  test "never hands a pasted key to a run's persisted arguments (#58)" do
    sign_in_as_owner
    started = Run.maximum(:id).to_i
    events_before = Event.maximum(:id).to_i
    patch settings_memory_provider_path, params: { slot: "llm", provider: "openai", secret: "chave-corrida-demo-0014" } # secret-scan: allow
    assert_redirected_to settings_memory_path
    assert_equal "chave-corrida-demo-0014", Credential.find_by!(key: "memory.llm").value
    drain_memory_runs(started)

    patch settings_memory_mode_path, params: { mode: "full", provider: "anthropic", secret: "chave-corrida-demo-0015" } # secret-scan: allow
    assert_redirected_to settings_memory_path
    runs = Run.where(kind: Memory::SetupJobs::KINDS).where("id > ?", started)
    assert_equal %w[ memory_apply memory_apply ], runs.order(:id).pluck(:kind), "each write started its apply"
    assert_empty runs.where("CAST(arguments AS TEXT) LIKE ? OR CAST(arguments AS TEXT) LIKE ?", "%chave-corrida-demo-0014%", "%chave-corrida-demo-0015%"),
      "a pasted key is a secret: it lives in its credential, never in a run"
    assert_empty Event.where("id > ?", events_before).select { it.particulars.to_json.match?(/chave-corrida-demo/) },
      "nor in an event"
  end

  private
    # The ticket the dialog that was just answered carries (GatesTest's).
    def ticket_in
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1].tap { assert it, "the dialog carries a ticket" }
    end

    def sign_in_as_owner
      get dev_session_path
    end

    def as_token(token, verb, path, body)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        headers = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
        process(verb, path, params: body.to_json, headers:)
      end
    end

    # A hosted LLM takes a key; the demo's memory runs locally, with none.
    def choose_hosted_llm
      acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "openai", "key" => "chave-demo-antes" } }) }
    end

    def memory_server_with(documents)
      extensions(:hindsight).update!(enabled: true)
      stub_request(:any, SERVER).to_rack(FakeHindsight.new)
      documents.each do |code, content|
        bank = code == "SRC-0905" ? "knowledge" : "memory"
        Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: code, bank:, title: code, content:) ], bank:)
      end
    end

    # What the app writes to its log while the block runs, the request lines and their parameters included.
    def capture_log
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io)
      old = Rails.logger
      Rails.logger = logger
      yield
      io.string
    ensure
      Rails.logger = old
    end
end
