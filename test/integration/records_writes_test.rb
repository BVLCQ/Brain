require "test_helper"

# The records' writes (P3-10, K-03; spec/02 §4, spec/03 §1): decisions added and superseded, wins revised, people edited,
# given aliases and merged, and the agents' narratives, each a command with its two faces, held to every presence:
# the owner, an agent relaying his words, an agent alone and an unattended run.
class RecordsWritesTest < ActionDispatch::IntegrationTest
  include GateLines

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze
  PROV = { prov: "observado", source: "SRC-0001" }.freeze
  # A Turbo form submit from a page of Brain's, as the owner's browser sends one.
  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/pessoas" }.freeze

  # -- decisions ----------------------------------------------------------------------------------------------------------

  test "adds a decision from the owner's form, decided by him when he names no one, and opens it" do
    sign_in
    get new_decision_path
    assert_select "dialog[data-form-dialog='decisions.add'] form[action=?]", decisions_path
    assert_select "input[name='decision[title]']"

    post decisions_path, params: { decision: { title: "Abrir aos domingos só até o meio-dia", rationale: "O movimento cai à tarde" } }

    decision = Decision.order(:id).last
    assert_redirected_to decision_path(decision)
    assert_equal [ [ "voce" ], "declarado", "painel" ], [ decision.decided_by.map(&:slug), decision.prov, decision.source ]
    follow_redirect!
    assert_select "[data-decision-detail='#{decision.code}']", text: /Abrir aos domingos/
  end

  test "puts the decision's form back with what the owner typed when it is refused" do
    sign_in
    post decisions_path, params: { decision: { title: "Fechar mais cedo", decided_by: [ "ninguem-demo" ] } }

    assert_response :unprocessable_content
    assert_select "dialog[data-form-dialog='decisions.add'] input[value='Fechar mais cedo']"
    assert_select "[data-form-error], .fieldset-label, [id$='_error']", text: /ninguem-demo/
    assert_no_broken_text
  end

  test "lets an agent add a decision naming who decided and its source, and refuses one that names no one" do
    as_token("agente") { post_json decisions_path, { title: "Comprar farinha da cooperativa", decided_by: [ "marina-demo" ], **PROV } }
    assert_response :created
    assert_equal [ [ "marina-demo" ], "agent", "SRC-0001" ], Decision.order(:id).last.then { [ it.decided_by.map(&:slug), it.events.sole.presence, it.source ] }

    as_token("agente") { post_json decisions_path, { title: "Sem quem decidiu", **PROV } }
    assert_response :unprocessable_content
    assert_equal "decided_by", response.parsed_body.dig("error", "field")

    as_token("auto-sync") { post_json decisions_path, { title: "Registrada à noite", decided_by: [ "eu" ], **PROV } }
    assert_response :created, "Brain 2 lets the night record decisions"
  end

  # P4-18: the day a decision was made, from every presence, each with the provenance it had before.
  test "records a decision on the day it was made, where Decisões and the timeline put it" do
    travel_to Time.utc(2026, 12, 14, 15)

    { "agente" => [ "agent", "observado", "SRC-0001" ], "agente-relay" => [ "agent", "declarado", "chat" ], "auto-sync" => [ "unattended", "observado", "SRC-0001" ] }.each do |who, recorded|
      said = who == "agente-relay" ? { quote: "registra a decisão" } : PROV
      as_token(who) { post_json decisions_path, { title: "Fornada extra, por #{who}", decided_by: [ "marina-demo" ], on: "01/12/2026", **said } }

      assert_response :created, response.body
      decision = Decision.order(:id).last
      assert_equal [ "2026-12-01", nil ], [ response.parsed_body.dig("data", "decision", "decided_on"), response.parsed_body["warnings"] ]
      assert_equal [ Date.new(2026, 12, 1), *recorded ], decision.events.sole.then { [ it.occurred_on, it.presence, it.prov, it.source ] }
    end

    rows = Decision::Log.new.rows
    assert_equal rows.map { [ it.date, it.id ] }.sort.reverse, rows.map { [ it.date, it.id ] }
    assert_not_equal Decision.order(:id).last.code, rows.first.id, "the newest record is not the newest decision"
    assert_equal [ Date.new(2026, 12, 1) ] * 3, Timeline.new.past.select { it.title.start_with?("Fornada extra") }.map(&:date)
  end

  test "reads the day of a decision as one that passed, tells the year taken, and refuses a day to come" do
    travel_to Time.utc(2026, 12, 14, 15)
    as_token("agente") { post_json decisions_path, { title: "Fechar na véspera do Natal", decided_by: [ "marina-demo" ], on: "24/12", **PROV } }
    assert_equal [ "2025-12-24", [ "on: «24/12», sem ano, foi lido como 24/12/2025. Se era de outro ano, mande de novo com o ano." ] ],
      [ response.parsed_body.dig("data", "decision", "decided_on"), response.parsed_body["warnings"] ]

    { "2026-12-15" => /ainda não chegou/, "amanhã" => /data não reconhecida/, "31/02" => /não existe no calendário/ }.each do |on, words|
      assert_no_difference -> { Decision.count } do
        as_token("agente") { post_json decisions_path, { title: "Fechar mais cedo", decided_by: [ "marina-demo" ], on:, **PROV } }
      end
      assert_equal [ "validation", "on" ], response.parsed_body["error"].values_at("code", "field"), on
      assert_match words, response.parsed_body.dig("error", "message")
    end
  end

  test "draws no day in Nova decisão, which has none in the picked design" do
    sign_in
    get new_decision_path

    assert_equal %w[ title decided_by project context rationale ], css_select("dialog [data-field]").map { it["data-field"] }
  end

  test "undoes a decision just added from its toast by retiring it" do
    sign_in
    post decisions_path, params: { decision: { title: "Testar o fermento novo" } }
    decision = Decision.order(:id).last

    post event_undo_path(decision.events.sole)
    assert_equal "substituida", decision.reload.status
  end

  test "supersedes a decision from the owner's page: the form, then the reason gate, with a new decision written there" do
    sign_in
    get new_decision_supersession_path("DEC-0903")
    assert_select "dialog[data-form-dialog='decisions.supersede'] form[action=?]", decision_supersession_path("DEC-0903")
    assert_select "textarea[name='supersession[reason]'], input[name='supersession[reason]']", count: 0, message: "the gate asks the reason, not the form"

    post decision_supersession_path("DEC-0903"), params: { supersession: { title: "Fechar às 13h na véspera de Natal" } }, headers: PAGE
    assert_response :unprocessable_content
    assert_match %r{data-gate="reason"}, response.body
    ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]

    post decision_supersession_path("DEC-0903"), params: { supersession: { title: "Fechar às 13h na véspera de Natal", reason: "a equipe pediu" }, gate: { ticket: } }, headers: PAGE

    old = decisions(:vespera_natal).reload
    successor = old.superseded_by
    assert_redirected_to decision_path(successor)
    assert_equal [ "Fechar às 13h na véspera de Natal", "a equipe pediu" ], [ successor.title, old.supersede_reason ]
    assert_equal "decision_superseded", Approval.last.approvable.action
  end

  test "supersedes by a decision already recorded, or retires one, and refuses both at once" do
    as_token("agente-relay") { post_json decision_supersession_path("DEC-0903"), { by: "DEC-0902", reason: "vale a do forno", quote: "ok" } }
    assert_response :success
    assert_equal decisions(:forno_misto), decisions(:vespera_natal).reload.superseded_by

    as_token("agente") { post_json decision_supersession_path("DEC-0902"), { reason: "a reforma acabou", **PROV } }
    assert_response :success
    assert_nil decisions(:forno_misto).reload.superseded_by
    assert decisions(:forno_misto).superseded?

    acting_as(:owner) { decisions(:forno_misto).reinstate(reason: "voltou") }
    as_token("agente") { post_json decision_supersession_path("DEC-0902"), { title: "x", by: "DEC-0901", reason: "as duas", **PROV } }
    assert_response :bad_request
  end

  test "sends an agent alone that writes the new decision here to decisions.add, then by" do
    as_token("agente") { post_json decision_supersession_path("DEC-0903"), { title: "Fechar às 13h", reason: "a equipe pediu", **PROV } }

    assert_response :unprocessable_content
    assert_equal "title", response.parsed_body.dig("error", "field")
    assert_match "decisions.add", response.parsed_body.dig("error", "message")
    assert_not decisions(:vespera_natal).reload.superseded?
  end

  # -- wins ---------------------------------------------------------------------------------------------------------------

  test "edits the win the address names: Editar on it, a form that sends only what changed, and an undo" do
    sign_in
    get win_path("WIN-0901")
    assert_select "article[data-win='WIN-0901'] a[href=?][aria-keyshortcuts=e]", edit_win_path("WIN-0901")

    get edit_win_path("WIN-0901")
    assert_select "dialog[data-form-dialog='deliveries.revise'] form[data-form-changed-only-value=true]"

    patch win_path("WIN-0901"), params: { win: { impact: "Virou o carro-chefe do café da manhã" } }
    assert_redirected_to win_path("WIN-0901")
    win = Win.find_by_code!("WIN-0901")
    assert_equal "Virou o carro-chefe do café da manhã", win.impact

    post event_undo_path(win.events.order(:id).last)
    assert_not_equal "Virou o carro-chefe do café da manhã", win.reload.impact
  end

  test "refuses a win's title cleared, and says nothing changed for an edit sent whole" do
    sign_in
    win = Win.find_by_code!("WIN-0901")

    patch win_path(win), params: { win: { title: " " } }
    assert_response :unprocessable_content
    assert_equal Win.find_by_code!("WIN-0901").title, win.title

    patch win_path(win), params: { win: { title: win.title } }
    follow_redirect!
    assert_match "Nada mudou em WIN-0901", response.body
  end

  # -- people -------------------------------------------------------------------------------------------------------------

  test "shows the person's writes on their card, and only Apelidos on the owner's" do
    sign_in
    get person_path("marina-demo")
    assert_select "[data-person-actions]" do
      assert_select "a[href=?][aria-keyshortcuts=e]", edit_person_path("marina-demo")
      assert_select "a[href=?][aria-keyshortcuts=a]", edit_person_aliases_path("marina-demo")
      assert_select "a[href=?][aria-keyshortcuts=u]", new_person_merge_path("marina-demo")
    end

    get person_path("voce")
    assert_select "[data-person-actions] a", count: 1
    assert_select "[data-person-actions] a[href=?]", edit_person_aliases_path("voce")
  end

  test "edits a person from the owner's form, sending only what changed, and sends the owner to his profile" do
    sign_in
    get edit_person_path("sonia-demo")
    assert_select "dialog[data-form-dialog='people.update'] input[name='person[name]'][value='Sônia-demo']"

    patch person_path("sonia-demo"), params: { person: { role: "contadora externa e consultora" } }
    assert_redirected_to person_path("sonia-demo")
    assert_equal [ "contadora externa e consultora", "Sônia-demo" ], people(:sonia_demo).reload.then { [ it.role, it.name ] }

    get edit_person_path("voce")
    assert_redirected_to settings_profile_path
    patch person_path("voce"), params: { person: { role: "padeiro" } }
    assert_response :unprocessable_content
    assert_equal "sócio-padeiro", people(:voce).reload.role
  end

  test "renames a person to a name another answers to with a warning, on both faces" do
    sign_in
    patch person_path("heitor-demo"), params: { person: { name: "Marina-demo" } }
    follow_redirect!
    assert_match "«Marina-demo» também é de marina-demo", response.body
    assert_equal "Marina-demo", people(:heitor_demo).reload.name

    as_token("agente") { patch_json person_path("sonia-demo"), { name: "Caio-demo", prov: "observado" } }
    assert_response :success
    assert_equal [ "«Caio-demo» também é de caio-demo: quem o citar precisa dizer de quem se trata." ], response.parsed_body["warnings"]

    as_token("agente") { patch_json person_path("sonia-demo"), { role: "contadora", prov: "observado" } }
    assert_nil response.parsed_body["warnings"], "only a new name is checked"
  end

  test "adds and removes aliases, folded, and warns of one another person answers to" do
    sign_in
    get edit_person_aliases_path("caio-demo")
    assert_select "dialog[data-form-dialog='people.alias'] input[name='aliases[add]']"

    patch person_aliases_path("caio-demo"), params: { aliases: { add: "Caio-demo Obras, Chef-demo" } }
    assert_redirected_to person_path("caio-demo")
    follow_redirect!
    assert_match "«Chef-demo» também é de marina-demo, heitor-demo", response.body
    assert_equal [ "Caio-demo Obras", "Chef-demo" ], people(:caio_demo).reload.aliases.map(&:name).sort

    patch person_aliases_path("caio-demo"), params: { aliases: { remove: "CHEF-DEMO" } }
    assert_equal [ "Caio-demo Obras" ], people(:caio_demo).reload.aliases.map(&:name)
  end

  test "answers an alias edit by the JSON face with its warnings, for every presence that may" do
    as_token("agente") { patch_json person_aliases_path("caio-demo"), { add: [ "Chef-demo" ], **PROV.slice(:prov) } }
    assert_response :success
    assert_equal [ "«Chef-demo» também é de marina-demo, heitor-demo: quem o citar precisa dizer de quem se trata." ], response.parsed_body["warnings"]

    as_token("auto-sync") { patch_json person_aliases_path("caio-demo"), { remove: [ "Chef-demo" ], prov: "observado" } }
    assert_response :success
    assert_empty people(:caio_demo).reload.aliases

    as_token("agente") { patch_json person_aliases_path("caio-demo"), { add: [ "x" * 201 ], prov: "observado" } }
    assert_response :unprocessable_content

    as_token("leitura") { patch_json person_aliases_path("caio-demo"), { add: [ "Leitura" ] } }
    assert_response :forbidden
  end

  test "edits a merged person's aliases on the person who absorbed them, as Editar does" do
    acting_as(:owner) { people(:caio_demo).merge(into: people(:heitor_demo)) }
    sign_in

    get edit_person_path("caio-demo")
    assert_redirected_to edit_person_path("heitor-demo")
    get edit_person_aliases_path("caio-demo")
    assert_redirected_to edit_person_aliases_path("heitor-demo")

    patch person_aliases_path("caio-demo"), params: { aliases: { add: "Caio-demo Obras" } }
    assert_response :unprocessable_content
    as_token("agente") { patch_json person_aliases_path("caio-demo"), { add: [ "Caio-demo Obras" ], prov: "observado" } }
    assert_response :unprocessable_content
    assert_match "foi unificada em heitor-demo", response.parsed_body.dig("error", "message")
    as_token("agente") { patch_json person_path("caio-demo"), { role: "empreiteiro", prov: "observado" } }
    assert_response :unprocessable_content
    assert_not_includes people(:heitor_demo).reload.aliases.map(&:name), "Caio-demo Obras"
  end

  test "lists the identities in doubt above Pessoas, each with the people a name points to" do
    sign_in
    get people_path

    assert_select "[data-in-doubt]" do
      assert_select "[data-doubt='Chef-demo'] a", 2
    end

    acting_as(:owner) { people(:heitor_demo).revise(aliases: []) }
    get people_path
    assert_select "[data-in-doubt]", 0
  end

  test "merges a person through the confirm gate, which shows what moves, then undoes it from the toast" do
    sign_in
    get new_person_merge_path("caio-demo")
    assert_select "dialog[data-form-dialog='people.merge'] form[action=?]", person_merge_path("caio-demo")

    post person_merge_path("caio-demo"), params: { merge: { into: "heitor-demo", why: "registrado duas vezes" } }, headers: PAGE
    assert_response :unprocessable_content
    assert_match %r{data-gate="confirm"}, response.body
    assert_includes gate_lines_shown, "Fica: “Heitor-demo” (heitor-demo)"
    assert_includes gate_lines_shown, "Viram apelidos: “Caio-demo”"
    assert_nil people(:caio_demo).reload.merged_into

    post person_merge_path("caio-demo"), params: { merge: { into: "heitor-demo", why: "registrado duas vezes" }, gate: { ticket: ticket_in } }, headers: PAGE
    assert_redirected_to person_path("heitor-demo")
    assert_equal people(:heitor_demo), people(:caio_demo).reload.merged_into
    assert_equal "person_merged", Approval.last.approvable.action

    get person_path("caio-demo")
    assert_redirected_to person_path("heitor-demo")

    post event_undo_path(people(:heitor_demo).events.sole)
    assert_nil people(:caio_demo).reload.merged_into
  end

  test "refuses, in the owner's words, to undo a merge whose survivor was merged away since" do
    acting_as(:owner) do
      people(:caio_demo).merge(into: people(:sonia_demo))
      people(:sonia_demo).reload.merge(into: people(:heitor_demo))
    end
    first = people(:sonia_demo).events.where(action: "person_merged").sole
    sign_in

    post event_undo_path(first), headers: PAGE
    assert_response :see_other
    assert_equal "Isto mudou depois: desfaça primeiro o que veio depois.", flash[:alert]
    assert_equal people(:sonia_demo), people(:caio_demo).reload.merged_into

    post event_undo_path(people(:heitor_demo).events.where(action: "person_merged").sole), headers: PAGE
    post event_undo_path(first), headers: PAGE
    assert_nil flash[:alert]
    assert_nil people(:caio_demo).reload.merged_into
  end

  test "refuses the merge's gate to an agent alone and an unattended run, and puts a refused merge back in its form" do
    as_token("agente") { post_json person_merge_path("caio-demo"), { into: "heitor-demo" } }
    assert_equal [ 403, "gate_required" ], [ response.status, response.parsed_body.dig("error", "code") ]

    as_token("auto-sync") { post_json person_merge_path("caio-demo"), { into: "heitor-demo" } }
    assert_equal [ 403, "forbidden_presence" ], [ response.status, response.parsed_body.dig("error", "code") ]

    sign_in
    post person_merge_path("caio-demo"), params: { merge: { into: "Chef-demo" } }, headers: PAGE
    assert_response :unprocessable_content
    assert_match "ambíguo", response.body
    assert_nil people(:caio_demo).reload.merged_into
  end

  # -- narratives ---------------------------------------------------------------------------------------------------------

  test "lets an agent write the brief, unattended too, with its provenance and no source, kept exactly as written" do
    body = "## Hoje\n- Conferir a farinha <script>x</script> fim"

    as_token("auto-sync") { post_json narratives_path, { kind: "brief", body:, prov: "observado" } }
    assert_response :created
    assert_equal body, Narrative.latest("brief").body

    as_token("agente") { post_json narratives_path, { kind: "brief", body: "   " } }
    assert_response :unprocessable_content
    as_token("agente") { post_json narratives_path, { kind: "diario", body: "x", prov: "observado" } }
    assert_response :bad_request
    turn_on "reports"
    as_token("agente") { post_json narratives_path, { kind: "week", body: "x" * (NarrativesController::BODY_LIMIT + 1), prov: "observado" } }
    assert_response :bad_request
    as_token("agente") { post_json narratives_path, { kind: "week", body: "x", date: "2026-02-30", prov: "observado" } }
    assert_response :bad_request
    as_token("agente") { post_json narratives_path, { kind: "week", body: "## Semana", date: "2026-12-11", prov: "observado" } }
    assert_equal [ "week", Date.new(2026, 12, 11) ], Narrative.order(:id).last.then { [ it.kind, it.written_on ] }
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

    def ticket_in
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1].tap { assert it, "the dialog carries a ticket" }
    end
end
