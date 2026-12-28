require "test_helper"

# The machine's zone where nothing names it: a TZ that is no zone's name, and no /etc/localtime, as in a bare container.
class Brain::MachineZoneTest < ActiveSupport::TestCase
  setup do
    @tz = ENV["TZ"]
    Brain::MachineZone.define_singleton_method(:name_from_localtime) { "" }
  end

  teardown do
    Brain::MachineZone.singleton_class.remove_method(:name_from_localtime)
    ENV["TZ"] = @tz
  end

  test "answers UTC for a clock with no offset, not the first zone of the list that has none" do
    ENV["TZ"] = "<+00>0"

    assert_equal "UTC", Brain::MachineZone.zone.name
  end

  test "answers a zone of the clock's own offset" do
    ENV["TZ"] = "<-03>3"

    assert_equal(-3.hours, Brain::MachineZone.zone.utc_offset)
  end
end
