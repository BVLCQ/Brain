require "test_helper"

# The `processes` extension's writes (P3-11a, K-02; spec/02 §Portfolio, spec/11 §4, ADR-0002's P3-11a amendment): its four
# commands served at the Core's one door on both faces, held to every presence. The JSON face answers agents; the owner's
# page draws each form from the declaration over the extension's own page, asks the reason gate's dialog for a retirement,
# lands on the record's page with a toast that offers Desfazer, and answers a refusal as the form back with what was typed.
# A retirement without its reason is refused on the server, whoever calls; the page asks for it.
class ProcessesWritesTest < ActionDispatch::IntegrationTest
  include QueryCounting

  setup :let_agents_bring_all

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze
  PROV = { prov: "observado", source: "SRC-0001" }.freeze
  # A Turbo form submit from a page of Brain's, as the owner's browser sends one.
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio/processos" }.freeze
  ADD = { title: "Recebimento de insumos", area: "producao", owner: "heitor-demo", recurrence: "semanal", duration: "1h" }.freeze

  setup do
    acting_as(:owner) { extensions(:processes).turn_on }
  end

  # -- the JSON face ------------------------------------------------------------------------------------------------------

  test "serves the four commands in the catalog with their owner, verbs and addresses, while the extension is on" do
    entries = Brain::Commands::Catalog.entries.select { it.owner == "processes" }.to_h { [ it.name, [ it.verb, it.path, it.gate, it.ui ] ] }

    assert_equal({ "processes.add" => [ "POST", "/processes/add", "none", true ], "processes.update" => [ "PATCH", "/processes/update", "none", true ],
      "processes.retire" => [ "POST", "/processes/retire", "reason", true ], "processes.reinstate" => [ "POST", "/processes/reinstate", "none", true ] }, entries)
    # The `opportunities` extension's writes are P3-11b's, served at the same door; the rubric stays a resource.
    assert_equal %w[ opportunities.rubric ], Brain::Commands::Catalog.unserved.select { it.start_with?("opportunities") }

    acting_as(:owner) { extensions(:processes).turn_off }
    assert_empty Brain::Commands::Catalog.entries.select { it.owner == "processes" }
  end

  test "answers an agent's call as the extension: the process is recorded with its source, the event names the caller" do
    assert_difference -> { Processes::Process.count }, 1 do
      as_token("agente") { post_json "/processes/add", ADD.merge(PROV) }
    end

    assert_response :success
    process = Processes::Process.find_by!(title: "Recebimento de insumos")
    assert_equal({ "code" => process.code, "title" => "Recebimento de insumos", "area" => "producao", "hours_per_month" => 4.33 }, response.parsed_body["data"])
    assert_equal [ "extension", "processes", "agent", "observado", "SRC-0001" ], process.events.sole.values_at(:actor_kind, :actor_name, :presence, :prov, :source)
    assert_equal I18n.t("processes.commands.add"), response.parsed_body["summary"]
  end

  test "refuses an agent's process without its source, and a read token's write" do
    as_token("agente") { post_json "/processes/add", ADD }
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_match(/fonte/, response.parsed_body.dig("error", "message"))

    as_token("leitura") { post_json "/processes/add", ADD.merge(PROV) }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")
    assert_no_difference -> { Processes::Process.count } do
      as_token("leitura") { post_json "/processes/add", ADD.merge(PROV) }
    end
  end

  test "lets an unattended run and a relay record a process, each with what the presence asks" do
    as_token("auto-sync") { post_json "/processes/add", { title: "Conferir o freezer", area: "producao", **PROV } }
    assert_response :success
    assert_equal "unattended", Processes::Process.find_by!(title: "Conferir o freezer").events.sole.presence
    assert_equal [ "autosync" ], Processes::Process::Page.new(Processes::Process.find_by!(title: "Conferir o freezer")).history.map(&:who),
      "the history names the Auto-sync as who drove the unattended command"

    as_token("agente-relay") { post_json "/processes/add", ADD.merge(PROV).merge(quote: "pode registrar") }
    assert_response :success
    assert_equal [ "extension", "agent", "pode registrar" ], Processes::Process.find_by!(title: "Recebimento de insumos").events.sole.values_at(:actor_kind, :presence, :quote)
    assert_equal [ "agent" ], Processes::Process::Page.new(Processes::Process.find_by!(title: "Recebimento de insumos")).history.map(&:who)
  end

  test "refuses, on the JSON face, what the model refuses, in Brain's words, and records nothing" do
    [
      [ { area: "confeitaria" }, "not_found" ], [ { recurrence: "anual" }, "usage" ], [ { duration: "uma hora" }, "validation" ],
      [ { title: "Primeira\u2028segunda" }, "validation" ], [ { title: "Primeira\u2029segunda" }, "validation" ],
      [ { title: "Primeira\u0085segunda" }, "validation" ], [ { title: "Primeira\vsegunda" }, "validation" ],
      [ { title: "Primeira\fsegunda" }, "validation" ], [ { recurrence: "por-evento" }, "validation" ], [ { maturity: 6 }, "usage" ]
    ].each do |override, code|
      body = ADD.merge(override)

      assert_no_difference -> { Processes::Process.count } do
        as_token("agente") { post_json "/processes/add", body.merge(PROV) }
      end
      assert_equal code, response.parsed_body.dig("error", "code"), override.inspect
      assert_match(/process_added: título: use uma linha só, não vazia/, response.parsed_body.dig("error", "message"), override.inspect) if override.key?(:title)
      assert_equal "title", response.parsed_body.dig("error", "field"), override.inspect if override.key?(:title)
    end
  end

  test "edits a process with only what changed, as any presence may, and says nothing changed when nothing did" do
    process = processes_processes(:caixa)

    as_token("agente") { patch_json "/processes/update", { code: "proc-92", recurrence: "mensal", **PROV } }
    assert_response :success
    assert_equal [ "mensal", %w[ recurrence ], 1 ], [ process.reload.recurrence, response.parsed_body["data"]["changed"], process.events.count ]

    as_token("agente") { patch_json "/processes/update", { code: "PROC-0092", recurrence: "mensal" } }
    assert_equal [], response.parsed_body["data"]["changed"], "an edit that changes nothing records nothing"
    assert_equal 1, process.events.count

    as_token("auto-sync") { patch_json "/processes/update", { code: "PROC-0092", owner: "", note: "sem dono por enquanto", **PROV } }
    assert_response :success
    assert_equal [ nil, [ "sem dono por enquanto" ] ], [ process.reload.owner_slug, process.notes ], "a blank clears, a note is added"

    as_token("agente") { patch_json "/processes/update", { code: "PROC-9999", title: "Ninguém" } }
    assert_response :not_found
  end

  test "refuses a retirement without its reason on the server, whoever calls, and takes it only from the owner's voice" do
    process = processes_processes(:levain)

    as_token("agente") { post_json "/processes/retire", { code: "PROC-0091" } }
    assert_equal "gate_required", response.parsed_body.dig("error", "code"), "an agent alone at an owner act"

    as_token("auto-sync") { post_json "/processes/retire", { code: "PROC-0091", reason: "de madrugada" } }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

    sign_in
    post "/processes/retire.json", params: { code: "PROC-0091", reason: "   " }.to_json, headers: json_headers
    assert_equal "gate_required", response.parsed_body.dig("error", "code"), "the owner's JSON face takes no approval without a relay's words"

    assert_equal "ativo", process.reload.status
    assert_empty process.events
  end

  test "takes a retirement from a relay with the owner's literal yes and the reason, recorded via cli with his words" do
    as_token("agente-relay") { post_json "/processes/retire", { code: "PROC-0091", reason: "o forno novo chega antes", quote: "ok" } }

    assert_response :success
    process = processes_processes(:levain).reload
    assert_equal({ "code" => "PROC-0091", "status" => "aposentado", "reason" => "o forno novo chega antes" }, response.parsed_body["data"])
    assert_equal [ "aposentado", "o forno novo chega antes" ], [ process.status, process.retired_reason ]
    assert_equal [ "agent", "cli", "ok", "processes.retire" ], Approval.last.values_at(:presence, :via, :quote, :command)
    assert_equal [ "extension", "processes", "agent", "ok" ], process.events.sole.values_at(:actor_kind, :actor_name, :presence, :quote)
    assert_equal({ "reason" => "o forno novo chega antes", "via" => "cli", "voice" => "relay" }, process.events.sole.particulars, "the relayed act keeps how its yes came in")
  end

  test "refuses a relay whose words are not the owner's yes, or that names no reason" do
    as_token("agente-relay") { post_json "/processes/retire", { code: "PROC-0091", reason: "pode aposentar", quote: "pode fazer, sim" } }
    assert_equal "gate_required", response.parsed_body.dig("error", "code")

    as_token("agente-relay") { post_json "/processes/retire", { code: "PROC-0091", quote: "ok", reason: "\u00a0" } }
    assert_equal [ "gate_required", "reason" ], response.parsed_body.dig("error").values_at("code", "field")
    assert_equal "ativo", processes_processes(:levain).reload.status
  end

  test "reinstates a retired process as the owner's act, and refuses one that is active" do
    process = processes_processes(:levain)
    acting_as(:owner) { process.retire(reason: "virou máquina") }

    as_token("auto-sync") { post_json "/processes/reinstate", { code: "PROC-0091" } }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

    as_token("agente") { post_json "/processes/reinstate", { code: "PROC-0091" } }
    assert_equal "gate_required", response.parsed_body.dig("error", "code")

    sign_in
    post "/processes/reinstate.json", params: { code: "proc-91" }.to_json, headers: json_headers
    assert_equal({ "code" => "PROC-0091", "status" => "ativo" }, response.parsed_body["data"])
    assert_equal "ativo", process.reload.status

    post "/processes/reinstate.json", params: { code: "PROC-0091" }.to_json, headers: json_headers
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_match(/não está aposentado/, response.parsed_body.dig("error", "message"))
  end

  # A relay's call is the owner's voice with his words on the event (D-06): for reinstate, a command with no gate, as
  # for a revision; a relay token that brings none of his words is an agent alone.
  test "records the owner's words a relay brings to a revision and to a reinstatement, and sends a relay without them to the gate" do
    process = processes_processes(:caixa)
    as_token("agente-relay") { patch_json "/processes/update", { code: process.code, recurrence: "semanal", quote: "pode mudar para semanal", **PROV } }
    assert_response :success
    assert_equal "semanal", process.reload.recurrence
    assert_equal [ "agent", "pode mudar para semanal" ], process.events.sole.values_at(:presence, :quote)
    assert_equal({ "recurrence" => "sob-demanda" }, process.events.sole.particulars["before"])
    assert_equal "cli", process.events.sole.particulars["via"], "the relayed revision keeps how his words came in"
    assert_equal [ "agent" ], Processes::Process::Page.new(process).history.map(&:who)

    process = processes_processes(:levain)
    acting_as(:owner) { process.retire(reason: "virou máquina") }
    as_token("agente-relay") { post_json "/processes/reinstate", { code: process.code } }
    assert_equal "gate_required", response.parsed_body.dig("error", "code"), "a relay with none of the owner's words is an agent alone"
    assert_equal "aposentado", process.reload.status

    as_token("agente-relay") { post_json "/processes/reinstate", { code: process.code, quote: "pode trazer de volta" } }
    assert_response :success
    assert_equal "ativo", process.reload.status
    assert_equal [ "process_reinstated", "agent", "pode trazer de volta" ], process.events.order(:id).last.values_at(:action, :presence, :quote)
  end

  test "refuses the commands on every face while the extension is off" do
    acting_as(:owner) { extensions(:processes).turn_off }
    sign_in

    get "/processes/add"
    assert_response :not_found
    post "/processes/retire", params: { code: "PROC-0091" }, headers: PAGE
    assert_response :not_found

    as_token("agente") { post_json "/processes/add", ADD.merge(PROV) }
    assert_response :not_found
    assert_empty Brain::Commands::Catalog.entries.select { it.owner == "processes" }
  end

  # -- the owner's page ---------------------------------------------------------------------------------------------------

  test "draws Novo processo's form over Processos, from the command's declaration, with the pick's fields in its order" do
    sign_in
    get "/processes/add"

    assert_response :success
    assert_select "h1", text: "Portfólio"
    assert_select "[data-processes], [data-processes-empty]", count: 1
    assert_select "dialog#form-dialog[data-form-dialog='processes.add']" do
      assert_select "h2", text: "Novo processo"
      assert_select "form[action='/processes/add'][method=post] button[type=submit][data-command='form-submit']", text: /Criar processo/
      end
    assert_equal %w[ title area owner recurrence duration executors per_month tools io pains maturity note ], css_select("[data-field]").map { it["data-field"] }
    assert_select "[data-field=title] label", text: /Nome/
    assert_select "[data-field=title] input[placeholder='Ex.: Recebimento de insumos'][required]"
    assert_select "[data-field=area] [data-controller~=combobox], [data-field=area] [data-combobox]"
    assert_select "[data-field=recurrence] select option", count: 7
    assert_select "[data-field=recurrence] option[value=sob-demanda]", text: "sob demanda"
    assert_select "[data-field=duration] input[placeholder='45m, 1h30'][value='1h']"
    assert_select "[data-field=duration] p#duration_hint", text: /As horas por mês são calculadas: duração × vezes por mês × executores\./
    assert_select "[data-field=maturity] select option", count: 5
    assert_select "[data-field=per_month] input[type=number]"
    assert_select "[data-field=prov], [data-field=source], [data-field=hours_per_month]", { count: 0 }, "no provenance and no hours in the form"
    assert_no_broken_text
  end

  test "gives Processos Novo processo (n) in its header, a process's page Editar (e) and Aposentar (x), a retired one Trazer de volta (o)" do
    sign_in
    get "/portfolio/processos"
    assert_select "header a[href='/processes/add'][aria-keyshortcuts='n'][data-command='process-new']", text: "Novo processo"

    get "/portfolio/processos/PROC-0091"
    assert_select "header a[href='/processes/update?code=PROC-0091'][aria-keyshortcuts='e'][data-command='process-edit']", text: "Editar"
    assert_select "header form[action='/processes/retire'] button[data-command='process-retire'][aria-keyshortcuts='x']", text: "Aposentar…"
    assert_select "[data-maturity=''] button[data-command='process-maturity']", count: 5
    assert_select "[data-maturity] button[data-command='process-maturity'][aria-pressed='true']", count: 0
    assert_select "form[action='/processes/update'].contents input[name='maturity'][value='3']"

    acting_as(:owner) { processes_processes(:levain).retire(reason: "virou máquina") }
    get "/portfolio/processos/PROC-0091"
    assert_select "header form[action='/processes/reinstate'] button[data-command='process-reinstate'][aria-keyshortcuts='o']", text: "Trazer de volta"
    assert_select "header form[action='/processes/retire']", count: 0
    assert_select "[data-retired]", text: /Aposentado: virou máquina/
    assert_select "[data-maturity] button", { count: 0 }, "a retired process's maturity is read, not set"
  end

  test "draws the edit over the process's page with its values as the form shows them, sending only what changes" do
    sign_in
    get "/processes/update", params: { code: "PROC-0092" }

    assert_response :success
    assert_select "h1", text: "Portfólio"
    assert_select "[data-process-page='PROC-0092']"
    assert_select "dialog#form-dialog[data-form-dialog='processes.update']" do
      assert_select "h2", text: "Editar PROC-0092"
      assert_select "form[action='/processes/update'][method=post] input[name='_method'][value='patch']"
      assert_select "input[name='code'][type=hidden][value='PROC-0092']"
      assert_select "[data-field=title] input[value='Fechar o caixa'][data-form-original='Fechar o caixa']", { count: 0 }, "the original rides the fieldset"
      assert_select "[data-field=title][data-form-original='\"Fechar o caixa\"'] input[value='Fechar o caixa']"
      assert_select "[data-field=duration] input[value='45m']"
      assert_select "[data-field=per_month] input[value='8']"
      assert_select "[data-field=maturity]", { count: 0 }, "the buttons of the detail are maturity's one editor"
      assert_select "button[type=submit]", text: /Salvar/
    end
    assert_no_broken_text
  end

  test "answers 404 for the form of a code no process has, and an agent's token never reaches a form" do
    sign_in
    get "/processes/update", params: { code: "PROC-9999" }
    assert_response :not_found

    reset!
    Brain::BearerAuth.with_tokens("agente-x" => { scopes: %w[ read write ] }) do
      queries = queries_in { get "/processes/add", headers: { "Authorization" => "Bearer agente-x" } }
      assert_includes [ 401, 403 ], response.status, "a token never reaches a form"
      assert_equal 0, queries, "refused before any query"
    end
  end

  test "records a process from the owner's form, lands on its page and offers Desfazer; the undo retires it" do
    sign_in
    assert_difference -> { Processes::Process.count }, 1 do
      post "/processes/add", params: { title: "Recebimento de insumos", area: "producao", owner: "heitor-demo", recurrence: "semanal", duration: "1h",
        executors: [ "marina-demo" ], pains: "esquece de anotar", note: "pesar na chegada", maturity: "2" }
    end

    process = Processes::Process.find_by!(title: "Recebimento de insumos")
    assert_redirected_to "/portfolio/processos/#{process.code}"
    assert_equal [ "semanal", 60, %w[ marina-demo ], [ "esquece de anotar" ], [ "pesar na chegada" ], 2, "ativo" ],
      [ process.reload.recurrence, process.duration_minutes, process.executor_slugs, process.pains, process.notes, process.maturity, process.status ]
    assert_equal [ "owner", "declarado", "painel" ], process.events.sole.values_at(:presence, :prov, :source)
    follow_redirect!
    assert_select "#toasts .alert", text: /#{process.code} registrado/
    assert_select "#toasts form[action=?] button[aria-keyshortcuts='Meta+Z Control+Z']", event_undo_path(process.events.sole)
    assert_select "[data-history-entry=added]", text: /você registrou/, count: 1
    assert_select "[data-history-entry=added]", text: /extensão/, count: 0

    undo_from_toast
    assert_equal [ "aposentado", I18n.t("events.undo.reason", action: "process_added") ], [ process.reload.status, process.retired_reason ]
  end

  test "puts Novo processo's form back with what the owner typed when it is refused, the refusal beside its field" do
    sign_in
    post "/processes/add", params: { title: "Primeira\u2028segunda", area: "producao", recurrence: "semanal", duration: "uma hora" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "h1", text: "Portfólio"
    assert_select "dialog#form-dialog[data-form-dialog='processes.add']" do
      assert_select "[data-field=title] input[value='Primeira\u2028segunda']"
      assert_select "[data-field=title] [data-field-error]", text: /título: use uma linha só, não vazia/
      assert_select "[data-field=title] [data-field-error]", { text: /process_added/, count: 0 }, "never the event's name"
      assert_select "[data-field=recurrence] option[selected][value='semanal']"
      assert_select "[data-field-error], [data-form-error]", { count: 1 }, "the first refusal only"
    end
    assert_no_difference -> { Processes::Process.count } do
      post "/processes/add", params: { title: "Recebimento", area: "confeitaria" }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_select "[data-form-error], [data-field=area] [data-field-error]", text: /confeitaria/
    assert_no_broken_text
  end

  test "refuses an unknown param on the page too, judged by the same schema as the agent's call" do
    sign_in
    post "/processes/add", params: ADD.merge(hours_per_month: 99), headers: PAGE

    assert_response :unprocessable_content
    assert_select "[data-form-error]", text: /hours_per_month/
  end

  test "saves an edit from its form with only what changed, lands on the page, and says so when nothing changed" do
    sign_in
    process = processes_processes(:caixa)

    patch "/processes/update", params: { code: process.code, title: "Fechar o caixa", duration: "1h", note: "a contadora fecha no dia 5" }, headers: PAGE
    assert_redirected_to "/portfolio/processos/#{process.code}"
    assert_equal [ 60, [ "a contadora fecha no dia 5" ], %w[ duration_minutes notes ] ], [ process.reload.duration_minutes, process.notes, process.events.sole.particulars["after"].keys ]
    follow_redirect!
    assert_select "#toasts .alert", text: /#{process.code} atualizado/

    patch "/processes/update", params: { code: process.code }, headers: PAGE
    assert_redirected_to "/portfolio/processos/#{process.code}"
    follow_redirect!
    assert_select "#toasts .alert", text: /Nada mudou em #{process.code}/
    assert_select "#toasts form[action*='/desfazer']", count: 0
    assert_equal 1, process.events.count
  end

  test "sets the maturity from the detail's buttons, with the change in the history and its Desfazer" do
    sign_in
    patch "/processes/update", params: { code: "PROC-0091", maturity: "4" }, headers: PAGE

    assert_redirected_to "/portfolio/processos/PROC-0091"
    assert_equal({ "maturity" => nil }, processes_processes(:levain).events.sole.particulars["before"])
    assert_equal({ "maturity" => 4 }, processes_processes(:levain).reload.maturity.then { it && { "maturity" => it } })
    follow_redirect!
    assert_select "#toasts .alert", text: /PROC-0091 atualizado/
    assert_select "[data-maturity='4'] button[aria-pressed='true'][data-command='process-maturity']", text: "4"
  end

  test "refuses to edit a retired process from its page, with the form back and the refusal above it" do
    sign_in
    process = processes_processes(:levain)
    acting_as(:owner) { process.retire(reason: "virou máquina") }

    patch "/processes/update", params: { code: process.code, title: "Outro" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='processes.update'] [data-form-error]", text: /já está aposentado/
  end

  # A post from a stale page, refused by the model itself: the form comes back over the page with the owner's words for
  # its title and its submit, and the refusal above (pitfall 9). No GET shows retire's or reinstate's form first, so
  # this is the one place their words are drawn. The valid ticket handed to a retire of a process retired meanwhile
  # takes no Approval either way — `Gateable` grants it only after an event records, inside the gate's transaction, so
  # a model refusal never burns a ticket; what the reorder changed (P3-11a's nit 4) is only what a non-owner voice
  # reads: "já está aposentado", not `gate_required` for an act that cannot happen.
  test "answers a post from a stale page for a process already back or already retired with the form back in the owner's words, taking no ticket" do
    sign_in
    process = processes_processes(:levain)

    post "/processes/reinstate", params: { code: process.code }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='processes.reinstate']" do
      assert_select "h2", text: "Trazer PROC-0091 de volta"
      assert_select "button[type=submit]", text: /Trazer de volta/
      assert_select "[data-form-error]", text: "PROC-0091 não está aposentado Ver como está agora"
    end
    assert_no_broken_text

    post "/processes/retire", params: { code: process.code }, headers: PAGE
    ticket = ticket_in
    acting_as(:owner) { process.retire(reason: "virou máquina") }

    assert_no_difference -> { Approval.count } do
      post "/processes/retire", params: { code: process.code, reason: "de novo", gate: { ticket: } }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='processes.retire']" do
      assert_select "h2", text: "Aposentar PROC-0091"
      assert_select "button[type=submit]", text: /\AAposentar/
      assert_select "[data-form-error]", text: "PROC-0091 já está aposentado Ver como está agora"
    end
    assert_no_broken_text
    assert_equal %w[ process_retired ], process.events.pluck(:action)
  end

  test "opens the reason gate's dialog over the process's page for Aposentar, asks the reason until it is given, then retires" do
    sign_in
    process = processes_processes(:levain)

    assert_no_difference -> { Approval.count } do
      post "/processes/retire", params: { code: process.code }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_match %r{<turbo-stream action="update" target="gate">}, response.body
    assert_match %r{<dialog id="gate-dialog"[^>]+data-gate="reason"[^>]+data-gate-command="processes\.retire"}, response.body
    assert_match %r{data-gate-act[^>]*>Extensão “Processos”: “Aposentar este processo}, response.body
    assert_equal [ "A extensão “Processos” diz o que vai gravar:", "Processo: PROC-0091" ], css_select("[data-gate-preview] li").map(&:text), "the dialog names the record"

    ticket = ticket_in
    [ nil, "", "   ", "\u00a0", "\u0085", "\u2028" ].each do |blank|
      assert_no_difference -> { Approval.count } do
        post "/processes/retire", params: { code: process.code, reason: blank, gate: { ticket: } }, headers: PAGE
      end
      assert_response :unprocessable_content, blank.inspect
      assert_match %r{data-gate-error="reason"}, response.body, blank.inspect
      assert_equal "ativo", process.reload.status, blank.inspect
    end

    assert_difference -> { Approval.count }, 1 do
      post "/processes/retire", params: { code: process.code, reason: "o forno novo chega antes", gate: { ticket: } }, headers: PAGE
    end
    assert_redirected_to "/portfolio/processos/#{process.code}"
    assert_equal [ "aposentado", "o forno novo chega antes" ], [ process.reload.status, process.retired_reason ]
    assert_equal({ "reason" => "o forno novo chega antes", "voice" => "owner" }, process.events.sole.particulars)
    assert_equal [ "owner", "ui", nil, "processes.retire" ], Approval.last.values_at(:presence, :via, :quote, :command)
    follow_redirect!
    assert_select "#toasts .alert", text: /PROC-0091 aposentado/
    assert_select "#toasts form[action$='/desfazer']", 1
    assert_select "#toasts form[action=?]", event_undo_path(process.events.sole)
    assert_select "#toasts input[name='together[]']", 0

    # A replayed ticket opens the gate again and writes nothing.
    assert_no_difference [ -> { Approval.count }, -> { Event.count } ] do
      post "/processes/retire", params: { code: process.code, reason: "de novo", gate: { ticket: } }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_match %r{já foi usada}, response.body
    assert_equal %w[ process_retired ], process.events.pluck(:action)
  end

  test "brings a retired process back from its page, and the toast's Desfazer retires it again with its reason" do
    sign_in
    process = processes_processes(:levain)
    acting_as(:owner) { process.retire(reason: "virou máquina") }
    retired = process.events.sole

    post "/processes/reinstate", params: { code: process.code }, headers: PAGE
    assert_redirected_to "/portfolio/processos/#{process.code}"
    assert_equal "ativo", process.reload.status
    follow_redirect!
    assert_select "#toasts .alert", text: /PROC-0091 voltou a ativo/
    assert_select "#toasts form[action=?]", event_undo_path(process.events.order(:id).last)

    undo_from_toast
    assert_equal [ "aposentado", "virou máquina" ], [ process.reload.status, process.retired_reason ], "the reason it had comes back"

    # Desfazer on the retirement brings it back.
    post event_undo_path(retired)
    assert_equal "ativo", process.reload.status
  end

  test "renders the gate's dialog on a page of its own for a submit that is not Turbo's" do
    sign_in
    post "/processes/retire", params: { code: "PROC-0091" }, headers: { "Referer" => "http://127.0.0.1/portfolio/processos/PROC-0091" }

    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=reason][data-gate-command='processes.retire']" do
      assert_select "a[data-dialog-target=dismiss][href=?]", "http://127.0.0.1/portfolio/processos/PROC-0091"
    end
    assert_no_broken_text
  end

  test "reads each form's page in the same number of queries however many processes there are" do
    sign_in
    acting_as(:owner) do
      5.times { |index| Processes::Process.add(title: "Processo #{index}", area: "producao", recurrence: "mensal", duration: "30m") }
    end

    get "/processes/update", params: { code: "PROC-0091" }
    with_rows = queries_in { get "/processes/update", params: { code: "PROC-0091" } }
    acting_as(:owner) { Processes::Process.where("title LIKE ?", "Processo %").each { it.retire(reason: "teste") } }
    get "/processes/update", params: { code: "PROC-0091" }
    without_rows = queries_in { get "/processes/update", params: { code: "PROC-0091" } }

    assert_equal without_rows, with_rows
  end

  private
    def sign_in
      get dev_session_path
    end

    def as_token(name, &)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        @token = name
        yield
      end
    end

    def post_json(path, body)
      post "#{path}.json", params: body.to_json, headers: token_headers
    end

    def patch_json(path, body)
      patch "#{path}.json", params: body.to_json, headers: token_headers
    end

    def token_headers
      { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    end

    def json_headers
      { "Content-Type" => "application/json" }
    end

    def ticket_in
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1].tap { assert it, "the dialog carries a ticket" }
    end

    # Presses the toast's Desfazer as its form posts it: the newest event in the path, the earlier ones in `together`.
    def undo_from_toast
      form = css_select("#toasts form[action*='/desfazer']").sole
      together = form.css("input[name='together[]']").map { it["value"] }
      post form["action"], params: (together.any? ? { together: } : {})
    end
end
