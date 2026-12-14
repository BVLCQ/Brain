require "test_helper"

# ADR-0001 §2: events are immutable. SQLite triggers refuse UPDATE and DELETE on `events`, whatever the caller, and
# db/schema.rb carries them so every database built from it (test, a fresh install) has them too.
class EventsImmutableTest < ActiveSupport::TestCase
  TRIGGERS = %w[ events_refuse_update events_refuse_delete ]

  setup do
    @event = Event.create!(action: "oven_checked", presence: "system", actor_kind: "system", prov: "sistema",
      occurred_on: Date.new(2026, 12, 14))
  end

  test "has an update and a delete trigger on events" do
    triggers = connection.select_rows("SELECT name, tbl_name FROM sqlite_master WHERE type = 'trigger'").to_h

    TRIGGERS.each { |name| assert_equal "events", triggers[name], "#{name} is missing" }
  end

  test "refuses a raw UPDATE" do
    assert_refused { connection.execute("UPDATE events SET action = 'oven_ignored' WHERE id = #{@event.id}") }
    assert_refused { Event.where(id: @event.id).update_all(action: "oven_ignored") }
    assert_equal "oven_checked", @event.reload.action
  end

  test "refuses a raw DELETE" do
    assert_refused { connection.execute("DELETE FROM events WHERE id = #{@event.id}") }
    assert_refused { Event.where(id: @event.id).delete_all }
    assert_refused { Event.delete_all }
    assert Event.exists?(@event.id)
  end

  test "still accepts new events" do
    assert_difference -> { Event.count } do
      Event.create!(action: "oven_checked", presence: "system", actor_kind: "system", prov: "sistema", occurred_on: Date.current)
    end
  end

  test "keeps the triggers in db/schema.rb" do
    schema = Rails.root.join("db/schema.rb").read

    TRIGGERS.each { |name| assert_includes schema, "CREATE TRIGGER #{name}" }
  end

  private
    def connection
      ActiveRecord::Base.connection
    end

    def assert_refused(&)
      error = assert_raises(ActiveRecord::StatementInvalid, &)
      assert_match(/events are immutable/, error.message)
    end
end
