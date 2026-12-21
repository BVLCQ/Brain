require "test_helper"

# Refletir in the /ask panel (P5-07b, spec/05 §6, ADR-0022 item 7): a reflection asked as a turn of the conversation, on
# the fake Hindsight in full mode. The turn keeps the label, the text and the state Memory::Reflection gave; the thread goes
# on with a recall; no event carries the text; a blank question and a mode that does not reflect refuse before anything is
# sent; every presence may ask it.
class ConversationReflectTest < ActiveSupport::TestCase
  include MachineZone, FullMemory

  setup do
    full_memory
    Hindsight::Provider.store([ Brain::Extensions::MemoryProvider::Document.new(id: "SRC-0901", bank: "memory", title: "forno",
      content: "heitor-demo conferiu o forno a lenha às 5h") ], bank: "memory")
  end

  test "keeps a reflection as a turn, labelled [memória], and the thread goes on with a recall" do
    turn = acting_as(:owner) { Conversation.reflect("o forno a lenha foi conferido?") }

    assert_equal [ 1, true, "answered", "[memória]", false ], [ turn.position, turn.reflection?, turn.reflection_state, turn.answer["label"], turn.none? ]
    assert_includes turn.reflection_text, "conferiu o forno a lenha"
    assert_equal %w[ kind label state text ], turn.answer.keys.sort, "nothing else of the reflection is kept"
    assert_equal [ "o forno a lenha foi conferido?", "owner" ], [ turn.conversation.title, turn.conversation.presence ]
    assert_equal [ "conversation_opened" ], turn.conversation.events.pluck(:action)
    assert_not_includes turn.conversation.events.map(&:particulars).to_json, "conferiu o forno"

    follow_up = acting_as(:owner) { Conversation.ask("e a DEC-0902?", conversation: turn.conversation) }
    assert_equal [ 2, false ], [ follow_up.position, follow_up.reflection? ]
    assert_equal "DEC-0902", follow_up.parts.first["code"]
    assert_equal %w[ conversation_opened conversation_asked ], turn.conversation.reload.events.order(:id).pluck(:action)
  end

  test "says Não consta, and the server down, as the turn's state, with no text" do
    empty = acting_as(:owner) { Conversation.reflect("qual cor preferida tem gato vizinho?") }
    assert_equal [ "empty", true, nil ], [ empty.reflection_state, empty.none?, empty.reflection_text ]

    stub_request(:post, "http://127.0.0.1:8890/v1/default/banks/brain/reflect").to_raise(Errno::ECONNREFUSED)
    down = acting_as(:owner) { Conversation.reflect("e o fermento?", conversation: empty.conversation) }
    assert_equal [ 2, "unavailable", true, nil ], [ down.position, down.reflection_state, down.none?, down.reflection_text ]
  end

  test "refuses a blank question as a recall's, and a reflect outside full mode, before anything is written or sent" do
    counts = -> { [ Conversation.count, ConversationTurn.count, EgressEntry.count ] }
    before = counts.call

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Conversation.reflect("   ") } }
    assert_equal [ Conversation.refusal(:asked, :question_blank, field: :question).message, "question" ], [ error.message, error.details[:field] ]
    assert_not_requested :post, %r{/reflect\z}

    MemorySetup.current.update!(mode: "embed", mental_models: false)
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Conversation.reflect("o forno?", conversation: conversations(:forno)) } }
    assert_equal "mode", error.details[:field]
    assert_equal before, counts.call, "nothing written, nothing sent"
    assert_equal 2, conversations(:forno).turns.count, "the conversation it would continue is untouched"
    assert_not_requested :post, %r{/reflect\z}
  end

  test "lets every presence ask a reflection, each the same answer" do
    turns = PRESENCE_CASES.keys.excluding(:system).map do |who|
      acting_as(who) { Conversation.reflect("o forno a lenha foi conferido?") }
    end

    assert_equal [ "answered" ], turns.map(&:reflection_state).uniq
    assert_equal %w[ owner agent agent unattended ], turns.map { it.presence }
    assert_equal [ nil, "claude-code", "claude-code", "auto-sync" ], turns.map(&:actor_name)
  end

  test "summarises a turn as the JSON face says it: a recall's parts, a reflection's state" do
    assert_equal "1 parte com fonte", conversation_turns(:forno_1).summary
    assert_equal "Não consta: nenhum registro, documento ou memória com fonte responde a isso.",
      ConversationTurn.new(answer: { parts: [] }).summary
    assert_equal "Reflexão da memória [memória]: confirme no documento antes de afirmar.",
      acting_as(:owner) { Conversation.reflect("o forno a lenha foi conferido?") }.summary
    assert_match(/\ANão consta/, acting_as(:owner) { Conversation.reflect("qual cor preferida tem gato vizinho?") }.summary)
  end
end
