# A due date as people type it (Brain 2's dates.parse_due), read on the server (E-15, L-06): an ISO date, "hoje",
# "amanhã", "+3d", "20/10" (this year) or "20/10/2027", or a weekday ("sex", "sexta-feira"), which is its next
# occurrence, a week ahead when it is today. Accents, letter case and the space around it (U+0085, U+2028 and U+2029
# included) do not matter. Today is the machine's (B-14), and what it cannot read is refused in words, never guessed: a
# day the month does not have (29/02 in a year that is not a leap year) says so. A past date is accepted, as Brain 2 did:
# a task may be late the day it is written down, and the preview says how long ago it was.
module DueDate
  WEEKDAYS = {
    "seg" => 1, "segunda" => 1, "ter" => 2, "terca" => 2, "qua" => 3, "quarta" => 3, "qui" => 4, "quinta" => 4,
    "sex" => 5, "sexta" => 5, "sab" => 6, "sabado" => 6, "dom" => 7, "domingo" => 7
  }.freeze

  WEEKDAY = /\A(?<weekday>#{WEEKDAYS.keys.join("|")})(?:-feira)?\z/
  ISO = /\A(?<year>[0-9]{4})-(?<month>[0-9]{2})-(?<day>[0-9]{2})\z/
  DAY_MONTH = %r{\A(?<day>[0-9]{1,2})/(?<month>[0-9]{1,2})(?:/(?<year>[0-9]{4}))?\z}
  DAYS_AHEAD = /\A\+(?<days>[0-9]{1,3})d?\z/

  extend self

  def parse(text, today: Current.today)
    if text.is_a?(Date)
      text
    elsif (folded = Folding.fold(text)).present?
      read(folded, today) || raise(unreadable(text))
    end
  end

  private
    def read(folded, today)
      case folded
      when ISO then calendar_day(folded, $~[:year], $~[:month], $~[:day])
      when "hoje" then today
      when "amanha" then today + 1
      when DAYS_AHEAD then today + $~[:days].to_i
      when DAY_MONTH then calendar_day(folded, $~[:year] || today.year, $~[:month], $~[:day])
      when WEEKDAY then next_weekday(today, WEEKDAYS.fetch($~[:weekday]))
      end
    end

    # A day the calendar has, or the refusal that says which one it lacks.
    def calendar_day(text, year, month, day)
      Date.new(year.to_i, month.to_i, day.to_i)
    rescue Date::Error
      raise Brain::Error::Validation.new(I18n.t("due_dates.no_such_day", value: text, year: year.to_i), field: "due_on")
    end

    def next_weekday(today, cwday)
      today + ((cwday - today.cwday - 1) % 7 + 1)
    end

    def unreadable(text)
      Brain::Error::Validation.new(I18n.t("due_dates.unreadable", value: text.to_s.scrub), field: "due_on")
    end
end
