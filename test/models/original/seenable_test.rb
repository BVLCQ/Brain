require "test_helper"

# Marcar como visto (P3-12b): the mark is an event, never a column, the pair seen/unseen undoes itself, and "novo" is
# read from the history — no seen event, or the last one undone. Anyone present marks it; see and unsee refuse what is
# already so.
class Original::SeenableTest < ActiveSupport::TestCase
  include TaskTestHelper

  setup do
    @original = originals(:manual_forno)
  end

  test "starts unseen, and a seen event makes it seen without touching the row" do
    assert_not_predicate @original, :seen?
    assert_includes Original.unseen.ids, @original.id

    acting_as(:owner) do
      assert_no_changes -> { @original.reload.updated_at } do
        assert_difference -> { Event.count }, 1 do
          @original.see
        end
      end
    end

    assert_predicate @original, :seen?
    assert_not_includes Original.unseen.ids, @original.id
    event = @original.events.where(action: "original_seen").sole
    assert_equal [ "owner", "declarado", "painel" ], [ event.presence, event.prov, event.source ]
  end

  test "a note he took back is no news" do
    acting_as(:owner) { originals(:slack_forno).discard(reason: "repetida") }
    assert_not_includes Original.unseen.ids, originals(:slack_forno).id
  end

  test "refuses a second mark, of either verb, in the model's own words" do
    acting_as(:owner) { @original.see }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { @original.see } }
    assert_match(/original_seen: .*já está marcado como visto/, error.message)

    acting_as(:owner) { @original.unsee }
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { @original.unsee } }
    assert_match(/original_unseen: .*não está marcado como visto/, error.message)
  end

  test "an agent states its provenance, and unattended marks like any fact" do
    acting_as(:agent) { @original.see(**provenance_of(:agent)) }
    event = @original.events.where(action: "original_seen").sole
    assert_equal [ "agent", "observado", "SRC-0001" ], [ event.presence, event.prov, event.source ]

    acting_as(:owner) { @original.unsee }
    acting_as(:unattended) { @original.see(**provenance_of(:unattended)) }
    assert_predicate @original, :seen?
  end

  test "the undo of a mark is the other verb, and Desfazer puts the original back in the news" do
    acting_as(:owner) { @original.see }
    event = @original.events.where(action: "original_seen").sole

    assert_difference -> { Event.count }, 1 do
      acting_as(:owner) { event.undo }
    end

    assert_not_predicate @original, :seen?
    assert_includes Original.unseen.ids, @original.id
    unseen = @original.events.where(action: "original_unseen").sole
    assert_equal event.id, unseen.undoes_event_id

    acting_as(:owner) { unseen.undo }
    assert_predicate @original, :seen?
  end

  test "reads the news of every kind: a processed original he has not opened is new too" do
    processed = originals(:reuniao_obra)
    assert_equal "processed", processed.status

    acting_as(:owner) { originals(:slack_forno).see }
    assert_includes Original.unseen.ids, processed.id
    assert_not_includes Original.unseen.ids, originals(:slack_forno).id
  end
end
