require "test_helper"

# A live job's page and its JSON face (E-12, U3, P3-06): the card shows each step's state, the failure's message and
# the control that acts on it, and never a dialog; the owner retries, resumes and cancels from it; an agent follows a
# run and acts on it as the class of the command that started it allows (ADR-0003).
class RunsPageTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper

  setup { RunKinds::CALLS.clear }

  test "shows a failed run's steps, its message beside Tentar de novo, and no dialog" do
    get dev_session_path
    get run_path(runs(:failed_demo))

    assert_response :success
    assert_select "h1", "Trabalho de demonstração"
    assert_select "section#run_9101[data-controller=live-job]" do
      assert_select "[role=status]", text: "parado num erro"
      assert_select "li.step", count: 3
      assert_select "li.step.step-success[data-content='✓'][data-state=feito]", text: /Ler o pedido/
      assert_select "li.step.step-error[data-content='✗'][data-state=falhou]" do
        assert_select "[data-step-message]", "A fonte de demonstração não respondeu."
        assert_select "form[action='/execucoes/9101/nova-tentativa'] button[aria-keyshortcuts=t][data-command=run-retry]", "Tentar de novo"
      end
      assert_select "li.step[data-content='3'][data-state=a-fazer]"
      assert_select "button[aria-keyshortcuts=x][data-command=run-cancel]", "Cancelar o trabalho"
      assert_select "turbo-cable-stream-source[signed-stream-name=?]", Turbo::StreamsChannel.signed_stream_name(runs(:failed_demo))
    end
    assert_select "dialog", count: 0, text: /Trabalho de demonstração/
    assert_select "main dialog", count: 0
    assert_select "meta[name='turbo-cache-control'][content='no-cache']"
  end

  test "shows each state with its own words and only the controls that act on it" do
    get dev_session_path

    {
      succeeded_demo: [ "concluído", "Concluído. Está em Atividade.", [] ],
      queued_demo: [ "na fila", "Na fila.", %w[ run-cancel ] ],
      interrupted_demo: [ "interrompido", "Continuar retoma", %w[ run-resume run-cancel ] ],
      canceled_demo: [ "cancelado", "Cancelado.", [] ]
    }.each do |fixture, (badge, note, commands)|
      get run_path(runs(fixture))

      assert_select "[role=status]", { text: badge }, fixture
      assert_select "[data-run-note]", { text: /#{note}/ }, fixture
      assert_equal commands, css_select("main [data-command]").map { it["data-command"] }, fixture
    end

    get run_path(runs(:interrupted_demo))
    assert_select "li.step.step-warning[data-content='!'][data-state=rodando] button[aria-keyshortcuts=c]", "Continuar"
  end

  test "offers Continuar on the next step of a run a crash stopped between two steps" do
    get dev_session_path
    get run_path(runs(:between_steps_demo))

    assert_select "[role=status]", text: "interrompido"
    assert_select "li.step[data-step=source][data-state=a-fazer] button[aria-keyshortcuts=c]", "Continuar"
    assert_select "button[aria-keyshortcuts=c]", count: 1
    assert_select "[data-step-message]", count: 0
  end

  test "opens Atividade from a job that ended" do
    get dev_session_path
    get run_path(runs(:succeeded_demo))

    assert_select "#run_9102 button[data-action='activity#open'][aria-controls=activity]", "Ver em Atividade"
  end

  test "refuses a provenance outside the list, in the body or in the query, and stores nothing" do
    run = acting_as(:agent) { Run.start(:test_fact, arguments: { fail: "one" }, prov: "observado") }
    run.execute_now

    assert_no_difference -> { Event.count } do
      as_agent :post, run_retry_path(run, format: :json), %w[ read write ], body: { prov: "inventado" }
      assert_response :bad_request
      assert_equal "prov", response.parsed_body.dig("error", "field")
      as_agent :post, run_retry_path(run, format: :json, prov: "observado"), %w[ read write ]
      assert_equal "prov", response.parsed_body.dig("error", "field")
      as_agent :post, run_retry_path(run, format: :json), %w[ read write ], body: { run: { prov: "observado" }, prov: "doc" }
      assert_equal "usage", response.parsed_body.dig("error", "code")
    end
    assert run.reload.failed?
  end

  test "shows a running step with its marker while the run's process holds it" do
    get dev_session_path
    run = runs(:interrupted_demo)

    Run::Lock.hold(run) { get run_path(run) }

    assert_select "[role=status]", text: "rodando"
    assert_select "li.step.step-primary[data-content='●'] .loading"
    assert_select "[data-run-note]", text: /Você pode sair desta tela/
  end

  test "keeps a step's message as text" do
    run = acting_as(:owner) { Run.start(:test_fact, arguments: { fail: "one", message: %(<img src=x onerror="window.pwned=1"> A fonte caiu.) }) }
    run.execute_now

    get dev_session_path
    get run_path(run)

    assert_select "[data-step-message]", %(<img src=x onerror="window.pwned=1"> A fonte caiu.)
    assert_select "main img", count: 0
  end

  test "retries, resumes and cancels for the owner, back on the run's page" do
    get dev_session_path

    post run_retry_path(runs(:failed_demo))
    assert_redirected_to run_path(runs(:failed_demo))
    assert runs(:failed_demo).reload.queued?
    assert_enqueued_with job: Run::ExecutionJob, args: [ runs(:failed_demo) ]

    post run_resumption_path(runs(:interrupted_demo))
    assert_redirected_to run_path(runs(:interrupted_demo))
    assert runs(:interrupted_demo).reload.queued?

    # Cancelar o trabalho is for good, so it asks first (the confirm gate, P3-04); Tentar de novo and Continuar do not.
    post run_cancellation_path(runs(:queued_demo))
    assert_response :unprocessable_content
    assert_select "dialog#gate-dialog[data-gate=confirm]" do
      assert_select "[data-gate-act]", text: "Cancelar o trabalho"
      assert_select "[data-gate-preview]", text: /“Trabalho de demonstração” para antes do próximo passo/
    end
    assert_not runs(:queued_demo).reload.canceled?

    post run_cancellation_path(runs(:queued_demo)), params: { gate: { ticket: css_select("input[name='gate[ticket]']").first["value"] } }
    assert_redirected_to run_path(runs(:queued_demo))
    assert runs(:queued_demo).reload.canceled?
    assert_equal [ "runs.cancel", "ui" ], Approval.last.then { [ it.command, it.via ] }
  end

  test "a second press of Tentar de novo changes nothing" do
    get dev_session_path
    post run_retry_path(runs(:failed_demo))

    assert_no_difference -> { Event.count } do
      assert_no_enqueued_jobs { post run_retry_path(runs(:failed_demo)) }
    end
    assert_redirected_to run_path(runs(:failed_demo))
  end

  test "answers a run to an agent that reads, with its steps" do
    as_agent :get, run_path(runs(:failed_demo), format: :json), %w[ read ]

    assert_response :success
    data = response.parsed_body["data"]
    assert_equal [ 9101, "demo", "Trabalho de demonstração", "falhou", "falhou", 1 ], data.values_at("id", "kind", "title", "status", "state", "attempts")
    assert_equal [ [ "request", "feito", nil ], [ "source", "falhou", "A fonte de demonstração não respondeu." ], [ "record", "a-fazer", nil ] ],
      data["steps"].map { it.values_at("key", "state", "message") }
    assert_equal "Trabalho de demonstração: parado num erro.", response.parsed_body["summary"]
  end

  # The demo is an owner act: an agent alone asks the owner; relaying his words, it may.
  {
    "an agent alone" => [ %w[ read write ], nil, "gate_required" ],
    "an agent relaying the owner" => [ %w[ read write relay ], "pode tentar de novo", nil ],
    "an unattended run" => [ %w[ read write ], nil, "forbidden_presence", "unattended" ],
    "an agent that only reads" => [ %w[ read ], nil, "forbidden_presence" ]
  }.each do |caller, (scopes, quote, refusal, presence)|
    test "#{refusal ? "refuses" : "lets"} #{caller} retry an owner act's run" do
      before = Event.count
      as_agent :post, run_retry_path(runs(:failed_demo), format: :json), scopes, presence: presence || "agent", body: { quote: }.compact

      if refusal
        assert_equal refusal, response.parsed_body.dig("error", "code")
        assert_equal before, Event.count
        assert runs(:failed_demo).reload.failed?
      else
        assert_response :success
        assert_equal "na-fila", response.parsed_body.dig("data", "status")
        assert_equal "Trabalho de demonstração: tentando de novo.", response.parsed_body["summary"]
        assert_equal [ "agent", "pode tentar de novo" ], Event.last.values_at(:presence, :quote)
      end
    end
  end

  test "lets an agent alone retry and cancel a fact's run it started, with its provenance" do
    run = acting_as(:agent) { Run.start(:test_fact, arguments: { fail: "one" }, prov: "observado") }
    run.execute_now

    as_agent :post, run_retry_path(run, format: :json), %w[ read write ], body: { prov: "observado", source: "SRC-0007" }
    assert_response :success
    as_agent :post, run_cancellation_path(run, format: :json), %w[ read write ], body: { prov: "observado" }
    assert_response :success

    assert run.reload.canceled?
    assert_equal [ "observado", "SRC-0007" ], run.events.find_by(action: "run_retried").values_at(:prov, :source)
  end

  test "tells the drawer that a job started, stopped and was retried, and leaves its steps' journal out" do
    run = acting_as(:owner) { Run.start(:demo) }
    perform_enqueued_jobs
    acting_as(:owner) { run.retry }
    perform_enqueued_jobs

    get dev_session_path
    get activity_path

    lines = css_select("main tbody tr").map { |row| row.css("[data-activity-who], [data-activity-what]").map { it.text.strip }.join(" · ") }
    assert_equal [ "Sistema · Concluiu «Trabalho de demonstração»", "Você · Tentou de novo «Trabalho de demonstração»",
      "Sistema · Parou num erro em «Trabalho de demonstração»", "Você · Iniciou «Trabalho de demonstração»" ], lines.first(4)
    assert_not lines.any? { it.include?("passo") }
  end

  test "tells the drawer apart a step that failed after the job was canceled" do
    run = acting_as(:owner) { Run.start(:test_fact, arguments: { cancel: "two", fail: "two" }) }
    run.execute_now

    get dev_session_path
    get activity_path

    lines = css_select("main tbody tr").map { |row| row.css("[data-activity-who], [data-activity-what]").map { it.text.strip }.join(" · ") }
    job = Run.title_of(run.kind)
    assert_equal [ "Sistema · Registrou um erro depois do cancelamento de «#{job}»", "Você · Cancelou «#{job}»", "Você · Iniciou «#{job}»" ],
      lines.first(3)
    assert_not lines.any? { it.include?("arou num erro") }
  end

  test "starts the demo from the styleguide, in development and tests only" do
    get dev_session_path
    get styleguide_path
    assert_select "section#job form[action='/dev/execucoes'] button", "Iniciar o trabalho de demonstração"

    assert_difference -> { Run.count } do
      post dev_runs_path
    end
    assert_redirected_to run_path(Run.last)
    assert_equal [ "demo", { "pause" => 0 } ], [ Run.last.kind, Run.last.arguments ]
  end

  private
    def as_agent(verb, path, scopes, presence: "agent", body: nil)
      Brain::BearerAuth.with_tokens("t" => { scopes:, presence: }) do
        process verb, path, params: body&.to_json, headers: { "Authorization" => "Bearer t", "Content-Type" => "application/json" }
      end
    end
end
