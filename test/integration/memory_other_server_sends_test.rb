require "test_helper"
require "support/other_memory_server"

# A whole round with the memory in a server that is not Brain's (P5-14): the sync, his pages, his questions, an agent over MCP, and the hook at
# each message. Everything that server hears is looked at, and what it is must be one of the things the page told him before his yes
# (Memory::OtherServer::GOES), and each of those must be heard. Who sends each, in the code: test/static/other_server_sends_test.rb.
class MemoryOtherServerSendsTest < ActionDispatch::IntegrationTest
  include ActiveJob::TestHelper, OtherMemoryServer, McpCalls

  QUESTIONS = [ "O que a Marina decidiu sobre o forno?", "Quando a padaria fecha na véspera de Natal?", "Quem cuida da reforma?" ].freeze
  # Nothing of Brain's: the agent asks at any message.
  MESSAGE = "refatora o cliente de outro repositório e usa a senha azul-123 do banco de testes".freeze

  test "the server hears what the page told him, and nothing else" do
    setup = move_there
    get dev_session_path

    sync_all
    get person_path(people(:marina_demo).slug)
    get goal_path(goals(:sem_sustos).code)
    get project_path(projects(:reforma).code)
    get planning_path
    get settings_memory_recall_test_path, params: { pergunta: QUESTIONS.first }
    post conversations_path, params: { question: QUESTIONS.second }

    agent = mcp_token(:read)
    mcp_call("brain_memory", { action: "recall", params: { question: QUESTIONS.third } }, token: agent)
    [ decisions(:forno_misto).code, goals(:sem_sustos).code, people(:marina_demo).slug ].each { |ref| mcp_call("brain_memory", { action: "dossier", params: { ref: } }, token: agent) }
    post "/hooks/recall", params: { prompt: MESSAGE, cwd: "/tmp/outro" }.to_json, headers: { "Authorization" => "Bearer #{agent}", "Content-Type" => "application/json", "Accept" => "application/json" }
    gone = wins(:farinha).tap { it.class.where(id: it.id).delete_all }.code
    sync_all

    told = @there.heard.map { |verb, path, _, body| [ kind_of(verb, path, body, setup), verb, path, body ] }
    assert_empty told.select { it.first.nil? }.map { it.drop(1) }, "heard, and not told"
    assert_equal Memory::OtherServer::GOES.sort, told.map(&:first).grep(String).uniq.sort
    assert_includes told.map(&:third), "/v1/default/banks/#{setup.server_bank}/documents/#{gone}", "a removed one by its code alone"
    assert_empty @here.heard
  end

  private
    # What a call carried, as the page names it; `:nothing` for one with no word of his, and nil for what nobody told.
    def kind_of(verb, path, body, setup)
      fields = body.present? ? JSON.parse(body) : {}
      return if path.sub(setup.server_bank, "").match?(/#{names.map { Regexp.escape(ERB::Util.url_encode(it)) }.join("|")}/)

      case [ verb, path ]
      in [ "POST", %r{/(?:memories|ingest)\z} ] then "texts" if fields["items"].all? { codes.include?(it["document_id"]) }
      in [ "POST", %r{/(?:recall|search)\z} ] then asked(fields.fetch("query"))
      in [ "GET" | "DELETE", _ ] then :nothing if body.blank?
      else :nothing if names.none? { body.to_s.include?(it) }
      end
    end

    def asked(query)
      if query.start_with?(MESSAGE) then "messages"
      elsif QUESTIONS.any? { query.start_with?(it) } then "questions"
      elsif names.include?(query) then "opened"
      end
    end

    def codes = @codes ||= [ Original, Decision, Win ].flat_map { it.pluck(:code) } + [ "WIN-0901", "WIN-0902" ]

    def names
      @names ||= Person.pluck(:name) + Goal.pluck(:title) + Project.pluck(:title) + Decision.pluck(:title)
    end
end
