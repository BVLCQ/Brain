require "test_helper"

# With two agents connected, one rule says who runs a door, and all that is offered is about that one (#400): the check of the
# connector, the door's state on Conexões, what refuses a run, the gate he reads. Both agents and what they reach are fake.
class DoorAgentTest < ActionDispatch::IntegrationTest
  include MachineZone, FakeCalendar, FakeDocs

  PAGE = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1/foco" }.freeze

  setup do
    travel_to Current.zone.parse("2026-12-14 12:00")
    Harness.delete_all
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    get dev_session_path
  end

  [ %w[ hermes claude-code ], %w[ claude-code hermes ] ].each do |order|
    test "the agent that answers the check is the one that runs the doors: #{order.join(", then ")}" do
      order.each { connect_agent it }
      check_with DoorSetting.of(%w[ docs focus ]).flat_map(&:tools)
      assert_equal "claude-code", Connections::Probe.latest("google").harness.slug

      acting_as(:owner) { Extension.turn_on("focus") }
      get settings_connections_path
      %w[ docs focus ].each do |door|
        assert_select "li[data-door=#{door}][data-door-state=available]", text: /agente Claude Code, que é quem usa esta porta/
      end

      open_the_drive
      export = to_drive
      assert_match(/, pelo agente Claude Code\z/, fresh(export).destination)
      send_it export
      open_the_calendar
      acting_as(:owner) { Focus::Plan.make }
      ask_for_the_calendar
      assert_match "a sua agenda principal do Google, pelo agente Claude Code", response.body
      accept_it.execute_now

      assert_equal %w[ calendar_events calendar_look drive_doc ], EgressEntry.door_runs.pluck(:kind).uniq.sort
      assert_equal %w[ claude-code ], EgressEntry.door_runs.map { it.harness.slug }.uniq
    end
  end

  test "what another agent has says nothing of the one that runs the doors: neither available, nor refused for it" do
    other = another_agent
    open_the_drive
    export = to_drive
    probed DoorSetting.of([ "docs" ]).sole.tools, by: harness("claude-code")
    state("docs") { assert_equal "available", it }

    leaves harness("claude-code")
    state("docs") { assert_equal "other", it }
    assert_select "li[data-door=docs]", text: /respondida pelo Claude Code, e quem usa as portas agora é o Outro Claude Code/
    assert_select "nav[aria-label='Conexões'] span.text-xs", text: "ainda não sondado"

    probed %w[ mcp__claude_ai_Google_Drive__search_files ], by: harness("claude-code")
    assert_nil fresh(export).trouble, "the tools the other one lacks are no reason"
    probed %w[ mcp__claude_ai_Google_Drive__search_files ], by: other
    assert_match(/o conector não tem mais/, fresh(export).trouble)
    state("docs") { assert_equal "unavailable", it }
  end

  test "says that nobody runs the doors, or that nobody wrote down who answered" do
    connect_agent
    Connections::Probe.create!(connection: "google", status: "ok", tools: [])
    state("docs") { assert_equal "other", it }
    assert_select "li[data-door=docs]", text: /não sabe qual agente respondeu/

    probed DoorSetting.of([ "docs" ]).sole.tools
    leaves harness("claude-code")
    connect_agent "hermes"
    state("docs") { assert_equal "nobody", it }
    assert_select "li[data-door=docs]", text: /Nenhum agente conectado/
  end

  test "his yes was to one agent: when another runs the door by then, the export stays and he is asked again" do
    another_agent
    open_the_drive
    export = to_drive
    run = approve(export)
    leaves harness("claude-code")
    run.execute_now

    assert_equal [ "falhou", I18n.t("exports.drive.moved", code: export.code) ], [ run.reload.status, run.steps.sole.message ]
    assert_empty docs
    assert_match(/, pelo agente Outro Claude Code\z/, fresh(export).destination)
  end

  test "his yes was to one agent: when another runs the door by then, nothing goes to the calendar" do
    another_agent
    open_the_calendar
    acting_as(:owner) { Focus::Plan.make }
    ask_for_the_calendar
    run = accept_it
    leaves harness("claude-code")
    run.execute_now

    assert_equal [ "falhou", "O seu sim foi para o Claude Code, e quem usa esta porta agora é o Outro Claude Code. Veja de novo e aprove. Nada foi iniciado." ], [ run.reload.status, run.steps.sole.message ]
    assert_empty turns
    ask_for_the_calendar
    assert_match "pelo agente Outro Claude Code", response.body
  end

  test "the setup says whose connector the answer is, and that of the others connected Brain knows nothing" do
    connect_agent
    check_with Source::Kind.find("gcal").tools_for("claude-code")
    get "/configuracao/conectores"
    assert_select "[data-finding=gcal][data-found=true]"
    assert_select "[data-connector-only]", 0

    connect_agent "hermes"
    get "/configuracao/conectores"
    assert_select "[data-connector-only]", text: /só do Claude Code.*Hermes/m
  end

  private
    def harness(slug) = Harness.find_by!(slug:)

    # A second agent that can be held to a door's tools, connected after the first.
    def another_agent
      connect_agent
      Harness.create!(harness("claude-code").attributes.except("id", "slug", "name").merge("slug" => "outro-claude", "name" => "Outro Claude Code"))
    end

    def leaves(harness) = harness.update_columns(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)

    def check_with(tools)
      @harness_machine.install_program("claude-code")
      @harness_machine.answer = ->(_call) { answered({ tools: tools.uniq.map { { name: it, inputs: [] } } }) }
      acting_as(:owner) { Connections::Kinds.start_probe }.execute_now
    end

    def state(door)
      get settings_connections_path
      yield css_select("li[data-door=#{door}]").sole["data-door-state"]
    end

    def ask_for_the_calendar
      plan = Focus::Plan.proposed
      @asked = { code: plan.code, seal: plan.digest }
      post "/focus/apply", params: @asked, headers: PAGE
      assert_response :unprocessable_content
    end

    def accept_it
      post "/focus/apply", params: @asked.merge(gate: { ticket: response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1] }), headers: PAGE
      assert_response :see_other
      Run.where(kind: "calendar_send").last
    end
end
