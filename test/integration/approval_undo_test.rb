require "test_helper"

# The approval beside the act it approved (#374; spec/02 §Approval, ADR-0003): one used the moment it is given offers no
# Desfazer on any face and says why, one of a door that has not run keeps it, and each says what was approved. A door that ran: DoorApprovalTest.
class ApprovalUndoTest < ActionDispatch::IntegrationTest
  include TestExtension, McpCalls, QueryCounting, DiskFixtures

  WHY = "a aprovação já foi usada, e retirá-la não desfaz o que ela liberou: quando isso tem como se desfazer, o Desfazer fica na linha do próprio ato"
  PAYLOAD = "# Relatório da semana"
  # Who asks, by the token it carries over JSON (the owner's session with none) and what else it says.
  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze
  SOURCED = { prov: "observado", source: "SRC-0901" }.freeze
  CALLERS = { nil => {}, "agente" => SOURCED, "agente-relay" => { quote: "ok" }, "auto-sync" => SOURCED }.freeze

  setup { get dev_session_path }

  test "offers no Desfazer on the approval of an act that has run, says why, and names what was approved" do
    drop_the_question

    assert_equal "Aprovou “Descartar a pergunta” (ASK-0901)", what_of(granted)
    assert_row granted, irreversible: "Não se desfaz: #{WHY}."
    assert_row Event.find_by!(action: "question_dropped"), undo: true
  end

  test "refuses to undo a used approval to everyone, over JSON and over MCP, with the same reason and nothing written" do
    drop_the_question

    CALLERS.each do |token, body|
      assert_no_difference("Event.count", token.inspect) { undo_over_json(granted, token, body) }

      assert_response :unprocessable_content, token.inspect
      assert_equal [ "validation", "approval_granted: não se desfaz — #{WHY}" ], response.parsed_body["error"].values_at("code", "message"), token.inspect
    end
    %i[ write relay unattended ].each do |kind|
      extra = kind == :relay ? { quote: "ok" } : SOURCED
      body, failed = mcp_call("brain_events", { action: "undo", params: { event_id: granted.id, **extra } }, token: mcp_token(kind))

      assert failed, kind.to_s
      assert_match "não se desfaz — #{WHY}", body.to_json, kind.to_s
    end
    assert_not_predicate Approval.sole, :withdrawn?
  end

  test "answers the owner's press on a page left open in a toast that says why" do
    drop_the_question

    post event_undo_path(granted), headers: { "Referer" => tasks_url }
    follow_redirect!

    assert_select "#toasts .alert-error span", text: "Isto não se desfaz: #{WHY}."
    assert_not_predicate Approval.sole, :withdrawn?
  end

  test "keeps the toast's Desfazer of the act, which takes the act back and leaves the approval as it is" do
    drop_the_question
    follow_redirect!
    button = css_select("#toasts form[action^='/eventos/']").sole
    together = css_select("#toasts form input[name='together[]']").map { it["value"] }
    assert_equal [ event_undo_path(Event.find_by!(action: "question_dropped")), [] ], [ button["action"], together ]

    post button["action"], headers: { "Referer" => tasks_url }
    follow_redirect!

    assert_predicate questions(:empreiteiro).reload, :pending?
    assert_not_predicate Approval.sole, :withdrawn?
    assert_select "#toasts .alert", text: /Desfeito: descartou ASK-0901\./
  end

  # An undo takes 51 changes back at most: the approvals are no part of it, so they do not count.
  test "offers the toast's Desfazer for as many changes as one undo takes, however many approvals came with them" do
    { 25 => 26, 50 => 51, 51 => 0 }.each do |others, offered|
      just_before(Approval, :grant) do
        others.times { |n| Approval.grant(Win.record(title: "Fornada #{others}/#{n}").events.sole, command: "deliveries.record") }
      end
      drop_the_question

      assert_equal offered, flash[:undo].to_a.size, "#{others + 1} changes"
      follow_redirect!
      acting_as(:owner) { questions(:empreiteiro).reload.events.where(action: "question_dropped").last.undo }
    end
  end

  test "keeps Desfazer on the approval of a door that has not run, for the owner and his relay alone" do
    approval, event = approve_the_door
    assert_equal "Aprovou “Enviar pela porta Exportações para o Drive”", what_of(event)
    assert_row event, undo: true

    { "agente" => "gate_required", "auto-sync" => "forbidden_presence" }.each do |token, code|
      undo_over_json(event, token, SOURCED)
      assert_equal code, response.parsed_body.dig("error", "code"), token
    end
    assert_not_predicate approval.reload, :withdrawn?

    undo_over_json(event, "agente-relay", quote: "ok")
    assert_response :success
    assert_predicate approval.reload, :withdrawn?
    assert_equal "Retirou a aprovação de “Enviar pela porta Exportações para o Drive”", what_of(Event.find_by!(action: "approval_withdrawn"))
    assert_row event, undone: true
  end

  # An event written before this rule, as the press of the old button left it: read by the new one, never rewritten.
  test "reads an older approval that was withdrawn after its act ran as what it is, never as an act undone" do
    drop_the_question
    acting_as(:owner) { Current.set(undoing: granted) { Approval.sole.withdraw } }
    rows = Event.order(:id).map(&:attributes)

    assert_row granted, irreversible: "Não se desfaz: #{WHY}."
    assert_equal "Retirou a aprovação de “Descartar a pergunta” (ASK-0901)", what_of(Event.find_by!(action: "approval_withdrawn"))
    assert_equal rows, Event.order(:id).map(&:attributes)
  end

  test "says what an approval was of in every shape its event has, and never an internal name" do
    { { command: "backup.let_go", approvable: "Event#12" } => "Aprovou “Apagar de vez um Brain guardado”",
      { command: "runs.cancel", approvable: "run-12" } => "Aprovou “Cancelar o job”",
      { command: "opportunities.promote", approvable: "OPP-0901" } => "Aprovou “Promover a oportunidade ao plano” (OPP-0901)",
      { command: "batches.bake", approvable: "Event#12" } => "Aprovou “#{I18n.t("batches.commands.bake").truncate(60, omission: "…")}”",
      { command: "gone.command", approvable: "TASK-0901" } => "Aprovou uma ação (TASK-0901)",
      { command: "plan", approvable: "Event#12" } => "Aprovou uma ação",
      { approvable: "TASK-0901" } => "Aprovou TASK-0901",
      { approvable: "Event#12" } => "Aprovou uma ação",
      {} => "Aprovou uma ação" }.each do |particulars, line|
      event = Event.create!(action: "approval_granted", eventable_type: "Approval", presence: "owner", actor_kind: "owner",
        occurred_on: Current.today, prov: "declarado", particulars:)

      assert_equal line, what_of(event), particulars.inspect
    end
  end

  test "asks once for all the approvals of the list" do
    approve_the_door
    few = queries_in { get activity_path, headers: { "Turbo-Frame" => "activity_entries" } }
    3.times { approve_the_door }

    assert_equal few, queries_in { get activity_path, headers: { "Turbo-Frame" => "activity_entries" } }
  end

  private
    # Descartar, as the owner's page does it: the gate's dialog, then his reason.
    def drop_the_question
      path, body = "/revisao/ASK-0901/descarte", { reason: "a obra já tem quem faça" }
      page = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => tasks_url }
      post path, params: {}, headers: page
      ticket = css_select("input[name='gate[ticket]']").first["value"]
      post path, params: { **body, gate: { ticket: } }, headers: page
      assert_equal "descartada", questions(:empreiteiro).reload.status
    end

    def door = DoorSetting.find_or_create_by!(door: "exports")

    def approve_the_door
      approval = acting_as(:owner) { Approval.grant(door, via: "ui", payload: PAYLOAD) }
      [ approval, approval.events.sole ]
    end

    def granted = Event.find_by!(action: "approval_granted")

    def undo_over_json(event, token, body)
      Brain::BearerAuth.with_tokens(TOKENS) do
        post event_undo_path(event, format: :json), params: body.to_json,
          headers: { "Content-Type" => "application/json", "Authorization" => ("Bearer #{token}" if token) }.compact
      end
    end

    def row_of(event)
      get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
      css_select("tr##{ActionView::RecordIdentifier.dom_id(event)}").sole
    end

    def what_of(event) = row_of(event).at_css("[data-activity-what]").text.squish

    def assert_row(event, undo: false, undone: false, irreversible: nil)
      row = row_of(event)
      assert_equal [ undo, undone, irreversible ],
        [ row.css("form[action='#{event_undo_path(event)}']").any?, row.css("[data-undone]").any?, row.at_css("[data-irreversible]")&.text&.squish ]
    end
end
