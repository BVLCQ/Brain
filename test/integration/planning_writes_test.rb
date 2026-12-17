require "test_helper"

# Planejamento's writes (P3-09; spec/02 Planning, spec/04 §4–5; C-09, D-04, K-01). A goal and a project are added,
# edited, closed and removed behind the structural gate, whose dialog shows the diff the PlanChange then keeps, word for
# word, and asks the reason it records; what the model would refuse is refused before any reason is asked. A deliverable
# is added, edited and its state set, none of it structural. The owner declares a progress beside the computed one and
# retracts it. The gate's whole presence matrix for every structural command is test/integration/gates_test.rb's.
class PlanningWritesTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, MachineZone

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/planejamento" }.freeze
  JSON_HEADERS = { "Content-Type" => "application/json" }.freeze
  REASON = "a sócia pediu na reunião de segunda"
  TOKENS = {
    "escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "repasse" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "noturno" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  setup { get dev_session_path }

  # -- the structural gate: the diff, the reason, the approval ------------------------------------------------------------

  test "adds a goal through its form and the gate, which shows its fields and keeps the reason and the owner's approval" do
    get new_goal_path
    assert_select "dialog#form-dialog form[action=?]", goals_path do
      assert_select "input[name='goal[title]']"
      assert_select "input[name='goal[horizon]']"
      assert_select "textarea[name='goal[why]']"
      assert_select "[name='goal[reason]']", count: 0, message: "the reason is the gate's to ask"
    end

    given = { title: "Encomendas para festas", horizon: "2027-06-30", why: "as festas pagam o forno novo" }
    assert_no_difference -> { Goal.count } do
      post goals_path, params: { goal: given }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_equal [ "novo objetivo: Encomendas para festas", "horizonte: 2027-06-30", "por quê: as festas pagam o forno novo" ], preview_lines

    assert_difference [ -> { Goal.count }, -> { PlanChange.count }, -> { Approval.count } ], +1 do
      post goals_path, params: { goal: given.merge(reason: REASON), gate: { ticket: ticket_in } }, headers: PAGE
    end

    goal = Goal.order(:id).last
    assert_redirected_to goal_path(goal)
    change = PlanChange.last
    assert_equal [ goal.code, "added", "#{goal.code} goal criado: Encomendas para festas", REASON, "owner" ],
      [ change.node_code, change.kind, change.diff, change.reason, change.approval_presence ]
    event = goal.events.sole
    assert_equal [ REASON, change.id ], event.particulars.values_at("reason", "plan_change_id")
    assert_equal [ event, "plan.add_goal", "ui" ], [ Approval.last.approvable, Approval.last.command, Approval.last.via ]
  end

  test "shows in the gate exactly the diff the plan change then keeps" do
    [ [ :patch, goal_path("GOAL-92"), { goal: { title: "Produtores da região", status: "congelado" } }, "GOAL-92" ],
      [ :post, goal_closure_path("GOAL-91"), {}, "GOAL-91" ],
      [ :patch, plan_project_path("PROJ-92"), { project: { owner: "heitor-demo" } }, "PROJ-92" ],
      [ :delete, plan_project_path("PROJ-94"), {}, "PROJ-94" ] ].each do |verb, path, params, code|
      process verb, path, params:, headers: PAGE
      shown = preview_lines
      scope = code.start_with?("GOAL") ? :goal : :project
      process verb, path, params: params.deep_merge(scope => { reason: REASON }).merge(gate: { ticket: ticket_in }), headers: PAGE

      assert_response :see_other, code
      assert_equal [ PlanChange.last.diff ], shown, code
      assert_equal [ code, REASON ], [ PlanChange.last.node_code, PlanChange.last.reason ]
    end

    assert_equal [ "GOAL-92 editado · título: Parceria com produtores locais → Produtores da região; status: ativo → congelado",
      "GOAL-91 editado · status: ativo → finalizado", "PROJ-92 editado · dono: marina-demo → heitor-demo", "PROJ-94 project removido: Escolher o segundo ponto" ],
      PlanChange.chronologically.last(4).map(&:diff)
  end

  test "binds the node as it stands: a change after the dialog opened refuses the ticket and shows the new diff" do
    patch goal_path("GOAL-92"), params: { goal: { status: "congelado" } }, headers: PAGE
    ticket = ticket_in
    assert_equal [ "GOAL-92 editado · status: ativo → congelado" ], preview_lines

    Current.set(presence: "owner") { goals(:produtores).revise(status: "depois", reason: "outra aba") }

    assert_no_difference -> { PlanChange.count } do
      patch goal_path("GOAL-92"), params: { goal: { status: "congelado", reason: REASON }, gate: { ticket: } }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_match %r{o conteúdo mudou}, response.body
    assert_equal [ "GOAL-92 editado · status: depois → congelado" ], preview_lines
    assert_equal "depois", goals(:produtores).reload.status
  end

  test "binds what a removal takes with it: a child added after the dialog opened refuses the ticket and shows it" do
    delete goal_path("GOAL-93"), headers: PAGE
    ticket = ticket_in
    assert_equal [ "GOAL-93 goal removido: Abrir o segundo ponto da Forno & Farinha (com 1 item dentro: PROJ-94)" ], preview_lines

    added = Current.set(presence: "owner") { goals(:segundo_ponto).add_project(title: "Alugar o ponto", reason: "outra aba") }

    assert_no_difference [ -> { Goal.count }, -> { Project.count } ] do
      delete goal_path("GOAL-93"), params: { goal: { reason: REASON }, gate: { ticket: } }, headers: PAGE
    end
    assert_response :unprocessable_content
    assert_match %r{o conteúdo mudou}, response.body
    assert_equal [ "GOAL-93 goal removido: Abrir o segundo ponto da Forno & Farinha (com 2 itens dentro: PROJ-94, #{added.code})" ], preview_lines
  end

  test "says nothing changed, records nothing and asks no reason when an edit or a close changes nothing" do
    Current.set(presence: "owner") { projects(:acordos).revise(status: "finalizado") }

    assert_no_difference [ -> { Event.count }, -> { PlanChange.count } ] do
      patch goal_path("GOAL-92"), params: { goal: { title: "Parceria com produtores locais" } }, headers: PAGE
      assert_redirected_to goal_path("GOAL-92")
      assert_equal "GOAL-92: nada mudou, já estava assim.", flash[:notice]

      post project_closure_path("PROJ-93"), headers: PAGE
      assert_redirected_to "/planejamento/PROJ-93"
      assert_equal "PROJ-93: nada mudou, já estava assim.", flash[:notice]
    end
  end

  test "refuses what the model would refuse before the gate asks a reason, the form back with the refusal beside its field" do
    [ "", "   ", "Primeira linha\nsegunda", "Forno novo", "Forno novo", "Forno\u0085novo" ].each do |title|
      patch goal_path("GOAL-92"), params: { goal: { title: } }, headers: PAGE

      assert_response :unprocessable_content, title.inspect
      assert_select "dialog#gate-dialog", count: 0
      assert_select "dialog#form-dialog [data-field-error]", text: /título: use uma linha só/
    end

    post goal_projects_path("GOAL-92"), params: { project: { title: "Feira", owner: "ninguem-com-esse-nome" } }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog", count: 0
    assert_select "dialog#form-dialog", text: /ninguem-com-esse-nome/

    patch goal_path("GOAL-92"), params: { goal: { title: "x" * 301 } }, headers: PAGE
    assert_select "dialog#gate-dialog", count: 0
    assert_equal "Parceria com produtores locais", goals(:produtores).reload.title
  end

  test "keeps a title in any script and its accents, and shows it escaped" do
    title = "Pães <b>de</b> fermentação — 酵母"
    patch goal_path("GOAL-92"), params: { goal: { title: } }, headers: PAGE
    assert_includes response.body, "Pães &lt;b&gt;de&lt;/b&gt; fermentação — 酵母"

    patch goal_path("GOAL-92"), params: { goal: { title:, reason: REASON }, gate: { ticket: ticket_in } }, headers: PAGE
    assert_equal title, goals(:produtores).reload.title
  end

  # -- remove: only without history ----------------------------------------------------------------------------------------

  test "refuses to remove a goal with history, with the model's reason, before asking any reason" do
    assert_no_difference [ -> { Goal.count }, -> { Event.count } ] do
      delete goal_path("GOAL-91"), headers: PAGE
    end

    assert_redirected_to goal_path("GOAL-91")
    assert_match %r{\AGOAL-91 tem histórico .* mude o status para finalizado, congelado ou depois\z}, flash[:alert]
    assert_no_match %r{goal_removed}, flash[:alert], "never the event's name on the owner's page"

    Brain::BearerAuth.with_tokens(TOKENS) do
      delete "#{goal_path("GOAL-91")}.json", params: { reason: REASON, quote: "ok" }.to_json, headers: JSON_HEADERS.merge("Authorization" => "Bearer repasse")
    end
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_match %r{goal_removed: GOAL-91 tem histórico}, response.parsed_body.dig("error", "message")
  end

  test "removes a goal without history with what is inside it, keeping its change in the plan's history" do
    delete goal_path("GOAL-93"), headers: PAGE
    assert_equal [ "GOAL-93 goal removido: Abrir o segundo ponto da Forno & Farinha (com 1 item dentro: PROJ-94)" ], preview_lines

    delete goal_path("GOAL-93"), params: { goal: { reason: REASON }, gate: { ticket: ticket_in } }, headers: PAGE
    assert_redirected_to planning_path
    assert_not Goal.exists?(code: "GOAL-93")
    assert_not Project.exists?(code: "PROJ-94")

    get planning_path
    assert_select "[data-plan-history] [data-change=GOAL-93]" do
      assert_select "[data-change-diff]", text: /GOAL-93 goal removido/
      assert_select "[data-change-reason]", text: "motivo: #{REASON}"
      assert_select "[data-change-approval]", text: /aprovado na sua sessão/
    end
  end

  test "keeps a removed project's change in its goal's history" do
    delete plan_project_path("PROJ-94"), headers: PAGE
    delete plan_project_path("PROJ-94"), params: { project: { reason: REASON }, gate: { ticket: ticket_in } }, headers: PAGE
    assert_redirected_to planning_path(objetivo: "GOAL-93")

    get goal_path("GOAL-93")
    assert_select "[data-plan-history] [data-change=PROJ-94] [data-change-diff]", text: "PROJ-94 project removido: Escolher o segundo ponto"
  end

  test "takes a goal just added back with Desfazer: its approval names it, and is no history that keeps it" do
    post goals_path, params: { goal: { title: "Vender para cafés" } }, headers: PAGE
    post goals_path, params: { goal: { title: "Vender para cafés", reason: REASON }, gate: { ticket: ticket_in } }, headers: PAGE
    goal = Goal.find_by!(title: "Vender para cafés")
    undo = flash[:undo]
    assert_equal 2, undo.size, "the goal's event and its approval's"

    post event_undo_path(undo.last), params: { together: undo[0...-1] }, headers: { "Referer" => "http://127.0.0.1/planejamento" }
    assert_nil flash[:alert]
    assert_not Goal.exists?(goal.id)
  end

  test "takes a close back with Desfazer, to the status it had" do
    post project_closure_path("PROJ-93"), headers: PAGE
    post project_closure_path("PROJ-93"), params: { project: { reason: REASON }, gate: { ticket: ticket_in } }, headers: PAGE
    assert_equal "finalizado", projects(:acordos).reload.status

    undo = flash[:undo]
    post event_undo_path(undo.last), params: { together: undo[0...-1] }
    assert_equal "ativo", projects(:acordos).reload.status
  end

  # -- an agent: relayed or alone ------------------------------------------------------------------------------------------

  test "lets an agent relaying the owner add a project, keeping his words and the agent on the plan change" do
    as_token("repasse") do
      post "#{goal_projects_path("GOAL-92")}.json", params: { title: "Feira de produtores", owner: "marina-demo", reason: REASON, quote: "aprovo" }.to_json,
        headers: JSON_HEADERS.merge("Authorization" => "Bearer repasse")
    end

    assert_response :created
    data = response.parsed_body["data"]
    assert_equal [ "Feira de produtores", "GOAL-92", "marina-demo" ], data["project"].values_at("title", "goal", "owner")
    assert_equal({ "presence" => "agent", "quote" => "aprovo", "actor" => "claude-code" }, data.dig("plan_change", "approval"))
    assert_equal REASON, data.dig("plan_change", "reason")
    assert_equal [ "agent", "cli", "aprovo" ], Approval.last.values_at(:presence, :via, :quote)
  end

  test "refuses a structural change from an agent alone and from an unattended run, even one that would change nothing" do
    { "escrita" => [ 403, "gate_required" ], "noturno" => [ 403, "forbidden_presence" ] }.each do |token, (status, code)|
      as_token(token) do
        assert_no_difference -> { Event.count } do
          patch "#{goal_path("GOAL-92")}.json", params: { title: "Parceria com produtores locais", reason: REASON }.to_json,
            headers: JSON_HEADERS.merge("Authorization" => "Bearer #{token}")
        end
      end

      assert_equal [ status, code ], [ response.status, response.parsed_body.dig("error", "code") ], token
    end
  end

  # -- declared progress ---------------------------------------------------------------------------------------------------

  test "declares a goal's progress beside the computed one, and retracts it back to the one before" do
    get new_progress_declaration_path("GOAL-91")
    assert_select "dialog#form-dialog" do
      assert_select "h2", text: /Declarar progresso de GOAL-91 · calculado \d+%/
      assert_select "[data-declared-now]", text: /Declarado agora: 35%, em 13\/12/
      assert_select "button[data-command=progress-retract]"
    end

    post progress_declaration_path("GOAL-91"), params: { progress: { pct: "60", note: "a cozinha ficou pronta" } }, headers: PAGE
    assert_redirected_to goal_path("GOAL-91")
    assert_equal "Progresso de GOAL-91 declarado: 60%.", flash[:notice]
    assert_equal [ 60, "a cozinha ficou pronta" ], goals(:sem_sustos).declared_progress.values_at(:pct, :note)

    delete progress_declaration_path("GOAL-91"), headers: PAGE
    assert_equal 35, goals(:sem_sustos).reload.declared_progress.pct
  end

  test "refuses a declared progress outside 0 to 100, or not whole, with the form back" do
    [ "101", "-1", "50.5", "cinquenta" ].each do |pct|
      post progress_declaration_path("PROJ-93"), params: { progress: { pct: } }, headers: PAGE

      assert_response :unprocessable_content, pct
      assert_select "dialog#form-dialog", true, pct
    end
    assert_empty projects(:acordos).progress_declarations
  end

  test "lets an agent relay a declared progress, and refuses one alone or unattended" do
    as_token("repasse") do
      post "#{progress_declaration_path("PROJ-93")}.json", params: { pct: 20, quote: "ok" }.to_json, headers: JSON_HEADERS.merge("Authorization" => "Bearer repasse")
    end
    assert_response :created
    assert_equal 20, response.parsed_body.dig("data", "project", "declared_progress", "pct")
    assert_not response.parsed_body["data"].key?("plan_change"), "a declared progress shapes no tree"

    { "escrita" => "gate_required", "noturno" => "forbidden_presence" }.each do |token, code|
      as_token(token) { post "#{progress_declaration_path("PROJ-93")}.json", params: { pct: 30 }.to_json, headers: JSON_HEADERS.merge("Authorization" => "Bearer #{token}") }
      assert_equal code, response.parsed_body.dig("error", "code"), token
    end
    assert_equal 20, projects(:acordos).reload.declared_progress.pct
  end

  test "refuses a computed field sent as input" do
    post "#{progress_declaration_path("GOAL-92")}.json", params: { pct: 10, computed: 50 }.to_json, headers: JSON_HEADERS
    assert_equal [ 400, "usage" ], [ response.status, response.parsed_body.dig("error", "code") ]

    patch "#{goal_path("GOAL-92")}.json", params: { progress: 90, reason: REASON }.to_json, headers: JSON_HEADERS
    assert_equal [ 400, "usage" ], [ response.status, response.parsed_body.dig("error", "code") ]
  end

  # -- deliverables --------------------------------------------------------------------------------------------------------

  test "edits a deliverable with no gate, sending only what changed" do
    get edit_deliverable_path("PROJ-93.1")
    assert_select "dialog#form-dialog form[action=?]", deliverable_path("PROJ-93.1")

    patch deliverable_path("PROJ-93.1"), params: { deliverable: { weight: "3", due: "sex" } }, headers: PAGE
    assert_redirected_to "/planejamento/PROJ-93.1"
    deliverable = deliverables(:contratos).reload
    assert_equal [ 3, Date.new(2026, 12, 18) ], [ deliverable.weight, deliverable.due_on ]
    assert_equal 0, Approval.count
  end

  test "refuses to add or edit a deliverable from an unattended run, even with its source, as the contract says" do
    as_token("noturno") do
      assert_no_difference [ -> { Event.count }, -> { Deliverable.count } ] do
        patch "#{deliverable_path("PROJ-93.1")}.json", params: { weight: 2, prov: "doc", source: "SRC-0901" }.to_json,
          headers: JSON_HEADERS.merge("Authorization" => "Bearer noturno")
        assert_equal [ 403, "forbidden_presence" ], [ response.status, response.parsed_body.dig("error", "code") ]

        post "#{project_deliverables_path("PROJ-93")}.json", params: { title: "Feira de janeiro", prov: "doc", source: "SRC-0901" }.to_json,
          headers: JSON_HEADERS.merge("Authorization" => "Bearer noturno")
        assert_equal [ 403, "forbidden_presence" ], [ response.status, response.parsed_body.dig("error", "code") ]
      end
    end

    assert_equal 3, deliverables(:contratos).reload.weight
    commands = Brain::Commands::Catalog.snapshot.as_json["commands"].index_by { it["name"] }
    assert_equal %w[ forbidden_presence forbidden_presence ],
      commands.values_at("plan.add_deliverable", "plan.revise_deliverable").map { it.dig("presence", "unattended") }
  end

  test "refuses a deliverable's weight over 1000 in F-06's shape, never a 500" do
    [ 1001, 2**63 ].each do |weight|
      patch "#{deliverable_path("PROJ-93.1")}.json", params: { weight: }.to_json, headers: JSON_HEADERS

      assert_response :unprocessable_content, weight
      assert_equal [ "validation", "peso: use um inteiro de 1 a 1000" ], response.parsed_body["error"].values_at("code", "message")
    end
    assert_equal 3, deliverables(:contratos).reload.weight
  end

  test "marks a deliverable done today with one button, and reopens it" do
    patch deliverable_state_path("PROJ-93.1"), params: { deliverable: { state: "feito" } }, headers: PAGE
    assert_equal [ "feito", Date.new(2026, 12, 14) ], deliverables(:contratos).reload.values_at(:state, :done_on)
    assert_equal "PROJ-93.1 agora está feito.", flash[:notice]

    patch deliverable_state_path("PROJ-93.1"), params: { deliverable: { state: "em-andamento" } }, headers: PAGE
    assert_equal [ "em-andamento", nil ], deliverables(:contratos).reload.values_at(:state, :done_on)
  end

  test "lets an unattended run set a deliverable's state with its source, and refuses one without" do
    as_token("noturno") do
      patch "#{deliverable_state_path("PROJ-93.1")}.json", params: { state: "em-andamento" }.to_json, headers: JSON_HEADERS.merge("Authorization" => "Bearer noturno")
      assert_equal "validation", response.parsed_body.dig("error", "code")

      patch "#{deliverable_state_path("PROJ-93.1")}.json", params: { state: "em-andamento", prov: "doc", source: "SRC-0901" }.to_json,
        headers: JSON_HEADERS.merge("Authorization" => "Bearer noturno")
    end

    assert_response :success
    assert_equal "em-andamento", response.parsed_body.dig("data", "deliverable", "state")
  end

  private
    def as_token(name, &block)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        block.call
      end
    end

    def ticket_in
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1].tap { assert it, "the gate's dialog carries a ticket" }
    end

    # The lines the gate's dialog shows of the change, as the owner reads them.
    def preview_lines
      assert_match %r{<dialog id="gate-dialog"[^>]+data-gate="structural"}, response.body
      CGI.unescapeHTML(response.body[%r{<pre[^>]*data-gate-preview>(.*?)</pre>}m, 1].to_s).split("\n")
    end
end
