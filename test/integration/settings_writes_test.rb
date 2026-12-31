require "test_helper"

# Configurações writes, part A (P3-13; B-12, C-10, O-01, O-09, M-05): Perfil, its proposed change and Áreas, Atalhos,
# a memory slot's key (write-only), and `settings.show`, each through the owner's page and the JSON face, for every
# presence: the owner, an agent relaying him, an agent alone and an unattended run.
class SettingsWritesTest < ActionDispatch::IntegrationTest
  include McpCalls

  setup :let_agents_bring_all

  TOKENS = {
    "escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] },
    "noturno" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html" }.freeze
  SECRET = "chave-demo-NUNCA-NA-TELA-7f3a9c"

  setup do
    acting_as(:owner) { Profile.current.revise(name: "Você (demo)", role: "sócio-padeiro") }
  end

  # -- Perfil -------------------------------------------------------------------------------------------------------------

  test "edits the profile from its dialog, sending only what changed, and says so" do
    sign_in_as_owner
    get edit_settings_profile_path

    assert_response :success
    assert_select "dialog#form-dialog form[action=?]", settings_profile_path do
      assert_select "input[name='profile[name]'][value=?]", "Você (demo)"
      assert_select "textarea[name='profile[about]']"
    end
    assert_select "[aria-keyshortcuts=e][data-command=profile-edit]"

    patch settings_profile_path, params: { profile: { role: "sócio-padeiro e confeiteiro" } }
    assert_redirected_to settings_profile_path
    follow_redirect!
    assert_match "Perfil salvo.", response.body
    assert_select "[data-profile-field=role]", text: "sócio-padeiro e confeiteiro"
    assert_equal "Você (demo)", Profile.sole.name

    patch settings_profile_path, params: { profile: { role: "sócio-padeiro e confeiteiro" } }
    follow_redirect!
    assert_match "Nada mudou no perfil.", response.body
  end

  test "puts the dialog back with what the owner typed when the name is left blank" do
    sign_in_as_owner
    patch settings_profile_path, params: { profile: { name: "  ", role: "padeiro novo" } }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog input[name='profile[role]'][value=?]", "padeiro novo"
    assert_match "o nome no perfil não pode ficar vazio", response.body
    assert_no_match "profile_revised", response.body
    assert_equal "sócio-padeiro", Profile.sole.role
  end

  test "lets an agent relaying the owner edit the profile, and sends an agent alone or an unattended run away" do
    as_token("relay", :patch, "/configuracoes/perfil.json", { role: "padeiro-chefe", quote: "pode mudar meu papel" })
    assert_response :success
    assert_equal "padeiro-chefe", response.parsed_body.dig("data", "profile", "role")

    as_token("escrita", :patch, "/configuracoes/perfil.json", { role: "outro" })
    assert_refused "gate_required"
    as_token("noturno", :patch, "/configuracoes/perfil.json", { role: "outro" })
    assert_refused "forbidden_presence"
    as_token("leitura", :patch, "/configuracoes/perfil.json", { role: "outro" })
    assert_refused "forbidden_presence"
    assert_equal "padeiro-chefe", Profile.sole.role
  end

  test "refuses a profile field over its length, and a field the command does not take" do
    sign_in_as_owner
    patch "/configuracoes/perfil.json", params: { role: "x" * 201 }.to_json, headers: { "Content-Type" => "application/json" }
    assert_refused "usage"

    patch "/configuracoes/perfil.json", params: { proposal: { role: "x" } }.to_json, headers: { "Content-Type" => "application/json" }
    assert_refused "usage"
  end

  test "keeps an agent's proposal on Você with Aplicar and Descartar, and applies it as the owner's act" do
    as_token("escrita", :post, "/configuracoes/perfil/proposta.json", { role: "sócio e chef", about: "Cuida do segundo ponto.", prov: "doc", source: "SRC-0901" })
    assert_response :created
    assert_equal "sócio-padeiro", Profile.sole.role

    sign_in_as_owner
    get settings_profile_path
    assert_select "[data-profile-proposal]" do
      assert_select "[data-proposed=role]", text: /sócio-padeiro\s+→\s+sócio e chef/
      assert_select "[data-proposed=about]", text: /Cuida do segundo ponto\./
      assert_select "button[aria-keyshortcuts=a][data-command=profile-apply]", text: "Aplicar"
      assert_select "button[aria-keyshortcuts=x][data-command=profile-discard]", text: "Descartar"
      assert_select "p", text: /claude-code.*SRC-0901/
    end

    post settings_profile_proposal_application_path
    assert_redirected_to settings_profile_path
    assert_equal [ "sócio e chef", nil ], Profile.sole.then { [ it.role, it.proposal ] }
    follow_redirect!
    assert_match "Proposta aplicada ao perfil.", response.body
    assert_select "[data-profile-proposal]", count: 0
  end

  test "lets the owner discard the proposal, and answers a second discard in his words, in a toast" do
    acting_as(:agent) { Profile.sole.propose(role: "sócio e chef", prov: "doc", source: "SRC-0901") }
    sign_in_as_owner

    delete settings_profile_proposal_path
    assert_redirected_to settings_profile_path
    assert_nil Profile.sole.proposal

    delete settings_profile_proposal_path, headers: { "Referer" => "http://127.0.0.1/configuracoes/perfil" }
    assert_redirected_to "http://127.0.0.1/configuracoes/perfil"
    assert_equal "nenhuma mudança proposta espera no perfil", flash[:alert]
  end

  test "keeps applying and discarding the owner's: an agent alone is sent to him, an unattended run refused" do
    acting_as(:agent) { Profile.sole.propose(role: "sócio e chef", prov: "doc", source: "SRC-0901") }

    as_token("escrita", :post, "/configuracoes/perfil/proposta/aplicacao.json", { prov: "doc" })
    assert_refused "usage"
    as_token("escrita", :post, "/configuracoes/perfil/proposta/aplicacao.json", {})
    assert_refused "gate_required"
    as_token("noturno", :delete, "/configuracoes/perfil/proposta.json", {})
    assert_refused "forbidden_presence"
    assert Profile.sole.proposal

    as_token("relay", :post, "/configuracoes/perfil/proposta/aplicacao.json", { quote: "pode aplicar" })
    assert_response :success
    assert_equal "sócio e chef", Profile.sole.role
  end

  test "refuses an agent's proposal without its source, and one that changes nothing" do
    as_token("escrita", :post, "/configuracoes/perfil/proposta.json", { role: "sócio e chef", prov: "doc" })
    assert_refused "validation"
    as_token("escrita", :post, "/configuracoes/perfil/proposta.json", { role: "sócio-padeiro", prov: "doc", source: "SRC-0901" })
    assert_refused "validation"
    assert_nil Profile.sole.proposal
  end

  # -- Perfil › Áreas -----------------------------------------------------------------------------------------------------

  test "adds an area from Perfil › Áreas with the portfolio extensions off" do
    assert %w[ processes opportunities ].none? { Brain::Extensions.on?(it) }
    sign_in_as_owner

    get settings_profile_path(aba: "areas")
    assert_select "a[aria-keyshortcuts=n][data-command=area-new][href=?]", new_settings_profile_area_path
    get new_settings_profile_area_path
    assert_select "dialog#form-dialog form[action=?]", settings_profile_areas_path do
      assert_select "input[name='area[name]']"
      assert_select "input[name='area[aliases]']"
    end

    post settings_profile_areas_path, params: { area: { name: "Pós-venda", aliases: "encomendas, retirada" } }
    assert_redirected_to settings_profile_path(aba: "areas")
    area = Area.find_by!(slug: "pos-venda")
    assert_equal [ "Pós-venda", %w[ encomendas retirada ] ], [ area.name, area.aliases ]
    follow_redirect!
    assert_match "Área Pós-venda adicionada.", response.body
    assert_select "[data-area=pos-venda]", text: /Pós-venda/
  end

  test "puts the area's dialog back with what was typed when its name is another area's" do
    sign_in_as_owner
    post settings_profile_areas_path, params: { area: { name: "Balcão", note: "a frente da loja" } }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog input[name='area[name]'][value=?]", "Balcão"
    assert_select "dialog#form-dialog textarea[name='area[note]']", text: "a frente da loja"
    assert_match "já é um nome da área", response.body
    assert_no_match "area_added", response.body
  end

  test "edits an area's name and the whole list of its other names, and clears them with a blank list" do
    sign_in_as_owner
    get edit_settings_profile_area_path("atendimento")
    assert_select "dialog#form-dialog input[name='area[aliases]'][value=?]", "balcão"

    patch settings_profile_area_path("atendimento"), params: { area: { name: "Atendimento e encomendas", aliases: "balcão, encomendas" } }
    assert_equal [ "Atendimento e encomendas", %w[ balcão encomendas ] ], areas(:atendimento).reload.then { [ it.name, it.aliases ] }

    patch settings_profile_area_path("atendimento"), params: { area: { aliases: "" } }
    assert_empty areas(:atendimento).reload.aliases

    get edit_settings_profile_area_path("nada")
    assert_response :not_found
  end

  test "lets an agent add an area as a fact with its source, and refuses one without" do
    as_token("escrita", :post, "/configuracoes/perfil/areas.json", { name: "Confeitaria", aliases: [ "doces" ], prov: "doc", source: "SRC-0901" })
    assert_response :created
    assert_equal "confeitaria", response.parsed_body.dig("data", "area", "slug")
    assert_equal [ "doc", "SRC-0901", "agent" ], Event.where(action: "area_added").last.then { [ it.prov, it.source, it.presence ] }

    as_token("escrita", :post, "/configuracoes/perfil/areas.json", { name: "Logística" })
    assert_refused "validation"
    as_token("escrita", :post, "/configuracoes/perfil/areas.json", { name: "Logística", aliases: Array.new(51) { "a#{it}" }, prov: "doc", source: "SRC-0901" })
    assert_refused "usage"
    assert_nil Area.find_by(slug: "logistica")
  end

  # -- Atalhos ------------------------------------------------------------------------------------------------------------

  test "lists every page's key on Atalhos, with Brain's default, and Atalhos in the settings menu" do
    sign_in_as_owner
    get settings_number_keys_path

    assert_response :success
    assert_select "h1", "Atalhos"
    assert_select "nav a[href=?][aria-current=page]", settings_number_keys_path
    assert_select "[data-number-key=pessoas] [data-current-number] kbd", "7"
    assert_select "[data-number-key=decisoes] [data-current-number]", text: "sem tecla"
    assert_select "[data-number-key=pessoas] select#number-key-pessoas option[selected]", text: "7"
    assert_select "[data-command=number-key-reset]", count: 0
    assert_no_broken_text
  end

  test "gives a page the owner's key from Atalhos, says which page lost it, and gives it back to the default" do
    sign_in_as_owner
    patch settings_number_key_path("decisoes"), params: { number_key: { number: "7" } }

    assert_redirected_to settings_number_keys_path
    assert_equal "Decisões abre com 7. Pessoas ficou sem tecla.", flash[:notice]
    follow_redirect!
    assert_select "[data-number-key=decisoes] [data-current-number] kbd", "7"
    assert_select "[data-number-key=pessoas] [data-current-number]", text: "sem tecla"
    get root_path
    assert_select "nav a[href='/decisoes'][aria-keyshortcuts='7']"
    assert_select "nav a[href='/pessoas']", count: 1
    assert_select "nav a[href='/pessoas'][aria-keyshortcuts]", count: 0

    delete settings_number_key_path("decisoes")
    assert_equal "Decisões voltou ao padrão do Brain, sem tecla.", flash[:notice]
    follow_redirect!
    assert_select "[data-number-key=pessoas] [data-current-number] kbd", "7"
    get root_path
    assert_select "nav a[href='/pessoas'][aria-keyshortcuts='7']"
  end

  test "takes a Core page's key away when no number is chosen" do
    sign_in_as_owner
    patch settings_number_key_path("inicio"), params: { number_key: { number: "" } }

    assert_equal "Início ficou sem tecla.", flash[:notice]
    assert_equal({ "inicio" => nil }, Preference.current.number_keys)
  end

  test "sets, clears and resets a key through the JSON face, relayed, and refuses an agent alone, a key that is not one and a page that is not" do
    as_token("relay", :patch, "/configuracoes/atalhos/conquistas.json", { number: "9", quote: "põe conquistas no 9" })
    assert_response :success
    assert_includes response.parsed_body.dig("data", "number_keys"), { "page" => "conquistas", "number" => "9", "default" => nil, "owner_set" => true }

    as_token("escrita", :delete, "/configuracoes/atalhos/conquistas.json", {})
    assert_refused "gate_required"
    as_token("relay", :patch, "/configuracoes/atalhos/conquistas.json", { number: "10", quote: "ok" })
    assert_refused "usage"
    as_token("relay", :patch, "/configuracoes/atalhos/nada.json", { number: "8", quote: "ok" })
    assert_refused "validation"
    assert_equal({ "conquistas" => "9" }, Preference.current.number_keys)
  end

  # -- Secrets: write-only ------------------------------------------------------------------------------------------------

  test "never shows a pasted key back: not the page, the JSON, settings.show, the events, the log or the record" do
    choose_hosted_llm
    sign_in_as_owner
    log = capture_log do
      get settings_memory_path
      assert_select "form[data-memory-key=llm] input[type=password][name='credential[secret]']:not([value])"

      patch settings_memory_key_path("llm"), params: { credential: { secret: SECRET } }
      assert_redirected_to settings_memory_path
      follow_redirect!
      assert_match "Chave do modelo de IA definida.", response.body
      assert_select "tr[data-slot=llm] [data-secret=set]", "definida"
      assert_no_match SECRET, response.body

      patch "/configuracoes/memoria/chaves/llm.json", params: { secret: "#{SECRET}-2" }.to_json, headers: { "Content-Type" => "application/json" }
      assert_response :success
      assert_equal({ "slot" => "llm", "key" => "definida" }, response.parsed_body["data"])
      assert_no_match SECRET, response.body

      get "/configuracoes.json"
      assert_equal "definida", response.parsed_body.dig("data", "memory", "keys", "llm")
      assert_no_match SECRET, response.body

      get "/commands.json"
      assert_no_match SECRET, response.body
    end

    assert_equal "#{SECRET}-2", Credential.find_by!(key: "memory.llm").value, "the key is kept, for the memory container alone"
    assert_match %r{Parameters: .*"credential" => "\[FILTERED\]"}, log, "the log did see the request, with its key filtered"
    assert_no_match SECRET, log
    assert_no_match SECRET, Event.where(eventable_type: "MemorySetup").map(&:particulars).to_json
    assert_no_match SECRET, Credential.find_by!(key: "memory.llm").inspect
    assert_no_match SECRET, Credential.find_by!(key: "memory.llm").to_json
    assert_no_match SECRET, Credential.connection.select_value("SELECT value FROM credentials WHERE key = 'memory.llm'"), "encrypted at rest"
  end

  test "keeps a slot's key the owner's: relayed it is set, an agent alone is sent to him, an unattended run refused, a blank one refused" do
    choose_hosted_llm

    as_token("escrita", :patch, "/configuracoes/memoria/chaves/llm.json", { secret: SECRET })
    assert_refused "gate_required"
    as_token("noturno", :patch, "/configuracoes/memoria/chaves/llm.json", { secret: SECRET })
    assert_refused "forbidden_presence"
    as_token("relay", :patch, "/configuracoes/memoria/chaves/llm.json", { secret: "  ", quote: "ok" })
    assert_refused "usage"
    assert_equal "chave-demo-antes", Credential.find_by!(key: "memory.llm").value

    as_token("relay", :patch, "/configuracoes/memoria/chaves/llm.json", { secret: SECRET, quote: "a chave é essa" })
    assert_response :success
    assert_no_match SECRET, response.body
    assert_equal SECRET, Credential.find_by!(key: "memory.llm").value
  end

  # The owner handing over a key nearly always says it, so the relayed words carry it too (M-05): they are kept with the
  # key in its place, and the log filters them.
  test "keeps a relayed quote that holds the key without it: not the event, an approval or the log" do
    choose_hosted_llm

    log = capture_log do
      as_token("relay", :patch, "/configuracoes/memoria/chaves/llm.json", { secret: " #{SECRET} ", quote: "a chave é #{SECRET}, pode trocar" })
      assert_response :success
    end

    assert_equal SECRET, Credential.find_by!(key: "memory.llm").value
    assert_equal "a chave é (segredo), pode trocar", Event.where(action: "memory_setup_changed").last.quote
    assert_no_match SECRET, Event.pluck(:quote).to_json
    assert_no_match SECRET, Approval.pluck(:quote).to_json
    assert_match %r{Parameters: \{"secret" => "\[FILTERED\]", "quote" => "\[FILTERED\]"}, log, "the log did see the request, with both filtered"
    assert_no_match SECRET, log
  end

  test "takes a slot's key over MCP from an agent relaying the owner, and neither the answer, the event nor the log carries it" do
    choose_hosted_llm
    BrainMcp::Endpoint.reset!
    token = mcp_token(:relay)

    body = nil
    log = capture_log do
      body, error = mcp_call("brain_settings", { action: "credential_set", params: { slot: "llm", secret: SECRET }, quote: "a chave é #{SECRET}" }, token:)
      assert_not error, body.inspect
    end

    assert_equal SECRET, Credential.find_by!(key: "memory.llm").value
    assert_match %r{Processing by Configurations::MemoryKeysController#update as JSON\n\s+Parameters: \{"secret" => "\[FILTERED\]", "quote" => "\[FILTERED\]"},
      log, "the tool call's own request was logged, with the key and the quote filtered"
    assert_no_match SECRET, log
    assert_no_match SECRET, body.to_json
    assert_no_match SECRET, Event.pluck(:quote).to_json
    assert_no_match SECRET, Approval.pluck(:quote).to_json
  end

  test "refuses a key for a slot whose provider takes none, or a slot that does not exist, never echoing the key" do
    sign_in_as_owner
    patch "/configuracoes/memoria/chaves/embeddings.json", params: { secret: SECRET }.to_json, headers: { "Content-Type" => "application/json" }
    assert_refused "validation"
    assert_no_match SECRET, response.body

    patch "/configuracoes/memoria/chaves/tudo.json", params: { secret: SECRET }.to_json, headers: { "Content-Type" => "application/json" }
    assert_refused "not_found"
    assert_nil Credential.find_by(key: "memory.embeddings")
  end

  # -- settings.show ------------------------------------------------------------------------------------------------------

  test "shows an agent with a read token every setting, a key only as definida or ausente" do
    choose_hosted_llm
    as_token("leitura", :get, "/configuracoes.json", nil)

    assert_response :success
    data = response.parsed_body["data"]
    assert_equal "Você (demo)", data.dig("profile", "name")
    assert_equal %w[ atendimento financeiro producao ], data["areas"].map { it["slug"] }.sort
    assert_includes data["number_keys"], { "page" => "pessoas", "number" => "7", "default" => "7", "owner_set" => false }
    assert_equal({ "llm" => "definida", "embeddings" => "ausente", "reranker" => "ausente", "decider" => "ausente" }, data.dig("memory", "keys"))
    assert_no_match "chave-demo-antes", response.body
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def as_token(token, verb, path, body)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        headers = { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
        verb == :get ? get(path, headers:) : process(verb, path, params: body.to_json, headers:)
      end
    end

    def assert_refused(code)
      assert_equal code, response.parsed_body.dig("error", "code"), response.body
    end

    # A hosted LLM takes a key; the demo's memory runs locally, with none.
    def choose_hosted_llm
      acting_as(:owner) { MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "openai", "key" => "chave-demo-antes" } }) }
    end

    # What the app writes to its log while the block runs, the request lines and their parameters included.
    def capture_log
      io = StringIO.new
      logger = ActiveSupport::Logger.new(io).tap { it.level = :debug }
      previous = [ Rails.logger, ActionController::Base.logger, ActiveRecord::Base.logger ]
      Rails.logger = ActionController::Base.logger = ActiveRecord::Base.logger = logger
      yield
      io.string
    ensure
      Rails.logger, ActionController::Base.logger, ActiveRecord::Base.logger = previous
    end
end
