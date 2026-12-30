require "test_helper"

# Every place that shows what the memory answers, with a fact its LLM invented (Memory::Citation, spec/05 §4): `[memória]`, with the note
# that it is a hint, and never the record's provenance; and nothing for the exact words. /ask, the test on Memória, the pages of a person,
# a goal and a project, the hook, and an agent's recall, question and dossier.
class MemoryHintsTest < ActionDispatch::IntegrationTest
  include McpCalls

  INVENTED = "Marina prometeu entregar as chaves novas na sexta."
  ASKED = "como ficou a entrega das chaves da padaria?"
  LITERAL = "o que foi dito exatamente sobre as chaves da padaria?"

  setup do
    BrainMcp::Endpoint.reset!
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, FakeHindsight::ROOT).to_rack(FakeHindsight.new)
    acting_as(:owner) do
      MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0513" } }) # secret-scan: allow
      Memory::Sync.new.then { |sync| sync.rebuild(digest: sync.preview(strangers: sync.strangers).digest) }
    end
    2.times { Memory::Sync.new.run }
    @facts = Decision.order(:id).pluck(:code)
    stub_request(:post, %r{/memories/recall\z}).to_return { { status: 200, headers: { "content-type" => "application/json" }, body: { results: @facts.map { fact(it) } }.to_json } }
    @hint = I18n.t("memory.recall.hint", code: "DEC-0901")
  end

  test "/ask and the test on Memória say under it that it is a hint, and answer the exact words with nothing" do
    @facts = %w[ DEC-0901 ]
    get dev_session_path
    post conversations_path, params: { question: ASKED }
    get conversation_path(Conversation.last)
    assert_hint "[data-part='DEC-0901']"

    get settings_memory_recall_test_path, params: { pergunta: ASKED }
    assert_hint "[data-part='DEC-0901']"
    get settings_memory_recall_test_path, params: { pergunta: LITERAL }
    assert_select "[data-part='DEC-0901']", 0
    assert_no_match INVENTED, response.body
  end

  test "the pages of a person, a project and a goal say it in “Da memória”" do
    get dev_session_path
    project = projects(:reforma)
    acting_as(:owner) { decisions(:forno_misto).update!(project:) }
    [ person_path("marina-demo"), project_path(project.code), goal_path(project.goal.code) ].each do |page|
      get page
      follow_redirect! while response.redirect?
      assert_select "[data-memory] [data-excerpt]", { minimum: 1 }, page
      css_select("[data-memory] [data-excerpt]").each do |excerpt|
        assert_equal [ "[memória]" ], excerpt.css(".badge").map { it.text.strip }, page
        assert_equal I18n.t("memory.recall.hint", code: excerpt["data-excerpt"]), excerpt.at_css("[data-hint]").text, page
      end
    end
  end

  test "an agent reads it so too, in a recall, a question, a dossier and the hook" do
    @facts = %w[ DEC-0901 ]
    token = mcp_token(:write)
    { "recall" => { question: ASKED }, "ask" => { question: ASKED }, "dossier" => { ref: "marina-demo" } }.each do |action, params|
      body, error = mcp_call("brain_memory", { action:, params: }, token:)
      assert_not error, body.inspect
      told = parts_in(body)
      assert_equal [ [ "[memória]", INVENTED, @hint, nil ] ], told.map { it.values_at("label", "excerpt", "note", "on") }, action
    end

    hook = acting_as(:owner) { AccessToken.issue(harness: harnesses(:claude_code), scopes: %w[ read relay ]) }.token
    post recall_hook_path, params: JSON.generate("hook_event_name" => "UserPromptSubmit", "prompt" => ASKED),
      headers: { "Authorization" => "Bearer #{hook}", "Content-Type" => "application/json", "Accept" => "application/json" }
    assert_match "- [memória] DEC-0901 (#{I18n.t("memory.hook.hint")}): #{INVENTED}", response.body
  end

  private
    def fact(document_id) = { id: SecureRandom.uuid, text: INVENTED, type: "world", document_id:, tags: [], scores: { semantic: 0.9 } }

    def assert_hint(place)
      assert_select place, 1 do
        assert_select ".badge-success", 0
        assert_select ".badge", text: "[memória]"
        assert_select "[data-hint]", text: @hint
      end
    end

    # The parts of an answer that cite the decision from the memory, wherever its JSON has them.
    def parts_in(value)
      case value
      when Hash then value["code"] == "DEC-0901" && value["leg"] == "memory" ? [ value ] : value.values.flat_map { parts_in(it) }
      when Array then value.flat_map { parts_in(it) }
      else []
      end
    end
end
