require "test_helper"

# What a door's run holds of his connector (P4-13h; ADR-0007's amendment, Q-70 B). One he approved loads it, with that door's tools alone;
# one with nobody present keeps the strict flag of before until P4-13i, and says so plainly. The agent, the calendar and the Drive are
# fake: no connector was seen by any of these runs.
class DoorConnectorTest < ActionDispatch::IntegrationTest
  include MachineZone, ConnectedAgent, ConnectorsAlone

  CODE = "OPP-0091"
  HIDDEN = "não deu certo, e, numa rodada do Auto-sync, o Brain ainda não libera o conector do Google para ele."

  setup do
    travel_to Current.zone.parse("2026-12-14 12:00")
    @program = @harness_machine.install_program("claude-code")
    get dev_session_path
  end

  test "ships with nobody present kept apart from his connector, in one line of code that nothing running can change" do
    assert_equal false, Doors::AgentRun::CONNECTORS_ALONE, "turning it on is P4-13i's, after he watched: docs/plan/checklists/P4-13.md, part h"
    assert_not Doors::AgentRun.connectors_alone?

    sources = Dir[Rails.root.join("{app,lib,extensions,config,bin,db}/**/*.{rb,rake,yml,erb,jbuilder}")].to_h { [ Pathname(it).relative_path_from(Rails.root).to_s, File.read(it).lines.grep_v(/\A\s*#/).join ] }
    assert_equal({ "app/models/doors/agent_run.rb" => [ "  CONNECTORS_ALONE = false\n", "    def connectors_alone? = CONNECTORS_ALONE\n" ] },
      sources.transform_values { |source| source.lines.grep(/CONNECTORS_ALONE/) }.reject { |_, lines| lines.empty? })
    assert_equal %w[ app/models/connections/kinds.rb ], sources.select { |_, source| source.match?(/with_connectors: true/) }.keys - %w[ app/models/doors/agent_run.rb ]
    # Two runs have it whoever asks, and both answer to his voice: the one he approved, and the one he asked for at one press.
    asked = sources["app/models/doors/agent_run.rb"].split(/^    def /).select { it.include?("with_connectors: true") }
    assert_equal %w[ call interactive ], asked.map { it[/\A\w+/] }
    assert_equal %w[ authorize authorize_interactive ], asked.map { it[/^\s+Autonomy::Policy\.(\w+)\(/, 1] }
  end

  # A turn is handed some of its door's tools, whichever they are, so every choice of each door's is every act there is or will be.
  test "refuses every other door's writing tools and never one the run was handed: any door of the registry, any act, any server's name" do
    connect_agent
    doors = Brain::Extensions.registry.entries(:door).select { it.attributes[:tools].present? }
    assert_equal %w[ docs focus opportunity_drive ], doors.map(&:key).sort
    writers = Source::Kind.write_tools

    doors.each do |door|
      own = door.attributes[:tools].map { it.split("__").last }
      acts = (1..own.size).flat_map { own.combination(it).to_a }
      acts.product(%w[ claude_ai_Google_Drive outro_servidor google-2 ]).each do |act, server|
        handed = act.map { "mcp__#{server}__#{it}" }
        argv = restriction(handed).argv
        assert_equal handed, given(argv, "--allowedTools")
        refused = given(argv, "--disallowedTools")
        assert_empty refused.select { |pattern| handed.any? { File.fnmatch?(pattern, it) } }, "#{door.key}: #{act}"
        assert_equal (writers - act).map { "mcp__*__#{it}" } + Harness::Restriction::PUBLISHERS, refused, "#{door.key}: #{act}"
      end
      assert_predicate writers - own, :any?, "another door's tool is among them"
    end
  end

  # Windows takes 32,767 characters in a line, each argument between quotation marks and apart from the next. The two paths are a person's there.
  test "leaves room in a command line for the longest prompt beside any door's arguments" do
    connect_agent
    rest = Brain::Extensions.registry.entries(:door).filter_map { it.attributes[:tools].presence }.map do |tools|
      restriction(tools.map { |tool| "mcp__claude_ai_Google_Drive__#{tool.split("__").last}" }).argv.drop(1).sum { it.length + 3 + it.count('"') }
    end
    assert_operator rest.max, :>, 5_000
    assert_operator Harness::Restriction::LINE_MAX + rest.max + 400, :<, 32_767
  end

  test "a Doc he approved goes with his connector loaded, by exact arguments: what it needs of that door's tools, dontAsk, no hook, no Brain" do
    connect_agent
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    docs = DoorSetting.find_by!(door: "docs")
    payload = { "kind" => "drive_doc", "title" => "Relatório da semana", "content" => "# Pão de queijo\n", "document" => "1DocDaPadaria_demo", "expects" => "rev-1", "create_if_gone" => true }
    acting_as(:owner) { Approval.grant(docs, via: "ui", payload:) }
    config = nil
    @harness_machine.answer = ->(call) { config = JSON.parse(File.read(File.join(call.chdir, "brain-mcp.json"))); FakeHarnessMachine::SILENT }
    acting_as(:owner) { Doors::AgentRun.call("docs", payload:) }

    call = calls.sole
    handed = docs.tools - %w[ mcp__claude_ai_Google_Drive__trash_file ]
    writers = Source::Kind.write_tools - %w[ create_file update_doc ]
    assert_includes writers, "trash_file"
    assert_equal [ @program, "-p", call.argv[2], "--output-format", "json", "--setting-sources=", "--mcp-config", File.join(call.chdir, "brain-mcp.json"), "--tools", "",
      "--allowedTools", *handed, "--disallowedTools", *writers.map { "mcp__*__#{it}" }, *Harness::Restriction::PUBLISHERS, "--settings", '{"disableAllHooks":true,"enableArtifact":false}',
      "--permission-mode", "dontAsk" ], call.argv
    assert_equal({ "mcpServers" => {} }, config)
  end

  test "a Doc he approved is handed no tool that trashes, and is refused it by name (J-09)" do
    connect_agent
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) }
    docs = DoorSetting.find_by!(door: "docs")
    @harness_machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    { nil => %w[ read_doc create_file ], "1DocDaPadaria_demo" => %w[ read_doc update_doc get_file_metadata ] }.each do |document, needed|
      payload = { "kind" => "drive_doc", "title" => "Receita do pão", "content" => "# Pão\n", "folder" => "pasta-demo", "document" => document, "expects" => "rev-1", "create_if_gone" => false }
      acting_as(:owner) do
        Approval.grant(docs, via: "ui", payload:)
        Doors::AgentRun.call("docs", payload:)
      end
      argv = calls.last.argv
      assert_equal needed, given(argv, "--allowedTools").map { it.split("__").last }
      assert_includes given(argv, "--disallowedTools"), "mcp__*__trash_file"
    end
  end

  test "his calendar: what he approves loads the connector, and a round's removal keeps the strict flag" do
    calendar = open_his_calendar
    assert_operator calls.size, :>=, 2, "a look, and what writes"
    assert calls.all? { loads?(it) }

    @harness_machine.calls.clear
    close_a_task
    assert_equal "1 bloco de tarefa fechada tirado da agenda.", calendar.round
    assert_equal [ true ], calls.map { strict?(it) }.uniq
    assert_equal 3, calls.size

    @harness_machine.calls.clear
    close_a_task
    with_connectors_alone { assert_match(/tirados? da agenda/, calendar.round) }
    assert_equal [ true ], calls.map { loads?(it) }.uniq, "as P4-13i would make it"
  end

  test "a round whose agent does not see the calendar skips its step, says why once, on the page too, and asks no agent again for a week" do
    calendar = open_his_calendar
    close_a_task
    @harness_machine.calls.clear
    blind

    said = assert_raises(Run::Skipped) { calendar.round }.message
    assert_includes said, HIDDEN
    assert_equal 1, calls.size
    assert_equal [ said, 1 ], [ assert_raises(Run::Skipped) { calendar.round }.message, calls.size ], "no agent is asked again"
    get "/foco"
    assert_select "[data-focus-sync-hidden]", text: said
    assert_select "[data-focus-sync-waiting]", 0

    travel 8.days
    assert_nil Brain::Extensions::Calendar.hidden("focus"), "after that one looks again"
    travel_back
  end

  test "one agent that does not see the calendar never silences another that runs the doors" do
    calendar = open_his_calendar
    close_a_task
    blind
    assert_raises(Run::Skipped) { calendar.round }
    first = harnesses(:claude_code)
    assert_predicate Brain::Extensions::Calendar.hidden("focus"), :present?

    Harness.create!(first.attributes.except("id", "slug", "name").merge("slug" => "outro-claude", "name" => "Outro Claude Code"))
    first.update_columns(mcp_registered: false, cli_installed: false, skill_installed: false, hook_installed: false)
    assert_equal "outro-claude", Doors::AgentRun.agent.slug
    assert_nil Brain::Extensions::Calendar.hidden("focus")
  end

  test "what he approves is not held by what a round could not see, and with the connector handed over a round asks again" do
    calendar = open_his_calendar
    close_a_task
    blind
    assert_raises(Run::Skipped) { calendar.round }
    @harness_machine.answer = ->(call) { calendar.send(:answer_for, call) }

    with_connectors_alone { assert_equal "1 bloco de tarefa fechada tirado da agenda.", calendar.round }
  end

  test "an agent that stopped or ran out of time is no agent that does not see: the step fails as before" do
    calendar = open_his_calendar
    close_a_task
    @harness_machine.answer = ->(_call) { FakeHarnessMachine::SILENT }
    assert_raises(Run::Failure) { calendar.round }
    assert_nil Brain::Extensions::Calendar.hidden("focus")
  end

  test "his folders: what he approves loads the connector, a round's keep the strict flag, and one that does not see the Drive says so once" do
    folders = acting_as(:owner) { DriveApart.new(self, @harness_machine).tap(&:open_the_drive) }
    press "make", code: CODE
    Run.where(kind: "folder_send").last.execute_now
    assert_equal [ 3, [ true ] ], [ calls.size, calls.map { loads?(it) }.uniq ]
    press "sync"

    @harness_machine.calls.clear
    blind
    state, said = folders.round
    assert_equal "skipped", state
    assert_includes said, HIDDEN
    assert_equal [ 1, true ], [ calls.size, strict?(calls.sole) ]
    assert_equal said, Run.where(kind: "folder_send").last.steps.sole.message
    assert_equal [ "skipped", said ], folders.round
    assert_equal 1, calls.size, "no agent is asked again"
    get "/portfolio/pastas"
    assert_select "[data-folders-sync-hidden]", text: said
    assert_select "[data-folders-sync-next], [data-folder-next], [data-folders-sync-not-yet]", 0

    press "make", code: "OPP-0092"
    his = Run.where(kind: "folder_send").last
    his.execute_now
    assert_equal "O agente não disse como o seu Drive está.", his.steps.sole.message, "his own send says its own reason"

    @harness_machine.answer = ->(call) { folders.send(:answer_for, call) }
    with_connectors_alone { assert_equal "done", folders.round.first }
  end

  private
    def calls = @harness_machine.calls.select { it.argv.first == @program }
    def loads?(call) = call.argv.include?("--setting-sources=") && call.argv.exclude?("--strict-mcp-config") && call.argv.include?("--disallowedTools")
    def strict?(call) = call.argv.include?("--strict-mcp-config") && call.argv.grep(/setting-sources|disallowedTools/).empty?
    def given(argv, flag) = argv[argv.index(flag) + 1..].take_while { !it.start_with?("--") }
    def restriction(allowed) = Harness::Restriction.new(harnesses(:claude_code), prompt: "x", url: ConnectedAgent::URL, work_dir: @harness_machine.root.to_s, allowed:, with_connectors: true)

    # Foco's plan sent to his calendar, with his yes.
    def open_his_calendar
      CalendarApart.new(self, @harness_machine).tap do |calendar|
        acting_as(:owner) { calendar.open_the_calendar }
        Shift.create!(weekday: 2, start_time: "08:00", end_time: "12:00")
        plan = acting_as(:owner) { Focus::Plan.make }
        post "/focus/apply", params: { code: plan.code, seal: plan.digest }, headers: page("/foco")
        post "/focus/apply", params: { code: plan.code, seal: plan.digest, gate: { ticket: } }, headers: page("/foco")
        Run.where(kind: "calendar_send").last.execute_now
        @blocks = plan.reload.blocks.to_a
        assert_equal @blocks.size, calendar.events.size
      end
    end

    # The one with the fewest blocks still there: the first has one.
    def close_a_task
      task = @blocks.map(&:task).tally.min_by(&:last).first
      @blocks.reject! { it.task == task }
      Task.find_by!(code: task).update_columns(status: "fechada")
    end

    # As an agent that has no tool of the connector answers what it was asked.
    def blind = @harness_machine.answer = ->(_call) { FakeHarnessMachine::Result.new(ok: true, out: JSON.generate({ type: "result", session_id: SecureRandom.uuid, permission_denials: [], result: { status: "falhou", message: "não tenho essa ferramenta" }.to_json }), code: 0, timed_out: false) }

    def press(act, **params)
      post "/opportunity_drive/#{act}", params:, headers: page("/portfolio/pastas")
      post "/opportunity_drive/#{act}", params: params.merge(gate: { ticket: }), headers: page("/portfolio/pastas")
      assert_response :see_other
    end

    def page(path) = { "Accept" => "text/vnd.turbo-stream.html, text/html", "Referer" => "http://127.0.0.1#{path}" }
    def ticket = response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
end
