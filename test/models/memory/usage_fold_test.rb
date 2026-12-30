require "test_helper"

# The daily fold (P5-09b, spec/05 §7): the server's record of its model calls lands in Brain's own table, one
# row per day, kind of call, operation and model, with the price snapshot taken as it was folded. A day is
# written once — running the fold again changes nothing — and every day the server still holds that the table
# lacks is folded, so the days missed while Brain was off come back with it.
class Memory::UsageFoldTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, MachineZone

  MemoryProvider = Brain::Extensions::MemoryProvider
  Price = MemoryProvider::Price

  # A provider that meters, but whose reading of a day is never whole (past the reading's cap, say): it
  # answers the day's rows and says the reading is not complete, under the retention the test names (35 days
  # unless it sets another).
  class CappedProvider
    @retention_days = 35

    class << self
      attr_accessor :retention_days
    end

    def self.attributes = { provider: name }

    def self.usage(**)
      MemoryProvider::UsageLog.new(rows: [ MemoryProvider::Usage.new(kind: "llm", operation: "retain", model: "modelo-capado",
        requests: 1, input_tokens: 1, output_tokens: 1, price: nil) ], retention_days:, complete: false)
    end
  end

  # A memory provider on that records no usage at all.
  class Unmetered; end

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    MemorySetup.create!(mode: "full", providers: { "llm" => "anthropic", "embeddings" => "openai" })
    # The fold's swept-since mark is a cache entry; the test store is Null, so the tests hold their own.
    @original_cache = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
  end

  teardown do
    Rails.cache = @original_cache
    CappedProvider.retention_days = 35
  end

  test "folds the day that closed into the table, one row per kind, operation and model, priced as read" do
    @fake.record_llm_requests("brain", [
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T08:00:00+00:00", input: 1_000, output: 500),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T09:00:00+00:00", input: 2_000, output: 1_000),
      trace(operation: "reflect", model: "claude-haiku-5-5", started_at: "2026-12-20T10:00:00+00:00", input: 500, output: 250),
      trace(operation: "retain", scope: "embedding_document", model: "text-embedding-bge-m3", started_at: "2026-12-20T11:00:00+00:00", input: 5_000, output: 0),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-21T09:00:00+00:00", input: 9_999, output: 9_999)
    ])

    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"))

    rows = Memory::Usage.where(source: "server").order(:day, :kind, :operation)
    assert_equal [
      [ Date.new(2026, 12, 20), "embedding", "retain", "text-embedding-bge-m3", 1, 5_000, 0 ],
      [ Date.new(2026, 12, 20), "llm", "reflect", "claude-haiku-5-5", 1, 500, 250 ],
      [ Date.new(2026, 12, 20), "llm", "retain", "claude-haiku-5-5", 2, 3_000, 1_500 ]
    ], rows.map { [ it.day, it.kind, it.operation, it.model, it.calls, it.input_tokens, it.output_tokens ] }
    assert rows.all? { it.recorded == "tokens" }
    assert_equal "https://platform.claude.com/docs/en/about-claude/pricing", rows.second.price_source, "the snapshot taken as it was folded"
    assert_equal Hindsight::Prices::MEASURED_ON, rows.second.price_measured_on
    assert_equal BigDecimal("0.1"), rows.third.price_input
    assert_nil Memory::Usage.where(source: "server", day: Date.new(2026, 12, 21)).first, "the day still open is not folded"
    assert_equal Date.new(2026, 12, 20), Memory::Usage.newest_server_day
  end

  test "changes nothing when it runs again" do
    @fake.record_llm_requests("brain", [ trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T08:00:00+00:00", input: 1_000, output: 500) ])
    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"))
    before = Memory::Usage.order(:id).map { [ it.day, it.fold_key, it.calls, it.input_tokens, it.price_source ] }

    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))
    Memory::UsageFold.fold(now: Time.new(2026, 12, 22, 0, 15, 0, "-03:00"))

    assert_equal before, Memory::Usage.order(:id).map { [ it.day, it.fold_key, it.calls, it.input_tokens, it.price_source ] },
      "a day is written once; the fold of the 22nd folds only its own yesterday"
  end

  test "folds the days Brain was off, as far back as the server still holds them" do
    # Brain off from the 17th to the 19th, back at one past midnight on the 20th: the run folds its own
    # yesterday (the 19th) and the window back to the 15th, which still holds the missed 17th and 18th.
    @fake.retention_days = 5
    @fake.now = Time.new(2026, 12, 20, 0, 15, 0, "-03:00")
    @fake.record_llm_requests("brain", [
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-16T10:00:00+00:00", input: 1_000, output: 500),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-17T10:00:00+00:00", input: 1_100, output: 550),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-18T10:00:00+00:00", input: 1_200, output: 600),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-19T10:00:00+00:00", input: 1_300, output: 650)
    ])

    Memory::UsageFold.fold(now: Time.new(2026, 12, 20, 0, 15, 0, "-03:00"))

    assert_equal [ Date.new(2026, 12, 16), Date.new(2026, 12, 17), Date.new(2026, 12, 18), Date.new(2026, 12, 19) ],
      Memory::Usage.where(source: "server").order(:day).pluck(:day), "the back-fill covers the missed days"
    assert_equal Date.new(2026, 12, 16), Memory::UsageFold.swept_since,
      "the window's first proof starts on the first day read whole: the 15th may have lost its head to the server's line"
  end

  test "folds only what the server still holds, never the days beyond its window" do
    @fake.retention_days = 1
    @fake.now = Time.new(2026, 12, 21, 0, 15, 0, "-03:00")
    @fake.record_llm_requests("brain", [
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-18T10:00:00+00:00", input: 1_000, output: 500),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T10:00:00+00:00", input: 1_000, output: 500)
    ])

    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"))

    assert_equal [ Date.new(2026, 12, 20) ], Memory::Usage.where(source: "server").pluck(:day).uniq,
      "the 18th is beyond the server's one-day window: not ours to claim"
  end

  test "does not claim the days a missed fold night lost, once the server's window has moved past them" do
    # The reviewer's scenario: the mark primed on 19 November (its steady state after a month-wide sweep),
    # the machine off at 00:15 while December's calls happened, the server keeping its default one day. Only
    # the 19th is still there to fold; the deleted days answer empty and complete, and their emptiness is no
    # proof — the mark lifts to the window's begin, so the meter says where its reading reaches.
    @fake.retention_days = 1
    @fake.now = Time.new(2026, 12, 20, 0, 15, 0, "-03:00")
    Memory::UsageFold.mark_swept(Date.new(2026, 11, 19))
    @fake.record_llm_requests("brain", [
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-02T10:00:00+00:00", input: 1_000, output: 500),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-18T10:00:00+00:00", input: 2_000, output: 1_000),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-19T10:00:00+00:00", input: 1_300, output: 650)
    ])

    Memory::UsageFold.fold(now: @fake.now)

    assert_equal [ Date.new(2026, 12, 19) ], Memory::Usage.where(source: "server").pluck(:day).uniq,
      "only the day the server still holds folds; the deleted ones come back empty"
    assert_equal Date.new(2026, 12, 19), Memory::UsageFold.swept_since,
      "the proof of 19 November expired with the server's window: the mark lifts to the window's begin"

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 20, 12, 0, 0, "-03:00"))

    assert_equal Date.new(2026, 12, 19), meter.covered_since, "the meter says where its reading reaches"
    assert_not meter.complete?, "the days the missed nights lost are short, never claimed whole"
    assert_equal BigDecimal("0.000455"), meter.total, "the month's total is the one day the server held, not a whole month"
  end

  test "never sinks the mark below the window's begin when the server's retention grows" do
    # The mark sat at the 21st under the default one-day window; the owner then gives the server a month of
    # retention, and the run's window reaches back to 17 November — days the one-day server deleted long ago,
    # which now answer empty and complete. Their emptiness is no proof: the mark stays where it was.
    @fake.retention_days = 35
    @fake.now = Time.new(2026, 12, 22, 0, 15, 0, "-03:00")
    @fake.record_llm_requests("brain", [ trace(operation: "retain", model: "claude-haiku-5-5",
      started_at: "2026-12-21T10:00:00+00:00", input: 1_000, output: 500) ])
    Memory::UsageFold.mark_swept(Date.new(2026, 12, 21))

    Memory::UsageFold.fold(now: @fake.now)

    assert_equal [ Date.new(2026, 12, 21) ], Memory::Usage.where(source: "server").pluck(:day).uniq
    assert_equal Date.new(2026, 12, 21), Memory::UsageFold.swept_since,
      "the deleted days inside the grown window answer empty: their emptiness never lowers the proof"
  end

  test "keeps the month's last day when it runs just after midnight, in the machine's zone" do
    @fake.record_llm_requests("brain", [
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-31T23:30:00-03:00", input: 1_000, output: 500),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2027-01-01T02:30:00+00:00", input: 10, output: 10)
    ])
    travel_to Time.new(2027, 1, 1, 0, 15, 0, "-03:00")

    Memory::UsageFold.fold

    assert_equal [ Date.new(2026, 12, 31) ], Memory::Usage.where(source: "server").pluck(:day).uniq,
      "just after midnight on 1 January in the UTC-3 zone, the day that closed is 31 December, and the trace of 02:30 UTC belongs to the open day"
  end

  test "folds a day with no calls into nothing, and stays a no-op for it" do
    @fake.record_llm_requests("brain", [ trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T08:00:00+00:00", input: 1_000, output: 500) ])

    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"))

    assert_equal 1, Memory::Usage.count
    assert_equal Date.new(2026, 12, 20), Memory::Usage.newest_server_day
    assert_equal Date.new(2026, 11, 19), Memory::UsageFold.swept_since, "the sweep proved the window, the quiet day among it, and holds no row for it"
  end

  test "writes a unicode model name as it read it, and the meter reads it back" do
    @fake.record_llm_requests("brain", [ trace(operation: "retain", model: "modelo-nômade 🛠", started_at: "2026-12-20T08:00:00+00:00", input: 1_000, output: 500) ])

    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"))

    row = Memory::Usage.sole
    assert_equal "modelo-nômade 🛠", row.model
    assert_equal "modelo-nômade 🛠", Memory::Usage.monthly_lines(Time.new(2026, 12, 1, 0, 0, 0, "-03:00")...Time.new(2027, 1, 1, 0, 0, 0, "-03:00")).sole.model
  end

  test "waits for a day read past the cap, and never writes it short" do
    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"), provider: provider_of(CappedProvider))

    assert_empty Memory::Usage.all, "an incomplete day waits: its tail may still be readable"
    assert_nil Memory::UsageFold.swept_since, "a run that could not prove its days proves none"
  end

  # apps/brain #37, the review of PR #35: a mark poisoned under another retention must not survive a streak that never
  # proves a day — the server has deleted the days the mark names, and their emptiness answers no proof.
  test "lifts an expired mark on a run that names a retention, though it proved nothing" do
    # The mark primed on 19 November under a server that now keeps one day: every day it names is deleted, and the
    # capped run proves nothing — and still the mark lifts to the window's begin, the day before the run.
    Memory::UsageFold.mark_swept(Date.new(2026, 11, 19))
    CappedProvider.retention_days = 1

    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"), provider: provider_of(CappedProvider))

    assert_equal Date.new(2026, 12, 20), Memory::UsageFold.swept_since, "lifted to the window's begin, the run's own yesterday"
    assert_empty Memory::Usage.all, "nothing was written: a capped day waits"
  end

  # apps/brain #37, the sliver row: at the 00:15 schedule under the one-day default the server's line falls a quarter
  # hour into the day that just closed, and the server has deleted everything before it (docs/reports/hindsight.md §3).
  test "folds a day the server trimmed at its head as read, and proves nothing by it" do
    # The line is 00:15 on the 20th in the zone: the 00:05 call is gone before the fold reads the day.
    @fake.retention_days = 1
    @fake.now = Time.new(2026, 12, 21, 0, 15, 0, "-03:00")
    @fake.record_llm_requests("brain", [
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T03:05:00+00:00", input: 9_999, output: 9_999),
      trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T13:00:00+00:00", input: 1_000, output: 500)
    ])

    Memory::UsageFold.fold(now: @fake.now)

    assert_equal [ [ Date.new(2026, 12, 20), "llm", "retain", "claude-haiku-5-5", 1, 1_000, 500 ] ],
      Memory::Usage.where(source: "server").map { [ it.day, it.kind, it.operation, it.model, it.calls, it.input_tokens, it.output_tokens ] },
      "the day folds minus the call the server deleted before the reading: what it still holds is real, and tomorrow it is gone"
    assert_nil Memory::UsageFold.swept_since, "a day read partially is no proof: the run sets no mark"

    meter = Memory::CostMeter.new(now: Time.new(2026, 12, 21, 12, 0, 0, "-03:00"))

    assert_equal Date.new(2026, 12, 20), meter.covered_since, "the meter says its reading reaches the folded day, and no further"
    assert_not meter.complete?, "the month is not claimed whole on a day the server trimmed"
  end

  test "does nothing when memory is off, and asks nothing when its provider cannot meter" do
    MemorySetup.current.update!(mode: "none")

    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"))

    assert_empty Memory::Usage.all
    assert_not_requested :get, %r{/llm-requests}

    MemorySetup.current.update!(mode: "full")
    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"), provider: provider_of(Unmetered))

    assert_empty Memory::Usage.all
    assert_not_requested :get, %r{/llm-requests}
  end

  test "stays silent when the server does not answer, and the next run folds what was missed" do
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)
    Memory::UsageFold.fold(now: Time.new(2026, 12, 21, 0, 15, 0, "-03:00"))
    assert_empty Memory::Usage.all
    assert_nil Memory::UsageFold.swept_since

    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    @fake.record_llm_requests("brain", [ trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T08:00:00+00:00", input: 1_000, output: 500) ])
    Memory::UsageFold.fold(now: Time.new(2026, 12, 22, 0, 15, 0, "-03:00"))

    assert_equal [ Date.new(2026, 12, 20) ], Memory::Usage.where(source: "server").pluck(:day).uniq,
      "the missed 20th folds on the run that could read; the 21st held no calls and holds no row"
    assert_equal Date.new(2026, 11, 20), Memory::UsageFold.swept_since
  end

  test "the job folds as the system would, and the schedule names it once" do
    @fake.record_llm_requests("brain", [ trace(operation: "retain", model: "claude-haiku-5-5", started_at: "2026-12-20T08:00:00+00:00", input: 1_000, output: 500) ])

    Current.set(presence: "owner", actor_kind: "owner") { Memory::UsageFoldJob.new.perform }

    assert_equal 1, Memory::Usage.count, "the recurring job folds like the fold itself"

    schedule = YAML.safe_load_file(Rails.root.join("config/recurring.yml")).fetch("production")
    entry = schedule.fetch("memory_usage_fold")
    assert_equal "Memory::UsageFoldJob", entry.fetch("class")
    assert_equal "every day at 12:15am", entry.fetch("schedule")
    assert_equal [ "memory_usage_fold" ], schedule.keys.grep(/fold/), "the fold is registered once"
  end

  # Issue #83: the server deletes a call after a day, so a run the machine slept through cannot wait for the next one.
  test "runs a fold the day missed at the first look, once" do
    # Asleep from before midnight to 08:00. The server swept to its own line, so the hours before 08:00 on the 20th are
    # gone; the rest is saved now, and an hour later there would be less.
    @fake.retention_days = 1
    @fake.now = at("2026-12-21 08:00")
    @fake.record_llm_requests("brain", calls_of("2026-12-20"))

    travel_to at("2026-12-21 08:00")
    2.times { Memory::UsageCatchUpJob.perform_now }

    assert_equal 16, Memory::Usage.where(day: Date.new(2026, 12, 20)).sum(:calls), "every call the server still held"
    assert_reads(1) { "the second look" }

    @fake.now = at("2026-12-21 14:00")
    travel_to at("2026-12-21 14:00")
    Memory::UsageCatchUpJob.perform_now
    Memory::UsageFoldJob.perform_now
    assert_reads(1) { "a late timer of the 00:15 run finds the day done" }
    assert_equal 16, Memory::Usage.sum(:calls)
  end

  test "leaves the day to its 00:15 run, and folds a quiet day once too" do
    @fake.record_llm_requests("brain", [])

    travel_to at("2026-12-21 00:24")
    Memory::UsageFold.catch_up
    assert_reads(0) { "too early to call it missed" }

    travel_to at("2026-12-21 00:25")
    2.times { Memory::UsageFold.catch_up }
    assert_reads(1) { "a day without calls writes no row, and is done all the same" }

    travel_to at("2026-12-22 00:15")
    Memory::UsageFold.fold_today
    Memory::UsageFold.catch_up
    assert_reads(1, day: "2026-12-21") { "the next day has its own run" }
  end

  test "looks again until the server answers" do
    @fake.record_llm_requests("brain", calls_of("2026-12-20"))
    travel_to at("2026-12-21 07:00")
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)
    Memory::UsageCatchUpJob.perform_now
    stub_request(:any, FakeHindsight::ROOT).to_return(status: 500, body: "{}")
    assert_nothing_raised { Memory::UsageCatchUpJob.perform_now }
    assert_empty Memory::Usage.all

    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    Memory::UsageCatchUpJob.perform_now

    assert_equal 24, Memory::Usage.sum(:calls)
  end

  test "folds once when two look at the same time" do
    entered, go = Queue.new, Queue.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(->(env) { entered << true; go.pop; @fake.call(env) })
    @fake.record_llm_requests("brain", calls_of("2026-12-20"))
    travel_to at("2026-12-21 09:00")

    first = Thread.new { Memory::UsageFold.catch_up }
    entered.pop
    second = Thread.new { Memory::UsageFold.catch_up }
    assert_nil second.join(0.3), "the second waits for the first"
    go.close
    [ first, second ].each { it.join(30) }

    assert_reads(1) { "the second found the day done" }
    assert_equal 24, Memory::Usage.sum(:calls)
  end

  test "folds a day whose clock skips 00:15" do
    # Chile moves its clock from 00:00 to 01:00 on 6 September 2026, so Solid Queue's next 00:15 is the 7th's.
    ENV["TZ"] = "America/Santiago"
    Current.reset
    @fake.record_llm_requests("brain", calls_of("2026-09-05"))

    travel_to at("2026-09-06 01:24")
    Memory::UsageFold.catch_up
    assert_empty Memory::Usage.all

    travel_to at("2026-09-06 01:25")
    Memory::UsageFold.catch_up
    assert_equal({ Date.new(2026, 9, 5) => 24 }, Memory::Usage.group(:day).sum(:calls))

    # The 6th begins at 01:00: 23 hours of its own, and none of the 7th's.
    @fake.record_llm_requests("brain", calls_of("2026-09-06").reject { it[:started_at].start_with?("2026-09-07") } + calls_of("2026-09-07"))
    travel_to at("2026-09-08 00:15")
    Memory::UsageFold.fold_today
    assert_equal({ Date.new(2026, 9, 5) => 24, Date.new(2026, 9, 6) => 23, Date.new(2026, 9, 7) => 24 }, Memory::Usage.group(:day).sum(:calls))
  end

  test "looks every 5 minutes, and whenever Solid Queue starts" do
    entry = YAML.safe_load_file(Rails.root.join("config/recurring.yml")).dig("production", "memory_usage_catch_up")
    assert_equal({ "class" => "Memory::UsageCatchUpJob", "schedule" => "every 5 minutes" }, entry)

    assert_enqueued_with job: Memory::UsageCatchUpJob do
      SolidQueue::Worker.lifecycle_hooks[:start].each { it.call(nil) }
    end
  end

  private
    def at(time)
      Current.zone.parse(time)
    end

    # One call an hour, all through a day of the machine's zone.
    def calls_of(date)
      Array.new(24) { |hour| trace(operation: "retain", model: "claude-haiku-5-5", started_at: (at("#{date} 00:30") + hour.hours).iso8601, input: 10, output: 5) }
    end

    # How many times a fold read the day from the server's memory bank.
    def assert_reads(count, day: "2026-12-20")
      assert_requested(:get, %r{/banks/brain/llm-requests}, times: count) { |request| request.uri.query_values["start_date"].to_s.start_with?(day) }
    end

    # A registry entry of a provider whose class answers as the given stub does.
    def provider_of(klass)
      Struct.new(:extension, :attributes).new("hindsight", { provider: "Memory::UsageFoldTest::#{klass.name.demodulize}" })
    end

    # A recorded call, as Hindsight 1.3 lists it.
    def trace(operation:, model:, started_at:, scope: nil, input:, output:)
      { id: SecureRandom.uuid, operation:, scope:, model:, status: "success", started_at:, input_tokens: input, output_tokens: output }
    end
end
