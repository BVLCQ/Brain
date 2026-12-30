require "test_helper"

# Routed recall and the dossier as commands (P5-05, spec/03 `brain_memory`): the owner and every token that may read get
# the same labelled parts, or "Não consta"; an agent's read through /mcp reaches the memory server and lists the call in
# the egress register, though a token's read writes nothing else; the params are judged like any command's.
class MemoryRecallTest < ActionDispatch::IntegrationTest
  include McpCalls, MachineZone, TaskTestHelper

  setup { BrainMcp::Endpoint.reset! }

  test "answers the owner a question of state from the records, each part with its leg, label and code" do
    get dev_session_path
    get memory_recall_path(format: :json), params: { question: "o que está atrasado?" }

    assert_response :success
    data = response.parsed_body.fetch("data")
    assert_equal({ "leg" => "record", "code" => "TASK-0908", "label" => "[declarado]", "excerpt" => "Fechar o cardápio de Natal · atrasada (vence 2026-12-12) · dono voce",
      "on" => nil, "status" => nil, "superseded_by" => nil }, data["parts"].first)
    assert_equal "answered", data.dig("legs", "record")
    assert_equal [ false, true ], [ data["none"], data.dig("route", "record") ]
  end

  test "says Não consta when nothing with a source answers" do
    get dev_session_path
    get memory_recall_path(format: :json), params: { question: "qual a cor preferida do gato do vizinho?" }

    assert_response :success
    assert response.parsed_body.dig("data", "none")
    assert_empty response.parsed_body.dig("data", "parts")
    assert_match(/\ANão consta/, response.parsed_body["summary"])
  end

  test "says that the records could not be read, on every face, when a question takes too long to read" do
    fold = Folding.method(:fold)
    Folding.define_singleton_method(:fold) { |text| text.to_s.include?("ZZZ") ? raise(Regexp::TimeoutError, "regexp match timeout") : fold.call(text) }
    asked = "o que está atrasado ZZZ?"
    get dev_session_path

    get memory_recall_path(format: :json), params: { question: asked }
    assert_response :success
    assert_equal [ true, "unread", false ], [ response.parsed_body.dig("data", "none"), response.parsed_body.dig("data", "legs", "record"), response.parsed_body.dig("data", "route", "record") ]
    assert_equal I18n.t("memory.recall.unread"), response.parsed_body["summary"]

    get settings_memory_recall_test_path(format: :json), params: { pergunta: asked }
    assert_match I18n.t("memory.recall.unread"), response.parsed_body["summary"]
    get settings_memory_recall_test_path, params: { pergunta: asked }
    assert_select "[data-recall-unread]", /#{I18n.t("conversations.answer.unread")}/
    assert_select "[data-recall-none]", 0

    post conversations_path, params: { question: asked }
    follow_redirect!
    assert_select "[data-answer=unread]", /#{I18n.t("conversations.answer.unread")}/
    assert_no_match(/Não consta\./, css_select("[data-answer]").text)
    assert_equal I18n.t("memory.recall.unread"), ConversationTurn.last.summary
  ensure
    Folding.define_singleton_method(:fold, fold)
  end

  # Read in no time, and known not to be readable (issue #421): "Não consta" would be false.
  test "says that the records could not be read, on every face, when the question denies what Brain cannot tell" do
    memory_server_with("SRC-0901" => "heitor-demo conferiu o forno a lenha às 5h")

    [ "o que eu não preciso fazer hoje?", "não me fala do cardápio, o que está atrasado?" ].each do |asked|
      assert_said_everywhere "unread", asked, legs: %w[ empty unconfirmed ]
      assert_equal [ "unread", true ], response_to(asked).values_at("legs", "route").then { |legs, route| [ legs["record"], route["record"] ] }
    end
  end

  # Issue #421: hers are told, and that nothing is recorded of the other one is told with them.
  test "names, on every face, whom it asks about beside somebody Brain knows and no record is of" do
    asked = "quais as pendências do caio-demo e do contador?"
    said = I18n.t("memory.recall.missing", names: "contador")

    body, error = mcp_call("brain_memory", { action: "recall", params: { question: asked } }, token: mcp_token(:read))
    assert_not error
    assert_equal [ "1 parte com fonte. #{said}", [ "contador" ] ], [ body["summary"], body.dig("data", "missing") ]

    get dev_session_path
    assert_equal [ "contador" ], response_to(asked)["missing"]
    assert_not response_to("quais as pendências do caio-demo?").key?("missing")
    get settings_memory_recall_test_path(format: :json), params: { pergunta: asked }
    assert response.parsed_body["summary"].end_with?(said), response.parsed_body["summary"]
    get settings_memory_recall_test_path, params: { pergunta: asked }
    assert_select "[data-leg=record] [data-missing]", said
    post conversations_path, params: { question: asked }
    follow_redirect!
    assert_select "[data-leg=record] [data-part]", 1
    assert_select "[data-leg=record] [data-missing]", said
    assert_equal "1 parte com fonte. #{said}", ConversationTurn.last.summary
  end

  test "asks the banks all the same when the records could not be read" do
    memory_server_with("SRC-0901" => "heitor-demo conferiu o forno a lenha às 5h", "SRC-0905" => "forno a lenha: varrer as brasas antes de assar")
    fold = Folding.method(:fold)
    Folding.define_singleton_method(:fold) { |text| text.to_s.include?("ZZZ") ? raise(Regexp::TimeoutError, "regexp match timeout") : fold.call(text) }

    recall = Memory::Router.new.recall("forno a lenha conferido às 5h ZZZ?")
    assert_equal [ "unread", "answered" ], recall.legs.values_at("record", "memory")
    assert_includes recall.parts.map(&:code), "SRC-0901"
  ensure
    Folding.define_singleton_method(:fold, fold)
  end

  test "reaches the memory server for an agent's read through MCP, and lists the call though the read writes nothing else" do
    memory_server_with("SRC-0901" => "heitor-demo conferiu o forno a lenha às 5h", "SRC-0905" => "forno a lenha: varrer as brasas antes de assar")
    token = mcp_token(:read)

    body, error = nil
    assert_difference -> { EgressEntry.where(purpose: "memory.server").count }, 2 do
      assert_no_difference -> { Event.count } do
        body, error = mcp_call("brain_memory", { action: "recall", params: { question: "forno a lenha conferido às 5h?" } }, token:)
      end
    end

    assert_not error
    assert_equal [ [ "memory", "SRC-0901", "[doc]" ], [ "knowledge", "SRC-0905", "[doc]" ] ],
      body.dig("data", "parts").map { it.values_at("leg", "code", "label") }
    assert_equal [ true ], EgressEntry.where(purpose: "memory.server").order(:id).last(2).map(&:allowed).uniq
  end

  # A question the memory bank has nothing for is not answered with the nearest reference document (P5-10j), the same on every
  # surface, and each says what was not asked and how to ask it.
  test "says Não consta on every surface, and how to ask for a document, when only the knowledge bank has something" do
    memory_server_with("SRC-0905" => "forno a lenha: varrer as brasas antes de assar")
    asked = "forno a lenha conferido às 5h?"

    body, error = mcp_call("brain_memory", { action: "recall", params: { question: asked } }, token: mcp_token(:read))
    assert_not error
    assert_equal [ true, "unconfirmed" ], [ body.dig("data", "none"), body.dig("data", "legs", "knowledge") ]
    assert_equal I18n.t("memory.recall.unconfirmed"), body["summary"]
    assert_nil Memory::Hook.frame(Memory::Hook.recall(asked))

    get dev_session_path
    get settings_memory_recall_test_path, params: { pergunta: asked }
    assert_select "[data-recall-none]", /#{Regexp.escape I18n.t("conversations.answer.details.unconfirmed")}/
    post conversations_path, params: { question: asked }
    follow_redirect!
    assert_select "[data-answer=none]", /Não consta\..*#{Regexp.escape I18n.t("conversations.answer.details.unconfirmed")}/m
    assert_equal I18n.t("memory.recall.unconfirmed"), ConversationTurn.last.summary
    assert_not_requested :post, %r{/knowledge-banks/brain-knowledge/search\z}

    # What the sentence tells him to do.
    get memory_recall_path(format: :json), params: { question: "o que diz o manual sobre o forno a lenha?" }
    assert_equal [ "SRC-0905" ], response.parsed_body.dig("data", "parts").map { it["code"] }
  end

  # A leg that could not be asked found nothing because it did not look (P5-10j): on no surface is that "Não consta".
  test "says that Brain could not look, on every surface, when the memory failed, alone or with the knowledge bank" do
    memory_server_with("SRC-0905" => "forno a lenha: varrer as brasas antes de assar")

    stub_request(:post, %r{/banks/brain/memories/recall\z}).to_timeout
    assert_said_everywhere "unreached", "forno a lenha conferido às 5h?", legs: %w[ unavailable unconfirmed ]
    stub_request(:post, %r{/knowledge-banks/brain-knowledge/search\z}).to_timeout
    assert_said_everywhere "unreached", "o que diz o manual do forno a lenha?", legs: %w[ unavailable unavailable ]
  end

  test "says that Brain could not look, on every surface, when the server is asked nothing now" do
    memory_server_with("SRC-0901" => "heitor-demo conferiu o forno a lenha às 5h")
    silence = Memory.method(:silence)

    %w[ held another untold ].each do |state|
      Memory.define_singleton_method(:silence) { state }
      assert_said_everywhere "unreached", "forno a lenha conferido às 5h?", legs: [ state, state ]
      assert_select "[data-memory-held]", I18n.t("conversations.answer.states.#{state}")
    end
  ensure
    Memory.define_singleton_method(:silence, silence)
  end

  test "says that a question was too short to be sent to the memory, on every surface" do
    memory_server_with("SRC-0901" => "a senha do wifi está no quadro")

    assert_said_everywhere "short", "senha wifi", legs: %w[ skipped skipped ]
  end

  test "sends nothing and lists nothing for a recall or a dossier asked outside the JSON face" do
    memory_server_with("SRC-0901" => "heitor-demo conferiu o forno a lenha às 5h", "SRC-0905" => "forno a lenha: varrer as brasas antes de assar")
    get dev_session_path

    [ [ memory_recall_path, { question: "forno a lenha conferido às 5h?" } ], [ memory_recall_path, { question: "forno a lenha " * 200 } ],
      [ memory_dossier_path, { ref: "heitor-demo" } ] ].each do |path, params|
      [ {}, { "Accept" => "*/*" } ].each do |headers|
        assert_no_difference -> { EgressEntry.count }, headers.inspect do
          get path, params:, headers:
        end
        assert_response :not_acceptable, "#{path} #{headers.inspect}"
      end
    end
    assert_not_requested :post, %r{/banks/brain/memories/recall\z}
    assert_not_requested :post, %r{/knowledge-banks/brain-knowledge/search\z}
  end

  test "answers every presence the same" do
    question = { question: "como está a DEC-0902?" }
    get dev_session_path
    get memory_recall_path(format: :json), params: question
    owner = response.parsed_body["data"]
    reset!

    %i[ read write relay unattended ].each do |kind|
      get memory_recall_path(format: :json), params: question, headers: { "Authorization" => "Bearer #{mcp_token(kind)}" }
      assert_response :success, kind
      assert_equal owner, response.parsed_body["data"], kind
    end
    assert_equal [ "DEC-0902" ], owner["parts"].map { it["code"] }
  end

  test "judges the question like any param: required, text, at most two thousand characters" do
    token = mcp_token(:read)

    [ {}, { question: "x" * (Memory::QUESTION_MAX + 1) }, { question: "forno", extra: "1" } ].each do |params|
      body, error = mcp_call("brain_memory", { action: "recall", params: }, token:)
      assert error, params.keys.inspect
      assert_equal "usage", body.dig("error", "code"), params.keys.inspect
    end
  end

  test "answers a dossier from the records alone with memory off, and says the memory is off" do
    MemorySetup.create!(mode: "none")
    get dev_session_path
    get memory_dossier_path(format: :json), params: { ref: "PROJ-91" }

    assert_response :success
    data = response.parsed_body["data"]
    assert_equal [ "project", "PROJ-91", "Reforma da loja", "off" ], [ data["kind"], data["code"], data.dig("card", "title"), data["memory"] ]
    assert_empty data["excerpts"]
  end

  test "refuses a dossier of what is no record and no person as not found" do
    body, error = mcp_call("brain_memory", { action: "dossier", params: { ref: "PROJ-9999" } }, token: mcp_token(:read))

    assert error
    assert_equal "not_found", body.dig("error", "code")
    assert_match(/não consta/, body.dig("error", "message"))
  end

  test "lists recall and dossier in brain_memory for a read token" do
    tool = mcp_tools(token: mcp_token(:read)).find { it["name"] == "brain_memory" }
    assert_equal %w[ conversations_list cost describe dossier model_show models_list recall reflect ], tool.dig("inputSchema", "properties", "action", "enum").sort
  end

  private
    # The JSON face, MCP, the recall test on both faces, /ask and the hook, each in the words of `name`, and none with "Não consta".
    # The last page asked is /ask's.
    def response_to(asked)
      get memory_recall_path(format: :json), params: { question: asked }
      response.parsed_body.fetch("data")
    end

    def assert_said_everywhere(name, asked, legs:)
      summary = I18n.t("memory.recall.#{name}")
      words = [ I18n.t("conversations.answer.#{name}"), I18n.t("conversations.answer.details.#{name}") ]
      assert_no_match(/não consta/i, [ summary, *words ].join(" "))

      body, error = mcp_call("brain_memory", { action: "recall", params: { question: asked } }, token: mcp_token(:read))
      assert_not error
      assert_equal [ summary, *legs ], [ body["summary"], *body.dig("data", "legs").values_at("memory", "knowledge") ], asked

      get dev_session_path
      get memory_recall_path(format: :json), params: { question: asked }
      assert_equal summary, response.parsed_body["summary"]
      get settings_memory_recall_test_path(format: :json), params: { pergunta: asked }
      assert response.parsed_body["summary"].end_with?(summary), response.parsed_body["summary"]
      assert_nil Memory::Hook.frame(Memory::Hook.recall(asked))

      get settings_memory_recall_test_path, params: { pergunta: asked }
      assert_equal words, css_select("[data-recall-#{name}] p").map { it.text.squish }
      assert_select "[data-recall-none]", 0
      post conversations_path, params: { question: asked }
      follow_redirect!
      assert_equal words, css_select("[data-answer=#{name}] p").first(2).map { it.text.squish }
      assert_select "[data-answer=none]", 0
      assert_equal summary, ConversationTurn.last.summary
    end

    def memory_server_with(documents)
      extensions(:hindsight).update!(enabled: true)
      stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)
      documents.each do |code, content|
        bank = code == "SRC-0905" ? "knowledge" : "memory"
        Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: code, bank:, title: code, content:) ], bank:)
      end
    end
end
