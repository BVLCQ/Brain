require "test_helper"

# The `opportunities` extension's writes (P3-11b, K-02; spec/02 §Portfolio, spec/11 §4, ADR-0002's P3-11a amendment):
# its seven commands served at the Core's one door on both faces, held to every presence. The JSON face answers agents;
# the owner's page draws each form from the declaration over the extension's own page, lands on the record's page with a
# toast that offers Desfazer (never for a promotion), and answers a refusal as the form back with what was typed. A
# lateral without its reason is refused on the server, whoever calls; the mover's select offers no em-andamento while
# the record was not promoted, and the model refuses the move for every caller — mirrored on both faces. The score is
# the model's: no request carries one, and confirming is the owner's word on the suggestion.
class OpportunitiesWritesTest < ActionDispatch::IntegrationTest
  include GateLines, QueryCounting

  setup :let_agents_bring_all

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze
  PROV = { prov: "observado", source: "SRC-0001" }.freeze
  # A Turbo form submit from a page of Brain's, as the owner's browser sends one.
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/portfolio?aba=oportunidades" }.freeze
  ADD = { title: "Encomendas pelo site", area: "atendimento", kind: "novo-processo", problem: "os pedidos chegam por telefone e se perdem" }.freeze

  setup do
    acting_as(:owner) { extensions(:opportunities).turn_on }
  end

  # -- the catalog ---------------------------------------------------------------------------------------------------------

  test "serves the seven commands in the catalog with their owner, verbs, gates and addresses, while the extension is on" do
    entries = Brain::Commands::Catalog.entries.select { it.owner == "opportunities" }.to_h { [ it.name, [ it.verb, it.path, it.gate, it.ui ] ] }

    assert_equal({
      "opportunities.add" => [ "POST", "/opportunities/add", "none", true ],
      "opportunities.update" => [ "PATCH", "/opportunities/update", "none", true ],
      "opportunities.rename" => [ "PATCH", "/opportunities/rename", "none", true ],
      "opportunities.status" => [ "POST", "/opportunities/status", "none", true ],
      "opportunities.score" => [ "POST", "/opportunities/score", "none", true ],
      "opportunities.evidence" => [ "POST", "/opportunities/evidence", "none", true ],
      "opportunities.promote" => [ "POST", "/opportunities/promote", "structural", true ]
    }, entries)
    assert_equal %w[ opportunities.rubric ], Brain::Commands::Catalog.unserved.select { it.start_with?("opportunities") },
      "the rubric is the extension's resource, not a served command"

    acting_as(:owner) { extensions(:opportunities).turn_off }
    assert_empty Brain::Commands::Catalog.entries.select { it.owner == "opportunities" }
  end

  # -- the JSON face -------------------------------------------------------------------------------------------------------

  test "answers an agent's call as the extension: the opportunity is recorded with its source, the event names the caller" do
    assert_difference -> { Opportunities::Opportunity.count }, 1 do
      as_token("agente") { post_json "/opportunities/add", ADD.merge(PROV) }
    end

    assert_response :success
    opportunity = Opportunities::Opportunity.find_by!(title: "Encomendas pelo site")
    assert_equal({ "code" => opportunity.code, "title" => opportunity.title, "area" => "atendimento", "status" => "ideia" }, response.parsed_body["data"])
    assert_equal [ "extension", "opportunities", "agent", "observado", "SRC-0001" ], opportunity.events.sole.values_at(:actor_kind, :actor_name, :presence, :prov, :source)
    assert_equal I18n.t("opportunities.commands.add"), response.parsed_body["summary"]
  end

  test "refuses an agent's opportunity without its source, a read token's write, and what the model refuses, in Brain's words" do
    as_token("agente") { post_json "/opportunities/add", ADD }
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_match(/fonte/, response.parsed_body.dig("error", "message"))

    as_token("leitura") { post_json "/opportunities/add", ADD.merge(PROV) }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

    [
      [ { area: "nao-existe" }, "not_found" ], [ { kind: "grande" }, "usage" ], [ { hours_saved: -1 }, "validation" ],
      [ { title: "Primeira\u2028segunda" }, "validation" ], [ { title: "Primeira\u2029segunda" }, "validation" ],
      [ { title: "Primeira\u0085segunda" }, "validation" ], [ { title: "Primeira\vsegunda" }, "validation" ],
      [ { title: "Primeira\fsegunda" }, "validation" ], [ { status: "priorizada" }, "gate_required" ]
    ].each do |override, code|
      body = ADD.merge(override)

      assert_no_difference -> { Opportunities::Opportunity.count } do
        as_token("agente") { post_json "/opportunities/add", body.merge(PROV) }
      end
      assert_equal code, response.parsed_body.dig("error", "code"), override.inspect
    end
  end

  # -- one like another (P4-19) ----------------------------------------------------------------------------------------------

  LIKE = { title: "Encomenda pelo site", area: "producao" }.freeze

  test "refuses one like another still open to every presence, with its candidates and the way to go on, and writes nothing" do
    twin = acting_as(:owner) { Opportunities::Opportunity.add(**ADD) }

    %w[ agente agente-relay auto-sync ].each do |who|
      said = who == "agente-relay" ? { quote: "registra a ideia" } : PROV
      assert_no_changes -> { [ Opportunities::Opportunity.count, Event.count ] }, who do
        as_token(who) { post_json "/opportunities/add", { **LIKE, **said } }
      end

      assert_response :conflict
      error = response.parsed_body["error"]
      assert_equal "duplicate_suspected", error["code"]
      assert_equal [ [ twin.code, twin.title, "ideia" ] ], error["candidates"].map { it.values_at("code", "title", "status") }
      assert_match(/opportunities\.evidence.+not_duplicate_of/, error["message"])
    end
  end

  test "records it once the caller names the ones it judged, and the event keeps them" do
    twin = acting_as(:owner) { Opportunities::Opportunity.add(**ADD) }

    as_token("agente") { post_json "/opportunities/add", { **LIKE, **PROV, not_duplicate_of: [ twin.code.downcase ] } }
    assert_response :success
    made = Opportunities::Opportunity.find_by!(title: LIKE[:title])
    assert_equal [ [ twin.code ], "agent", "observado", "SRC-0001" ], made.events.sole.then { [ it.particulars["not_duplicate_of"], it.presence, it.prov, it.source ] }

    as_token("agente") { post_json "/opportunities/add", { **LIKE, **PROV, not_duplicate_of: [ twin.code ] } }
    assert_equal [ made.code ], response.parsed_body.dig("error", "candidates").pluck("code"), "the one it did not judge still refuses"

    as_token("agente") { post_json "/opportunities/add", { title: "Totem na calçada", area: "producao", **PROV, not_duplicate_of: [ "OPP-9999" ] } }
    assert_equal "not_found", response.parsed_body.dig("error", "code")
  end

  test "keeps of the codes named only those that are alike, and the answer and its history say which" do
    twin = acting_as(:owner) { Opportunities::Opportunity.add(**ADD) }
    over = acting_as(:owner) { Opportunities::Opportunity.add(**ADD, area: "producao", status: "descartada", reason: "já foi tentado") }
    apart = opportunities_opportunities(:encomendas)

    as_token("agente") { post_json "/opportunities/add", { **LIKE, **PROV, not_duplicate_of: [ apart.code, over.code, twin.code ] } }
    assert_response :success
    made = Opportunities::Opportunity.find_by!(title: LIKE[:title])
    assert_equal [ twin.code, over.code ], made.events.sole.particulars["not_duplicate_of"]
    assert_equal [ twin.code, over.code ], response.parsed_body.dig("data", "not_duplicate_of")

    sign_in
    get "/portfolio/#{made.code}"
    assert_select "[data-history-entry=added]", text: /Ideia · outra ideia que não #{twin.code}, #{over.code}/

    as_token("agente") { post_json "/opportunities/add", { title: "Totem na calçada", area: "producao", **PROV, not_duplicate_of: [ twin.code ] } }
    assert_equal [], response.parsed_body.dig("data", "not_duplicate_of"), "nothing was judged, since none was alike"
    assert_not Opportunities::Opportunity.find_by!(title: "Totem na calçada").events.sole.particulars.key?("not_duplicate_of")
  end

  test "refuses the very same title, even one of no telling word" do
    [ "1:1", "Ver com o time", "Меню", "🍞🥐" ].each do |title|
      as_token("agente") { post_json "/opportunities/add", { title:, area: "producao", **PROV } }
      assert_response :success, title
      as_token("agente") { post_json "/opportunities/add", { title: " #{title.downcase} ", area: "atendimento", **PROV } }
      assert_equal "duplicate_suspected", response.parsed_body.dig("error", "code"), title
    end
  end

  test "compares with every stage but entregue and descartada, one that waits included, and judges none already over" do
    twin = acting_as(:owner) { Opportunities::Opportunity.add(**ADD) }

    { "em-espera" => :conflict, "priorizada" => :conflict, "descartada" => :success, "entregue" => :success }.each_with_index do |(status, answer), index|
      acting_as(:owner) { twin.change_status(status, reason: "depois do Natal") }
      as_token("agente") { post_json "/opportunities/add", { title: "Encomendas #{index} pelo site", area: "producao", **PROV } }

      assert_response answer, status
      acting_as(:owner) { Opportunities::Opportunity.where.not(id: twin.id).where("title LIKE ?", "Encomendas % pelo site").each { it.change_status("descartada", reason: "teste") } }
    end

    acting_as(:owner) { twin.change_status("ideia") }
    sign_in
    post "/opportunities/add.json", params: { **LIKE, status: "descartada", reason: "já foi tentado" }.to_json, headers: json_headers
    assert_response :success, "one recorded as already over repeats no open one"
  end

  test "asks the owner on his form, in his words, and goes on with the box ticked" do
    twin = acting_as(:owner) { Opportunities::Opportunity.add(**ADD) }
    sign_in

    get "/opportunities/add"
    assert_select "[data-form-judgement]", { count: 0 }, "nothing to judge before a refusal"

    post "/opportunities/add", params: LIKE.merge(problem: "os bolos saem trocados"), headers: PAGE
    assert_response :unprocessable_content
    assert_select "dialog#form-dialog [data-form-error]", text: /\AJá há uma ideia parecida, e nada foi gravado: #{twin.code} · #{twin.title}\. /
    assert_select "dialog#form-dialog [data-form-error]", { text: /not_duplicate_of|opportunities\.|duplicate/, count: 0 }, "no param and no command in the owner's words"
    assert_select "[data-form-judgement] input[type=checkbox][name=not_duplicate_of][value='#{twin.code}']:not([checked])[aria-invalid=true][aria-describedby=form-refusal]"
    assert_select "[data-form-judgement]", text: "É outra ideia: registrar mesmo assim"
    assert_select "[data-form-error] a", 1, "the one alike, and not the page under the form"
    assert_select "[data-form-error] a[href='/portfolio/#{twin.code}'][target=_blank]", text: "Ver #{twin.code} em outra aba"
    assert_select "[data-field=problem] textarea", text: "os bolos saem trocados"
    assert_no_broken_text

    # Another refusal keeps what he judged.
    post "/opportunities/add", params: LIKE.merge(title: "", not_duplicate_of: twin.code), headers: PAGE
    assert_select "[data-form-judgement] input[value='#{twin.code}'][checked]:not([aria-invalid])"

    # A new one he was not asked about asks again, with both.
    other = acting_as(:owner) { Opportunities::Opportunity.add(**LIKE) }
    post "/opportunities/add", params: LIKE.merge(not_duplicate_of: twin.code), headers: PAGE
    assert_select "[data-form-judgement] input[value='#{twin.code},#{other.code}']:not([checked])"

    assert_difference -> { Opportunities::Opportunity.count }, 1 do
      post "/opportunities/add", params: LIKE.merge(not_duplicate_of: "#{twin.code},#{other.code}"), headers: PAGE
    end
    made = Opportunities::Opportunity.order(:id).last
    assert_redirected_to "/portfolio/#{made.code}"
    assert_equal [ twin.code, other.code ], made.events.sole.particulars["not_duplicate_of"]
  end

  test "escapes the title of the one it found" do
    acting_as(:owner) { Opportunities::Opportunity.add(title: "Encomendas <script>alert(1)</script> pelo site", area: "atendimento") }
    sign_in
    post "/opportunities/add", params: { title: "Encomendas <script>alert(1)</script> pelo site", area: "producao" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog script", count: 0
    assert_select "[data-form-error]", text: /<script>alert\(1\)<\/script>/
  end

  test "lets an unattended run and a relay record an opportunity, each with what the presence asks" do
    as_token("auto-sync") { post_json "/opportunities/add", { title: "Fila do balcão no app", area: "atendimento", **PROV } }
    assert_response :success
    assert_equal "unattended", Opportunities::Opportunity.find_by!(title: "Fila do balcão no app").events.sole.presence

    as_token("agente-relay") { post_json "/opportunities/add", ADD.merge(PROV).merge(quote: "pode registrar") }
    assert_response :success
    assert_equal [ "extension", "agent", "pode registrar" ], Opportunities::Opportunity.find_by!(title: "Encomendas pelo site").events.sole.values_at(:actor_kind, :presence, :quote)
  end

  test "edits with only what changed, as any presence may, and says nothing changed when nothing did" do
    opportunity = opportunities_opportunities(:encomendas)

    as_token("agente") { patch_json "/opportunities/update", { code: "opp-0091", hours_saved: 12.5, **PROV } }
    assert_response :success
    assert_equal [ 12.5, %w[ hours_saved ], 1 ], [ opportunity.reload.hours_saved, response.parsed_body["data"]["changed"], opportunity.events.count ]

    as_token("agente") { patch_json "/opportunities/update", { code: "OPP-0091", hours_saved: 12.5, **PROV } }
    assert_equal [], response.parsed_body["data"]["changed"], "an edit that changes nothing records nothing"

    as_token("agente") { patch_json "/opportunities/update", { code: "OPP-9999", problem: "ninguém" } }
    assert_response :not_found
  end

  test "keeps the owner's words a relay brings to a revision and to a rename" do
    opportunity = opportunities_opportunities(:encomendas)

    as_token("agente-relay") { patch_json "/opportunities/update", { code: opportunity.code, problem: "pedidos por mensagem também", quote: "pode mudar o problema", **PROV } }
    assert_response :success
    assert_equal [ "agent", "pode mudar o problema" ], opportunity.events.sole.values_at(:presence, :quote)
    assert_equal({ "problem" => "pedidos por mensagem também" }, opportunity.reload.events.order(:id).last.particulars["after"].slice("problem"))
    assert_equal "cli", opportunity.events.sole.particulars["via"], "the relayed revision keeps how his words came in"

    as_token("agente-relay") { patch_json "/opportunities/rename", { code: opportunity.code, title: "Encomendas de Natal pelo site", quote: "pode renomear" } }
    assert_response :success
    event = opportunity.events.order(:id).last
    assert_equal [ "agent", "pode renomear" ], event.values_at(:presence, :quote)
    assert_equal "Encomendas de Natal pelo site", opportunity.reload.title
  end

  test "moves an opportunity: the model asks the laterals' reason for whoever calls, and every move is the owner's" do
    opportunity = opportunities_opportunities(:encomendas)

    as_token("agente") { post_json "/opportunities/status", { code: opportunity.code, status: "priorizada" } }
    assert_equal "gate_required", response.parsed_body.dig("error", "code"), "a non-ideia move is the owner's, per target"

    as_token("auto-sync") { post_json "/opportunities/status", { code: opportunity.code, status: "descartada", reason: "repetida" } }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

    as_token("agente") { post_json "/opportunities/status", { code: opportunity.code, status: "ideia", **PROV } }
    assert_equal "gate_required", response.parsed_body.dig("error", "code"), "back to ideia too (D-11)"
    assert_equal "triagem", opportunity.reload.status

    sign_in
    post "/opportunities/status.json", params: { code: opportunity.code, status: "ideia" }.to_json, headers: json_headers
    assert_equal "ideia", opportunity.reload.status

    post "/opportunities/status.json", params: { code: opportunity.code, status: "em-espera" }.to_json, headers: json_headers
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_equal "reason", response.parsed_body.dig("error", "field")
    assert_match(/o estágio 'Em espera' pede o motivo/, response.parsed_body.dig("error", "message"),
      "the stage as the owner reads it, never the enum key (pitfall 9)")
    assert_equal "ideia", opportunity.reload.status

    post "/opportunities/status.json", params: { code: opportunity.code, status: "em-espera", reason: "\u00a0" }.to_json, headers: json_headers
    assert_response :unprocessable_content, "a unicode blank is no reason"
    assert_equal "reason", response.parsed_body.dig("error", "field")
    assert_equal "ideia", opportunity.reload.status

    post "/opportunities/status.json", params: { code: opportunity.code, status: "em-espera", reason: "depois do Natal" }.to_json, headers: json_headers
    assert_response :success
    assert_equal "em-espera", opportunity.reload.status
    assert_equal({ "before" => "ideia", "after" => "em-espera", "reason" => "depois do Natal", "voice" => "owner" }, opportunity.events.order(:id).last.particulars)
  end

  # The Done-when: `em-andamento` only by promotion, refused by the model on the server, not just hidden on the client.
  test "refuses em-andamento on the server for every voice, and lets a promoted one come back to it" do
    opportunity = opportunities_opportunities(:encomendas)

    sign_in
    post "/opportunities/status.json", params: { code: opportunity.code, status: "em-andamento" }.to_json, headers: json_headers
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_equal "status", response.parsed_body.dig("error", "field")
    assert_match(/promo/, response.parsed_body.dig("error", "message"))
    assert_equal "triagem", opportunity.reload.status

    as_token("agente-relay") { post_json "/opportunities/status", { code: opportunity.code, status: "em-andamento", quote: "pode mover" } }
    assert_equal "validation", response.parsed_body.dig("error", "code")

    acting_as(:owner) { opportunity.promote(goal: "GOAL-91") }
    sign_in
    post "/opportunities/status.json", params: { code: opportunity.code, status: "piloto" }.to_json, headers: json_headers
    assert_response :success
    post "/opportunities/status.json", params: { code: opportunity.code, status: "em-andamento" }.to_json, headers: json_headers
    assert_response :success
    assert_equal "em-andamento", opportunity.reload.status
  end

  test "gives the ICE: an agent's rating is a suggestion, the owner's and the relay's are confirmed, and no request carries a score" do
    opportunity = opportunities_opportunities(:encomendas)

    as_token("agente") { post_json "/opportunities/score", { code: opportunity.code, impact: 4, confidence: 2, ease: 3, reason: "três pedidos perdidos", **PROV } }
    assert_response :success
    assert_equal [ 24, true, "três pedidos perdidos" ], [ opportunity.reload.score, opportunity.ice_suggested, opportunity.ice_reason ]

    as_token("auto-sync") { post_json "/opportunities/score", { code: opportunity.code, impact: 3, confidence: 2, ease: 3, **PROV } }
    assert opportunity.ice_suggested

    as_token("agente-relay") { post_json "/opportunities/score", { code: opportunity.code, impact: 5, confidence: 3, ease: 3, quote: "pode dar o ICE" } }
    assert_response :success
    assert_equal [ 45, false, nil ], [ opportunity.reload.score, opportunity.ice_suggested, opportunity.ice_reason ]

    sign_in
    post "/opportunities/score.json", params: { code: opportunity.code, score: 60 }.to_json, headers: json_headers
    assert_response :bad_request
    assert_equal "usage", response.parsed_body.dig("error", "code")
    assert_equal "score", response.parsed_body.dig("error", "field")

    post "/opportunities/score.json", params: { code: opportunity.code, impact: 4, confidence: 3, ease: 3, confirm: true }.to_json, headers: json_headers
    assert_equal "validation", response.parsed_body.dig("error", "code"), "confirm takes no axes"

    post "/opportunities/score.json", params: { code: opportunity.code }.to_json, headers: json_headers
    assert_equal "validation", response.parsed_body.dig("error", "code"), "the three axes, or confirm"

    post "/opportunities/score.json", params: { code: opportunity.code, impact: 9, confidence: 3, ease: 3 }.to_json, headers: json_headers
    assert_equal "usage", response.parsed_body.dig("error", "code"), "each axis is 1 to 5"

    as_token("agente") { post_json "/opportunities/score", { code: opportunity.code, impact: 0, confidence: 3, ease: 3, **PROV } }
    assert_equal "usage", response.parsed_body.dig("error", "code")
  end

  test "confirms a suggested ICE as the owner's voice only, and keeps the axes it confirms" do
    opportunity = opportunities_opportunities(:levain_automatico)

    as_token("agente") { post_json "/opportunities/score", { code: opportunity.code, confirm: true } }
    assert_equal "gate_required", response.parsed_body.dig("error", "code")
    assert opportunity.ice_suggested

    sign_in
    post "/opportunities/score.json", params: { code: opportunity.code, confirm: true }.to_json, headers: json_headers
    assert_response :success
    assert_equal [ 60, false, nil ], [ opportunity.reload.score, opportunity.ice_suggested, opportunity.ice_reason ]

    post "/opportunities/score.json", params: { code: opportunity.code, confirm: true }.to_json, headers: json_headers
    assert_equal "validation", response.parsed_body.dig("error", "code"), "nothing suggested, nothing to confirm"
  end

  test "adds evidence, whose source is required and whose record takes no undo" do
    opportunity = opportunities_opportunities(:encomendas)

    as_token("agente") { post_json "/opportunities/evidence", { **PROV, code: opportunity.code, source: "SRC-0002" } }
    assert_response :success
    assert_equal({ "code" => opportunity.code, "evidence" => "SRC-0002", "count" => 1 }, response.parsed_body["data"])
    assert_equal [ "extension", "observado", "SRC-0002" ], opportunity.events.sole.values_at(:actor_kind, :prov, :source),
      "the cited source is the provenance's too"

    as_token("agente") { post_json "/opportunities/evidence", { **PROV, code: opportunity.code, source: " " } }
    assert_equal "validation", response.parsed_body.dig("error", "code")

    event = opportunity.events.find_by(action: "opportunity_evidenced")
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { event.undo } }
  end

  test "promotes behind the structural gate: the owner's voice or a relay's, with the reason, and nobody else" do
    opportunity = opportunities_opportunities(:encomendas)

    as_token("agente") { post_json "/opportunities/promote", { code: opportunity.code, level: "goal" } }
    assert_equal "gate_required", response.parsed_body.dig("error", "code")

    as_token("auto-sync") { post_json "/opportunities/promote", { code: opportunity.code, level: "goal", reason: "de madrugada" } }
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

    sign_in
    post "/opportunities/promote.json", params: { code: opportunity.code, level: "goal" }.to_json, headers: json_headers
    assert_equal "gate_required", response.parsed_body.dig("error", "code"), "the owner's JSON face takes no approval without a relay's words"

    as_token("agente-relay") { post_json "/opportunities/promote", { code: opportunity.code, goal: "GOAL-91", reason: "vale um projeto", quote: "ok" } }
    assert_response :success
    assert_equal [ "em-andamento", "project" ], [ opportunity.reload.status, opportunity.promoted_level ]
    assert_equal [ "agent", "cli", "ok", "opportunities.promote" ], Approval.last.values_at(:presence, :via, :quote, :command)
    added = Event.find_by(action: "project_added")
    assert_equal [ "extension", "opportunities" ], added.values_at(:actor_kind, :actor_name)
    assert_equal [ "agent", "ok" ], [ PlanChange.find_by(node_code: added.code).approval_presence, Approval.last.quote ]
    assert_equal "agent", Event.find_by(action: "opportunity_promoted").presence
    assert_match(/já foi promovida/, promote_again(opportunity))
  end

  test "refuses a promotion whose target the plan does not have, and one already promoted, before the gate is asked" do
    opportunity = opportunities_opportunities(:encomendas)

    # The model refuses the target before anything is written, for the voices the gate admits (a relay; the owner's
    # no-ticket JSON face meets the gate first, as every gated command's does).
    as_token("agente-relay") { post_json "/opportunities/promote", { code: opportunity.code, level: "project", goal: "GOAL-404", reason: "nada", quote: "ok" } }
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_empty PlanChange.all
    assert_empty Approval.all

    acting_as(:owner) { opportunity.promote(goal: "GOAL-91") }
    as_token("agente-relay") { post_json "/opportunities/promote", { code: opportunity.code, level: "goal", reason: "de novo", quote: "ok" } }
    assert_response :unprocessable_content
    assert_match(/já foi promovida/, response.parsed_body.dig("error", "message"))
    assert_equal 1, PlanChange.count
  end

  test "refuses the commands on every face while the extension is off" do
    acting_as(:owner) { extensions(:opportunities).turn_off }
    sign_in

    get "/opportunities/add"
    assert_response :not_found
    post "/opportunities/status", params: { code: "OPP-0091", status: "ideia" }, headers: PAGE
    assert_response :not_found

    as_token("agente") { post_json "/opportunities/add", ADD.merge(PROV) }
    assert_response :not_found
    assert_empty Brain::Commands::Catalog.entries.select { it.owner == "opportunities" }
  end

  # -- the owner's page ----------------------------------------------------------------------------------------------------

  test "gives the board's tab Nova oportunidade (n) and its cards Mover and Editar, and the page its writes" do
    sign_in
    get "/portfolio?aba=oportunidades"
    assert_select "header a[href='/opportunities/add'][aria-keyshortcuts='n'][data-command='opportunity-new']", text: "Nova oportunidade"
    assert_select "[data-opportunity] [data-command='opportunity-card-move']", text: "Mover"
    assert_select "[data-opportunity] [data-command='opportunity-card-edit']", text: "Editar"

    get "/portfolio/OPP-0091"
    assert_select "header a[href='/opportunities/update?code=OPP-0091'][aria-keyshortcuts='e'][data-command='opportunity-edit']", text: "Editar"
    assert_select "header a[href='/opportunities/rename?code=OPP-0091'][aria-keyshortcuts='r'][data-command='opportunity-rename']", text: "Renomear"
    assert_select "header a[href='/opportunities/promote?code=OPP-0091'][aria-keyshortcuts='p'][data-command='opportunity-promote']", text: "Promover"
    assert_select "[data-ice-block] [data-command='opportunity-ice-axes'][aria-keyshortcuts='i']"
    assert_select "[data-ice-block] [data-command='opportunity-ice-confirm']", { count: 0 }, "nothing suggested, nothing to confirm"
    assert_select "[data-evidence] [data-command='opportunity-evidence'][aria-keyshortcuts='f']"
  end

  test "draws Nova oportunidade's form over the board, from the command's declaration, and offers no score field anywhere" do
    sign_in
    get "/opportunities/add"

    assert_response :success
    assert_select "h1", text: "Portfólio"
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.add']" do
      assert_select "h2", text: "Nova oportunidade"
      assert_select "form[action='/opportunities/add'][method=post] button[type=submit][data-command='form-submit']", text: /Registrar oportunidade/
    end
    assert_equal %w[ title area kind problem suggestion gain hours_saved goal people process ], css_select("[data-field]").map { it["data-field"] }
    assert_select "[data-field=title] label", text: /Título/
    assert_select "[data-field=area] [data-controller~=combobox], [data-field=area] [data-combobox]"
    assert_select "[data-field=kind] select option", count: 3
    assert_select "[data-field=status], [data-field=reason], [data-field=prov], [data-field=source]", { count: 0 }, "no provenance, and the mover is the status command's"
    css_select("[data-field] select option").each { assert_no_match(/ICE|score/i, it.text) }
    assert_no_broken_text
  end

  test "puts Nova oportunidade back with what was typed when the server refuses the save, the refusal beside its field" do
    sign_in
    post "/opportunities/add", params: { title: "Primeira\u2028segunda", area: "atendimento" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.add'] [data-field=title] [data-field-error], dialog#form-dialog[data-form-dialog='opportunities.add'] [data-form-error]", text: /título: use uma linha só/
    assert_no_broken_text
    assert_equal 2, Opportunities::Opportunity.count, "a refused save records nothing"
  end

  test "opens the edit form over the board with the record's values, and saves with only what changed" do
    sign_in
    get "/opportunities/update", params: { code: "OPP-0091" }

    assert_response :success
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.update']" do
      assert_select "h2", text: "Editar OPP-0091"
      assert_select "textarea[name='problem']"
      assert_select "input[name='title'], textarea[name='title']", { count: 0 }, "the title is rename's, never a field of the edit"
    end

    patch "/opportunities/update", params: { code: "OPP-0091", hours_saved: "8", problem: "pedidos por mensagem também" }, headers: PAGE
    assert_redirected_to "/portfolio/OPP-0091"
    opportunity = opportunities_opportunities(:encomendas)
    assert_equal [ 8.0, "pedidos por mensagem também" ], [ opportunity.reload.hours_saved, opportunity.problem ]
    follow_redirect!
    assert_select "#toasts .alert", text: /OPP-0091 atualizada/
    assert_select "#toasts form[action*='/desfazer']"
  end

  test "renames from its own form, records nothing for the same title, and says so" do
    sign_in
    patch "/opportunities/rename", params: { code: "OPP-0091", title: "Encomendas de Natal pelo site" }, headers: PAGE
    assert_redirected_to "/portfolio/OPP-0091"
    assert_equal "Encomendas de Natal pelo site", opportunities_opportunities(:encomendas).reload.title
    follow_redirect!
    assert_select "#toasts .alert", text: /OPP-0091 renomeada/

    patch "/opportunities/rename", params: { code: "OPP-0091", title: "Encomendas de Natal pelo site" }, headers: PAGE
    follow_redirect!
    assert_select "#toasts .alert", text: /Nada mudou em OPP-0091/
    assert_select "#toasts form[action*='/desfazer']", count: 0
  end

  test "opens the mover's form over the board without em-andamento for an unpromoted record, with the rule in its hint, and with it once promoted" do
    sign_in
    get "/opportunities/status", params: { code: "OPP-0091" }

    assert_response :success
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.status']" do
      assert_select "h2", text: "Mover OPP-0091"
      assert_select "[data-field=status] select option", count: 8
      assert_select "[data-field=status] select option[value='em-andamento']", count: 0
      assert_select "[data-field=status] p, [data-field=status] .hint", text: /Em andamento só pela promoção/
    end
    assert_no_broken_text

    acting_as(:owner) { opportunities_opportunities(:encomendas).promote(goal: "GOAL-91") }
    get "/opportunities/status", params: { code: "OPP-0091" }
    assert_select "[data-field=status] select option[value='em-andamento']"
  end

  test "moves from the form to a lateral only with the reason, which comes back beside its field" do
    sign_in
    post "/opportunities/status", params: { code: "OPP-0091", status: "em-espera" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.status']" do
      assert_select "[data-field=reason] [data-field-error], [data-form-error]", text: /o estágio 'Em espera' pede o motivo/
    end
    assert_equal "triagem", opportunities_opportunities(:encomendas).reload.status
    assert_no_broken_text

    post "/opportunities/status", params: { code: "OPP-0091", status: "em-espera", reason: "depois do Natal" }, headers: PAGE
    assert_redirected_to "/portfolio/OPP-0091"
    assert_equal "em-espera", opportunities_opportunities(:encomendas).reload.status
    follow_redirect!
    assert_select "#toasts .alert", text: /OPP-0091 movida de estágio/
    assert_select "#toasts form[action*='/desfazer']"

    # The move back is its Desfazer; the redo (the undo's undo) takes it to the lateral again.
    undo_from_toast
    assert_equal "triagem", opportunities_opportunities(:encomendas).reload.status
  end

  test "answers a post to em-andamento from a stale page with the form back and the model's refusal, whatever the mover showed" do
    sign_in
    post "/opportunities/status", params: { code: "OPP-0091", status: "em-andamento" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.status']" do
      assert_select "h2", text: "Mover OPP-0091"
      assert_select "button[type=submit]", text: /Mover/
      assert_select "[data-form-error], [data-field-error]", text: /só fica em andamento pela promoção/
    end
    assert_no_broken_text
    assert_equal "triagem", opportunities_opportunities(:encomendas).reload.status
  end

  test "confirms a suggested ICE from the ICE block with c, and the toast offers no Desfazer for the evidence it adds" do
    sign_in
    opportunity = opportunities_opportunities(:levain_automatico)
    get "/portfolio/OPP-0092"
    assert_select "[data-ice-block='suggested']"
    assert_select "[data-ice-suggested] [data-command='opportunity-ice-confirm'][aria-keyshortcuts='c']", text: "Confirmar"

    post "/opportunities/score", params: { code: "OPP-0092", confirm: "true" }, headers: { "Referer" => "http://127.0.0.1/portfolio/OPP-0092" }
    assert_redirected_to "/portfolio/OPP-0092"
    assert_not opportunity.reload.ice_suggested
    follow_redirect!
    assert_select "#toasts .alert", text: /OPP-0092: ICE anotado/
    assert_select "#toasts form[action*='/desfazer']"
    undo_from_toast
    assert opportunity.reload.ice_suggested, "the undo of the confirm brings the suggestion back"
  end

  test "gives the three axes against the rubric from the ICE block's Dar notas, and an owner's rating stands confirmed" do
    sign_in
    get "/opportunities/score", params: { code: "OPP-0091" }

    assert_response :success
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.score']" do
      assert_select "h2", text: "Notas do ICE de OPP-0091"
      assert_select "[data-field=impact] select option[value='5']"
      assert_select "[data-field=impact] select option", { count: 5 }, "5 to 1, the rubric's words"
      assert_select "[data-field=score], input[name='score']", { count: 0 }, "the score is the model's, never a field"
    end
    assert_no_broken_text

    post "/opportunities/score", params: { code: "OPP-0091", impact: "4", confidence: "3", ease: "4" }, headers: PAGE
    assert_redirected_to "/portfolio/OPP-0091"
    opportunity = opportunities_opportunities(:encomendas)
    assert_equal [ 4, 3, 4, 48, false ], [ opportunity.reload.impact, opportunity.confidence, opportunity.ease, opportunity.score, opportunity.ice_suggested ]
    follow_redirect!
    assert_select "#toasts .alert", text: /OPP-0091: ICE anotado/
  end

  test "asks the axes again when a rating is refused, with the rubric's words beside the axis" do
    sign_in
    post "/opportunities/score", params: { code: "OPP-0091", impact: "", confidence: "", ease: "" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.score'] [data-form-error], dialog#form-dialog[data-form-dialog='opportunities.score'] [data-field=impact] [data-field-error]", text: /dê as três notas do ICE/
    assert_no_broken_text
    assert_nil opportunities_opportunities(:encomendas).reload.score

    post "/opportunities/score", params: { code: "OPP-0091", impact: "9", confidence: "3", ease: "3" }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "[data-form-error], [data-field=impact] [data-field-error]", text: /máximo 5|inteiro/
  end

  # A crafted form post carrying the computed `score` is refused by the same schema the agent's JSON face is judged
  # by (the ICE is the model's), and the form the refusal brings back has no score field (one guard, both faces).
  test "refuses a form post that carries a score, and no score field comes back on the page" do
    sign_in
    post "/opportunities/score", params: { code: "OPP-0091", score: "60" }, headers: PAGE

    assert_response :unprocessable_content
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.score']" do
      assert_select "[data-form-error], [data-field-error]", text: /score/
      assert_select "[data-field=score], input[name='score']", { count: 0 }, "the score is the model's, never a field"
    end
    assert_no_broken_text
    assert_nil opportunities_opportunities(:encomendas).reload.score
  end

  test "adds a source from the sheet's Reforçar com fonte, and the count shows on the page" do
    sign_in
    post "/opportunities/evidence", params: { code: "OPP-0091", source: "SRC-0002" }, headers: PAGE

    assert_redirected_to "/portfolio/OPP-0091"
    opportunity = opportunities_opportunities(:encomendas)
    assert_equal [ %w[ SRC-0002 ], 1 ], [ opportunity.evidence, opportunity.evidence_count ]
    follow_redirect!
    assert_select "#toasts .alert", text: /OPP-0091 reforçada/
    assert_select "#toasts form[action*='/desfazer']", { count: 0 }, "evidence only accumulates"
    assert_select "[data-evidence]", text: /vista 1 vez/
  end

  test "opens the promotion's form from Promover (p), and the structural gate's dialog shows what it creates and asks the reason" do
    sign_in
    get "/opportunities/promote", params: { code: "OPP-0091" }

    assert_response :success
    assert_select "dialog#form-dialog[data-form-dialog='opportunities.promote']" do
      assert_select "h2", text: "Promover OPP-0091 ao plano"
      assert_select "[data-field=level] select option", { count: 3 }
      assert_select "[data-field=goal] [data-controller~=combobox], [data-field=goal] [data-combobox]"
    end

    post "/opportunities/promote", params: { code: "OPP-0091", level: "project", goal: "GOAL-91", title: "Encomendas pelo site" }, headers: PAGE
    assert_response :unprocessable_content
    assert_equal "text/vnd.turbo-stream.html", response.media_type
    assert_match %r{<turbo-stream action="update" target="gate">}, response.body
    assert_match %r{<dialog id="gate-dialog"[^>]+data-gate="structural"[^>]+data-gate-command="opportunities\.promote"}, response.body
    assert_match(/Promover esta oportunidade ao plano/, Nokogiri::HTML(response.body).css("[data-gate-act]").text)
    assert gate_lines_shown.any?(/novo projeto sob GOAL-91: “Encomendas pelo site”/), "the dialog shows the diff the promotion makes"
    assert_match(/reason/, response.body)

    ticket = ticket_in
    assert_no_difference -> { Approval.count } do
      [ nil, "", "   ", "\u00a0", "\u0085", "\u2028" ].each do |blank|
        post "/opportunities/promote", params: { code: "OPP-0091", level: "project", goal: "GOAL-91", title: "Encomendas pelo site", reason: blank, gate: { ticket: } }, headers: PAGE
        assert_response :unprocessable_content, blank.inspect
        assert_match(/reason/, response.body, blank.inspect)
      end
    end
    assert_empty PlanChange.all

    assert_difference -> { Approval.count }, 1 do
      post "/opportunities/promote", params: { code: "OPP-0091", level: "project", goal: "GOAL-91", title: "Encomendas pelo site", reason: "vale um projeto", gate: { ticket: } }, headers: PAGE
    end
    assert_redirected_to "/portfolio/OPP-0091"
    opportunity = opportunities_opportunities(:encomendas)
    assert_equal [ "em-andamento", "project" ], [ opportunity.reload.status, opportunity.promoted_level ]
    assert_equal [ "owner", "ui", nil, "opportunities.promote" ], Approval.last.values_at(:presence, :via, :quote, :command)
    follow_redirect!
    assert_select "#toasts .alert", text: /OPP-0091 promovida ao plano/
    assert_select "#toasts form[action*='/desfazer']", { count: 0 }, "a promotion is irreversible: the node stays in the plan"

    # A replayed ticket writes nothing: the opportunity was promoted already, which the owner reads in place of the gate.
    assert_no_difference [ -> { Approval.count }, -> { PlanChange.count } ] do
      post "/opportunities/promote", params: { code: "OPP-0091", level: "project", goal: "GOAL-91", reason: "de novo", gate: { ticket: } }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_match(/já foi promovida/, response.body)
  end

  test "renders the structural gate's dialog on a page of its own for a submit that is not Turbo's" do
    sign_in
    post "/opportunities/promote", params: { code: "OPP-0091", level: "goal" },
      headers: { "Referer" => "http://127.0.0.1/portfolio/OPP-0091" }

    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=structural][data-gate-command='opportunities.promote']" do
      assert_select "a[data-dialog-target=dismiss][href=?]", "http://127.0.0.1/portfolio/OPP-0091"
    end
    assert_no_broken_text
  end

  test "reads each form's page in the same number of queries however many opportunities there are" do
    sign_in
    acting_as(:owner) { 5.times { |index| Opportunities::Opportunity.add(title: "Oportunidade #{index}", area: "producao") } }

    get "/opportunities/update", params: { code: "OPP-0091" }
    with_rows = queries_in { get "/opportunities/update", params: { code: "OPP-0091" } }
    acting_as(:owner) { Opportunities::Opportunity.where("title LIKE ?", "Oportunidade %").each { it.rename("Sem #{it.title}") } }
    get "/opportunities/update", params: { code: "OPP-0091" }
    without_rows = queries_in { get "/opportunities/update", params: { code: "OPP-0091" } }

    assert_equal without_rows, with_rows
  end

  private
    def promote_again(opportunity)
      as_token("agente-relay") { post_json "/opportunities/promote", { code: opportunity.code, level: "goal", reason: "de novo", quote: "ok" } }
      response.parsed_body.dig("error", "message")
    end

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
