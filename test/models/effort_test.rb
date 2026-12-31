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

  test "trims every kind of space the browser may send, U+0085, U+2028 and U+2029 included" do
    [ "\u0085", "\u2028", "\u2029", "\u00a0", "\u3000", "\t", "\n" ].each do |space|
      assert_equal 90, Effort.parse("#{space}1h30#{space}"), space.inspect
      assert_equal 480, Effort.parse("#{space}1D#{space}"), space.inspect
      assert_nil Effort.parse(space * 2), space.inspect
    end
  end

  test "refuses a duration longer than a working year, and a negative number, rather than keep what the database cannot" do
    assert_equal 175_200, Effort.parse("365d")
    [ "366d", "99999999999d", "#{"9" * 40}m", -1, Effort::MAX_MINUTES + 1 ].each do |value|
      assert_raises(Brain::Error::Validation, value.inspect[0, 30]) { Effort.parse(value) }
    end
    assert_equal 0, Effort.parse("0")
  end

  test "names the field in a refusal, so a form shows it beside the field" do
    error = assert_raises(Brain::Error::Validation) { Effort.parse("1x") }

    assert_equal "effort", error.details[:field]
  end

  test "refuses what is not a duration" do
    [ "meia hora", "1x", "h", "1.5h", "-30m", "1,5h", "1h 30", "1 h", "2d3h", "1h30m5", "m", "d", "∞", "1h\u200b" ].each do |value|
      error = assert_raises(Brain::Error::Validation, value) { Effort.parse(value) }

      assert_equal "duração inválida: '#{value}' (ex.: 90m, 2h, 1h30, 1d)", error.message
    end
  end

  test "reads back what Brain writes, minutes alone included" do
    assert_equal [ 41, 41, 45 ], [ "41 min", "41min", "45 MIN" ].map { Effort.parse(it) }
    [ 1, 41, 60, 95, 480, 575 ].each { assert_equal it, Effort.parse(Effort.format(it)) }
  end

  test "refuses in words bytes that are no text" do
    error = assert_raises(Brain::Error::Validation) { Effort.parse("90\x80") }

    assert_equal "duração inválida: '90\uFFFD' (ex.: 90m, 2h, 1h30, 1d)", error.message
  end
end
