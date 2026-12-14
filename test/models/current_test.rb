require "test_helper"

class CurrentTest < ActiveSupport::TestCase
  test "lists the four presences and the six actor kinds of the spec" do
    assert_equal %w[ owner agent unattended system ], Current::PRESENCES
    assert_equal %w[ owner agent autosync system import extension ], Current::ACTOR_KINDS
  end

  test "derives the actor kind from the presence" do
    { "owner" => "owner", "agent" => "agent", "unattended" => "autosync", "system" => "system" }.each do |presence, kind|
      Current.set(presence:) { assert_equal kind, Current.actor_kind }
    end
  end

  test "keeps an actor kind set by authentication" do
    Current.set(presence: "system", actor_kind: "import") { assert_equal "import", Current.actor_kind }
  end

  test "has no presence and no actor until authentication sets them" do
    assert_nil Current.presence
    assert_nil Current.actor_kind
  end

  test "reads time and today in the machine's zone" do
    travel_to Time.utc(2026, 12, 15, 1, 30) do
      with_machine_zone("Etc/GMT+3") do
        assert_equal Date.new(2026, 12, 14), Current.today
        assert_equal "22:30", Current.time.strftime("%H:%M")
        assert_equal(-3.hours, Current.time.utc_offset)
      end

      with_machine_zone("UTC") do
        assert_equal Date.new(2026, 12, 15), Current.today
        assert_equal "01:30", Current.time.strftime("%H:%M")
      end
    end
  end

  test "reads the zone again on every request and job" do
    with_machine_zone("Etc/GMT+3") { assert_equal "Etc/GMT+3", Current.zone.tzinfo.name }
    with_machine_zone("Asia/Tokyo") { assert_equal "Asia/Tokyo", Current.zone.tzinfo.name }
  end

  test "falls back to the machine's local zone when TZ is unset" do
    with_machine_zone(nil) { assert_equal Time.now.utc_offset, Current.zone.now.utc_offset }
  end

  test "still answers a zone when TZ is empty or unknown" do
    [ "", ":", "Nowhere/Bakery" ].each do |tz|
      with_machine_zone(tz) { assert_kind_of ActiveSupport::TimeZone, Current.zone }
    end
  end

  private
    # Each block stands for a new request or job: Rails resets Current between them.
    def with_machine_zone(tz)
      previous = ENV["TZ"]
      ENV["TZ"] = tz
      Current.reset
      yield
    ensure
      ENV["TZ"] = previous
      Current.reset
    end
end
