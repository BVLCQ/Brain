require "test_helper"

# What is asked of one record goes by an index to its rows, and never over every task, decision or event there is (P10-04). SQLite
# says how it will look; with no statistics it picks the same way however many rows there are. Nothing in Brain runs ANALYZE; after one,
# SQLite reads the few rows of the fixtures whole, and two of these tests fail.
class IndexedLookupsTest < ActiveSupport::TestCase
  include TaskTestHelper

  # The events of a type, all of them: the first column of the index alone.
  EVERY_EVENT = /events USING .*index_events_on_eventable \(eventable_type=\?\)/

  test "finds what came out of a document by its code" do
    plans = plans_of { Original::Reading.new("SRC-0901").facts }

    assert_equal %w[ decisions questions tasks ], plans.filter_map { it[/SEARCH (\w+) USING .*INDEX index_\w+_on_source/, 1] }.sort
    assert_empty plans.grep(/SCAN (tasks|decisions|questions)/)
  end

  test "counts what came out of each document of the list by its code" do
    assert_empty plans_of { Original::Listing.new.of(Original.ids) }.grep(/SCAN (tasks|decisions|questions) (?!USING COVERING)/)
  end

  test "finds the last movement of a project from its tasks to their events" do
    plans = plans_of { projects(:reforma).last_activity_on }

    assert plans.any? { it.include?("events USING INDEX index_events_on_eventable (eventable_type=? AND eventable_id=?)") }, plans.join("\n")
    assert_equal 1, plans.grep(EVERY_EVENT).size, "the deliverables', which are few"
  end

  test "finds the merges a task was in without going over the events of every task" do
    acting_as(:owner) { tasks(:orcamento_forno).merge(into: "TASK-0901") }
    events = tasks(:orcamento_forno).events.where(action: "task_dropped").to_a
    plans = plans_of { assert Task::MergeParts.of(events).whole(events.sole) }

    assert_empty plans.grep(EVERY_EVENT)
  end

  private
    def plans_of(&)
      asked = []
      ActiveSupport::Notifications.subscribed(->(*, payload) { asked << payload.values_at(:sql, :type_casted_binds) if payload[:sql].start_with?("SELECT") }, "sql.active_record", &)

      asked.uniq.flat_map do |sql, binds|
        Task.connection.raw_connection.execute("EXPLAIN QUERY PLAN #{sql}", binds.respond_to?(:call) ? binds.call : binds).map { it.is_a?(Hash) ? it["detail"] : it.last }
      end
    end
end
