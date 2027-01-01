require "test_helper"

# A day and a month typed with no year (P4-17), on every face that takes one: what is due looks ahead, what was done looks back,
# the owner's page shows the reading before he saves, and whoever calls with no page is told the year in the answer. Today is
# Monday 14 December 2026.
class YearlessDaysTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper, MachineZone

  setup :let_agents_bring_all

  PROVENANCE = { prov: "observado", source: "SRC-0001" }.freeze
  QUOTE = "pode fazer isso"
  CALLERS = {
    owner: nil,
    relay: { scopes: %w[ read write relay ], body: { quote: QUOTE } },
    agent: { scopes: %w[ read write ], body: PROVENANCE.merge(due_reason: "a licença sai no meio do mês") },
    unattended: { scopes: %w[ read write ], presence: "unattended", body: PROVENANCE.merge(due_reason: "a licença sai no meio do mês") }
  }.freeze

  test "opens a task for the January to come, and tells the year to every caller" do
    CALLERS.each_key do |who|
      call :post, tasks_path, { title: "Renovar a licença #{who}", due: "15/01" }, who

      assert_response :created, response.body
      assert_equal "2027-01-15", response.parsed_body.dig("data", "task", "due_on"), who
      assert_equal [ taken("due", "15/01", "15/01/2027") ], response.parsed_body["warnings"], who
    end
  end

  test "tells the year beside the other warnings, and says nothing of a day whose year was typed or left out of the question" do
    call :patch, task_path("TASK-0901"), { due: "21/12" }, :agent
    waits, year = response.parsed_body["warnings"]
    assert_match(/o prazo de TASK-0901 é do dono/, waits)
    assert_equal taken("due", "21/12", "21/12/2026"), year

    [ "15/01/2027", "2027-01-15", "sex", "amanhã", "" ].each do |due|
      call :patch, task_path("TASK-0901"), { due: }, :relay
      assert_response :success
      assert_not response.parsed_body.key?("warnings"), due.inspect
    end
  end

  test "reads a goal's horizon and a deliverable's due ahead, and the day a deliverable was done behind" do
    call :post, project_deliverables_path("PROJ-91"), { title: "Alvará renovado", due: "15/01" }, :relay
    assert_equal [ "2027-01-15", [ taken("due", "15/01", "15/01/2027") ] ], [ response.parsed_body.dig("data", "deliverable", "due_on"), response.parsed_body["warnings"] ]

    call :patch, goal_path("GOAL-91"), { horizon: "30/06", reason: "a obra atrasou", quote: "ok" }, :relay
    assert_equal [ "2027-06-30", [ taken("horizon", "30/06", "30/06/2027") ] ], [ response.parsed_body.dig("data", "goal", "horizon_on"), response.parsed_body["warnings"] ]

    call :patch, deliverable_state_path("PROJ-93.1"), { state: "feito", on: "20/12" }, :relay
    assert_equal [ "2025-12-20", [ taken("on", "20/12", "20/12/2025") ] ], [ response.parsed_body.dig("data", "deliverable", "done_on"), response.parsed_body["warnings"] ]
  end

  test "answers a mark that takes no day, whatever was typed for one" do
    %w[ 31/02 20/12 ].each do |typed|
      call :patch, deliverable_state_path("PROJ-93.1"), { state: "em-andamento", on: typed }, :relay

      assert_response :success, response.body
      assert_not response.parsed_body.key?("warnings"), typed
    end
  end

  test "tells the year through /mcp, and of a fact inside an artifact" do
    answer, = mcp_call("brain_tasks", { action: "open", params: { title: "Renovar a licença da fachada", due: "15/01", quote: QUOTE } }, token: mcp_token(:relay))
    assert_equal [ taken("due", "15/01", "15/01/2027") ], answer["warnings"]

    fact = { command: "actions.open", params: { title: "Levar a vistoria à prefeitura", due: "15/01", due_reason: "o texto diz" } }
    call :post, document_artifact_path("SRC-0904"), { kind: "conector", title: "Slack: a vistoria", facts: [ fact ] }, :agent, except: :due_reason
    assert_equal [ taken("due", "15/01", "15/01/2027") ], response.parsed_body.dig("data", "facts", 0, "warnings")
  end

  test "shows the owner the year before he saves, and keeps the day it showed" do
    get "/dev/session"
    get form_preview_path(format: :json), params: { kind: "due", text: "15/01" }
    assert_equal [ "2027-01-15", "sex 15/01/2027 · em 32 dias" ], response.parsed_body["data"].values_at("value", "label")

    post tasks_path, params: { task: { title: "Renovar a licença da fachada", due: "15/01" } }
    assert_equal Date.new(2027, 1, 15), Task.find_by!(title: "Renovar a licença da fachada").due_on
  end

  test "asks the server to read Feito em as a day that passed" do
    get "/dev/session"
    get edit_deliverable_state_path("PROJ-93.1")
    assert_select "input[name='deliverable[on]'][data-form-preview-kind=past]"
    assert_select "[data-form-preview=on]", text: "em branco é hoje"

    get form_preview_path(format: :json), params: { kind: "past", text: "ontem" }
    assert_equal [ "2026-12-13", "dom 13/12 · ontem" ], response.parsed_body["data"].values_at("value", "label")

    patch deliverable_state_path("PROJ-93.1"), params: { deliverable: { state: "feito", on: "amanhã" } }, headers: { "Accept" => "text/html" }
    assert_response :unprocessable_content
    assert_select "[data-field=on] [data-field-error]", text: "data não reconhecida: 'amanhã' (hoje · ontem · sex · 14/12 · 2026-12-14)"
  end

  private
    def taken(field, typed, day)
      "#{field}: «#{typed}», sem ano, foi lido como #{day}. Se era de outro ano, mande de novo com o ano."
    end

    def call(verb, path, body, who, except: nil)
      if (caller = CALLERS.fetch(who))
        body = caller[:body].except(*(:due_reason unless body.key?(:due)), *except).merge(body)
        Brain::BearerAuth.with_tokens("t" => { scopes: caller[:scopes], presence: caller.fetch(:presence, "agent") }) do
          process verb, "#{path}.json", params: body.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
        end
      else
        get "/dev/session"
        process verb, "#{path}.json", params: body.to_json, headers: { "Content-Type" => "application/json" }
      end
    end
end
