require "test_helper"

# "Pedir ao agente agora" at the command layer (P4-11b, spec/07 §2 with §5's limits): the write behind the caixa's and
# the reader's button, on Documentos' page and on the JSON face, for every presence; the dump under way keeps a second
# from starting, and its card and button follow on the page.
class InboxDumpPageTest < ActionDispatch::IntegrationTest
  TOKENS = {
    "escrita" => { client_id: "claude-code", scopes: %w[ read write ] },
    "relay" => { client_id: "claude-code", scopes: %w[ read write relay ] },
    "noturno" => { client_id: "auto-sync", scopes: %w[ read write ], presence: "unattended" }
  }.freeze

  test "starts the dump from the caixa for the owner, and follows it on the page while it runs" do
    sign_in_as_owner
    get documents_path
    assert_select "button[data-command=inbox-agent-run][aria-keyshortcuts=a]", text: "Pedir ao agente agora"
    assert_select "[data-inbox] form[action=?]", documents_dump_path

    post documents_dump_path
    assert_redirected_to documents_path
    assert_equal "O agente vai processar a caixa de entrada agora; o andamento fica na caixa e em Atividade.", flash[:notice]
    run = Run.find_by!(kind: "inbox_dump")
    assert_equal [ "owner", "owner" ], [ run.presence, run.actor_kind ]

    get documents_path
    assert_select "section[id=run_#{run.id}]", text: /Processamento da caixa de entrada/
    # the button waits while the dump runs
    assert_select "button[data-command=inbox-agent-run]", count: 0
  end

  test "says that nobody will read the inbox when no agent can run" do
    Harness.delete_all
    sign_in_as_owner
    post documents_dump_path
    assert_match(/\ANinguém vai ler a caixa de entrada agora: .+\. Os originais continuam nela\.\z/, flash[:notice])
  end

  test "offers the reader's summary-less original the same ask, and its page carries the card too" do
    original = Original.inbox.first
    sign_in_as_owner
    get document_path(original.code, aba: "resumo")
    assert_select "[data-summary-empty] button[data-command=inbox-agent-run][aria-keyshortcuts=a]", text: "Pedir ao agente agora"

    post documents_dump_path
    get document_path(original.code)
    assert_select "section[id=run_#{Run.find_by!(kind: 'inbox_dump').id}]"
    assert_select "[data-summary-empty] button[data-command=inbox-agent-run]", count: 0
  end

  test "shows the dump's card on the reader while it is active or an hour fresh, and leaves an older one to the caixa" do
    original = Original.inbox.first
    sign_in_as_owner
    post documents_dump_path
    run = Run.find_by!(kind: "inbox_dump")

    get document_path(original.code)
    assert_select "section[id=run_#{run.id}]", text: /Processamento da caixa de entrada/

    run.update!(status: Run::STATUSES[:succeeded], finished_at: 2.hours.ago, updated_at: 2.hours.ago)
    get document_path(original.code)
    assert_select "section[id=run_#{run.id}]", { count: 0 }, "a dump past the news window is not the reader's card"
    get documents_path
    assert_select "section[id=run_#{run.id}]", { count: 1 }, "the caixa keeps the last dump, so its result stays reachable"

    run.update!(finished_at: 30.minutes.ago, updated_at: 30.minutes.ago)
    get document_path(original.code)
    assert_select "section[id=run_#{run.id}]", { text: /Processamento da caixa de entrada/ },
      "an end within the news window is still news on the reader"
  end

  test "serves the JSON face with its summary, and refuses a second dump while one is under way" do
    sign_in_as_owner
    post documents_dump_path(format: :json), as: :json
    assert_response :created
    assert_equal true, response.parsed_body["ok"]
    run = Run.find_by!(kind: "inbox_dump")
    assert_equal Run::STATUSES[:queued], response.parsed_body.dig("data", "run", "state")
    assert_equal run_path(run), response.parsed_body.dig("data", "run", "path")
    assert_equal I18n.t("documents.dumps.create.asked"), response.parsed_body["summary"]

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { InboxDump.start_now } }
    assert_equal "O agente já está na caixa de entrada: espere ele terminar.", error.message
  end

  test "answers every presence: an agent relaying the owner starts it with his words, an agent alone meets his gate, an unattended run is refused" do
    as_token("relay", :post, "/documentos/processamento.json", { quote: "pode processar agora" })
    assert_response :created
    assert_equal [ "agent", "pode processar agora" ], Run.find_by!(kind: "inbox_dump").then { [ it.presence, it.quote ] }
    Run.find_by!(kind: "inbox_dump").update!(status: Run::STATUSES[:succeeded])

    as_token("escrita", :post, "/documentos/processamento.json", {})
    assert_refused "gate_required"
    as_token("noturno", :post, "/documentos/processamento.json", {})
    assert_refused "forbidden_presence"
    assert_equal 1, Run.where(kind: InboxDump::KIND).count, "a refusal starts nothing"
  end

  private
    def sign_in_as_owner
      get dev_session_path
    end

    def as_token(token, verb, path, body)
      Brain::BearerAuth.with_tokens(TOKENS) do
        reset!
        process(verb, path, params: body.to_json, headers: { "Authorization" => "Bearer #{token}", "Content-Type" => "application/json" })
      end
    end

    def assert_refused(code)
      assert_equal code, response.parsed_body.dig("error", "code"), response.body
    end
end
