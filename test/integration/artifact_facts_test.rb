require "test_helper"

# The facts that ride in `brain_inbox.artifact_write` (P4-06 part B; spec/07 §1 and §2 step 5; ADR-0018 item 7): each one
# a command of the catalog, run as that command inside the artifact's transaction, so the first refusal leaves nothing
# written. Held to every presence: the owner's session, an agent alone, an agent relaying him, Auto-sync, and a read token.
class ArtifactFactsTest < ActionDispatch::IntegrationTest
  include McpCalls

  setup :let_agents_bring_all

  TOKENS = {
    "agente" => { client_id: "claude-code", scopes: %w[ read write ] },
    "agente-relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "auto-sync" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" },
    "leitura" => { client_id: "claude-code", scopes: %w[ read ] }
  }.freeze

  DECISION = { command: "decisions.add", params: { title: "A massa madre fica na câmara fria", decided_by: [ "heitor-demo" ], project: "PROJ-92" } }.freeze
  TASK = { command: "actions.open", params: { title: "Conferir a câmara fria antes da fornada", list: "watching" } }.freeze
  WIN = { command: "deliveries.record", params: { title: "Massa madre pronta um dia antes", result: "a fornada de sábado saiu no horário" } }.freeze

  test "writes the artifact with its facts in one call, each sourced to the original, and answers what each one wrote" do
    with_forgery_protection do
      as_token("agente") { post_json document_artifact_path("SRC-0904"), artifact(facts: [ DECISION, TASK, WIN ]) }
    end

    assert_response :created
    decision, task, win = Decision.find_by!(title: DECISION[:params][:title]), Task.find_by!(title: TASK[:params][:title]), Win.find_by!(title: WIN[:params][:title])
    assert_equal [ [ "SRC-0904", "doc" ] ] * 3, [ decision, task, win ].map { [ it.source, it.prov ] }, "sourced to the original, with the call's provenance"
    assert_equal "SRC-0904", originals(:slack_forno).reload.artifact.source

    facts = response.parsed_body.dig("data", "facts")
    assert_equal %w[ decisions.add actions.open deliveries.record ], facts.pluck("command")
    [ decision, task, win ].zip(facts).each { |record, fact| assert_includes fact["data"].to_json, %("code":"#{record.code}"), fact["command"] }
    assert facts.all? { it["summary"].present? }
    assert_equal "Artefato de SRC-0904 gravado com 3 fatos: Slack: a massa madre.", response.parsed_body["summary"]

    events = Event.order(:id).last(4)
    assert_equal [ "artifact_written", "decision_made", "task_opened", "win_recorded" ], events.map(&:action)
    assert events.all? { it.presence == "agent" && it.actor_name.present? }
  end

  test "gives each fact its own undo: taking the artifact back leaves its facts" do
    as_token("agente") { post_json document_artifact_path("SRC-0904"), artifact(facts: [ DECISION ]) }
    written = Event.find_by!(action: "artifact_written")

    acting_as(:owner) { written.undo(reason: "artefato errado") }

    assert_nil originals(:slack_forno).reload.artifact
    assert_equal "ativa", Decision.find_by!(title: DECISION[:params][:title]).status
  end

  test "keeps a fact's own source and provenance when it gives them" do
    fact = { command: "decisions.add", params: { title: "Abrir mais cedo no sábado", decided_by: [ "marina-demo" ], source: "conversa de 14/12", prov: "declarado" } }

    as_token("agente") { post_json document_artifact_path("SRC-0904"), artifact(facts: [ fact ]) }

    assert_response :created
    assert_equal [ "conversa de 14/12", "declarado" ], Decision.find_by!(title: "Abrir mais cedo no sábado").then { [ it.source, it.prov ] }
  end

  # P4-18: what was decided in a meeting was decided on its day, and no decision is of a day to come.
  test "dates a decision as its artifact, unless the fact says its own day, and never ahead of today" do
    travel_to Time.utc(2026, 12, 20, 15)

    captured = originals(:slack_forno).captured_at.in_time_zone(Current.zone).to_date
    assert_operator captured, :<, Current.today

    {
      {} => captured, { occurred_on: "2026-12-02" } => Date.new(2026, 12, 2), { occurred_on: "2026-12-24" } => Current.today
    }.each_with_index do |(given, day), index|
      original = index.zero? ? "SRC-0904" : acting_as(:owner) { Original.capture(io: StringIO.new("ata #{index}"), filename: "ata-#{index}.txt") }
      own = { command: "decisions.add", params: { title: "Forno novo, rodada #{index}", decided_by: [ "marina-demo" ], on: "2026-11-30" } }
      blank = { command: "decisions.add", params: { title: "Forno velho, rodada #{index}", decided_by: [ "marina-demo" ], on: "" } }
      none = { command: "decisions.add", params: { title: "Forno de apoio, rodada #{index}", decided_by: [ "marina-demo" ] } }

      as_token("agente") { post_json document_artifact_path(original), artifact(facts: [ own, blank, none ], **given) }

      assert_response :created, response.body
      made = Decision.order(:id).last(3)
      assert_equal [ Date.new(2026, 11, 30), day, day ], made.map(&:decided_on), given.inspect
      assert_equal made.map(&:decided_on), made.map { it.events.sole.occurred_on }
    end
  end

  test "leaves no artifact, no fact, no event and no text when the third fact is refused, after the first two wrote" do
    video = acting_as(:owner) { Original.capture(io: StringIO.new("áudio da câmara fria"), filename: "reuniao-da-camara.m4a") }
    call = artifact(kind: "reuniao", title: "Reunião da câmara fria", text: "heitor-demo: a câmara fria fica pronta amanhã.")

    [
      [ { command: "decisions.add", params: { title: "A câmara fria abre às 5h" } }, "validation", "facts/2/decided_by" ],
      [ { command: "deliveries.record", params: { title: "Câmara pronta", ref: "TASK-9999" } }, "not_found", "facts/2" ],
      [ { command: "deliveries.record", params: { title: "Câmara pronta", progress: 1 } }, "usage", "facts/2/progress" ],
      [ { command: "actions.update", params: { id: "TASK-9999", title: "Outra" } }, "not_found", "facts/2" ],
      [ { command: "actions.close", params: { task_id: "TASK-0901" } }, "usage", "facts/2/command" ],
      [ { params: { title: "Sem comando" } }, "usage", "facts/2/command" ]
    ].each do |third, code, field|
      assert_no_changes -> { [ Artifact.count, Decision.count, Task.count, Win.count, Event.count ] } do
        as_token("agente") { post_json document_artifact_path(video), call.merge(facts: [ DECISION, TASK, third ]) }
      end
      assert_equal [ code, field ], response.parsed_body["error"].values_at("code", "field"), third.inspect
      assert_nil video.reload.extracted_text, "#{third.inspect}: the text went back with the facts"
      assert_match(/\AFato 3 \(/, response.parsed_body.dig("error", "message"), third.inspect) unless code == "usage" && field == "facts/2/command"
    end

    as_token("agente") { post_json document_artifact_path(video), call.merge(facts: [ DECISION, TASK ]) }
    assert_response :created
    assert_equal [ "reuniao", "heitor-demo: a câmara fria fica pronta amanhã." ], [ video.reload.artifact.kind, video.extracted_text ]
  end

  test "keeps a refused fact's own code and details, worded with which fact it was" do
    dupe = { command: "actions.open", params: { title: "Conferir o forno a lenha", list: "watching" } }

    assert_no_difference -> { Artifact.count } do
      as_token("agente") { post_json document_artifact_path("SRC-0904"), artifact(facts: [ dupe ]) }
    end

    error = response.parsed_body["error"]
    assert_equal "duplicate_suspected", error["code"]
    assert_response :conflict
    assert_match "Fato 1 (actions.open) recusado", error["message"]
    assert_match(/not_duplicate_of\. Nada foi gravado: nem o artefato/, error["message"], "one sentence ends before the other starts")
    assert error["candidates"].present?, "the fact's candidates travel with its refusal"
  end

  # P4-15: the refusal asked for a judgement that no param of the command could carry.
  test "opens the task a refusal suspected, in the same call, once the agent names the candidates it judged" do
    judged = tasks(:forno).code
    twin = { command: "actions.open", params: { title: "Conferir o forno a lenha", list: "watching", not_duplicate_of: [ judged ] } }

    assert_difference -> { Task.count } => 1, -> { DuplicatePair.count } => 1 do
      as_token("agente") { post_json document_artifact_path("SRC-0904"), artifact(facts: [ twin ]) }
    end
    assert_response :created
    assert_equal [ judged, Task.order(:id).last.code ].sort, DuplicatePair.last.then { [ it.task.code, it.other.code ].sort }

    stranger = { command: "actions.open", params: { title: "Conferir o forno a lenha outra vez", list: "watching", not_duplicate_of: [ "TASK-9999" ] } }
    assert_no_changes -> { [ Task.count, Event.count ] } do
      as_token("agente") { post_json document_artifact_path("SRC-0905"), artifact(facts: [ stranger ]) }
    end
    assert_response :not_found
  end

  test "refuses more facts than one call takes, and a fact that is not an object of a command and its params" do
    [
      [ [ TASK ] * (Brain::Commands::Facts::MAX + 1), "facts" ],
      [ [ "decisions.add" ], "facts/0" ],
      [ [ TASK.merge(quote: "x") ], "facts/0/quote" ],
      [ [ { command: "decisions.add", params: "título" } ], "facts/0/params" ]
    ].each do |facts, field|
      assert_no_changes -> { [ Artifact.count, Event.count ] } do
        as_token("agente") { post_json document_artifact_path("SRC-0904"), artifact(facts:) }
      end
      assert_response :bad_request, field
      assert_equal [ "usage", field ], response.parsed_body["error"].values_at("code", "field")
    end
  end

  test "runs the facts as the agent relaying the owner, his words for the call on each of them and no fact's own" do
    with_forgery_protection do
      as_token("agente-relay") do
        post_json document_artifact_path("SRC-0905"), { kind: "documento", title: "Manual do forno", quote: "pode registrar o manual e a decisão",
          facts: [ { command: "decisions.add", params: { title: "O manual fica na cozinha", quote: "palavras que ele não disse" } } ] }
      end
    end

    assert_response :created
    events = Event.order(:id).last(2)
    assert_equal %w[ artifact_written decision_made ], events.map(&:action)
    assert events.all? { it.presence == "agent" && it.quote == "pode registrar o manual e a decisão" && it.particulars["via"] == "cli" }
    assert_equal [ "SRC-0905", "declarado" ], Decision.find_by!(title: "O manual fica na cozinha").then { [ it.source, it.prov ] }
  end

  test "runs the facts the same through /mcp, each event saying it came in by MCP" do
    body, error = mcp_call("brain_inbox", { action: "artifact_write", quote: "pode registrar o manual",
      params: { document_id: "SRC-0905", kind: "documento", title: "Manual do forno", facts: [ { command: "decisions.add", params: { title: "O manual fica na cozinha" } } ] } },
      token: mcp_token(:relay))

    assert_not error, body.inspect
    assert_equal %w[ decisions.add ], body.dig("data", "facts").pluck("command")
    events = Event.order(:id).last(2)
    assert_equal %w[ artifact_written decision_made ], events.map(&:action)
    assert_equal [ [ "agent", "mcp", "pode registrar o manual" ] ] * 2, events.map { [ it.presence, it.particulars["via"], it.quote ] }
  end

  test "runs the facts unattended for Auto-sync, and refuses the whole call to a token that only reads" do
    assert_no_changes -> { [ Artifact.count, Decision.count, Event.count ] } do
      as_token("leitura") { post_json document_artifact_path("SRC-0904"), artifact(facts: [ DECISION ]) }
    end
    assert_equal "forbidden_presence", response.parsed_body.dig("error", "code")

    as_token("auto-sync") { post_json document_artifact_path("SRC-0904"), artifact(facts: [ DECISION ]) }
    assert_response :created
    assert_equal %w[ unattended unattended ], Event.order(:id).last(2).map(&:presence)
  end

  test "runs the facts in the owner's session, his own request verified once" do
    sign_in
    body = { kind: "documento", title: "Manual do forno", facts: [ { command: "decisions.add", params: { title: "O manual fica na cozinha" } } ] }.to_json

    with_forgery_protection do
      get root_path
      token = css_select("meta[name=csrf-token]").first["content"]

      post "#{document_artifact_path("SRC-0905")}.json", params: body, headers: { "Content-Type" => "application/json" }
      assert_response :unprocessable_content, "the owner's own request is checked"

      post "#{document_artifact_path("SRC-0905")}.json", params: body, headers: { "Content-Type" => "application/json", "X-CSRF-Token" => token }
    end

    assert_response :created
    assert_equal [ [ "owner", "declarado" ] ] * 2, Event.order(:id).last(2).map { [ it.presence, it.prov ] }
    assert_equal "SRC-0905", originals(:manual_forno).reload.artifact.source
    assert_equal "painel", Decision.find_by!(title: "O manual fica na cozinha").source, "the owner's fact is his word, sourced as his own call's"
  end

  test "lists only commands that take no gate and write a fact, none of the inbox's nor an undo" do
    Brain::Commands::Facts::COMMANDS.each do |name|
      entry = Brain::Commands::Catalog.find(name)

      assert entry, "#{name} is served"
      assert_equal [ "core", "fact", "none" ], [ entry.owner, entry.kind, entry.gate ], name
      assert_not entry.declaration.attended, name
    end
    assert_empty Brain::Commands::Facts::COMMANDS.grep(/\A(?:inbox|events)\./)
  end

  private
    def artifact(**changes)
      { kind: "conector", title: "Slack: a massa madre", people: [ "heitor-demo" ], prov: "doc" }.merge(changes)
    end

    def sign_in
      get dev_session_path
    end

    def with_forgery_protection
      ActionController::Base.allow_forgery_protection = true
      yield
    ensure
      ActionController::Base.allow_forgery_protection = false
    end

    def as_token(name, &)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        @token = name
        yield
      end
    end

    def post_json(path, body)
      post "#{path}.json", params: body.to_json, headers: { "Authorization" => "Bearer #{@token}", "Content-Type" => "application/json" }
    end
end
