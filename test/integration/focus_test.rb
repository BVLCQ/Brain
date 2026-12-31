require "test_helper"

# Foco on both faces (P6-02b; spec/04 §4, spec/06 §3, the owner's pick A of `foco`): the page says what it knows and what it does
# not, each change is posted through the Core's one door and lands on `/foco` with its Desfazer, every presence is held to its
# own, and with the extension off all of it is gone and nothing is lost. Read on Monday 14 December 2026.
class FocusPageTest < ActionDispatch::IntegrationTest
  include MachineZone, TaskTestHelper, McpCalls

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/foco" }.freeze

  setup do
    acting_as(:owner) { extensions(:focus).turn_on }
    Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
    get dev_session_path
  end

  test "plans the week from the page, draws it, and takes it back with the toast's Desfazer" do
    unplanned = acting_as(:owner) { Task.open(title: "Medir a vitrine nova") }
    get "/foco"
    assert_select "[data-command=focus-plan]", text: "Planejar semana"
    assert_select "[data-empty] h2", text: "Nenhum plano ainda"

    post "/focus/plan", headers: PAGE
    assert_redirected_to "/foco"
    follow_redirect!
    assert_no_broken_text
    assert_select "#toasts", text: /Plano da semana pronto/
    assert_select "[data-focus-week] h3", 7
    assert_equal [ "22:00–23:30 TASK-0908", "08:00–08:30 TASK-0908", "08:45–10:15 TASK-0901" ], css_select("[data-focus-block]").map { it.text.squish[/\A\S+ \S+/] }
    assert_select "[data-focus-summary]", text: /3 blocos, 3h30 de foco/
    assert_select "[data-focus-incomplete] .b-code", text: unplanned.code

    form = css_select("#toasts form[action*='/desfazer']").sole
    post form["action"]
    assert_nil Focus::Plan.proposed
  end

  test "says where the calendar stands: never read, not understood, old, and up to when" do
    plan
    { nil => [ "none", /ainda não leu a sua agenda/ ], "terça: visita" => [ "unreadable", /não conseguiu entender/ ] }.each do |text, (trouble, words)|
      snapshot text if text
      get "/foco"
      assert_select "[data-focus-agenda=#{trouble}]", text: words
      assert_select "[data-focus-read]", 0
    end

    snapshot({ events: [ { summary: "<b>Fiscal</b>", start: "2026-12-15T10:00", end: "2026-12-15T11:00" }, { summary: "Sem hora" } ] }.to_json)
    get "/foco"
    assert_select "[data-focus-agenda]", 0
    assert_select "[data-focus-read]", text: /Agenda lida em 14\/12, 12:00.*é de 15\/12.*1 compromisso veio sem horário ou se repete sem dizer os dias/m
    assert_select "[data-busy='10:00–11:00']", text: /<b>Fiscal<\/b>/
    assert_select "[data-focus-changed=agenda]"

    travel 2.days
    get "/foco"
    assert_select "[data-focus-agenda=old]", text: /lida em 14\/12, 12:00 e pode ter mudado/
  end

  test "gives the plan as a file he imports, and says Brain cannot undo it there" do
    get "/foco"
    assert_select "[data-focus-calendar]", 0
    plan
    get "/foco"

    link = css_select("a[data-command=focus-file]").sole
    assert_equal "focus-0001.ics", link["download"]
    kind, content = link["href"].split(",", 2)
    assert_equal "data:text/calendar;charset=utf-8;base64", kind
    assert_equal 3, Base64.strict_decode64(content).scan("BEGIN:VEVENT").size
    assert_select "[data-focus-calendar]", text: /é você que o importa/
    assert_select "[data-focus-file-undo]", text: /não sabe se você importou e não desfaz nada lá/

    body, error = mcp_call("brain_focus", { action: "file", params: {} }, token: mcp_token(:read))
    assert_not error
    assert_equal [ "FOCUS-0001", "focus-0001.ics", 3 ], body["data"].values_at("plan", "name", "events")

    travel 5.days
    get "/foco"
    assert_select "[data-focus-calendar]", 0
  end

  test "asks for the shifts first when there are none" do
    Shift.delete_all
    get "/foco"

    assert_select "[data-empty] a[href='/configuracoes/rotina']", text: "Definir turnos"
    assert_select "[data-command=focus-plan]", 0
  end

  test "opens Ajustar with the block as it is, moves it, and answers a refusal with the form as he left it" do
    plan
    get "/focus/move", params: { plan: "FOCUS-0001", block: 3 }
    assert_select "dialog#form-dialog" do
      assert_select "select[name=day] option[selected]", text: "ter 15/12"
      assert_select "select[name=day] option", 7
      assert_select "input[name=start][value='08:45']"
      assert_select "input[name=end][value='10:15']"
    end
    seal = css_select("dialog input[name=seal]").sole["value"]

    post "/focus/move", params: { plan: "FOCUS-0001", block: 3, seal:, start: "13:00", end: "14:00" }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "[data-field=start] [data-field-error]", text: "esse horário está fora dos seus turnos"
    assert_select "input[name=start][value='13:00']"
    assert_select "select[name=day] option[selected]", text: "ter 15/12" # a field he did not touch stays the block's
    assert_select "fieldset[data-field=start][data-form-original*='08:45']"

    post "/focus/move", params: { plan: "FOCUS-0001", block: 3, seal:, start: "10:00", end: "11:30" }, headers: PAGE
    assert_redirected_to "/foco"
    follow_redirect!
    assert_select "[data-focus-block='3']", text: /10:00–11:30/

    post "/focus/take_out", params: { plan: "FOCUS-0001", block: 3, seal: }, headers: PAGE
    assert_response :unprocessable_content
    assert_match "mudou desde que você abriu", response.body
    [ { start: "25:00" }, { start: "ontem" }, { day: "amanhã" }, { day: "1" * 200 }, { block: 9 } ].each do |typed|
      post "/focus/move", params: { plan: "FOCUS-0001", block: 3, seal: proposed.digest, **typed }, headers: PAGE
      assert_response :unprocessable_content, typed.inspect
    end
  end

  test "gives the way to the plan of now when the refusal is about the plan, and not when it is about a field" do
    plan
    seal = proposed.digest
    acting_as(:owner) { proposed.move(3, seal:, starts_at: Current.zone.parse("2026-12-15 11:00"), ends_at: Current.zone.parse("2026-12-15 12:00")) }

    post "/focus/move", params: { plan: "FOCUS-0001", block: 3, seal:, start: "10:00", end: "11:30" }, headers: PAGE
    assert_response :unprocessable_content
    assert_select "[data-form-error]", text: /o plano mudou desde que você abriu/ do
      assert_select "a[href='/foco']", text: "Ver como está agora"
    end
    assert_select "dialog input[name=seal][value='#{seal}']", 1, "the old seal never becomes the new plan's by itself"

    post "/focus/move", params: { plan: "FOCUS-0001", block: 3, seal: proposed.digest, start: "13:00", end: "14:00" }, headers: PAGE
    assert_select "[data-field=start] [data-field-error]"
    assert_select "[data-form-error], dialog a[href='/foco']:not(.btn)", 0
  end

  test "shows an older plan as it was, with nothing to press, and no page for a plan there never was" do
    plan
    tasks(:forno).update!(effort_minutes: 30)
    plan
    get "/foco/FOCUS-0001"

    assert_select "[data-focus-old] a[href='/foco']"
    assert_select "[data-focus-block]", 3
    assert_select "[data-command^=focus-], #focus-drag, .b-week-edge", 0
    get "/foco/FOCUS-0404"
    assert_response :not_found
    [ "/foco?bloco[]=1", "/foco?bloco=99", "/focus/move?plan[]=x&block[]=1" ].each { get(it) && assert_response(:success, it) }
  end

  test "puts the next blocks on Início, and nothing there while there is no plan" do
    get root_path
    assert_select "[data-home-block='focus.week']", 0

    plan
    get root_path
    assert_select "[data-home-block='focus.week']" do
      assert_select "h2", text: "Foco da semana"
      assert_select "[data-focus-block]", 3
      assert_select "a[href='/foco']", text: "Ver a semana"
    end
  end

  test "goes away whole with the extension, and comes back with the plan it had" do
    plan
    acting_as(:owner) { extensions(:focus).turn_off }

    get "/foco"
    assert_response :not_found
    assert_select "nav a[href='/foco']", 0
    get root_path
    assert_select "[data-home-block='focus.week']", 0
    assert_no_difference -> { Focus::Plan.count } do
      post "/focus/plan", headers: PAGE
      assert_response :not_found
    end

    acting_as(:owner) { extensions(:focus).turn_on }
    get "/foco"
    assert_select "[data-focus-plan='FOCUS-0001']"
  end

  test "answers an agent over MCP: it plans and shows, never moves, and an unattended run does neither" do
    body, error = mcp_call("brain_focus", { action: "plan", params: {} }, token: mcp_token(:write))
    assert_not error, body.inspect
    assert_equal [ "FOCUS-0001", 3, "none" ], body["data"].then { [ it["plan"], it["blocks"].size, it.dig("calendar", "trouble") ] }
    seal = body.dig("data", "seal")

    moved = { action: "move", params: { plan: "FOCUS-0001", block: 3, seal:, start: "10:00", end: "11:30" } }
    body, error = mcp_call("brain_focus", moved, token: mcp_token(:write))
    assert error
    assert_equal "gate_required", body.dig("error", "code")
    body, error = mcp_call("brain_focus", { action: "show", params: {} }, token: mcp_token(:read))
    assert_not error
    assert_equal "2026-12-15T08:45:00-03:00", body.dig("data", "blocks", 2, "starts_at")

    declared = Brain::Commands::Catalog.entries.find { it.name == "focus.plan" }.declaration.presence
    assert_equal [ "allowed", "forbidden_presence" ], declared.values_at("agent", "unattended")
  end

  test "takes no schedule from anybody" do
    body, error = mcp_call("brain_focus", { action: "plan", params: { blocks: [ { task: "TASK-0901" } ] } }, token: mcp_token(:write))

    assert error
    assert_equal "usage", body.dig("error", "code")
  end

  private
    def plan
      Current.zone = ActiveSupport::TimeZone[MachineZone::ZONE]
      acting_as(:owner) { Focus::Plan.make }
    end

    def proposed = Focus::Plan.proposed

    def snapshot(content)
      acting_as(:agent) { Original.snapshot(key: "gcal-semana", content:, source: "gcal-semana") }
    end
end
