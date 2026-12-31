require "test_helper"

# The questions loop on the command layer (P4-10; D-09, spec/07 §4; spec/03 §5's brain_review): the agent's asking
# (questions.ask), its record of how it applied (questions.applied), the queue it reads with the answered questions
# (review.queue), and the owner's Responder e retomar (questions.resume), on the JSON face for every presence, with the
# refusals the schema and the model give, and the rule a denial-born question grants never leaving the log.
class QuestionsLoopTest < ActionDispatch::IntegrationTest
  include TaskTestHelper, CatalogSamples

  setup :let_agents_bring_all

  JSON_HEADERS = { "Content-Type" => "application/json", "Accept" => "application/json" }.freeze
  UNICODE = "farinha \u2028do\u2029 moinho\u0085 de sempre"

  # --- questions.ask ---

  test "an agent asks through the JSON face, with the provenance of what it read, and again gets the open one" do
    assert_difference -> { Question.count } => 1 do
      token_post questions_path, { text: "Quem é \"o empreiteiro\" da reunião?", options: [ "caio-demo", "outra pessoa" ], context: [ "src-0001", "TASK-0905" ],
        kind: "identidade", run: "run-9107", prov: "observado", source: "SRC-0001" }, scopes: %w[ read write ]
    end
    assert_response :created
    data = response.parsed_body["data"]
    assert_equal [ "aberta", "identidade", [ "caio-demo", "outra pessoa" ], %w[ SRC-0001 TASK-0905 ], "run-9107", true ], data.values_at("status", "kind", "options", "context", "run", "newly_asked")
    assert_match(/\AASK-\d{4}\z/, data["code"])
    asked = Question.find_by!(code: data["code"])
    assert_equal [ "agent", "observado", "SRC-0001" ], [ asked.events.sole.actor_kind, asked.prov, asked.source ]

    assert_no_difference -> { Question.count } do
      token_post questions_path, { text: "Quem é \"o empreiteiro\" da reunião?", context: [ "TASK-0905", "SRC-0001" ], prov: "observado", source: "SRC-0001" }, scopes: %w[ read write ]
    end
    assert_response :success
    assert_equal [ data["code"], false ], response.parsed_body["data"].values_at("code", "newly_asked")
  end

  test "Auto-sync asks too, never planting a rule, and an agent's allow context is dropped" do
    token_post questions_path, { text: "O agente não pôde usar Bash (git status). Liberar sempre?", options: [ "liberar sempre", "não liberar" ],
      context: [ "allow:Bash(git:*)" ], kind: "permissao", prov: "observado", source: "run-9107" }, scopes: %w[ read write ], presence: "unattended"
    assert_response :created
    assert_equal [ [ "não liberar" ], [] ], response.parsed_body["data"].values_at("options", "context")
    assert_equal "unattended", Question.find_by!(code: response.parsed_body["data"]["code"]).events.sole.presence
  end

  test "the owner, in person or relayed, never asks: forbidden_presence with the command's own words" do
    get dev_session_path
    post questions_path(format: :json), params: { text: "Quem?" }.to_json, headers: JSON_HEADERS
    assert_refused "forbidden_presence", "questions.ask: isto é trabalho do agente"

    token_post questions_path, { text: "Quem?", quote: "pergunta aí" }, scopes: %w[ read write relay ]
    assert_refused "forbidden_presence", "questions.ask: isto é trabalho do agente"
    assert_no_difference -> { Question.count } do
      token_post questions_path, { text: "Quem?" }, scopes: %w[ read ]
    end
    assert_refused "forbidden_presence"
    assert_equal I18n.t("brain.errors.scope_required", needed: "write"), response.parsed_body.dig("error", "message")
  end

  test "refuses a question with no text, an unknown param, a bad kind, too many options, a long run or one with a control character" do
    [ [ {}, "text" ], [ { text: "x", options: Array.new(13) { "o" } }, "options" ], [ { text: "x", kind: "duvida" }, "kind" ],
      [ { text: "x", run: "x" * 101 }, "run" ], [ { text: "x", context: Array.new(21) { "SRC-0001" } }, "context" ], [ { text: "x", progress: 1 }, "progress" ],
      [ { text: "x", prov: "palpite" }, "prov" ], [ { text: "x" * 2001 }, "text" ] ].each do |body, field|
      token_post questions_path, body, scopes: %w[ read write ]
      assert_response :bad_request
      assert_equal "usage", response.parsed_body.dig("error", "code"), body.inspect
      assert_equal field, response.parsed_body.dig("error", "field"), body.inspect
    end
    token_post questions_path, { text: "x", run: "run-9107\u2028" }, scopes: %w[ read write ]
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    assert_no_difference(-> { Question.count }) { token_post questions_path, { text: "x" }, scopes: %w[ read write ] }
  end

  test "carries agent text whole, the line separators included, and keeps it out of no face" do
    token_post questions_path, { text: UNICODE, options: [ UNICODE ], context: [ "SRC-0001" ], prov: "observado", source: "SRC-0001" }, scopes: %w[ read write ]
    assert_response :created
    assert_equal UNICODE, response.parsed_body["data"]["text"]
    assert_equal UNICODE, Question.find_by!(code: response.parsed_body["data"]["code"]).text
  end

  # --- questions.applied ---

  test "an agent or Auto-sync records how it applied an answered question, stating its provenance; the owner never" do
    question = questions(:nota_sonia)
    token_post question_application_path(question), { how: "Liguei a sonia-demo à nota fiscal.", prov: "observado" }, scopes: %w[ read write ]
    assert_response :success
    assert_equal [ "aplicada", "Liguei a sonia-demo à nota fiscal." ], response.parsed_body["data"].values_at("status", "how")
    assert_equal "agent", question.reload.events.order(:id).last.actor_kind

    other = questions(:farinha_centeio)
    token_post question_application_path(other), { how: "x", prov: "observado" }, scopes: %w[ read write ], presence: "unattended"
    assert_response :success
    assert_equal "unattended", other.reload.events.order(:id).last.presence

    token_post question_application_path(questions(:empreiteiro)), { how: "x", prov: "observado" }, scopes: %w[ read write ]
    assert_includes response.parsed_body.dig("error", "message"), "só pergunta respondida pode ser aplicada"
    token_post question_application_path(question), { how: "  ", prov: "observado" }, scopes: %w[ read write ]
    assert_includes response.parsed_body.dig("error", "message"), "diga como a resposta foi aplicada"

    sign_in
    post question_application_path(question), params: { how: "x" }.to_json, headers: JSON_HEADERS
    assert_refused "forbidden_presence", "questions.applied: isto é trabalho do agente"
    token_post question_application_path(question), { how: "x", quote: "ok" }, scopes: %w[ read write relay ]
    assert_refused "forbidden_presence", "questions.applied: isto é trabalho do agente"
  end

  # --- review.queue ---

  test "reads the queue as Revisão shows it, with the answered questions step 0 applies, for any token that reads" do
    sign_in
    token_get review_queue_path, nil, scopes: %w[ read ]
    assert_response :success
    data = response.parsed_body["data"]
    assert_equal %w[ proposal ask dupe export ], data["kinds"]
    assert_includes data["items"].map { it["code"] }, "PROP-0901"
    assert_includes data["items"].map { it["code"] }, "ASK-0901"
    ask = data["items"].find { it["code"] == "ASK-0901" }
    assert_equal [ "ask", "“Quem é [\"]o empreiteiro[\"]?” (2 caracteres marcados entre [ ])", "contexto: SRC-0001", "answer" ], ask.values_at("kind", "title", "why", "gate")
    assert_equal %w[ ASK-0902 ASK-0905 ], data["answered"].map { it["code"] }
    first = data["answered"].first
    assert_equal [ "integral", false, "TASK-0905", "classificacao" ], [ first["answer"], first["free"], first["context"].first, first["kind"] ]
    assert_equal Question.answered.count, data["answered"].size

    token_get review_queue_path, { kind: "ask" }, scopes: %w[ read ]
    assert_equal %w[ ASK-0901 ASK-0904 ], response.parsed_body["data"]["items"].map { it["code"] }
    assert_equal 3, response.parsed_body["data"]["counts"]["proposal"], "the counts stay the whole queue's"
    token_get review_queue_path, { kind: "perguntas" }, scopes: %w[ read ]
    assert_response :unprocessable_content
    assert_equal "validation", response.parsed_body.dig("error", "code")
    token_get review_queue_path, { kind: "ask", extra: 1 }, scopes: %w[ read ]
    assert_refused "usage"
    token_get review_queue_path, nil, scopes: %w[ write ]
    assert_refused "forbidden_presence"
  end

  test "shows an agent the export that waits for the owner as a door, beside what step 0 applies, and lets it settle none" do
    sign_in
    export = export_to_drive
    token_get review_queue_path, { kind: "export" }, scopes: %w[ read ]
    data = response.parsed_body["data"]
    item = data["items"].sole
    assert_equal [ export.code, "exact_payload", true, false, nil ], item.values_at("code", "gate", "door", "batch_acceptable", "plan")
    assert_equal export.drive.text, item["effect"]
    assert_equal %w[ ASK-0902 ASK-0905 ], data["answered"].map { it["code"] }, "step 0 has only what he answered"

    said = { prov: "observado", source: "SRC-0001" }
    { "agent" => "gate_required", "unattended" => "forbidden_presence" }.each do |presence, code|
      token_post "/exportacoes/#{export.code}/envio", said, scopes: %w[ read write relay ], presence: presence
      assert_equal code, response.parsed_body.dig("error", "code"), "#{presence} sends"
      token_post "/exportacoes/#{export.code}/envio", said, scopes: %w[ read write relay ], presence: presence, method: :delete
      assert_equal code, response.parsed_body.dig("error", "code"), "#{presence} drops"
    end
    assert_predicate Export.find(export.id).drive, :waiting?
    assert_empty Run.where(kind: "export_send")
  end

  # --- questions.resume ---

  test "the owner in person answers and resumes through the gate's ticket, and the page carries the control" do
    sign_in
    get question_path("ASK-0904")
    ticket = response.body[/li data-option="liberar sempre".*?name="gate\[ticket\]" value="([^"]+)"/m, 1]
    assert ticket, "the option carries the confirm gate's ticket"

    assert_difference(-> { Run.where(kind: "question_resume").count }, 1) do
      post question_resumption_path("ASK-0904"), params: { answer: "liberar sempre", gate: { ticket: ticket } }, headers: page_headers
    end
    assert_response :see_other
    assert_match(/ASK-0904 respondida\. O Claude Code retoma/, flash[:notice])
    assert_equal [ "respondida", "liberar sempre" ], questions(:github_issue).reload.then { [ it.status, it.answer ] }
    assert_equal [ "mcp__github__get_issue" ], harnesses(:claude_code).allow_rules, "the denial-born question's rule is granted"
    run = Run.where(kind: "question_resume").order(:id).last
    assert_equal [ "ASK-0904", harnesses(:claude_code).id, "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d" ], run.arguments.values_at("question", "harness", "session")
    assert_equal "owner", run.presence
    assert_equal 1, Approval.where(command: "questions.resume").count
  end

  test "a relay resumes with the owner's words, an agent alone meets the gate, and Auto-sync is refused" do
    token_post question_resumption_path("ASK-0904"), { answer: "não liberar", quote: "ok" }, scopes: %w[ read write relay ]
    assert_response :success
    assert_equal "agent", Run.where(kind: "question_resume").order(:id).last.presence
    assert_equal "ok", questions(:github_issue).reload.events.order(:id).last.quote
    assert_equal [], harnesses(:claude_code).allow_rules

    token_post question_resumption_path("ASK-0905"), { answer: "não liberar" }, scopes: %w[ read write ]
    assert_refused "gate_required"
    token_post question_resumption_path("ASK-0905"), { answer: "não liberar" }, scopes: %w[ read write ], presence: "unattended"
    assert_refused "forbidden_presence"
    token_post question_resumption_path("ASK-0905"), { answer: "x" * 2001, quote: "ok" }, scopes: %w[ read write relay ]
    assert_refused "usage"
    assert_no_difference -> { Run.count } do
      token_post question_resumption_path("ASK-0905"), { answer: "ok", quote: "ok" }, scopes: %w[ read write relay ]
    end
    assert_includes response.parsed_body.dig("error", "message"), "não tem uma sessão do agente para retomar"
  end

  # Where the owner's answer is copied (pitfall 58): the question's own column (filtered in the log), and the
  # `question_answered` event's particulars, which keep it so the drawer can say what was answered and the undo of a
  # retraction can answer again, as every owner-text fact does today (a task's title in its event). The request and the
  # question's update never show it in the log.
  test "the owner's answer never reaches the log from the request or the question's own write" do
    answer_text = "segredo-da-resposta-7f3a"
    sign_in
    post question_resumption_path("ASK-0904"), params: { answer: answer_text, gate: { ticket: ticket_for("ASK-0904", answer_text) } }, headers: page_headers
    assert_response :see_other
    assert_equal answer_text, questions(:github_issue).reload.answer

    log = File.read(Rails.root.join("log/test.log"))
    assert_match(/Parameters: \{[^\n]*"answer" => "\[FILTERED\]"/, log)
    assert_match(/Question Update[^\n]*"answer", "\[FILTERED\]"/, log)
    lines = log.lines.grep(/segredo-da-resposta-7f3a/)
    assert lines.all? { it.include?("Event Create") && it.include?("question_answered") },
      "the answer is kept by the answered event alone, as a task's title is by its own"
  end

  private
    def sign_in = get(dev_session_path)

    def page_headers
      { "Accept" => "text/html, application/json", "Referer" => "http://127.0.0.1/revisao/ASK-0904" }
    end

    # The dialog's ticket for a free answer: the page's form has none, the gate's dialog does.
    def ticket_for(code, answer)
      post question_resumption_path(code), params: { answer: }, headers: page_headers
      assert_response :unprocessable_content
      response.body[/name="gate\[ticket\]" value="([^"]+)"/, 1]
    end

    def assert_refused(code, words = nil)
      assert_response Brain::Error.for(code).status
      assert_equal code, response.parsed_body.dig("error", "code")
      assert_includes response.parsed_body.dig("error", "message"), words if words
    end

    def token_post(path, body, scopes:, presence: "agent", method: :post)
      Brain::BearerAuth.with_tokens("t" => { scopes:, presence: }) do
        process method, "#{path}.json", params: body.to_json, headers: JSON_HEADERS.merge("Authorization" => "Bearer t")
      end
    end

    def token_get(path, query, scopes:, presence: "agent")
      Brain::BearerAuth.with_tokens("t" => { scopes:, presence: }) do
        get "#{path}.json", params: query, headers: JSON_HEADERS.merge("Authorization" => "Bearer t")
      end
    end
end
