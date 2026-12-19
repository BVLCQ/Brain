require "test_helper"

# Reflect (P5-07, spec/05 §6, Brain 2's `memory reflect`): the memory server's LLM answers from the memory bank, in full
# mode only, on the fake Hindsight. The answer is a clue labelled `[memória]`, "Não consta" when empty, and an
# unavailable server is said, never raised; outside full mode nothing is sent.
class Memory::ReflectionTest < ActiveSupport::TestCase
  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    MemorySetup.create!(mode: "full")
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno",
      content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
  end

  test "answers from the memory bank, labelled as a clue to confirm" do
    reflection = Memory::Reflection.new("o forno a lenha foi conferido?")

    assert_equal [ "answered", false, "[memória]" ], reflection.as_json.values_at("state", "none", "label")
    assert_includes reflection.text, "conferiu o forno a lenha"
    assert_match "Confirme no documento", reflection.as_json["note"]
    assert_requested :post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect", body: { query: "o forno a lenha foi conferido?", budget: "mid" }.to_json
  end

  test "says Não consta when the memory has nothing to answer" do
    reflection = Memory::Reflection.new("qual cor preferida tem gato vizinho?")

    assert_equal [ nil, "empty", true ], [ reflection.text, reflection.state, reflection.none? ]
    assert_match(/\ANão consta/, reflection.as_json["note"])
  end

  test "carries any question the command takes, unicode separators included, as JSON text" do
    question = "forno lenha conferido\u0085às 5h?"

    assert_equal "answered", Memory::Reflection.new(question).state
    assert_requested :post, %r{/reflect\z}, body: { query: question, budget: "mid" }.to_json
  end

  test "refuses a blank question before anything is sent" do
    [ "", "   ", "\n\t" ].each do |question|
      assert_raises(Brain::Error::Validation, question.inspect) { Memory::Reflection.new(question) }
    end

    assert_not_requested :post, %r{/reflect\z}
  end

  test "is refused outside full mode, and with the memory extension off, sending nothing" do
    %w[ embed none ].each do |mode|
      MemorySetup.current.update!(mode:)

      assert_no_difference -> { EgressEntry.count }, mode do
        assert_match "modo completo", assert_raises(Brain::Error::Validation) { Memory::Reflection.new("o forno?") }.message
      end
    end

    MemorySetup.current.update!(mode: "full")
    extensions(:hindsight).update!(enabled: false)
    assert_match "não reflete", assert_raises(Brain::Error::Validation) { Memory::Reflection.new("o forno?") }.message
    assert_not_requested :post, %r{/reflect\z}
  end

  test "says the server is unavailable when it does not answer or answers an error, and lists the call" do
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect").to_raise(Errno::ECONNREFUSED)
    down = assert_difference(-> { EgressEntry.where(purpose: "memory.server").count }, 1) { Memory::Reflection.new("o forno?") }

    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect").to_return(status: 500, body: { detail: "LLM key refused" }.to_json)
    failing = Memory::Reflection.new("o forno?")

    assert_equal [ "unavailable", "unavailable" ], [ down.state, failing.state ]
    assert_match "não respondeu", down.as_json["note"]
  end

  test "answers every presence the same, and writes nothing but the egress row" do
    answers = PRESENCE_CASES.keys.map do |who|
      assert_no_difference -> { Event.count } do
        acting_as(who) { Memory::Reflection.new("o forno a lenha foi conferido?").as_json }
      end
    end

    assert_equal 1, answers.uniq.size
  end

  test "keeps a long answer to a page" do
    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect").to_return(body: { text: "fermento " * 2_000 }.to_json)

    assert_equal Memory::Reflection::TEXT_MAX, Memory::Reflection.new("o fermento?").text.size
  end
end
