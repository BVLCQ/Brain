require "test_helper"

# `plan.tree` (spec/03 §5, issue 318): Planejamento's own address as JSON, for an agent that reads the plan before it proposes
# anything. Every presence reads it, it writes nothing, and a tree too big to send says what it left out.
class PlanTreeTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper, MachineZone

  test "answers the goals, projects and deliverables with the numbers the page shows" do
    get dev_session_path
    get "/planejamento.json"

    assert_response :success
    data = response.parsed_body["data"]
    assert_equal %w[ GOAL-91 GOAL-92 GOAL-93 ], data["goals"].map { it["code"] }

    goal = data["goals"].first
    assert_equal [ "Primeiro ponto sem sustos", "ativo", "2027-03-31", 31, 2 ], goal.values_at("title", "status", "horizon_on", "progress", "projects_total")
    assert_equal({ "pct" => 35, "note" => "a obra adiantou", "declared_on" => "2026-12-13" }, goal["declared_progress"])
    assert_equal({ "level" => "em-risco", "reason" => "PROJ-92.2 venceu há 1d (Cardápio e precificação)", "from" => "PROJ-92" }, goal["health"])

    reforma, cardapio = goal["projects"]
    assert_equal [ "PROJ-91", "Reforma da loja", "ativo", "voce", 25, nil, 0, 4 ],
      reforma.values_at("code", "title", "status", "owner", "progress", "declared_progress", "late", "deliverables_total")
    assert_equal({ "code" => "PROJ-91.3", "title" => "Forno misto instalado", "due_on" => "2026-12-18" }, reforma["next_due"])
    assert_equal 1, cardapio["late"]

    late = cardapio["deliverables"].last
    assert_equal [ "PROJ-92.2", "nao-iniciado", "2026-12-13", nil, 1, 0 ], late.values_at("code", "state", "due_on", "done_on", "days_late", "files")
    assert_equal %w[ TASK-0901 TASK-0905 ], data["outside_plan"].map { it["code"] }
    assert_equal [ { "goals" => 3, "projects" => 4, "deliverables" => 8, "outside_plan" => 2 }, false ], data.values_at("totals", "truncated")
    assert_not response.parsed_body.key?("warnings")
    assert_equal "3 objetivos · 4 projetos · 8 entregáveis.", response.parsed_body["summary"]
  end

  test "answers every presence the same tree, by the page's address and by brain_planning, and writes nothing" do
    get dev_session_path
    get "/planejamento.json"
    owners = response.parsed_body
    reset!

    %i[ read write relay unattended ].each do |kind|
      token = mcp_token(kind)
      assert_no_difference -> { Event.count }, kind do
        get "/planejamento.json", headers: { "Authorization" => "Bearer #{token}" }
        assert_equal owners, response.parsed_body, kind

        body, error = mcp_call("brain_planning", { action: "tree", params: {} }, token:)
        assert_equal [ owners, false ], [ body, error == true ], kind
      end
    end

    get "/planejamento.json"
    assert_response :unauthorized
  end

  test "narrows to the goal asked for in any form of its code, and refuses one Brain does not hold" do
    get dev_session_path

    [ "GOAL-92", "g92" ].each do |code|
      get "/planejamento.json", params: { objetivo: code }
      assert_equal [ [ "GOAL-92" ], [], 1 ], response.parsed_body["data"].then { [ it["goals"].map { |goal| goal["code"] }, it["outside_plan"], it["totals"]["goals"] ] }, code
    end

    [ "GOAL-999", "PROJ-91", "x\u2028y" ].each do |code|
      get "/planejamento.json", params: { objetivo: code }
      assert_response :not_found, code.inspect
      assert_equal "not_found", response.parsed_body.dig("error", "code")
    end

    get "/planejamento.json", params: { objetivo: "" }
    assert_equal 3, response.parsed_body.dig("data", "goals").size
    get "/planejamento.json", params: { goal: "GOAL-92" }
    assert_equal [ "usage", "goal" ], response.parsed_body["error"].values_at("code", "field")
  end

  test "answers a project's or a deliverable's address with that project's branch" do
    get dev_session_path

    [ "/planejamento/PROJ-92.json", "/planejamento/PROJ-92.2.json" ].each do |path|
      get path
      assert_response :success, path
      assert_equal [ [ "GOAL-91", [ "PROJ-92" ], 2 ] ], response.parsed_body.dig("data", "goals").map { [ it["code"], it["projects"].map { |project| project["code"] }, it["projects_total"] ] }, path
    end

    get "/planejamento/PROJ-999.json"
    assert_response :not_found
  end

  test "says what it left out of a tree too big to send, and how to read the rest" do
    get dev_session_path

    stub_const(PlanningTree::Listing, :LIMITS, PlanningTree::Listing::LIMITS.merge(projects: 1, deliverables: 2)) { get "/planejamento.json" }

    data = response.parsed_body["data"]
    assert_equal [ true, { "goals" => 0, "projects" => 3, "deliverables" => 6, "outside_plan" => 0 } ], data.values_at("truncated", "left_out")
    assert_equal [ 1, 2 ], data["goals"].first.then { [ it["projects"].size, it["projects_total"] ] }
    assert_match(/\AA árvore não coube inteira: .+ Peça um objetivo por vez/, response.parsed_body["warnings"].sole)

    stub_const(PlanningTree::Listing, :LIMITS, PlanningTree::Listing::LIMITS.merge(goals: 2, outside_plan: 1)) { get "/planejamento.json" }
    assert_equal %w[ GOAL-93 ], response.parsed_body.dig("data", "goals_left_out")
    plan, tasks = response.parsed_body["warnings"]
    assert_match(/goals_left_out/, plan)
    assert_match(/brain_actions/, tasks)
    open, = mcp_call("brain_actions", {}, token: mcp_token(:read))
    assert_equal %w[ TASK-0901 TASK-0905 ], open.select { it["project"].nil? }.map { it["id"] } & %w[ TASK-0901 TASK-0905 ], "where the warning sends him has them"

    stub_const(PlanningTree::Listing, :LIMITS, PlanningTree::Listing::LIMITS.merge(outside_plan: 1)) { get "/planejamento.json" }
    assert_match(/brain_actions/, response.parsed_body["warnings"].sole)
  end

  test "keeps the page as it was at the same address" do
    get dev_session_path

    get planning_path(objetivo: "G92")
    assert_response :success
    assert_select "[data-column=goals] a[aria-current=true]", text: /Parceria com produtores locais/
    get planning_path(objetivo: "GOAL-999")
    assert_response :success, "a code that names nothing opens the first goal, as before"
  end
end
