require "application_system_test_case"

# Configurações › Conexões in a real browser (P6-01a, ADR-0007, the owner's pick C of `cfg-conexoes`): the connection
# with its state on the list, the detail whole on the right, Sondar as a live job that resolves in place without a
# reload — answered by the fake agent — and the table it leaves. The keyboard presses what the mouse presses; the axe
# audit holds on the unprobed and the probed screens. The home is a fake one (FakeHarnessMachine); the browser is the
# owner's. The phone's reading is the evidence capture's (390×844), not this file's.
class ConnectionsSystemTest < ApplicationSystemTestCase
  include ActiveJob::TestHelper, ProbedConnector

  ANSWER = lambda do |_call|
    document = { "type" => "result", "subtype" => "success", "session_id" => "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d",
      "is_error" => false, "permission_denials" => [], "result" => <<~JSON.strip }
        {"tools": [
          {"name": "mcp__claude_ai_Google_Calendar__create_event", "inputs": ["summary", "startTime"]},
          {"name": "mcp__claude_ai_Google_Calendar__get_event", "inputs": ["eventId"]},
          {"name": "mcp__claude_ai_Google_Calendar__list_events", "inputs": ["calendarId"]},
          {"name": "mcp__claude_ai_Google_Calendar__update_event", "inputs": ["eventId"]},
          {"name": "mcp__claude_ai_Google_Calendar__delete_event", "inputs": ["eventId"]},
          {"name": "mcp__claude_ai_Google_Drive__create_file", "inputs": ["title", "textContent"]} ]}
    JSON
    FakeHarnessMachine::Result.new(ok: true, out: JSON.pretty_generate(document), code: 0, timed_out: false)
  end

  setup do
    @harness_machine.install_cli.install_program("claude-code")
    reduce_motion
    visit dev_session_path
    assert_selector "h1", text: "Início"
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) && Extension.turn_on("focus", consent: %w[ focus ]) }
    acting_as(:owner) { Harness.of("claude-code").connect(scopes: %w[ read ], url: "http://127.0.0.1:3000", skills: Extension::Skills.offered.map(&:token)) }
    perform_enqueued_jobs
    assert Harness.of("claude-code").reload.connected?, "the fake agent did not connect"
  end

  test "shows Conexões per pick C: the connection on the list, its doors unprobed, and sondes live with the key" do
    visit settings_connections_path

    within("nav[aria-label='Conexões']") do
      assert_selector "a.menu-active", text: "Google, pelo seu agente"
      assert_selector "span.status-warning"
    end
    within("[data-connection=google]") do
      assert_selector "li[data-door=focus][data-door-state=unprobed]", text: "ainda não sondado"
      assert_selector "li[data-door=docs][data-door-state=unprobed]"
      assert_no_selector "table[data-connection-tools]"
      assert_selector "button[data-command=connection-probe]", text: "Sondar as ferramentas"
    end
    assert_no_axe_violations

    find("main h1").click
    mark_the_page
    send_keys "s"
    assert_selector "#toasts", text: "Sondando as ferramentas do Google pelo seu agente. Pode sair desta tela."
    run = Run.find_by!(kind: "connection_probe")
    assert_selector "#run_#{run.id} li", count: 1

    @harness_machine.answer = ANSWER
    perform_enqueued_jobs

    within("[data-connection=google]") do
      assert_selector "#run_#{run.id} [role=status]", text: "concluído"
      assert_selector "li[data-door=focus][data-door-state=available] span.badge", text: "disponível"
      assert_selector "li[data-door=docs][data-door-state=unavailable]"
      assert_selector "table[data-connection-tools] tr[data-tool^='mcp__claude_ai']"
      assert_selector "li[data-door=docs]", text: /não reescreve o conteúdo de um arquivo no lugar/
    end
    assert_same_page
    assert_no_axe_violations
  end

  test "says a door's tools vanished since the probe, and teaches what to do" do
    tools = DoorSetting.find_by!(door: "focus").tools
    probed(tools.first(2))

    visit settings_connections_path

    within("li[data-door=focus]") do
      assert_selector "span.badge", text: "indisponível"
      assert_text "O conector não tem mais: #{tools.drop(2).join(", ")}"
      assert_text "sonde de novo"
    end
    assert_selector "nav[aria-label='Conexões'] span.text-xs", text: "faltam ferramentas"
    assert_no_axe_violations
  end

  test "shows what left through the connection, and the door whose consent the declaration left behind" do
    acting_as(:owner) do
      approval = Approval.grant(DoorSetting.find_by!(door: "docs"), via: "ui", payload: "conteúdo aprovado")
      EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: Approval.digest("conteúdo aprovado"),
        harness: Harness.of("claude-code"), tools: DoorSetting.find_by!(door: "docs").tools, approval:, bytes_out: 421)
    end
    DoorSetting.find_by!(door: "docs").update!(declaration_fingerprint: nil)

    visit settings_connections_path

    within("[data-connection-register]") do
      assert_selector "tr[data-egress-door=docs]", text: "Claude Code"
      assert_selector "td", text: "421 bytes"
      assert_selector "td", text: "você"
      assert_no_text "conteúdo aprovado"
    end
    within("li[data-door=docs]") do
      assert_selector "p[data-door-consent=missing]", text: /não tem o seu consentimento registrado/
    end
    assert_operator page.evaluate_script("document.documentElement.scrollWidth"), :<=, page.evaluate_script("document.documentElement.clientWidth"), "the register scrolls in its own box, not the page"
    assert_no_axe_violations
  end

  private
    # A reload would wipe this; a morph keeps it.
    def mark_the_page
      page.execute_script("window.livePage = 'the same page'")
    end

    def assert_same_page
      assert_equal "the same page", page.evaluate_script("window.livePage"), "the page was not reloaded"
    end
end
