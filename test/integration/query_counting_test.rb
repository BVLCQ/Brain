require "test_helper"

# QueryCounting is what the constant-queries tests and the owner guard's "refused before any query" stand on, so it
# must never report fewer queries than the code asked (#240): a read the query cache answers counts like any other.
class QueryCountingTest < ActionDispatch::IntegrationTest
  include QueryCounting

  test "counts a read the query cache answers" do
    cached = []
    record = ->(*, payload) { cached << payload[:cached] if payload[:sql].include?(%("people")) }

    ActiveRecord::Base.cache do
      Person.first
      ActiveSupport::Notifications.subscribed(record, "sql.active_record") do
        assert_equal 1, queries_in { Person.first }
      end
    end

    assert_equal [ true ], cached, "the counted read was not the cache's, so this test proves nothing"
  end

  test "counts the same page the same, however warm the cache the previous request left" do
    get dev_session_path

    first = queries_in { get people_path }
    second = queries_in { get people_path }

    assert_response :success
    assert_operator first, :>, 0
    assert_equal first, second
  end

  test "counts the same whether an answer is kept from before or not" do
    get dev_session_path

    %i[ queries_in rows_in ].each do |count|
      get people_path
      kept = public_send(count) { get people_path }
      forget_kept_answers

      assert_equal kept, public_send(count) { get people_path }, count
    end
  end

  test "leaves out only the schema's and the transactions' own statements" do
    assert_equal 0, queries_in { ActiveRecord::Base.transaction { } }
    assert_equal 1, queries_in { ActiveRecord::Base.connection.select_value("SELECT 1") }
  end
end
