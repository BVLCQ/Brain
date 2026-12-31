require "test_helper"

# Configurações › Conexões (P6-01a, ADR-0007, the owner's pick C of `cfg-conexoes`): the connection on the list and
# its whole detail on the right — each door's availability with its reason, the probe's tools with the inputs it read,
# Sondar as a live job, the extension-off alert. The screen's structure is asserted as DOM; the agent's answer is
# escaped, never html_safe; unicode line separators in a tool's name come out whole.
class ConnectionsTest < ActionDispatch::IntegrationTest
  include QueryCounting, ProbedConnector

  # A tool name carrying the separators ERB must keep whole, as data (U+2028, U+2029, U+0085).
  SEPARED_NAME = "mcp__claude_ai_Google_Docs__update_doc x y z".freeze
  JSON_HEADERS = { "Content-Type" => "application/json", "Accept" => "application/json" }.freeze

  setup do
    sign_in_as_owner
    acting_as(:owner) { Extension.turn_on("google", consent: %w[ docs ]) && Extension.turn_on("focus", consent: %w[ focus ]) }
  end

  test "shows the connection per pick C, unprobed: the list, the teaching, the doors without a verdict, and the button with its key" do
    get settings_connections_path

    assert_response :success
    assert_select "nav[aria-label='Conexões'] a.menu-active" do
      assert_select "span.status-warning"
      assert_select "span.text-xs", text: "ainda não sondado"
    end
    assert_select "[data-connection=google] h2", text: "Google, pelo seu agente"
    assert_equal %w[ docs focus ], css_select("[data-connection-doors] li[data-door-state=unprobed]").map { it["data-door"] }.sort, "whichever extension declares them"
    assert_select "[data-connection=google]", text: /Sonde as ferramentas para o Brain saber o que o conector tem/
    assert_select "[data-command=connection-probe][aria-keyshortcuts=s]", text: "Sondar as ferramentas"
    assert_select "table[data-connection-tools]", count: 0
    assert_select "[data-connection=google]", text: /não guarda login, token nem chave do Google/
    assert_select "table[data-connection-register]", count: 0
    assert_select "[data-register-empty]", text: /Nada saiu pelo conector ainda/
  end

  test "shows the register's door runs for this connection: what left, which door, which agent, whose yes, never the content" do
    acting_as(:owner) do
      approval = Approval.grant(DoorSetting.find_by!(door: "docs"), via: "ui", payload: "conteúdo aprovado")
      EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: Approval.digest("conteúdo aprovado"),
        harness: Harness.of("claude-code"), tools: DoorSetting.find_by!(door: "docs").tools, approval:, bytes_out: 421)
      EgressEntry.record_door_run(door: "focus", kind: "calendar_events", payload_digest: Approval.digest("outro"),
        harness: Harness.of("claude-code"), tools: DoorSetting.find_by!(door: "focus").tools, approval:, bytes_out: 90)
    end

    get settings_connections_path

    assert_response :success
    assert_select "table[data-connection-register] tr[data-egress-door=docs]" do
      assert_select "td", text: "Docs"
      assert_select "td", text: "Claude Code"
      assert_select "td", text: "um documento do Google"
      assert_select "td.font-mono", text: /\A\h{12}…\z/
      assert_select "td", text: "421 bytes"
      assert_select "td", text: "você"
    end
    assert_select "table[data-connection-register] tr[data-egress-door=focus] td", text: "eventos na agenda"
    assert_select "table[data-connection-register] tbody tr", count: 2
    assert_not_includes response.body, "conteúdo aprovado", "the register keeps the digest, never the content"
  end

  test "names a door whose consent the declaration left behind, beside its availability" do
    DoorSetting.find_by!(door: "focus").update!(declaration_fingerprint: nil)
    DoorSetting.find_by!(door: "docs").update!(declaration_fingerprint: "h" * 64)

    get settings_connections_path

    assert_response :success
    assert_select "li[data-door=focus] p[data-door-consent=missing]", text: /não tem o seu consentimento registrado/
    assert_select "li[data-door=docs] p[data-door-consent=changed]", text: /mudou depois do seu consentimento/

    DoorSetting.find_by!(door: "docs").then { it.update!(declaration_fingerprint: it.fingerprint) }
    get settings_connections_path
    assert_select "p[data-door-consent]", { count: 1 }, "none beside a door whose consent stands"
  end

  test "the register answers the read face: settings.egress, the calls and the door runs apart, for a token with read" do
    approval = nil
    acting_as(:owner) do
      approval = Approval.grant(DoorSetting.find_by!(door: "docs"), via: "ui", payload: "conteúdo aprovado")
      EgressEntry.record_door_run(door: "docs", kind: "drive_doc", payload_digest: Approval.digest("conteúdo aprovado"),
        harness: Harness.of("claude-code"), tools: DoorSetting.find_by!(door: "docs").tools, approval:, bytes_out: 421)
    end
    entry = EgressEntry.create!(purpose: "memory.embeddings", host: "api.forno-demo.com", classification: "remote",
      allowed: true, bytes_out: 12, payload_class: "owner_text")

    token_get settings_privacy_egress_entries_path, scopes: %w[ read ]

    assert_response :success
    rows = response.parsed_body["data"]["entries"]
    assert_equal 2, rows.size, "the newest first"
    call = rows.find { it["purpose"] == "memory.embeddings" }
    assert_equal [ entry.host, "remote", true, 12, "owner_text" ], call.values_at("host", "classification", "allowed", "bytes_out", "payload_class")
    assert_match(/\A\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:Z|[+-]\d{2}:\d{2})\z/, call["when"], "an ISO 8601 time in the zone the request reads")
    assert_equal entry.created_at.change(usec: 0), Time.iso8601(call["when"]), "the same instant the row was written"
    assert_not call.key?("door"), "a call's row carries no door columns"
    assert_not call.key?("approval"), "nor an approval"
    run = rows.find { it["purpose"] == "door.docs" }
    assert_equal [ "docs", "drive_doc", "Claude Code", "owner", 421, approval.id ], run.values_at("door", "kind", "agent", "presence", "bytes_out", "approval")
    assert_equal Approval.digest("conteúdo aprovado"), run["digest"]
    assert_equal DoorSetting.find_by!(door: "docs").tools, run["tools"]
    assert_nil run["host"]
    assert_not run.key?("classification"), "a door run names no host and no classification of a call's"
    assert_not_includes response.body, "conteúdo aprovado", "never the content"
    assert_equal "As 2 linhas mais novas do registro de saídas, que mostra no máximo 100.", response.parsed_body["summary"]
  end

  test "the read face is bounded: a register of hundreds of rows answers the 100 newest, the newest first, and says how many" do
    acting_as(:owner) do
      EgressEntry.create!(purpose: "memory.embeddings", host: "api.forno-demo.com", classification: "remote", allowed: true, bytes_out: 1, payload_class: "none")
      150.times do |index|
        EgressEntry.create!(purpose: "memory.embeddings", host: "api.forno-demo.com", classification: "remote", allowed: true,
          bytes_out: index + 2, payload_class: "none")
      end
      EgressEntry.create!(purpose: "memory.embeddings", host: "api.forno-demo.com", classification: "remote", allowed: true, bytes_out: 999, payload_class: "none")
    end

    token_get settings_privacy_egress_entries_path, scopes: %w[ read ]

    assert_response :success
    rows = response.parsed_body["data"]["entries"]
    assert_equal 152, EgressEntry.count
    assert_equal 100, rows.size, "never the register whole"
    assert_equal 999, rows.first["bytes_out"], "the newest row first"
    assert_equal 53, rows.last["bytes_out"], "the hundredth newest"
    assert_not_includes rows.pluck("bytes_out"), 1, "the oldest row is past the bound"
    assert_equal "As 100 linhas mais novas do registro de saídas, que mostra no máximo 100.", response.parsed_body["summary"]

    # Privacidade's page reads the same rows, bounded the same way.
    sign_in_as_owner
    get settings_privacy_path
    assert_select "table tbody tr[data-egress]", 100
  end

  test "reads the register's rows in a constant number of queries, however many door runs it lists, on Privacidade, its read face and Conexões" do
    acting_as(:owner) do
      approval = Approval.grant(DoorSetting.find_by!(door: "docs"), via: "ui", payload: "conteúdo aprovado")
      [ "docs", "focus" ].each do |door|
        EgressEntry.record_door_run(door:, kind: "drive_doc", payload_digest: Approval.digest(door), harness: Harness.of("claude-code"),
          tools: DoorSetting.find_by!(door:).tools, approval:, bytes_out: 421)
      end
    end
    sign_in_as_owner

    few = { privacy: queries_in { get settings_privacy_path }, connections: queries_in { get settings_connections_path },
      egress: queries_in { token_get settings_privacy_egress_entries_path, scopes: %w[ read ] } }

    acting_as(:owner) do
      other = Approval.grant(DoorSetting.find_by!(door: "focus"), via: "ui", payload: "outro")
      12.times do |index|
        EgressEntry.record_door_run(door: %w[ docs focus ][index % 2], kind: "drive_doc", payload_digest: Approval.digest(index.to_s),
          harness: Harness.of("claude-code"), tools: %w[ mcp__claude_ai_Google_Drive__create_file ], approval: other, bytes_out: 90)
      end
    end

    many = { privacy: queries_in { get settings_privacy_path }, connections: queries_in { get settings_connections_path },
      egress: queries_in { token_get settings_privacy_egress_entries_path, scopes: %w[ read ] } }

    assert_equal few, many, "no query per row: the agent each door run names is read at once"

    get settings_connections_path
    assert_select "table[data-connection-register] tbody tr", 10, "Conexões lists the newest ten, not the fourteen"
  end

  test "the read face answers HTML with 406, every presence that may read, and no token without the scope" do
    get settings_privacy_egress_entries_path
    assert_response :not_acceptable, "ui: false: the owner's face is the pages, never a form"

    %w[ owner agent unattended system ].each do |presence|
      token_get(settings_privacy_egress_entries_path, scopes: %w[ read ], presence:)
      assert_response :success, presence
    end

    token_get settings_privacy_egress_entries_path, scopes: %w[ write ]
    assert_response :forbidden, "a token without read reads nothing"
  end

  test "shows each door's availability with its reason, and the probed tools with their inputs, after a probe" do
    probed([
      { "name" => "mcp__claude_ai_Google_Calendar__create_event", "inputs" => %w[ summary startTime ] },
      { "name" => "mcp__claude_ai_Google_Calendar__get_event", "inputs" => %w[ eventId ] },
      { "name" => "mcp__claude_ai_Google_Calendar__update_event", "inputs" => [] },
      { "name" => "mcp__claude_ai_Google_Calendar__delete_event", "inputs" => [] },
      { "name" => "mcp__claude_ai_Google_Calendar__list_events", "inputs" => [] },
      { "name" => "mcp__claude_ai_Google_Drive__create_file", "inputs" => %w[ title textContent ] },
      { "name" => "mcp__claude_ai_Google_Drive__get_file_metadata", "inputs" => %w[ fileId ] },
      { "name" => "mcp__claude_ai_Google_Drive__update_file", "inputs" => %w[ fileId etag ] },
      { "name" => SEPARED_NAME, "inputs" => %w[ docId ] },
      { "name" => "mcp__claude_ai_Slack__slack_send_message", "inputs" => %w[ channel_id message ] }
    ])

    get settings_connections_path

    assert_response :success
    assert_select "nav[aria-label='Conexões'] span.status-warning"
    assert_select "nav[aria-label='Conexões'] span.text-xs", text: "faltam ferramentas"
    assert_select "li[data-door=focus][data-door-state=available] span.badge", text: "disponível"
    assert_select "li[data-door=docs][data-door-state=unavailable] span.badge", text: "indisponível"
    assert_select "li[data-door=docs]", text: /não reescreve o conteúdo de um arquivo no lugar/
    assert_select "[data-door-closed]", count: 0

    acting_as(:owner) { DoorSetting.find_by!(door: "focus").turn_off }
    get settings_connections_path
    assert_select "li[data-door=focus][data-door-state=available] [data-door-closed]", { text: "porta desligada" }, "the connector has what it needs, and he turned it off"
    assert_select "[data-door-closed]", count: 1
    assert_select "li[data-door=focus]", text: /não grava uma marca escondida num evento/
    assert_includes response.body, SEPARED_NAME, "the separators come out whole, as data"
    assert_select "table[data-connection-tools] td", text: "2", count: 3
    assert_select "table[data-connection-tools] tr[data-tool*=Slack]", 0, "another connector's is none of Google's"
    assert_select "table[data-connection-tools] tr[data-tool='mcp__claude_ai_Google_Drive__create_file']" do
      assert_select "td", text: "Docs", count: 1
    end
    assert_select "table[data-connection-tools] tr[data-tool='mcp__claude_ai_Google_Calendar__create_event'] td", text: "Foco na agenda"
    assert_select "table[data-connection-tools] tr[data-tool='mcp__claude_ai_Google_Calendar__update_event'] td", text: "nenhuma porta ainda"

    # A tool two doors use is one row, with both named.
    acting_as(:owner) { Extension.turn_on("opportunity_drive", consent: []) }
    get settings_connections_path
    assert_select "tr[data-tool='mcp__claude_ai_Google_Drive__create_file'] td", text: /\ADocs, Pastas de oportunidade\z|\APastas de oportunidade, Docs\z/
  end

  test "escapes what the agent answered, whole, never as markup" do
    probed([
      { "name" => "mcp__claude_ai_Google_Docs__<b>update_doc</b>", "inputs" => [ "<img src=x onerror=alert(1)>" ] }
    ])

    get settings_connections_path

    assert_response :success
    assert_select "table[data-connection-tools] tr[data-tool='mcp__claude_ai_Google_Docs__<b>update_doc</b>']"
    assert_not_includes response.body, "<img src=x"
  end

  test "says what an answer with no tool means and what to do, one kept as ok before included, and calls no tool missing" do
    probed([])

    get settings_connections_path

    assert_select "[data-probe-failed]", text: /não viu nenhuma ferramenta do Google.*se o conector do Google aparece conectado.*sonde de novo/m
    assert_select "li[data-door-state=failed]", count: 2
    assert_select "table[data-connection-tools]", count: 0
    assert_no_match(/O conector não tem mais/, response.body)
  end

  test "says the last probe failed, with Brain's words, and the doors stay without a verdict" do
    probed([], status: "falhou",
      message: "A resposta do agente não trouxe a lista de ferramentas como um documento JSON. Tente de novo.")

    get settings_connections_path

    assert_response :success
    assert_select "[data-probe-failed]", text: /não trouxe a lista de ferramentas/
    assert_select "li[data-door=focus][data-door-state=failed]"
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

    def token_get(path, scopes:, presence: "agent")
      Brain::BearerAuth.with_tokens("t" => { scopes:, presence: }) do
        get "#{path}.json", headers: JSON_HEADERS.merge("Authorization" => "Bearer t")
      end
    end
end
