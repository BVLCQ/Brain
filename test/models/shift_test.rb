require "test_helper"

class ShiftTest < ActiveSupport::TestCase
  test "allows several shifts on one weekday" do
    assert_equal 2, Shift.where(weekday: 1).count

    shift = Shift.new(weekday: 1, start_time: "13:00", end_time: "15:00")
    assert shift.valid?, shift.errors.full_messages.to_sentence
    shift.save!
    assert_equal %w[ 04:00 13:00 22:00 ], Shift.where(weekday: 1).ordered.pluck(:start_time)
  end

  test "allows a night shift that ends after midnight" do
    shift = Shift.new(weekday: 5, start_time: "22:00", end_time: "02:00")

    assert shift.valid?
    assert_predicate shift, :overnight?
    assert_not_predicate shifts(:monday_dawn), :overnight?
  end

  test "takes an ISO weekday, Monday 1 to Sunday 7" do
    assert Shift.new(weekday: 7, start_time: "08:00", end_time: "12:00").valid?

    [ nil, 0, 8, "segunda" ].each do |weekday|
      assert_not Shift.new(weekday:, start_time: "08:00", end_time: "12:00").valid?, weekday.inspect
    end
  end

  test "takes times as HH:MM" do
    [ nil, "", "8:00", "24:00", "12:60", "meio-dia", "08:00\n" ].each do |time|
      assert_not Shift.new(weekday: 2, start_time: time, end_time: "12:00").valid?, time.inspect
      assert_not Shift.new(weekday: 2, start_time: "06:00", end_time: time).valid?, time.inspect
    end
  end

  test "refuses a shift that starts when it ends" do
    shift = Shift.new(weekday: 2, start_time: "08:00", end_time: "08:00")

    assert_not shift.valid?
    assert shift.errors.of_kind?(:end_time, :same_as_start)
  end
end
