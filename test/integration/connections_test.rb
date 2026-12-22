require "test_helper"

# Configurações › Conexões (P6-01a, ADR-0007, the owner's pick C of `cfg-conexoes`): the connection on the list and
# its whole detail on the right — each door's availability with its reason, the probe's tools with the inputs it read,
# Sondar as a live job, the extension-off alert. The screen's structure is asserted as DOM; the agent's answer is
# escaped, never html_safe; unicode line separators in a tool's name come out whole.
class ConnectionsTest < ActionDispatch::IntegrationTest
  # A tool name carrying the separators ERB must keep whole, as data (U+2028, U+2029, U+0085).
  SEPARED_NAME = "mcp__claude_ai_Google_Docs__update_doc x y z".freeze

  setup do
    sign_in_as_owner
    acting_as(:owner) { Extension.turn_on("google", consent: %w[calendar drive docs]) }
  end

  test "shows the connection per pick C, unprobed: the list, the teaching, the doors without a verdict, and the button with its key" do
    get settings_connections_path

    assert_response :success
    assert_select "nav[aria-label='Conexões'] a.menu-active" do
      assert_select "span.status-warning"
      assert_select "span.text-xs", text: "ainda não sondado"
    end
    assert_select "[data-connection=google] h2", text: "Google, pelo seu agente"
    assert_select "[data-connection-doors] li[data-door=calendar][data-door-state=unprobed]"
    assert_select "[data-connection-doors] li[data-door=drive][data-door-state=unprobed]"
    assert_select "[data-connection-doors] li[data-door=docs][data-door-state=unprobed]"
    assert_select "[data-connection=google]", text: /Sonde as ferramentas para o Brain saber o que o conector tem/
    assert_select "[data-command=connection-probe][aria-keyshortcuts=s]", text: "Sondar as ferramentas"
    assert_select "table[data-connection-tools]", count: 0
    assert_select "[data-connection=google]", text: /não guarda login, token nem chave do Google/
  end

  test "shows each door's availability with its reason, and the probed tools with their inputs, after a probe" do
    Connections::Probe.create!(connection: "google", status: "ok", tools: [
      { "name" => "mcp__claude_ai_Google_Calendar__create_event", "inputs" => %w[ summary startTime ] },
      { "name" => "mcp__claude_ai_Google_Calendar__get_event", "inputs" => %w[ eventId ] },
      { "name" => "mcp__claude_ai_Google_Calendar__update_event", "inputs" => [] },
      { "name" => "mcp__claude_ai_Google_Calendar__delete_event", "inputs" => [] },
      { "name" => "mcp__claude_ai_Google_Drive__create_file", "inputs" => %w[ title textContent ] },
      { "name" => "mcp__claude_ai_Google_Drive__get_file_metadata", "inputs" => %w[ fileId ] },
      { "name" => "mcp__claude_ai_Google_Drive__update_file", "inputs" => %w[ fileId etag ] },
      { "name" => SEPARED_NAME, "inputs" => %w[ docId ] }
    ])

    get settings_connections_path

    assert_response :success
    assert_select "nav[aria-label='Conexões'] span.status-warning"
    assert_select "nav[aria-label='Conexões'] span.text-xs", text: "faltam ferramentas"
    assert_select "li[data-door=calendar][data-door-state=available] span.badge", text: "disponível"
    assert_select "li[data-door=drive][data-door-state=unavailable] span.badge", text: "indisponível"
    assert_select "li[data-door=docs][data-door-state=unavailable] span.badge", text: "indisponível"
    assert_select "li[data-door=drive]", text: /não reescreve o conteúdo de um arquivo no lugar/
    assert_select "li[data-door=calendar]", text: /não grava propriedade privada num evento/
    assert_includes response.body, SEPARED_NAME, "the separators come out whole, as data"
    assert_select "table[data-connection-tools] td", text: "2", count: 3
    assert_select "table[data-connection-tools] tr[data-tool='mcp__claude_ai_Google_Drive__create_file']" do
      # create_file is the drive door's, and the docs door's too: one row, both doors named, calendar none.
      assert_select "td", text: "Drive, Docs"
      assert_select "td", text: "Drive, Docs", count: 1
    end
  end

  test "escapes what the agent answered, whole, never as markup" do
    Connections::Probe.create!(connection: "google", status: "ok", tools: [
      { "name" => "<b>mcp__claude_ai_Google_Docs__update_doc</b>", "inputs" => [ "<img src=x onerror=alert(1)>" ] }
    ])

    get settings_connections_path

    assert_response :success
    assert_select "table[data-connection-tools] tr[data-tool='<b>mcp__claude_ai_Google_Docs__update_doc</b>']"
    assert_not_includes response.body, "<img src=x"
  end

  test "says the last probe failed, with Brain's words, and the doors stay without a verdict" do
    Connections::Probe.create!(connection: "google", status: "falhou", tools: [],
      message: "A resposta do agente não trouxe a lista de ferramentas como um documento JSON. Tente de novo.")

    get settings_connections_path

    assert_response :success
    assert_select "[data-probe-failed]", text: /não trouxe a lista de ferramentas/
    assert_select "li[data-door=calendar][data-door-state=failed]"
    assert_select "table[data-connection-tools]", count: 0
  end

  test "with the extension off, the alert and the way back, and nothing else" do
    acting_as(:owner) { Extension.find_by!(name: "google").turn_off }

    get settings_connections_path

    assert_response :success
    assert_select "[data-connection=google] div[role=alert]", text: /A extensão Google está desligada/
    assert_select "[data-connection=google] a", text: "Ligar em Extensões"
    assert_select "[data-connection-doors]", count: 0
    assert_select "[data-command=connection-probe]", count: 0
  end

  test "Sondar starts the owner's live job and returns to the screen" do
    post settings_connection_probe_path

    assert_redirected_to settings_connections_path
    follow_redirect!
    assert_match "Sondando as ferramentas do Google pelo seu agente. Pode sair desta tela.", response.body
    run = Run.find_by!(kind: "connection_probe")
    assert run.queued?
    assert_equal "google", run.arguments["connection"]
    assert_equal "owner", run.presence
    assert_select "section[data-controller=live-job]"
  end

  test "Sondar stands disabled while a probe run of the connection is unfinished, and comes back when it ends" do
    post settings_connection_probe_path
    run = Run.find_by!(kind: "connection_probe")

    get settings_connections_path
    assert_response :success
    # The control the key presses is disabled while the probe runs.
    assert_select "button[data-command=connection-probe][disabled]", count: 1

    acting_as(:owner) { run.update!(status: Run::STATUSES[:failed]) }
    get settings_connections_path
    assert_select "button[data-command=connection-probe][disabled]", count: 0
  end

  test "a second Sondar while a probe run is unfinished starts no second run" do
    post settings_connection_probe_path
    assert_redirected_to settings_connections_path

    assert_difference -> { Run.where(kind: "connection_probe").count }, 0 do
      post settings_connection_probe_path
    end
    assert_redirected_to settings_connections_path
    follow_redirect!
    assert_match "A sondagem já está rodando", response.body
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end
end
