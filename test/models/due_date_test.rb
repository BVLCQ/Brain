require "test_helper"

# Brain 2's dates.parse_due, on the server (E-15, L-06). Today is Monday 14 December 2026.
class DueDateTest < ActiveSupport::TestCase
  TODAY = Date.new(2026, 12, 14)

  test "reads ISO dates, today, tomorrow and a count of days" do
    {
      "2026-12-20" => Date.new(2026, 12, 20), "hoje" => TODAY, "HOJE" => TODAY, "amanhã" => Date.new(2026, 12, 15),
      "amanha" => Date.new(2026, 12, 15), "+3" => Date.new(2026, 12, 17), "+3d" => Date.new(2026, 12, 17),
      "+120d" => Date.new(2027, 4, 13), " amanhã\u2028" => Date.new(2026, 12, 15)
    }.each { |text, date| assert_equal date, DueDate.parse(text, today: TODAY), text.inspect }
  end

  test "reads day and month in the current year, or with the year" do
    assert_equal Date.new(2026, 12, 20), DueDate.parse("20/12", today: TODAY)
    assert_equal Date.new(2026, 1, 5), DueDate.parse("5/1", today: TODAY)
    assert_equal Date.new(2027, 1, 5), DueDate.parse("05/01/2027", today: TODAY)
  end

  test "reads a weekday as its next occurrence, a week ahead when it is today" do
    {
      "seg" => Date.new(2026, 12, 21), "segunda" => Date.new(2026, 12, 21), "ter" => Date.new(2026, 12, 15),
      "terça-feira" => Date.new(2026, 12, 15), "qua" => Date.new(2026, 12, 16), "quinta" => Date.new(2026, 12, 17),
      "sex" => Date.new(2026, 12, 18), "Sexta-Feira" => Date.new(2026, 12, 18), "sáb" => Date.new(2026, 12, 19),
      "sabado" => Date.new(2026, 12, 19), "dom" => Date.new(2026, 12, 20), "domingo" => Date.new(2026, 12, 20)
    }.each { |text, date| assert_equal date, DueDate.parse(text, today: TODAY), text }
  end

  test "answers nothing for an empty text and passes a date through" do
    [ nil, "", "  " ].each { |text| assert_nil DueDate.parse(text, today: TODAY), text.inspect }
    assert_equal TODAY, DueDate.parse(TODAY, today: TODAY)
  end

  test "refuses what it cannot read" do
    [ "depois de amanhã", "31/02", "2026-02-30", "+1000", "sexta-feira-feira", "12/2026" ].each do |text|
      error = assert_raises(Brain::Error::Validation, text) { DueDate.parse(text, today: TODAY) }

      assert_equal "data não reconhecida: '#{text}' (hoje · amanhã · sex · +3d · 20/10 · 2026-10-20)", error.message
      assert_equal "due_on", error.details[:field]
    end
  end

  test "reads today in the machine's zone by default" do
    travel_to Time.utc(2026, 12, 15, 1, 30) do
      Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]

      assert_equal TODAY, DueDate.parse("hoje")
    end
  end
end
