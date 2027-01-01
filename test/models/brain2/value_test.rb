require "test_helper"

# How a value of Brain 2 reads (Brain2::Value, spec/09 §2): as util.py and schema.py read it, or not at all.
class Brain2::ValueTest < ActiveSupport::TestCase
  test "reads a duration as Brain 2 does, and none that it refuses" do
    { "2h" => 120, "90m" => 90, "90 min" => 90, "1h30" => 90, "1H30M" => 90, "1d" => 480, "1d 2h" => 600, "45" => 45, 45 => 45, 45.0 => 45,
      "" => nil, "0" => nil, 0 => nil, -5 => nil, 1.5 => nil, "1,5h" => nil, "umas 2h" => nil, true => nil, nil => nil, [ 2 ] => nil }.each do |value, minutes|
      minutes.nil? ? assert_nil(Brain2::Value.minutes(value), value.inspect) : assert_equal(minutes, Brain2::Value.minutes(value), value.inspect)
    end
  end

  test "reads a day written whole, and completes none" do
    { "2026-12-20" => "2026-12-20", "2026-12-20T10:00:00-03:00" => "2026-12-20", "20261220" => "2026-12-20",
      "--12-20" => nil, "2026-354" => nil, "2026-13-40" => nil, "20" => nil, "15/01" => nil, "amanhã" => nil, nil => nil }.each do |value, day|
      day.nil? ? assert_nil(Brain2::Value.date(value), value.inspect) : assert_equal(day, Brain2::Value.date(value).iso8601)
    end
  end

  test "reads a number that is one, and a percentage from 0 to 100" do
    assert_equal [ 2.5, 2.5, 3, nil, nil, nil, nil ], [ 2.5, "2.5", 3, "2,5", "muitas", Float::NAN, false ].map { Brain2::Value.number(it) }
    assert_equal [ 0, 40, 40, 100, nil, nil, nil, nil ], [ 0, 40, "40", 100, 101, -1, 40.5, "quase tudo" ].map { Brain2::Value.percent(it) }
    assert_equal [ false ] * 6 + [ true, true, true ], [ nil, false, 0, "", [], {}, 1, "não", true ].map { Brain2::Value.on?(it) }
  end
end
