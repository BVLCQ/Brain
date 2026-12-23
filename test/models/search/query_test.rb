require "test_helper"

# What ⌘K says when the search cannot answer (issue #112): its doubt sends him to Saúde, whose last run may be from
# before — so the run the cache keeps expires the moment the search is in doubt, by whatever doubt, and only then.
class Search::QueryTest < ActiveSupport::TestCase
  setup { @cache, Rails.cache = Rails.cache, ActiveSupport::Cache::MemoryStore.new }
  teardown { Rails.cache = @cache }

  test "expires the cached health report when the search is in doubt, and never when it is not" do
    Search.repair
    Health::Report.run
    assert Rails.cache.exist?(Health::Report::CACHE_KEY)

    assert_nil Search::Query.new("xyzzy").doubt
    assert Rails.cache.exist?(Health::Report::CACHE_KEY), "a search that doubts nothing keeps the run"

    Search.index.remove(tasks(:forno))
    assert_not_nil Search::Query.new("xyzzy").doubt
    assert_not Rails.cache.exist?(Health::Report::CACHE_KEY), "a doubt of the standing expires the run"

    Health::Report.run
    ActiveRecord::Base.connection.execute("DROP TABLE search_records_fts")
    assert_not_nil Search::Query.new("xyzzy").doubt
    assert_not Rails.cache.exist?(Health::Report::CACHE_KEY), "a search that cannot look expires the run"
  end
end
