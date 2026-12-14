require "test_helper"

class EventTest < ActiveSupport::TestCase
  setup do
    @event = Event.create!(action: "oven_checked", presence: "owner", actor_kind: "owner", prov: "declarado",
      occurred_on: Date.new(2026, 12, 14), particulars: { "reason" => "rotina" })
  end

  test "lists the five provenances of Brain 2" do
    assert_equal %w[ doc observado declarado sem-fonte sistema ], Event::PROVENANCES
  end

  test "refuses to change a recorded event" do
    assert_raises(ActiveRecord::ReadOnlyRecord) { @event.update!(action: "oven_ignored") }
    assert_raises(ActiveRecord::ReadOnlyRecord) { @event.update_columns(action: "oven_ignored") }
    assert_equal "oven_checked", @event.reload.action
  end

  test "refuses to destroy a recorded event" do
    assert_raises(ActiveRecord::ReadOnlyRecord) { @event.destroy! }
    assert Event.exists?(@event.id)
  end

  test "keeps the time it was recorded apart from the day it happened" do
    assert_equal Date.new(2026, 12, 14), @event.occurred_on
    assert_not_nil @event.created_at
    assert_not @event.has_attribute?(:updated_at)
  end

  test "refuses a presence or an actor kind outside the spec" do
    event = Event.new(action: "oven_checked", presence: "nightly", actor_kind: "robot", occurred_on: Date.current)

    assert_not event.valid?
    assert event.errors.of_kind?(:presence, :inclusion)
    assert event.errors.of_kind?(:actor_kind, :inclusion)
  end

  test "refuses a provenance outside the list" do
    event = Event.new(action: "oven_checked", presence: "owner", actor_kind: "owner", prov: "boato", occurred_on: Date.current)

    assert_not event.valid?
    assert event.errors.of_kind?(:prov, :inclusion)
  end

  test "refuses an event with no action or no world date" do
    event = Event.new(presence: "owner", actor_kind: "owner")

    assert_not event.valid?
    assert event.errors.of_kind?(:action, :blank)
    assert event.errors.of_kind?(:occurred_on, :blank)
  end

  test "answers the action as an inquiry" do
    assert @event.action.oven_checked?
  end

  test "keeps particulars as JSON, unicode separators included" do
    text = "linha\u2028outra\u2029mais\u0085fim"
    event = Event.create!(action: "oven_noted", presence: "owner", actor_kind: "owner", prov: "declarado",
      occurred_on: Date.current, particulars: { "note" => text })

    assert_equal text, event.reload.particulars["note"]
  end

  test "points at the event it undoes" do
    undo = Event.create!(action: "oven_unchecked", presence: "owner", actor_kind: "owner", prov: "declarado",
      occurred_on: Date.current, undoes_event: @event)

    assert_equal @event, undo.reload.undoes_event
  end
end
