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
    assert_equal Date.new(2027, 1, 5), DueDate.parse("05/01/2027", today: TODAY)
    assert_equal Date.new(2026, 1, 5), DueDate.parse("05/01/2026", today: TODAY)
  end

  # P4-17: what is due looks ahead, and one a few days late is still this year's.
  test "reads a day and month that passed over thirty days ago as next year's" do
    last_day = Date.new(2026, 12, 31)

    {
      "15/01" => Date.new(2027, 1, 15), "20/12" => Date.new(2026, 12, 20), "31/12" => last_day, "01/01" => Date.new(2027, 1, 1),
      "01/12" => Date.new(2026, 12, 1), "30/11" => Date.new(2027, 11, 30)
    }.each { |text, date| assert_equal date, DueDate.parse(text, today: last_day), text }
  end

  test "never reads a due as last year's, in the first days of January either" do
    {
      "31/12" => Date.new(2027, 12, 31), "01/01" => Date.new(2027, 1, 1), "05/01" => Date.new(2027, 1, 5), "20/12" => Date.new(2027, 12, 20)
    }.each { |text, date| assert_equal date, DueDate.parse(text, today: Date.new(2027, 1, 5)), text }
  end

  test "reads a due with no year within the year that begins thirty days ago, on every day of two years" do
    (Date.new(2027, 1, 1)..Date.new(2028, 12, 31)).step(7) do |today|
      (today - 30..today + 300).step(11) do |day|
        next if day.year < today.year || day.strftime("%d/%m") == "29/02"

        assert_equal day, DueDate.parse(day.strftime("%d/%m"), today:), "#{day} typed on #{today}"
      end
    end
  end

  test "reads the day a thing was done as the last such day, never one to come" do
    {
      "hoje" => TODAY, "ontem" => TODAY - 1, "14/12" => TODAY, "13/12" => TODAY - 1, "15/12" => Date.new(2025, 12, 15), "5/1" => Date.new(2026, 1, 5),
      "seg" => TODAY - 7, "dom" => TODAY - 1, "terça-feira" => TODAY - 6, "15/12/2024" => Date.new(2024, 12, 15), "2026-12-01" => Date.new(2026, 12, 1)
    }.each { |text, date| assert_equal date, DueDate.past(text, today: TODAY), text }

    assert_equal Date.new(2026, 12, 20), DueDate.past("20/12", today: Date.new(2027, 1, 5))
    assert_equal Date.new(2028, 2, 29), DueDate.past("29/02", today: Date.new(2029, 1, 10))
    assert_equal [ nil, TODAY ], [ DueDate.past(" ", today: TODAY), DueDate.past(TODAY, today: TODAY) ]
  end

  test "refuses a day to come typed for a thing done, and one the calendar lacks, on the field of that day" do
    [ "amanhã", "+3d", "um dia" ].each do |text|
      error = assert_raises(Brain::Error::Validation, text) { DueDate.past(text, today: TODAY) }

      assert_equal [ "data não reconhecida: '#{text}' (hoje · ontem · sex · 14/12 · 2026-12-14)", "on" ], [ error.message, error.details[:field] ]
    end

    error = assert_raises(Brain::Error::Validation) { DueDate.past("29/02", today: TODAY) }
    assert_equal [ "data inexistente: '29/02' não existe no calendário de 2026", "on" ], [ error.message, error.details[:field] ]
  end

  test "says when a day was typed with no year" do
    [ "15/01", " 5/1\u2028" ].each { assert DueDate.yearless?(it), it.inspect }
    [ "15/01/2027", "2027-01-15", "sex", "hoje", "", nil, TODAY, "15/01 ou 16/01", "\x80" ].each { assert_not DueDate.yearless?(it), it.inspect }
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
    [ "depois de amanhã", "+1000", "sexta-feira-feira", "12/2026", "1/2/26", "10", "-1", "em 3 dias", "0x1F", "２０/１０/２０２７x", "hoje amanhã" ].each do |text|
      error = assert_raises(Brain::Error::Validation, text) { DueDate.parse(text, today: TODAY) }

      assert_equal "data não reconhecida: '#{text}' (hoje · amanhã · sex · +3d · 20/10 · 2026-10-20)", error.message
      assert_equal "due_on", error.details[:field]
    end
  end

  test "says which day the calendar lacks, and never moves it to another" do
    {
      "31/02" => [ "31/02", 2027 ], "2026-02-30" => [ "2026-02-30", 2026 ], "29/02" => [ "29/02", 2027 ], "31/04/2027" => [ "31/04/2027", 2027 ],
      "0/10" => [ "0/10", 2027 ], "10/13" => [ "10/13", 2026 ], "29/02/2027" => [ "29/02/2027", 2027 ]
    }.each do |text, (shown, year)|
      error = assert_raises(Brain::Error::Validation, text) { DueDate.parse(text, today: TODAY) }

      assert_equal "data inexistente: '#{shown}' não existe no calendário de #{year}", error.message
      assert_equal "due_on", error.details[:field]
    end
  end

  test "reads 29/02 in a leap year, and the day after it" do
    leap = Date.new(2028, 1, 10)

    assert_equal Date.new(2028, 2, 29), DueDate.parse("29/02", today: leap)
    assert_equal Date.new(2028, 2, 29), DueDate.parse("29/02", today: Date.new(2027, 12, 14))
    assert_equal Date.new(2028, 3, 1), DueDate.parse("29/02", today: leap) + 1
    assert_equal Date.new(2028, 2, 29), DueDate.parse("2028-02-29", today: TODAY)
    assert_equal Date.new(2028, 2, 29), DueDate.parse("+50", today: Date.new(2028, 1, 10))
    assert_equal Date.new(2028, 3, 1), DueDate.parse("amanhã", today: Date.new(2028, 2, 29))
  end

  test "accepts a date in the past, as Brain 2 did, for a task that is late the day it is written" do
    assert_equal Date.new(2026, 11, 20), DueDate.parse("20/11", today: TODAY)
    assert_equal Date.new(2020, 1, 1), DueDate.parse("2020-01-01", today: TODAY)
  end

  test "trims every kind of space the browser may send, U+0085, U+2028 and U+2029 included" do
    [ "\u0085", "\u2028", "\u2029", "\u00a0", "\u3000", "\t", "\n", " " ].each do |space|
      assert_equal Date.new(2026, 12, 15), DueDate.parse("#{space}amanhã#{space}", today: TODAY), space.inspect
      assert_equal Date.new(2026, 12, 18), DueDate.parse("#{space}sex#{space}", today: TODAY), space.inspect
      assert_nil DueDate.parse(space * 3, today: TODAY), space.inspect
    end
  end

  test "refuses a space inside the text, an invisible character and an emoji, with the same words, and never raises another error" do
    [ "20 /10", "20/ 10", "+ 3d", "se\u200bx", "20\u2028/10", "📅", "\u202e", "a" * 5000, "9" * 400 ].each do |text|
      error = assert_raises(Brain::Error::Validation, text.inspect[0, 30]) { DueDate.parse(text, today: TODAY) }

      assert_equal "due_on", error.details[:field]
    end
  end

  test "reads each weekday as the next one, over a whole week" do
    (0..13).each do |offset|
      today = TODAY + offset
      DueDate::WEEKDAYS.each do |name, cwday|
        found = DueDate.parse(name, today:)

        assert_equal cwday, found.cwday, name
        assert_operator found, :>, today, "#{name} from #{today}"
        assert_operator found, :<=, today + 7, "#{name} from #{today}"
      end
    end
  end

  test "counts days on the calendar, so a daylight-saving change never moves the date" do
    [ "America/New_York", "Europe/Lisbon", "Australia/Sydney", "America/Sao_Paulo", "UTC" ].each do |zone|
      Current.zone = ActiveSupport::TimeZone[zone]

      # The night the clocks go back or forward in that zone (or an ordinary one), at the hour the day is ambiguous.
      [ Time.utc(2026, 11, 1, 5, 30), Time.utc(2026, 3, 8, 7, 30), Time.utc(2026, 10, 24, 15, 30), Time.utc(2026, 4, 4, 15, 30) ].each do |instant|
        travel_to instant do
          today = Current.today

          assert_equal today + 1, DueDate.parse("amanhã"), "#{zone} #{instant}"
          assert_equal today + 7, DueDate.parse("+7"), "#{zone} #{instant}"
          assert_equal today, DueDate.parse("hoje"), "#{zone} #{instant}"
        end
      end
    end
  ensure
    Current.reset
  end

  test "reads today in the machine's zone by default" do
    travel_to Time.utc(2026, 12, 15, 1, 30) do
      Current.zone = ActiveSupport::TimeZone["America/Sao_Paulo"]

      assert_equal TODAY, DueDate.parse("hoje")
    end
  end

  test "refuses in words bytes that are no text" do
    [ "\x80", "hoje\xFF", "\xED\xA0\x80" ].each do |value|
      error = assert_raises(Brain::Error::Validation, value.dump) { DueDate.parse(value, today: TODAY) }

      assert_predicate error.message, :valid_encoding?
    end
  end
end
