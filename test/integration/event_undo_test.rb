require "test_helper"

# Desfazer (E-11, D-07, P3-05) over requests: the command `events.undo` for every presence, the refusals in the owner's
# words, the toast that carries the request's events, and the drawer's entries.
class EventUndoTest < ActionDispatch::IntegrationTest
  include TestExtension, QueryCounting, McpCalls

  setup :let_agents_bring_all

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-leitura" => { client_id: "claude-code", scopes: %w[ read ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze
  QUOTE = "pode desfazer, sim"

  # The undo by the JSON face, as the caller the name says.
  def undo_as(token, event, body = {})
    Brain::BearerAuth.with_tokens(TOKENS) do
      post event_undo_path(event, format: :json), params: body.to_json,
        headers: { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" }
    end
  end

  test "undoes an event as the owner, by the JSON face, and answers what it recorded" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole

    post event_undo_path(parked, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }

    assert_response :success
    assert_equal true, response.parsed_body["ok"]
    assert_equal [ [ "task_unparked", parked.id ] ], response.parsed_body.dig("data", "undone").map { it.values_at("action", "undoes_event_id") }
    assert_equal "Desfeito: adiou TASK-0901.", response.parsed_body["summary"]
    assert_not tasks(:forno).reload.parked?
    assert_predicate parked, :undone?
  end

  # Before issue 391 an artifact came back as another record, and the entry of the first still offered a Desfazer that failed.
  test "offers no Desfazer on the entry of a record that is gone, and says so when an open page asks for it" do
    get dev_session_path
    artifact = acting_as(:owner) { Artifact.write(original: originals(:slack_forno), kind: "conector", title: "Conversa do forno") }
    written = artifact.events.sole
    get activity_path
    assert_select "form[action='#{event_undo_path(written)}']"
    artifact.delete

    get activity_path
    assert_select "main tbody tr", text: /Escreveu o resumo de um original/
    assert_select "form[action='#{event_undo_path(written)}']", count: 0

    post event_undo_path(written, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :unprocessable_content
    assert_equal "artifact_written: o registro que isto mudou não está mais no Brain; nada mudou", response.parsed_body.dig("error", "message")

    post event_undo_path(written)
    follow_redirect!
    assert_select "#toasts", text: /O registro que isto mudou não está mais no Brain. Nada mudou./
  end

  test "leads to the list when the page he pressed on was of the record that the undo took away, and stays on any other" do
    get dev_session_path
    win = acting_as(:owner) { Win.record(title: "Fila do balcão pela metade") }
    page = win_url(win)

    post event_undo_path(win.events.sole), headers: { "Referer" => page }
    assert_redirected_to wins_url
    follow_redirect!
    assert_select "#toasts", text: /Desfeito/

    parked = acting_as(:owner) { tasks(:forno).park && tasks(:forno).events.last }
    post event_undo_path(parked), headers: { "Referer" => task_url("TASK-0901") }
    assert_redirected_to task_url("TASK-0901")
  end

  test "lets an agent undo a fact with its provenance, and asks for it" do
    acting_as(:agent) { tasks(:forno).add_note("Pedir lenha.", prov: "observado", source: "SRC-0001") }
    noted = tasks(:forno).events.sole

    undo_as "agente", noted
    assert_response :unprocessable_content
    assert_match "proveniência", response.parsed_body.dig("error", "message")

    undo_as "agente", noted, { prov: "observado", source: "SRC-0001" }
    assert_response :success
    assert_equal [ "task_note_removed", "agent", "observado" ], Event.order(:id).last.values_at(:action, :presence, :prov)
  end

  test "keeps what only the owner may do behind the gate for an agent alone, and opens it to one relaying him" do
    acting_as(:agent) { tasks(:forno).close(evidence: evidences(:forno_conferido), prov: "doc", source: "SRC-0904") }
    closing = tasks(:forno).events.sole

    undo_as "agente", closing, { prov: "observado" }
    assert_response :forbidden
    assert_equal "gate_required", response.parsed_body.dig("error", "code")
    assert_not closing.undone?

    undo_as "agente-relay", closing, { quote: QUOTE, reason: "o card voltou" }
    assert_response :success
    assert_predicate closing, :undone?
    assert_equal [ "task_reopened", QUOTE, "o card voltou" ], Event.order(:id).last.then { [ it.action, it.quote, it.particulars["reason"] ] }
  end

  # #55: what the owner confirmed, taken away or brought back by an undo, is his on every face. What the call answers is
  # the refusal in his words, and nothing is written.
  CONFIRMED = {
    # The originals' inverses (his ruling, #70): what he did there, and what he undid.
    "his discard of an original" => [ -> { originals(:slack_forno) }, [ ->(it) { it.discard(reason: "ruído") } ] ],
    "his undo of a discard" => [ -> { originals(:slack_forno) }, [ ->(it) { it.discard(reason: "ruído") }, ->(it) { it.events.last.undo } ] ],
    "his copy of a file" => [ -> { acting_as(:owner) { Original.capture(io: StringIO.new("nota do dono"), filename: "nota.md", origin: "copiado") } }, [] ],
    "a copy he cancelled" => [ -> { acting_as(:owner) { Original.capture(io: StringIO.new("nota do dono"), filename: "nota.md", origin: "copiado") } }, [ ->(it) { it.events.last.undo } ] ],
    "his undo of an agent's capture" => [ -> { acting_as(:agent) { Original.capture(io: StringIO.new("trazido"), filename: "nota.md", prov: "doc", source: "SRC-0901") } }, [ ->(it) { it.events.last.undo } ] ],
    "his return of a processed original" => [ -> { originals(:reuniao_obra) }, [ ->(it) { it.return_to_inbox } ] ],
    "his mark of an original as processed" => [ -> { originals(:reuniao_obra) }, [ ->(it) { it.return_to_inbox }, ->(it) { it.process } ] ],
    "his kind for an original" => [ -> { originals(:slack_forno) }, [ ->(it) { it.reclassify(kind: "notes") } ] ],
    "his transcription" => [ -> { transcribable }, [ ->(it) { it.transcribe("bom dia") } ] ],
    "a transcription he took away" => [ -> { transcribable }, [ ->(it) { it.transcribe("bom dia") }, ->(it) { it.forget_transcription } ] ],
    "his confirmed ICE" => [ -> { opportunities_opportunities(:levain_automatico) }, [ ->(it) { it.confirm_ice } ] ],
    "his own rating" => [ -> { opportunities_opportunities(:encomendas) }, [ ->(it) { it.rate(impact: 4, confidence: 3, ease: 5) } ] ],
    "his undo of a confirmed ICE" => [ -> { opportunities_opportunities(:levain_automatico) }, [ ->(it) { it.confirm_ice }, ->(it) { it.events.last.undo } ] ],
    "his confirmed due" => [ -> { tasks(:orcamento_forno) }, [ ->(it) { it.confirm_due } ] ],
    "his undo of a confirmed due" => [ -> { tasks(:orcamento_forno) }, [ ->(it) { it.confirm_due }, ->(it) { it.events.last.undo } ] ],
    "his move of an opportunity" => [ -> { opportunities_opportunities(:encomendas) }, [ ->(it) { it.change_status("ideia") }, ->(it) { it.change_status("triagem") } ] ]
  }.freeze

  CONFIRMED.each do |name, (record, acts)|
    test "refuses the undo of #{name} from an agent alone and an unattended run, over JSON and over MCP, and takes it relayed" do
      record = instance_exec(&record)
      acts.each { |act| acting_as(:owner) { act.call(record.reload) } }
      event = record.events.order(:id).last
      before = [ record.reload.attributes, event.undo_state ]
      sourced = { prov: "observado", source: "SRC-0001" }
      words = "o que o dono fez só ele desfaz, e nada foi desfeito: #{event.code} (evento #{event.id})"
      codes = { "agente" => "gate_required", "auto-sync" => "forbidden_presence" }

      assert_no_difference -> { Event.where.not(eventable_type: "AccessToken").count } do
        codes.each do |token, code|
          undo_as token, event, sourced
          assert_response :forbidden
          assert_undo_refused response.parsed_body, code, words
        end

        { write: "gate_required", unattended: "forbidden_presence" }.each do |kind, code|
          body, failed = mcp_call("brain_events", { action: "undo", params: { event_id: event.id, **sourced } }, token: mcp_token(kind))
          assert failed
          assert_undo_refused body, code, words
        end
      end
      assert_equal before, [ record.reload.attributes, event.reload.undo_state ]

      undo_as "agente-relay", event, { quote: QUOTE }
      assert_response :success
      assert_predicate event, :undone?
      assert_equal [ event.id, QUOTE ], record.events.order(:id).last.values_at(:undoes_event_id, :quote)
    end
  end

  test "takes what an agent did with the owner's words for his, and an extension's act for its own" do
    original = originals(:slack_forno)
    acting_as(:relay) { original.discard(reason: "ruído") }

    undo_as "agente", original.events.sole, { prov: "observado", source: "SRC-0901" }

    assert_equal [ "gate_required", "descartado" ], [ response.parsed_body.dig("error", "code"), original.reload.status ]
    # An extension's event keeps the voice it was done in: the extension's own is never his; an older one, with no voice,
    # is read by the presence that drove it, so one of his presence is his (the safe side).
    assert_not Event.new(presence: "owner", actor_kind: "extension", particulars: { "voice" => "extension" }).by_owner?
    assert Event.new(presence: "owner", actor_kind: "extension", particulars: { "voice" => "owner" }).by_owner?
    assert Event.new(presence: "agent", actor_kind: "extension", particulars: { "voice" => "relay" }).by_owner?
    assert_not Event.new(presence: "owner", actor_kind: "extension", particulars: { "voice" => "agent" }).by_owner?
    assert Event.new(presence: "owner", actor_kind: "extension").by_owner?
    assert_not Event.new(presence: "agent", actor_kind: "extension").by_owner?
    # Only the import tells whose act it was in Brain 2; written by anyone else, a `v2` says nothing, and an extension's
    # event of his presence is his by that presence alone.
    assert Event.new(presence: "owner", actor_kind: "import", particulars: { "v2" => { "by" => "owner" } }).by_owner?
    assert_not Event.new(presence: "owner", actor_kind: "import", particulars: { "v2" => { "by" => "agent" } }).by_owner?
    assert Event.new(presence: "owner", actor_kind: "extension", particulars: { "v2" => { "by" => "owner" } }).by_owner?
    assert_not Event.new(presence: "agent", actor_kind: "agent", particulars: { "v2" => { "by" => "owner" } }).by_owner?
    assert Event.new(presence: "owner", actor_kind: "owner", particulars: { "v2" => { "by" => "agent" } }).by_owner?
    assert_not Event.new(presence: "agent", actor_kind: "agent").by_owner?
  end

  test "lets an agent alone and an unattended run undo their own work on an original, and bring it back" do
    sourced = { prov: "observado", source: "SRC-0901" }

    { agent: "agente", unattended: "auto-sync" }.each do |who, token|
      original = acting_as(who) { Original.capture(io: StringIO.new("trazido por #{who}"), filename: "nota.md", **sourced) }

      %w[ descartado inbox ].each do |status|
        undo_as token, original.events.order(:id).last, sourced
        assert_response :success
        assert_equal status, original.reload.status
      end
    end
  end

  test "lets an agent alone undo its own suggested ICE and its own suggested due" do
    sourced = { prov: "observado", source: "SRC-0001" }
    opportunity, task = opportunities_opportunities(:encomendas), tasks(:orcamento_forno)
    acting_as(:agent) { opportunity.rate(impact: 4, confidence: 2, ease: 3, reason: "três pedidos perdidos", **sourced) }
    acting_as(:agent) { task.suggest_due("2026-12-19", reason: "o caio-demo adiou", **sourced) }

    [ opportunity, task ].each do |record|
      undo_as "agente", record.events.sole, sourced
      assert_response :success
    end
    assert_equal [ nil, Date.new(2026, 12, 16), true ], [ opportunity.reload.score, task.reload.due_on, task.due_suggested ]
  end

  test "refuses a token that only reads, and an unattended run's undo of what the owner must be present for" do
    acting_as(:owner) { tasks(:forno).close(how: "feito", outcome: "forno a 250 °C") }
    closing = tasks(:forno).events.sole

    undo_as "agente-leitura", closing
    assert_response :forbidden
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

    undo_as "auto-sync", closing, { prov: "observado" }
    assert_response :forbidden
    assert_not closing.undone?
  end

  test "refuses what was undone, what the record changed after and what never undoes, each with its reason" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).edit(title: "Conferir o forno a gás") }
    edit = tasks(:forno).events.order(:id).last
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.order(:id).last
    token = acting_as(:owner) { AccessToken.issue(name: "Codex", scopes: %w[ read ]) }
    acting_as(:owner) { token.revoke }
    revoked = token.events.order(:id).last

    { edit => [ "task_updated: o registro mudou depois disso; desfazer escreveria por cima da mudança mais nova" ],
      revoked => [ "access_token_revoked: não se desfaz — um token revogado continua revogado: o agente recebe um novo" ] }.each do |event, (message)|
      post event_undo_path(event, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
      assert_response :unprocessable_content
      assert_equal [ "validation", message ], response.parsed_body["error"].values_at("code", "message")
    end

    post event_undo_path(parked, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
    post event_undo_path(parked, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :unprocessable_content
    assert_equal "task_parked: já foi desfeito", response.parsed_body.dig("error", "message")

    post event_undo_path(0, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :not_found
  end

  test "refuses more events than one change could hold, and a list that holds no ids" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole

    post event_undo_path(parked, format: :json), params: { together: (1..51).map(&:to_s) }.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :bad_request
    assert_equal [ "together", "O parâmetro together passa de 50 itens." ], response.parsed_body["error"].values_at("field", "message")

    post event_undo_path(parked, format: :json), params: { together: "1" }.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :bad_request
    assert_not parked.undone?
  end

  test "answers a refusal to the owner in a toast, without the action's code in it" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole
    acting_as(:owner) { tasks(:forno).events.order(:id).last.undo }

    post event_undo_path(parked), headers: { "Referer" => tasks_url }
    assert_redirected_to tasks_url
    follow_redirect!

    assert_select "#toasts .alert-error span", text: "Isto já foi desfeito."
  end

  test "offers Desfazer in the toast of a write, with every event the request recorded, and undoes them together" do
    get dev_session_path

    post settings_extension_activation_path("batches"), params: { gate: { consent: [ "batch_board" ] } }
    follow_redirect!

    assert_select "#toasts .alert", count: 1
    assert_select "#toasts form[action^=?]", "/eventos/", count: 1 do
      assert_select "button[type=submit][aria-keyshortcuts=?]", "Meta+Z Control+Z", text: "Desfazer"
      assert_select "input[name='together[]']", count: 1
    end
    assert_select "#toasts span", text: /Fornadas ligada/
    assert_equal 1, css_select("#toasts .alert").size, "the events of the request are not a toast of their own"
    ids = css_select("#toasts form input[name='together[]']").map { it["value"].to_i } + [ css_select("#toasts form").first["action"][%r{\d+}].to_i ]
    assert_equal %w[ extension_enabled door_setting_enabled ], Event.where(id: ids).order(:id).map(&:action)

    post css_select("#toasts form").first["action"], params: { together: css_select("#toasts form input[name='together[]']").map { it["value"] } },
      headers: { "Referer" => settings_extensions_url }
    follow_redirect!

    assert_not Brain::Extensions.on?("batches")
    assert_not DoorSetting.find_by!(door: "batch_board").open?
    assert_select "#toasts span", text: "Desfeito: ligou uma porta e ligou uma extensão."
    assert_select "#toasts form", count: 0
  end

  test "offers no Desfazer on a toast whose write has no undo, and gives the reason in the drawer" do
    get dev_session_path
    acting_as(:owner) { Health::Fix.track("health_service_repaired") }
    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }

    assert_select "tbody tr [data-irreversible]", text: /Não se desfaz: o serviço de login é como o Brain abre/
    assert_select "tbody tr form[action^='/eventos/']", count: 0
  end

  test "refuses a reason, a source or a list past the cap on the page's face too, before anything is undone" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole

    { reason: "a" * 10_001, source: "a" * 10_001, together: (1..51).map(&:to_s) }.each do |field, value|
      assert_no_difference("Event.count") do
        post event_undo_path(parked), params: { field => value }
        assert_response :bad_request, field
      end
    end
    assert tasks(:forno).reload.parked?

    post event_undo_path(parked), params: { source: "a" * 10_000 }, headers: { "Referer" => tasks_url }
    assert_equal "a" * 10_000, Event.order(:id).last.source
  end

  # The review of #272: after park → undo → redo → undo of the park, the redo's Desfazer was still on the page, and
  # pressing it raised the inverse's validation as an error page with the action code in it.
  test "takes the Desfazer away from a redo the original's undo came after, and answers a stale one in a toast" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole
    unparking = acting_as(:owner) { parked.undo }.sole
    reparking = acting_as(:owner) { unparking.undo }.sole
    post event_undo_path(parked), headers: { "Referer" => tasks_url }
    assert_not tasks(:forno).reload.parked?

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "tr##{ActionView::RecordIdentifier.dom_id(reparking)}" do
      assert_select "[data-activity-who]", text: "Você"
      assert_select "[data-activity-what]", text: "Desfez: trouxe de volta TASK-0901"
      assert_select "form", count: 0
    end

    assert_no_difference("Event.count") { post event_undo_path(reparking), headers: { "Referer" => tasks_url } }
    assert_response :see_other
    follow_redirect!
    assert_select "#toasts .alert-error span", text: "Isto mudou depois: desfaça primeiro o que veio depois."
    assert_select "#toasts .alert:not(.alert-error)", count: 0
    assert_not tasks(:forno).reload.parked?
  end

  test "never toasts Desfeito for a stale redo of an edit, and changes nothing" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).edit(title: "Conferir o forno a gás") }
    edit = tasks(:forno).events.order(:id).last
    undoing = acting_as(:owner) { edit.undo }.sole
    redoing = acting_as(:owner) { undoing.undo }.sole
    acting_as(:owner) { edit.undo }
    assert_equal "Conferir o forno a lenha", tasks(:forno).reload.title

    assert_no_difference("Event.count") { post event_undo_path(redoing), headers: { "Referer" => tasks_url } }
    follow_redirect!

    assert_select "#toasts .alert-error span", text: "Isto mudou depois: desfaça primeiro o que veio depois."
    assert_select "#toasts span", text: /Desfeito/, count: 0
    assert_equal "Conferir o forno a lenha", tasks(:forno).reload.title
  end

  test "answers what the inverse itself refused in a toast on the page, and in F-06's shape to an agent" do
    get dev_session_path
    acting_as(:owner) { Artifact.write(original: originals(:slack_forno), kind: "conector", title: "Conversa do forno") }.then { |artifact| acting_as(:owner) { artifact.remove } }
    removal = Event.where(action: "artifact_removed").sole
    acting_as(:owner) { Artifact.write(original: originals(:slack_forno), kind: "nota", title: "Conversa do forno, de novo") }

    assert_no_difference("Event.count") { post event_undo_path(removal), headers: { "Referer" => tasks_url } }
    assert_response :see_other
    follow_redirect!
    assert_select "#toasts .alert-error span", text: "Não deu para desfazer isto: o registro não aceitou voltar como era. Nada mudou."
    assert_no_match "artifact_", css_select("#toasts").text

    post event_undo_path(removal, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_equal "Conversa do forno, de novo", originals(:slack_forno).reload.artifact.title
  end

  test "answers with only the events this undo recorded" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole
    acting_as(:owner) { parked.undo.sole.undo }

    post event_undo_path(parked, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }

    assert_response :success
    assert_equal [ Event.order(:id).last.id ], response.parsed_body.dig("data", "undone").pluck("id")
  end

  # Pitfall 3: the toast offers Desfazer only for what one undo takes together, the request's newest event and
  # TOGETHER_MAX earlier ones.
  test "offers Desfazer in the toast for as many events as one undo takes" do
    get dev_session_path

    assert_equal Event::Undoable::TOGETHER_MAX + 1, activate_after_notes(Event::Undoable::TOGETHER_MAX - 1)
    assert_select "#toasts form[action^='/eventos/']", count: 1
  end

  test "offers no Desfazer in the toast past the most events one undo takes" do
    get dev_session_path

    assert_equal Event::Undoable::TOGETHER_MAX + 2, activate_after_notes(Event::Undoable::TOGETHER_MAX)
    assert_select "#toasts .alert span", text: /Fornadas ligada/
    assert_select "#toasts form[action^='/eventos/']", count: 0
  end

  # Pitfall 30/31: the drawer answers every entry's Desfazer at once, so its queries do not grow with the entries.
  test "reads the drawer's entries with as many queries however many there are" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).park }
    acting_as(:owner) { tasks(:forno).events.sole.undo.sole.undo }
    acting_as(:owner) { 2.times { |n| tasks(:cardapio).add_note("Nota #{n}") } }
    few = queries_in { get activity_path, headers: { "Turbo-Frame" => "activity_entries" } }
    few_entries = css_select("tbody tr[id^='event_']").size

    acting_as(:owner) { 40.times { |n| [ tasks(:cardapio), tasks(:centeio), tasks(:das) ][n % 3].add_note("Mais #{n}") } }
    many = queries_in { get activity_path, headers: { "Turbo-Frame" => "activity_entries" } }

    assert_operator css_select("tbody tr[id^='event_']").size, :>=, few_entries + 40
    assert_operator css_select("tbody tr form[action^='/eventos/']").size, :>, 3
    assert_equal few, many
  end

  test "offers no Desfazer on the drop a merge made, and refuses one sent to it in words that name the merge" do
    get dev_session_path
    acting_as(:owner) { tasks(:cardapio).merge(into: tasks(:forno)) }
    merge, drop = tasks(:forno).events.find_by!(action: "task_merged"), tasks(:cardapio).events.find_by!(action: "task_dropped")

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "tr##{ActionView::RecordIdentifier.dom_id(drop)}", text: /Descartou TASK-0908/ do
      assert_select "form", count: 0
    end
    assert_select "tr##{ActionView::RecordIdentifier.dom_id(merge)} form[action=?] button", event_undo_path(merge), text: "Desfazer"

    assert_no_difference("Event.count") { post event_undo_path(drop), headers: { "Referer" => tasks_url } }
    follow_redirect!
    assert_select "#toasts .alert-error span", text: "Isto faz parte da unificação de duas tarefas: Você unificou TASK-0908 em TASK-0901. Nada mudou: desfaça essa linha, e as duas voltam juntas."

    assert_no_difference("Event.count") { post event_undo_path(drop, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" } }
    assert_equal [ "validation", "task_dropped: isto faz parte da unificação de duas tarefas e só se desfaz com ela: TASK-0901 (task_merged, evento #{merge.id}). " \
      "Nada mudou: desfaça aquele evento, e as duas voltam juntas" ], response.parsed_body["error"].values_at("code", "message")
  end

  # Reabrir on a unified duplicate, and then a merge into a third task: what the page offers is what Desfazer does.
  test "offers no Desfazer on a merge whose duplicate changed since, and names what to take back first" do
    get dev_session_path
    acting_as(:owner) { tasks(:cardapio).merge(into: tasks(:forno)) }
    merge = tasks(:forno).events.find_by!(action: "task_merged")
    acting_as(:owner) { tasks(:cardapio).reload.reopen }
    acting_as(:owner) { tasks(:cardapio).merge(into: tasks(:das)) }

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "tr##{ActionView::RecordIdentifier.dom_id(merge)}", text: /Unificou TASK-0908 em TASK-0901/ do
      assert_select "form", count: 0
    end

    assert_no_difference("Event.count") { post event_undo_path(merge), headers: { "Referer" => tasks_url } }
    follow_redirect!
    assert_select "#toasts .alert-error span", text: "TASK-0908 mudou depois disto, e desfazer agora deixaria a unificação pela metade: Você unificou TASK-0908 em TASK-0904; Você reabriu TASK-0908. " \
      "Nada mudou: em Atividade, desfaça antes cada mudança, da mais nova para a mais antiga, e depois isto."

    [ tasks(:das).events.find_by!(action: "task_merged"), tasks(:cardapio).events.find_by!(action: "task_reopened"), merge ].each do |event|
      post event_undo_path(event), headers: { "Referer" => tasks_url }
      follow_redirect!
      assert_select "#toasts .alert-error", { count: 0 }, event.action
    end
    assert_equal [ "fazendo", nil ], [ tasks(:cardapio).reload.status, tasks(:cardapio).duplicate_of ]
  end

  test "says the job left the queue to a Desfazer that comes late, on the page and to an agent" do
    get dev_session_path
    run = acting_as(:owner) { Run.start(:demo) }
    launched = run.events.find_by!(action: "run_launched")
    acting_as(:owner) { run.execute_now }

    assert_no_difference("Event.count") { post event_undo_path(launched), headers: { "Referer" => tasks_url } }
    follow_redirect!
    assert_select "#toasts .alert-error span", text: /\AO trabalho já saiu da fila: começou, terminou ou foi cancelado\. Nada mudou:/

    post event_undo_path(launched, format: :json), params: {}.to_json, headers: { "Content-Type" => "application/json" }
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_match(/runs\.cancel/, response.parsed_body.dig("error", "message"))
  end

  test "offers Desfazer on the drop of an accepted proposal, on a pair merged and reopened before" do
    get dev_session_path
    acting_as(:owner) { tasks(:cardapio).merge(into: tasks(:forno)) }
    acting_as(:owner) { tasks(:cardapio).reload.reopen(reason: "não era a mesma") }
    proposal = acting_as(:agent) { Proposal.propose(kind: "descartar-acao", summary: "é repetida", target: tasks(:cardapio), into: tasks(:forno), prov: "observado", source: "SRC-0901") }
    acting_as(:owner) { proposal.accept }
    drop = tasks(:cardapio).events.where(action: "task_dropped").order(:id).last

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "tr##{ActionView::RecordIdentifier.dom_id(drop)} form[action=?] button", event_undo_path(drop), text: "Desfazer"
    post event_undo_path(drop), headers: { "Referer" => tasks_url }
    assert_equal [ "aberta", nil ], [ tasks(:cardapio).reload.status, tasks(:cardapio).duplicate_of ]
  end

  # Merged, Reabrir, dropped by him, and then each line taken back, the newest first: the drop that comes back is the merge's.
  { "plain" => nil, "as a duplicate" => :forno }.each do |kind, into|
    test "gives a merged task back as it was, one line at a time, past a drop of his own (#{kind})" do
      get dev_session_path
      keep, dup = tasks(:forno), tasks(:cardapio)
      assert_equal "fazendo", dup.status
      acting_as(:owner) { dup.merge(into: keep) }
      acting_as(:owner) { dup.reload.reopen(reason: "não era a mesma") }
      acting_as(:owner) { dup.drop(reason: "não vai ser feita", duplicate_of: into && tasks(into)) }
      merge, his, reopening = [ [ keep, "task_merged" ], [ dup, "task_dropped" ], [ dup, "task_reopened" ] ].map { |task, action| task.events.where(action:).order(:id).last }

      press_desfazer his
      assert_equal "aberta", dup.reload.status
      press_desfazer reopening
      assert_equal [ "descartada", keep ], [ dup.reload.status, dup.duplicate_of ]

      again = dup.events.where(action: "task_dropped").order(:id).last
      get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
      assert_select "tr##{ActionView::RecordIdentifier.dom_id(again)}"
      assert_select "tr##{ActionView::RecordIdentifier.dom_id(again)} form", count: 0
      press_desfazer merge
      assert_equal [ "fazendo", nil ], [ dup.reload.status, dup.duplicate_of ]
      assert_equal [ task_notes(:forno_rachadura) ], keep.reload.notes.to_a
    end
  end

  test "never offers Desfazer for an update, and says why in the drawer" do
    get dev_session_path
    events = %w[ update_started update_applied update_rolled_back update_failed ].map do |action|
      Event.create!(action:, eventable_type: "Update::Apply", presence: "owner", actor_kind: "owner", occurred_on: Current.today)
    end
    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }

    assert_select "tbody tr form[action^='/eventos/']", count: 0
    assert_select "tbody tr [data-irreversible]", count: 1, text: /Não se desfaz: voltar à versão anterior perderia o que foi escrito depois da atualização; .* Atualização e Novidades/
    assert_equal [ :irreversible, nil, nil, nil ], events.map(&:undo_state)

    assert_no_difference("Event.count") { post event_undo_path(events.first) }
    follow_redirect!
    assert_select "#toasts .alert-error span", text: /\AIsto não se desfaz: voltar à versão anterior/
  end

  test "lists the undo in the drawer as what it undid, and marks the undone entry" do
    get dev_session_path
    acting_as(:owner) { tasks(:forno).park }
    parked = tasks(:forno).events.sole
    acting_as(:owner) { parked.undo }
    unparking = Event.where(undoes_event_id: parked.id).sole

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }

    assert_select "tr##{ActionView::RecordIdentifier.dom_id(parked)}" do
      assert_select "[data-activity-who]", text: "Você"
      assert_select "[data-activity-what]", text: "Adiou TASK-0901"
      assert_select "[data-undone]", text: "desfeito"
      assert_select "form", count: 0
    end
    assert_select "tr##{ActionView::RecordIdentifier.dom_id(unparking)}" do
      assert_select "[data-activity-who]", text: "Você"
      assert_select "[data-activity-what]", text: "Desfez: adiou TASK-0901"
      assert_select "form[action=?] button", event_undo_path(unparking), text: "Desfazer"
    end
  end

  private
    # An original whose words only an agent, or the owner, can write.
    def transcribable
      acting_as(:owner) { Original.capture(io: StringIO.new("som"), filename: "recado.m4a") }
    end

    # The line's own button on the drawer, which must be there.
    def press_desfazer(event)
      get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
      assert_select "tr##{ActionView::RecordIdentifier.dom_id(event)} form[action=?] button", event_undo_path(event), text: "Desfazer"
      post event_undo_path(event), headers: { "Referer" => tasks_url }
      assert_nil flash[:alert]
    end

    def assert_undo_refused(body, code, words)
      message = body.dig("error", "message")

      assert_equal code, body.dig("error", "code")
      assert_match words, message
      assert_no_match(/_|translation missing/i, message.split(": ", 2).last, "the words after the action name no key")
    end

    # Turns the test extension on in a request that recorded these many notes first (as a write of many events does),
    # and answers how many events the request recorded in all: the notes, the activation's and its door's.
    def activate_after_notes(count)
      notes = (1..count).map { |n| acting_as(:owner) { tasks(:forno).add_note("Nota #{n}") } && tasks(:forno).events.order(:id).last.id }
      recorded = nil
      record_notes = ->(*) { recorded = Current.recorded_event_ids.concat(notes) }

      ActiveSupport::Notifications.subscribed(record_notes, "start_processing.action_controller") do
        post settings_extension_activation_path("batches"), params: { gate: { consent: [ "batch_board" ] } }
      end
      assert Brain::Extensions.on?("batches"), "the extension was not turned on: #{flash[:alert]}"
      follow_redirect!

      recorded.size
    end
end
