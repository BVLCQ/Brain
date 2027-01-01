require "test_helper"
require "turbo/broadcastable/test_helper"

# One model says how the memory is, for the sidebar's foot, Visão geral, the conversation's panel and Saúde: by his settings and by what
# the watch saw last, asking nobody. Nothing is well that nobody saw.
class Memory::ConditionTest < ActiveSupport::TestCase
  include Turbo::Broadcastable::TestHelper, DiskFixtures

  ELSEWHERE = { "server" => { "at" => "2026-12-14T10:00:00-03:00", "url" => "https://memoria.forno-demo.example", "bank" => "brain-0123456789ab", "here" => { "mode" => "embed" } } }.freeze

  setup do
    extensions(:hindsight).update!(enabled: true)
    freeze_time
  end

  test "goes by what the watch saw of this computer's server" do
    { { "problem" => "runtime_stopped" } => :down, { "problem" => "server_stopped" } => :down, { "problem" => "server_unhealthy" } => :down,
      { "problem" => "server_missing" } => :missing, { "problem" => "runtime_missing" } => :missing,
      { "problem" => "lm_studio_stopped" } => :trouble, { "problem" => "settings_stale" } => :trouble,
      seen => :on, seen("problem" => "decider_stopped") => :on, seen("other" => "unanswered") => :on }.each do |note, state|
      assert_condition state, note, leads: ("health" unless state == :on)
    end
  end

  test "is unchecked, and never on, when nobody has looked, the look is old, or it is from while the memory was off" do
    [ {}, { "checked_at" => "ontem" }, { "checked_at" => 7.days.ago.iso8601 }, { "checked_at" => 15.minutes.ago.iso8601 }, seen("off" => true),
      seen("off" => true, "problem" => "server_stopped") ].each do |note|
      assert_condition :unchecked, note, leads: "health"
      assert_equal :neutral, Memory::Condition.new(note:).level
    end
    assert_condition :on, { "checked_at" => 14.minutes.ago.iso8601 }
    assert_condition :down, { "checked_at" => 7.days.ago.iso8601, "problem" => "server_stopped" }, leads: "health"
  end

  test "goes by what a server that is not Brain's answered, and leads to Memória" do
    MemorySetup.create!(mode: "embed", consents: ELSEWHERE)

    assert_condition :down, seen("other" => "unanswered"), leads: "memory"
    assert_condition :trouble, seen("other" => "key_refused"), leads: "memory"
    assert_condition :on, seen("problem" => "server_stopped")
    assert_condition :unchecked, {}, leads: "memory"
  end

  test "goes by his settings before any look" do
    down = { "problem" => "server_stopped" }
    MemorySetup.create!(mode: "none")
    assert_condition :off, down
    MemorySetup.delete_all
    extensions(:hindsight).update!(enabled: false)
    assert_condition :unprovided, down
  end

  test "tells the open pages, and Saúde, of a look that found another thing, and of no other" do
    state = Memory::Runtime.new.state
    looks = ->(note) { capture_turbo_stream_broadcasts(Event::Broadcastable::STREAM) { Memory::Condition.note(note, state:) }.size }

    assert_equal 1, looks.(seen)
    assert_equal 0, looks.(seen)
    just_before(Health::Report, :forget) { @forgotten = true }
    assert_equal 1, looks.(seen("problem" => "server_stopped"))
    assert @forgotten
    assert_equal 1, looks.(seen("problem" => "server_unhealthy")), "the same word on the foot, another on Saúde"
    assert_equal 0, looks.(seen("problem" => "server_unhealthy"))
    travel 1.hour
    assert_equal 0, looks.(seen("problem" => "server_unhealthy"))
    assert_equal "server_unhealthy", Memory::Runtime.new.state.watch["problem"]
  end

  test "keeps what a look found when the pages cannot be told" do
    just_before(Event, :broadcast_refresh) { raise IOError, "sem rede" }

    Memory::Condition.note(seen("problem" => "server_stopped"), state: Memory::Runtime.new.state)
    assert_equal [ IOError ], take_after_commit_errors.map(&:class)
    assert_equal "server_stopped", Memory::Runtime.new.state.watch["problem"]
  end

  private
    def seen(more = {}) = { "checked_at" => Time.current.iso8601, **more }

    def assert_condition(state, note, leads: nil)
      Memory::Condition.new(note:).then { assert_equal "#{state} #{leads}", "#{it.state} #{it.leads}", note.inspect }
    end
end
