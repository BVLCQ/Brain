require "test_helper"

# What came out of a document is asked by its code, of three tables that only grow: SQLite goes by the index to the few rows, and
# reads no table whole (P10-04).
class SourceIndexesTest < ActiveSupport::TestCase
  test "finds the tasks, decisions and questions of a source by the index" do
    assert_plan "SEARCH tasks USING INDEX index_tasks_on_source_and_status (source=?)", Task.where(source: "SRC-0901")
    assert_plan "SEARCH decisions USING INDEX index_decisions_on_source (source=?)", Decision.where(source: "SRC-0901")
    assert_plan "SEARCH questions USING INDEX index_questions_on_source (source=?)", Question.where(source: "SRC-0901")
  end

  # As Task::OpenableAgain asks. By the status alone SQLite would read every task ever closed.
  test "finds the closed and the dropped tasks of a source by both" do
    by_both = "SEARCH tasks USING INDEX index_tasks_on_source_and_status (source=? AND status=?)"

    assert_plan by_both, Task.where(status: "fechada", source: %w[ SRC-0901 SRC-0902 ])
    assert_plan by_both, Task.where(status: "descartada", source: "SRC-0901")
  end

  private
    def assert_plan(expected, rows)
      assert_equal expected, rows.connection.select_all("EXPLAIN QUERY PLAN #{rows.to_sql}").sole["detail"]
    end
end
