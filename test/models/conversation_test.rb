require "test_helper"

# /ask as a conversation (P5-05, O-02, P-08, P-14, P-15): a question starts a conversation or continues one, each turn
# kept with the answer routed recall gave; the owner renames and deletes, an agent only asks and continues; no event
# carries a question, an answer, a title or a relayed quote; a deleted conversation comes back with Desfazer until the
# window closes, and then its text is gone for good.
class ConversationTest < ActiveSupport::TestCase
  include MachineZone, TaskTestHelper, ActiveJob::TestHelper

  # Recall that, while it waits on the banks, sees the conversation deleted from another window.
  class DeletedWhileRecalling
    def initialize(conversation)
      @conversation = conversation
    end

    def recall(question)
      Current.set(presence: "owner") { Conversation.find(@conversation.id).discard }
      Memory::Router.new.recall(question)
    end
  end

  QUESTION = "quais os prazos do caio-demo?"

  test "starts a conversation with the first question, titled by it, and continues it with the next" do
    conversation = acting_as(:owner) { Conversation.ask(QUESTION) }.conversation

    assert_equal [ QUESTION, "owner", nil ], [ conversation.title, conversation.presence, conversation.agent_mark ]
    turn = conversation.turns.sole
    assert_equal [ 1, QUESTION ], [ turn.position, turn.question ]
    assert_equal "TASK-0903", turn.parts.first["code"]
    assert_equal "answered", turn.leg_state("record")

    follow_up = acting_as(:owner) { Conversation.ask("e a DEC-0902?", conversation:) }
    assert_equal [ 2, conversation ], [ follow_up.position, follow_up.conversation ]
    assert_equal [ "DEC-0902" ], follow_up.parts.map { it["code"] }
    assert_equal %w[ conversation_opened conversation_asked ], conversation.events.order(:id).pluck(:action)
  end

  test "titles a long question by its first eighty characters, on one line" do
    question = "Quando o forno #{"a" * 200}?"
    title = acting_as(:owner) { Conversation.ask(question) }.conversation.title

    assert_equal 80, title.size
    assert title.end_with?("…")
    assert_not_includes title, " "
  end

  test "keeps no question, answer, title or relayed quote in any event" do
    conversation = acting_as(:relay) { Conversation.ask(QUESTION) }.conversation
    acting_as(:relay) { Conversation.ask("e o forno a lenha da reforma?", conversation:) }
    acting_as(:owner) { conversation.rename("Atrasos da marina-demo") }
    acting_as(:owner) { conversation.discard }

    events = Event.where(eventable: conversation).to_a
    assert_equal 4, events.size
    events.each do |event|
      dump = [ event.particulars, event.quote, event.source, event.code ].to_json
      [ QUESTION, "forno a lenha", "Atrasos", "marina-demo", "caio-demo", "TASK-0903", "pode registrar" ].each { assert_not_includes dump, it, event.action }
      assert_nil event.quote, event.action
    end
    assert_equal "relay", acting_as(:relay) { Current.voice }
    assert_equal({ "position" => 1, "via" => nil }.compact, events.first.particulars.except("via"))
  end

  test "lets an agent start and continue any conversation, with its mark, and refuses it the owner's acts" do
    conversation = acting_as(:agent) { Conversation.ask(QUESTION) }.conversation
    assert_equal "claude-code", conversation.agent_mark
    assert_equal "claude-code", conversation.turns.sole.agent_mark

    owners = conversations(:forno)
    assert_equal 3, acting_as(:agent) { Conversation.ask("e o forno?", conversation: owners) }.position

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { owners.rename("Do agente") } }
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { owners.discard } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { owners.rename("Da madrugada") } }
    assert_raises(Brain::Error::ForbiddenPresence) { acting_as(:unattended) { owners.discard } }
    assert_equal [ "Quando o forno a lenha foi conferido?", nil ], owners.reload.values_at(:title, :discarded_at)

    acting_as(:relay) { owners.rename("Forno conferido") }
    assert_equal "Forno conferido", owners.reload.title
    acting_as(:owner) { conversations(:agente).rename("Atrasos da reforma") }
    assert_equal "Atrasos da reforma", conversations(:agente).reload.title
  end

  test "marks a conversation an unattended run opened, and each turn it asked, with the run's name" do
    conversation = acting_as(:unattended) { Conversation.ask(QUESTION) }.conversation
    assert_equal [ "unattended", "auto-sync" ], [ conversation.presence, conversation.agent_mark ]
    assert_equal "auto-sync", conversation.turns.sole.agent_mark

    follow_up = acting_as(:unattended) { Conversation.ask("e o forno?", conversation: conversations(:forno)) }
    assert_equal "auto-sync", follow_up.agent_mark
    assert_nil conversations(:forno).agent_mark, "the owner's conversation keeps no mark for an unattended follow-up"
  end

  test "renames, and its undo puts the title back from the row, never from the event" do
    conversation = conversations(:forno)
    acting_as(:owner) { conversation.rename("Forno da reforma") }
    assert_equal [ "Forno da reforma", "Quando o forno a lenha foi conferido?" ], conversation.reload.values_at(:title, :previous_title)

    acting_as(:owner) { conversation.events.where(action: "conversation_renamed").last.undo }
    assert_equal "Quando o forno a lenha foi conferido?", conversation.reload.title

    acting_as(:owner) { conversation.rename("B") }
    acting_as(:owner) { conversation.rename("C") }
    first, second = conversation.events.where(action: "conversation_renamed").order(:id).last(2)
    acting_as(:owner) { second.undo }
    assert_equal "B", conversation.reload.title
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { first.undo } }
    assert_equal "B", conversation.reload.title, "an earlier rename never puts back a title it did not replace"

    [ "", " ", "x" * 81 ].each { |title| assert_raises(ActiveRecord::RecordInvalid, title) { acting_as(:owner) { conversation.rename(title) } } }
  end

  test "refuses a blank question, and a follow-up of a deleted conversation" do
    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Conversation.ask("   ") } }

    conversation = conversations(:forno)
    acting_as(:owner) { conversation.discard }
    assert_raises(Brain::Error::NotFound) { acting_as(:owner) { Conversation.ask("e agora?", conversation:) } }
    assert_raises(Brain::Error::NotFound) { acting_as(:owner) { conversation.rename("Outro") } }
  end

  test "holds a deleted conversation for its Desfazer, which brings it back" do
    conversation = conversations(:forno)

    assert_enqueued_with(job: Conversation::PurgeJob, args: [ conversation ]) { acting_as(:owner) { conversation.discard } }
    assert conversation.reload.discarded?
    assert_not_includes Conversation.recent, conversation

    acting_as(:owner) { conversation.events.where(action: "conversation_discarded").last.undo }
    assert_not conversation.reload.discarded?
    assert_includes Conversation.recent, conversation

    acting_as(:system) { conversation.purge_now(now: 1.hour.from_now) }
    assert Conversation.exists?(conversation.id), "a restored conversation is never purged"
  end

  test "deletes a conversation for good once its Desfazer ran out, leaving no copy of its text" do
    conversation = conversations(:forno)
    turn_ids = conversation.turns.ids
    acting_as(:owner) { conversation.discard }

    acting_as(:system) { conversation.purge_now(now: Time.current + Conversation::UNDO_WINDOW - 1.second) }
    assert Conversation.exists?(conversation.id), "still within its Desfazer"

    travel Conversation::UNDO_WINDOW + 1.second
    perform_enqueued_jobs

    assert_not Conversation.exists?(conversation.id)
    assert_empty ConversationTurn.where(id: turn_ids)
    purged = Event.where(eventable_type: "Conversation", eventable_id: conversation.id, action: "conversation_purged").sole
    assert_equal({ "turns" => 2 }, purged.particulars)

    texts = [ "Quando o forno a lenha foi conferido?", "E a decisão sobre o forno?", "heitor-demo conferiu o forno a lenha às 5h" ]
    dump = Event.where(eventable_type: "Conversation").map { [ it.particulars, it.quote ] }.to_json
    texts.each { assert_not_includes dump, it }

    error = assert_raises(Event::Undoable::Refused) { acting_as(:owner) { Event.where(action: "conversation_discarded").last.undo } }
    assert_equal :superseded, error.key
    assert_raises(Brain::Error::NotFound) { Conversation.restore }
  end

  test "runs the primary database with SQLite's secure delete and the full flush of its log on, in every environment" do
    assert_equal [ 1, 1 ], %w[ secure_delete checkpoint_fullfsync ].map { Conversation.connection.select_value("PRAGMA #{it}") }

    %w[ development test production ].each do |env|
      config = ActiveRecord::Base.configurations.configs_for(env_name: env, name: "primary")
      assert_equal [ true, true ], config.configuration_hash[:pragmas].values_at("secure_delete", "checkpoint_fullfsync"), env
    end
  end

  test "refuses Desfazer once the window closed, even before the purge ran" do
    conversation = conversations(:forno)
    acting_as(:owner) { conversation.discard }
    undo = conversation.events.where(action: "conversation_discarded").last

    travel Conversation::UNDO_WINDOW + 1.second
    assert_raises(Brain::Error::NotFound) { acting_as(:owner) { undo.undo } }
    assert conversation.reload.discarded?, "still held for the purge"
    assert_not Event.exists?(action: "conversation_restored")
  end

  test "refuses a follow-up whose conversation was deleted while recall waited, and appends nothing" do
    conversation = conversations(:forno)

    assert_no_difference -> { ConversationTurn.count } do
      assert_raises(Brain::Error::NotFound) do
        acting_as(:owner) { Conversation.ask("e agora?", conversation:, router: DeletedWhileRecalling.new(conversation)) }
      end
    end
    assert conversation.reload.discarded?
  end

  test "refuses a follow-up, a rename or a delete on a copy read before the purge" do
    conversation = conversations(:forno)
    stale = Conversation.find(conversation.id)
    acting_as(:owner) { conversation.discard }

    travel Conversation::UNDO_WINDOW + 1.second
    acting_as(:system) { conversation.purge_now }

    assert_raises(Brain::Error::NotFound) { acting_as(:owner) { Conversation.ask("e agora?", conversation: stale) } }
    assert_raises(Brain::Error::NotFound) { acting_as(:owner) { stale.rename("Outro") } }
    assert_raises(Brain::Error::NotFound) { acting_as(:owner) { stale.discard } }
  end

  test "leaves the log's truncation to the job when the purge runs inside an open transaction" do
    conversation = conversations(:forno)
    acting_as(:owner) { conversation.discard }
    travel Conversation::UNDO_WINDOW + 1.second

    assert Conversation.connection.transaction_open?, "the test's own transaction holds the log"
    assert_not Conversation.truncate_log
    assert_enqueued_with(job: Conversation::TruncateLogJob) { acting_as(:system) { conversation.purge_now } }
    assert_not Conversation.exists?(conversation.id)
  end

  test "sweeps every conversation whose Desfazer ran out, and none still within it" do
    acting_as(:owner) { conversations(:forno).discard }
    travel 5.seconds
    acting_as(:owner) { conversations(:agente).discard }

    travel Conversation::UNDO_WINDOW - 2.seconds
    acting_as(:system) { Conversation.purge_expired }
    assert_equal [ conversations(:agente).id ], Conversation.where(id: [ 9101, 9102 ]).ids
  end

  test "purges as the system's own step, even when an agent's question sweeps it" do
    acting_as(:owner) { conversations(:forno).discard }
    travel Conversation::UNDO_WINDOW + 1.second

    acting_as(:agent) { Conversation.purge_expired }
    purged = Event.where(action: "conversation_purged").sole
    assert_equal [ "system", "system", nil ], [ purged.presence, purged.actor_kind, purged.quote ]
    assert_equal "agent", acting_as(:agent) { Current.presence }
  end

  test "gives each follow-up the next position, whoever asks it" do
    conversation = conversations(:forno)
    recall = Memory::Router.new.recall("e o forno?")

    first = acting_as(:owner) { conversation.continue("e o forno?", recall) }
    second = acting_as(:agent) { conversation.continue("e o forno?", recall) }
    assert_equal [ 3, 4 ], [ first.position, second.position ]
  end
end
