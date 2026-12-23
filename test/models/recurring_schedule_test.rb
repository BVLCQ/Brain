require "test_helper"
require "open3"

# The hours config/recurring.yml really runs at (issue #83): a schedule's words say nothing about the zone they are read
# in, so each daily job's next runs are computed by Solid Queue itself, in a Brain booted in that zone, on both sides of
# a change of the clock.
class RecurringScheduleTest < ActiveSupport::TestCase
  # A new daily job is added here with the hour it is meant for.
  DAILY = { "update_check" => "07:00", "agents_drift_check" => "08:00", "search_repair" => "11:00", "memory_usage_fold" => "00:15" }.freeze

  # The test environment has no queue database, so the child makes one in memory from its schema.
  RUNS = <<~RUBY
    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
    ActiveRecord::Schema.verbose = false
    load Rails.root.join("db/queue_schema.rb")
    entries = YAML.safe_load_file(Rails.root.join("config/recurring.yml"), symbolize_names: true).fetch(:production)
    runs = entries.to_h do |key, entry|
      task = SolidQueue::RecurringTask.from_configuration(key, **entry)
      raise task.errors.full_messages.to_sentence unless task.valid?

      from = Time.iso8601(ENV.fetch("FROM"))
      [ key, Array.new(3) { from = task.next_time_after(from) }.map(&:iso8601) ]
    end
    puts "RUNS=" + { zone: Current.zone.tzinfo.name, runs: }.to_json
  RUBY

  {
    "America/Sao_Paulo, which keeps one time all year" => [ "America/Sao_Paulo", "2026-12-20T12:00:00-03:00", %w[ -03:00 -03:00 -03:00 ] ],
    "America/New_York, as daylight saving starts" => [ "America/New_York", "2026-03-06T12:00:00-05:00", %w[ -05:00 -05:00 -04:00 ] ],
    "America/New_York, as daylight saving ends" => [ "America/New_York", "2026-10-30T12:00:00-04:00", %w[ -04:00 -04:00 -05:00 ] ]
  }.each do |where, (zone, from, offsets)|
    test "runs every daily job at its hour in #{where}" do
      runs = runs_in(zone, from:)
      daily = runs.select { |_, times| times.each_cons(2).all? { |before, after| after - before >= 22.hours } }

      assert_equal DAILY.keys.sort, daily.keys.sort, "a daily job needs its hour here"
      DAILY.each do |key, hour|
        days = (1..3).map { Date.iso8601(from) + it }
        assert_equal days.map { "#{it} #{hour}" }, daily[key].map { it.strftime("%Y-%m-%d %H:%M") }, key
      end
      assert_equal offsets, daily["memory_usage_fold"].map { it.formatted_offset }, "the clock changed between two of the runs"
    end
  end

  private
    # Each job's next three runs, in the zone's own time.
    def runs_in(zone, from:)
      stdout, stderr, status = Open3.capture3({ "RAILS_ENV" => "test", "TZ" => zone, "FROM" => from }, "bin/rails", "runner", RUNS, chdir: Rails.root.to_s)
      assert status.success?, stderr
      answer = JSON.parse(stdout[/^RUNS=(.*)$/, 1])
      assert_equal zone, answer["zone"], "the pages' zone is the schedule's"

      answer["runs"].transform_values { |times| times.map { Time.iso8601(it).in_time_zone(zone) } }
    end
end
