require "test_helper"

# Tentar de novo, Continuar and Responder e retomar beside a job at work (#382), as each caller meets them: the owner's page,
# the JSON face the command line reads, and MCP. Nothing starts twice, and each says what is happening.
class RunsBesideTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper

  setup :let_agents_bring_all

  SESSION = "3f2a9c1e-7b4d-4e8a-9c2d-5e8f1a2b3c4d"
  BUSY = "Uma rodada do Auto-sync já está rodando: espere ela terminar."
  RESUMING = "O agente já está retomando esta conversa com uma resposta sua: espere ele terminar."

  test "an old round is not taken up beside the one at work, and he reads why where he pressed" do
    get dev_session_path
    { failed: :run_retry_path, running: :run_resumption_path }.each do |status, path|
      old = left_behind(status)
      at_work = acting_as(:owner) { AutoSync.start_now }

      assert_nothing_put_to_work(old) do
        post public_send(path, old)
        assert_redirected_to run_path(old)
        follow_redirect!
        assert_select "#toasts", text: /#{BUSY}/

        relayed public_send(path, old, format: :json)
        assert_response :unprocessable_content
        assert_equal [ "validation", BUSY ], response.parsed_body["error"].values_at("code", "message")

        answer, error = mcp_call("brain_runs", { action: status == :failed ? "retry" : "resume", params: { run_id: old.id }, quote: "ok" }, token: mcp_token(:relay))
        assert error
        assert_equal BUSY, answer.dig("error", "message")
      end
      Run.where(id: [ old, at_work ]).update_all(status: "concluido")
    end
  end

  test "a double press says the job is under way, on the page, the command line and MCP" do
    get dev_session_path
    { failed_demo: [ :run_retry_path, "retry" ], interrupted_demo: [ :run_resumption_path, "resume" ] }.each do |fixture, (path, action)|
      run = runs(fixture)
      said = "Trabalho de demonstração: já está em andamento."
      post public_send(path, run)
      assert_nil flash[:notice], "the card shows it"

      assert_nothing_put_to_work(run, status: "na-fila") do
        post public_send(path, run)
        follow_redirect!
        assert_select "#toasts", text: /#{said}/
        relayed public_send(path, run, format: :json)
        assert_equal said, response.parsed_body["summary"]
        answer, error = mcp_call("brain_runs", { action:, params: { run_id: run.id }, quote: "ok" }, token: mcp_token(:relay))
        assert_equal [ said, false ], [ answer["summary"], !!error ]
      end
    end

    post run_retry_path(runs(:succeeded_demo))
    assert_equal "Trabalho de demonstração: não está parado num erro, nada a tentar de novo.", flash[:notice]
  end

  test "one session has one agent: a second Responder e retomar, or another question of it, waits, before he is asked" do
    twin = questions(:nota_sonia)
    twin.update_columns(run: questions(:github_issue).run)
    relayed question_resumption_path("ASK-0904", format: :json), answer: "não liberar"
    assert_response :success
    first = Run.where(kind: "question_resume").order(:id).last
    acting_as(:owner) { first.cancel }

    Run::Lock.hold(first) do
      %w[ ASK-0904 ASK-0905 ].each do |code|
        assert_nothing_put_to_work(first, status: "cancelado") do
          relayed question_resumption_path(code, format: :json)
          assert_equal RESUMING, response.parsed_body.dig("error", "message"), code
          answer, error = mcp_call("brain_review", { action: "resume", params: { question_id: code }, quote: "ok" }, token: mcp_token(:relay))
          assert_equal [ RESUMING, true ], [ answer.dig("error", "message"), error ], code

          get dev_session_path
          post question_resumption_path(code), headers: { "Accept" => "text/html", "Referer" => "http://127.0.0.1/revisao/#{code}" }
          assert_redirected_to question_path(code)
          assert_equal RESUMING, flash[:alert], code
          reset!
        end
      end
    end

    relayed question_resumption_path("ASK-0905", format: :json)
    assert_response :success
    assert_not_equal first, Run.where(kind: "question_resume").order(:id).last
  end

  private
    def left_behind(status)
      acting_as(:owner) { Run.start(:auto_sync) }.tap do |run|
        run.steps.first.update!(state: status == :failed ? "falhou" : "rodando")
        run.update!(status: Run::STATUSES[status])
      end
    end

    # The owner's yes, relayed by his agent, on the JSON face the command line reads.
    def relayed(path, **body)
      Brain::BearerAuth.with_tokens("t" => { scopes: %w[ read write relay ], presence: "agent" }) do
        post path, params: { quote: "ok", **body }.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
      end
    end

    def assert_nothing_put_to_work(run, status: run.reload.status, &)
      assert_no_difference([ -> { Run.count }, -> { Event.where(action: %w[ run_launched run_retried run_resumed question_answered ]).count } ], &)
      assert_equal status, run.reload.status
    end
end
