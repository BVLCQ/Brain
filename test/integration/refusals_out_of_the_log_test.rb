require "test_helper"

# A refusal quotes what was asked, and Rails logs every error a controller rescues with its message, at production's level.
# Each call here fails in one of the ways it can, over JSON, a page's form and MCP, and none of the words asked for reaches the log.
class RefusalsOutOfTheLogTest < ActionDispatch::IntegrationTest
  include McpCalls, TaskTestHelper

  # Nobody's e-mail, a name two people answer to, one too long, and one Brain knows.
  ASKED = { "zuleica-demo@example.com" => "not_found", "Chef-demo" => "ambiguous", "Zuleica-demo #{"x" * 320}" => "usage", "Mari-demo" => "ok" }.freeze

  test "keeps who people.resolve is asked for out of the log, whatever it answers, over JSON and MCP" do
    get dev_session_path
    token = mcp_token(:read)

    ASKED.each do |who, code|
      log = info_log { get "/pessoas/nomes/resolucao.json", params: { who: } }
      assert_equal code, answer(response.parsed_body), who
      assert_match(/resolucao\.json\?who=\[FILTERED\]/, log)
      assert_kept_out log, who, code

      log = info_log { assert_equal code, answer(mcp_call("brain_people", { action: "resolve", params: { who: } }, token:).first), who }
      assert_kept_out log, who, code

      assert_kept_out info_log { mcp_call("brain_person", { name: who }, token:) }, who, "ok"
    end
  end

  test "keeps the people a task is given out of the log, over JSON, the form and MCP" do
    get dev_session_path
    token = mcp_token(:write)

    { "Zuleica-demo" => "not_found", "Chef-demo" => "ambiguous" }.each do |who, code|
      { owner: who, people: [ who ] }.each do |field, given|
        log = info_log { post "/tarefas.json", params: { title: "Ligar", field => given }, as: :json }
        assert_equal code, response.parsed_body.dig("error", "code")
        assert_kept_out log, who, code

        assert_kept_out info_log { post "/tarefas", params: { task: { title: "Ligar", field => given } } }, who, code

        log = info_log do
          body, = mcp_call("brain_tasks", { action: "open", params: { title: "Ligar", field => given, prov: "observado", source: "SRC-0001" } }, token:)
          assert_equal code, body.dig("error", "code")
        end
        assert_kept_out log, who, code
      end
    end
  end

  test "keeps who took a decision out of the log" do
    get dev_session_path

    log = info_log { post "/decisoes.json", params: { title: "Abrir aos domingos", decided_by: [ "Zuleica-demo" ] }, as: :json }
    assert_equal "not_found", response.parsed_body.dig("error", "code")
    assert_kept_out log, "Zuleica-demo", "not_found"
  end

  test "keeps a name out of the address too, however it is typed" do
    get dev_session_path

    [ "who[]", "who[a]", "person[who]", "Who" ].each do |key|
      [ key, CGI.escape(key) ].each do |typed|
        log = info_log { get "/pessoas/nomes/resolucao.json?#{typed}=Zuleica-demo" }
        assert_response :bad_request, typed
        assert_no_match(/Zuleica/, log, typed)
      end
    end
  end

  test "keeps the record and the document a link or an unlink names out of its logged refusal" do
    get dev_session_path

    refused = [ "TASK-0901", "Zuleica-demo" ].map do |target|
      -> { delete documents_doc_unlink_path(format: :json), params: { target:, ref: "https://docs.example.com/zuleica-demo" }, as: :json }
    end
    refused << -> { post documents_doc_link_path, params: { doc_link: { target: "Zuleica-demo", kind: "playbook", ref: "https://docs.example.com/zuleica-demo" } } }

    refused.each do |call|
      log = info_log(&call)
      assert_response :not_found
      refusal = log.lines.grep(/rescue_from handled/).sole
      assert_no_match(/zuleica/i, refusal)
    end
  end

  test "names a refused record by its class, and any other error with its message" do
    person = Person.new.tap { it.errors.add(:name, "'Zuleica-demo' já existe") }

    assert_match(/rescue_from handled ActiveRecord::RecordInvalid - $/, rescued(ActiveRecord::RecordInvalid.new(person)))
    assert_match(/rescue_from handled ActionController::ParameterMissing \(param is missing.+person/, rescued(ActionController::ParameterMissing.new(:person)))
  end

  test "keeps the words of a refusal no page answers out of the log, and any other error's in it" do
    refused = Brain::Error::NotFound.new("ninguém se chama Zuleica-demo")
    { refused => /Brain::Error::NotFound \(\[FILTERED\]\)/, RuntimeError.new("o disco sumiu") => /RuntimeError \(o disco sumiu\)/ }.each do |error, line|
      app = ActionDispatch::DebugExceptions.new(->(_env) { raise error })
      log = info_log { assert_raises(error.class) { app.call(asked) } }
      assert_match line, log
      assert_no_match(/Zuleica/, log)
    end

    wrapping = begin
      begin raise refused rescue raise(ArgumentError, "por outra coisa") end
    rescue ArgumentError => error then error
    end
    app = ActionDispatch::DebugExceptions.new(->(_env) { raise wrapping })
    log = info_log { assert_raises(ArgumentError) { app.call(asked) } }
    assert_match(/ArgumentError \(por outra coisa\)/, log)
    assert_no_match(/Zuleica/, log)
  end

  test "keeps what a request nobody could read says out of the log" do
    get dev_session_path
    broken = { "a JSON cut in the middle" => -> { post "/tarefas", params: "{\"title\": Zuleica-demo", headers: { "CONTENT_TYPE" => "application/json", "Accept" => "text/html" } },
      "a bad percent" => -> { get "/tarefas?nome=Zuleica%" }, "bytes that are no text" => -> { get "/tarefas?nome=Zuleica%ff" }, "a name twice over" => -> { get "/tarefas?Zuleica=1&Zuleica[a]=2" } }

    broken.each do |how, call|
      log = info_log { in_production(&call) }
      assert_response :bad_request, how
      assert_no_match(/Zuleica(?!=\[FILTERED\]|=1|\[a\]=2)/, log, how)
    end
  end

  private
    # Where an error has its page, and its line in the log.
    def in_production
      config = Rails.application.env_config
      was = config.slice("action_dispatch.show_detailed_exceptions", "action_dispatch.show_exceptions")
      config.merge!("action_dispatch.show_detailed_exceptions" => false, "action_dispatch.show_exceptions" => :all)
      yield
    ensure
      config.merge!(was)
    end

    # A request as production has it, where an error with a status of its own is logged too.
    def asked
      Rack::MockRequest.env_for("/", "action_dispatch.show_exceptions" => :all, "action_dispatch.log_rescued_responses" => true, "action_dispatch.logger" => Rails.logger)
    end

    def answer(body) = body["ok"] ? "ok" : body.dig("error", "code")

    # What the log keeps at production's level.
    def info_log(&)
      written = StringIO.new
      logger = ActiveSupport::Logger.new(written, level: :info)
      Rails.logger.broadcast_to(logger)
      yield
      written.string
    ensure
      Rails.logger.stop_broadcasting_to(logger)
    end

    def assert_kept_out(log, who, code)
      assert_no_match(/#{Regexp.escape(who.first(12))}|marina-demo|heitor-demo/i, log)
      assert_match(/rescue_from handled #{Brain::Error.for(code)} - \S+\.rb:\d+/, log) unless code == "ok"
    end

    def rescued(error)
      info_log { ActiveSupport::Notifications.instrument("rescue_from_callback.action_controller", exception: error) }
    end
end
