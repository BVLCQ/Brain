require "test_helper"

# Desfazer on the plan, over requests (issue 386): the wizard's one press over a tree, the refusal that names what came later, and
# what the drawer says before he presses.
class PlanUndoTest < ActionDispatch::IntegrationTest
  PATH = "/configuracao/planejamento"
  TREE = { "0" => { title: "Encomendas para festas", projects: { "0" => { title: "Cardápio de festas", deliverables: { "0" => { title: "Tabela de preços" } } } } },
    "1" => { title: "Domingos", projects: { "0" => { title: "Café da manhã" } } } }.freeze
  PLAN = %w[ Goal.count Project.count Deliverable.count PlanChange.count Event.count ].freeze

  setup { get dev_session_path }

  test "takes the wizard's tree back in one press, and brings each goal back whole from the drawer" do
    undo = plant
    press undo
    assert_match(/\ADesfeito: /, flash[:notice])
    assert_empty Goal.where(code: %w[ GOAL-1 GOAL-2 ])

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "[data-undo-leaves-out]", count: 0
    Event.where(action: "goal_removed").each { press [ it.id ] }
    assert_equal %w[ PROJ-1 PROJ-1.1 ], Goal.find_by!(code: "GOAL-1").projects.flat_map { [ it.code, *it.deliverables.pluck(:code) ] }
    assert_equal "Café da manhã", Goal.find_by!(code: "GOAL-2").projects.sole.title
  end

  test "refuses the wizard's Desfazer whole, and says who did what to which code" do
    undo = plant
    Current.set(presence: "agent", actor_kind: "agent", actor_name: "claude-code", quote: "pode criar, sim", via: "mcp") { Goal.find_by!(code: "GOAL-2").add_project(title: "Pão de queijo") }

    assert_no_difference(PLAN) { press undo }
    assert_equal "GOAL-2 mudou depois disto, e desfazer levaria as mudanças junto: Agente claude-code adicionou o projeto PROJ-3. Nada foi desfeito: " \
      "em Atividade, desfaça antes cada uma delas ou, em Planejamento, use Remover em GOAL-2, que mostra tudo o que sai com ele.", flash[:alert]
  end

  test "opens both ways again once he undid what the toast named: the goal's Desfazer, and Remover" do
    { "GOAL-1" => ->(event) { press [ event.id ] }, "GOAL-2" => ->(event) { remove event.code } }.each do |code, leave|
      goal = acting_as(:owner) { Goal.add(title: "Feira #{code}") }
      project = acting_as(:owner) { goal.add_project(title: "Barraca") }
      deliverable = acting_as(:agent) { project.add_deliverable(title: "Toldo", prov: "observado", source: "conversa") }

      press [ goal.events.sole.id ]
      assert_match(/#{deliverable.code}.*#{project.code}/, flash[:alert])
      press [ deliverable.events.sole.id ]
      press [ project.events.sole.id ]
      assert_match(/\ADesfeito: /, flash[:notice])

      leave.(goal.events.sole)
      assert_nil flash[:alert]
      assert_not Goal.exists?(code:)
    end
  end

  test "names what rests on the goal, few of many, in a toast that fits its cookie" do
    undo = plant
    acting_as(:owner) { 30.times { |n| Win.record(title: "#{n} #{"pão " * 60}", ref: "PROJ-1") } }

    press undo
    assert_match(/\AGOAL-1 já tem histórico, que desfazer apagaria\. O que veio depois: (Você [^;]*WIN-\d+; ){5}e mais 25\. Nada foi desfeito/, flash[:alert])
  end

  test "says before the press what an older removal cannot bring back" do
    goal = acting_as(:owner) { Goal.add(title: "Feira").tap { |goal| 7.times { |n| goal.add_project(title: "Barraca #{n}") } } }
    goal.define_singleton_method(:inside) { nil }
    acting_as(:owner) { goal.remove }

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "tr:has([data-undo-leaves-out])", count: 1 do
      assert_select "[data-undo-leaves-out]", text: "Desfazer traz de volta só GOAL-1, sem o que havia dentro (PROJ-1, PROJ-2, PROJ-3, PROJ-4, PROJ-5, e mais 2): " \
        "esta remoção é de uma versão antiga, que não guardava isso."
      assert_select "button", text: "Desfazer"
    end
  end

  test "keeps what a removal took out of the drawer's details, but for the codes" do
    acting_as(:owner) do
      goal = Goal.add(title: "Feira").tap { it.add_project(title: "Barraca do Heitor") }
      goal.projects.sole.tap { it.add_deliverable(title: "Toldo") }.remove
      goal.reload.add_project(title: "Barraca")
      goal.remove
    end

    get activity_path, headers: { "Turbo-Frame" => "activity_entries" }
    assert_select "dd", text: /"removed":\["PROJ-1.1"\]/
    assert_select "dd", text: /"removed":\["PROJ-2"\]/
    assert_select "dd", text: /"inside"/, count: 0
  end

  test "names the changes and their events to whoever asks by JSON" do
    goal = acting_as(:owner) { Goal.add(title: "Feira") }
    later = acting_as(:owner) { goal.add_project(title: "Barraca") }.events.sole

    post event_undo_path(goal.events.sole, format: :json), as: :json
    assert_response :unprocessable_content
    assert_match "goal_added: GOAL-1 mudou depois disso, e desfazer levaria as mudanças junto: PROJ-1 (project_added, evento #{later.id})", response.parsed_body.dig("error", "message")
  end

  private
    # The tree through its gate, and the events its toast's Desfazer sends.
    def plant
      post PATH, params: { tree: { goals: TREE } }
      ticket = css_select("input[name='gate[ticket]']").first["value"]
      post PATH, params: { tree: { goals: TREE, reason: "o plano do ano" }, gate: { ticket: } }
      flash[:undo].tap { assert_equal 2, it.size, "each goal; his approval, spent on them, has no undo of its own" }
    end

    # Remover, through its gate.
    def remove(code)
      delete goal_path(code)
      ticket = css_select("input[name='gate[ticket]']").first["value"]
      delete goal_path(code), params: { goal: { reason: "criado por engano" }, gate: { ticket: } }
      assert_redirected_to planning_path
    end

    def press(ids)
      post event_undo_path(ids.last), params: { together: ids[0...-1].presence }.compact, headers: { "Referer" => "http://127.0.0.1#{PATH}" }
      assert_response :see_other
    end
end
