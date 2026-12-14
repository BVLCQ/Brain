require "test_helper"

# Brain 2's util.parse_duration, on the server (E-15): minutes from 90m, 2h, 1h30, 1d (a day of 480 minutes) or 45.
class EffortTest < ActiveSupport::TestCase
  test "reads a duration as minutes" do
    {
      "90m" => 90, "2h" => 120, "1h30" => 90, "1h30m" => 90, "1d" => 480, "45" => 45, 45 => 45, "2H" => 120,
      " 1h30 " => 90
    }.each { |value, minutes| assert_equal minutes, Effort.parse(value), value.inspect }
  end

  test "answers nothing for an empty value" do
    [ nil, "", " " ].each { |value| assert_nil Effort.parse(value), value.inspect }
  end

  test "refuses what is not a duration" do
    [ "meia hora", "1x", "h", "1.5h", "-30m" ].each do |value|
      error = assert_raises(Brain::Error::Validation, value) { Effort.parse(value) }

      assert_equal "duração inválida: '#{value}' (ex.: 90m, 2h, 1h30, 1d)", error.message
    end
  end
end
