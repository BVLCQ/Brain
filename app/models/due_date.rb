# A day as people type it (Brain 2's dates.parse_due), read on the server (E-15, L-06). Accents, letter case and the space
# around it (U+0085, U+2028 and U+2029 included) do not matter. Today is the machine's (B-14), and what it cannot read is
# refused in words, never guessed: a day the month does not have (29/02 in a year that is not a leap year) says so.
#
# `parse` reads a day something is due, which looks ahead: an ISO date, "hoje", "amanhã", "+3d", "20/10/2027", a weekday
# ("sex", "sexta-feira"), its next occurrence, a week ahead when it is today, or "20/10", with no year (P4-17). That is this
# year's, unless it passed more than LATE days ago: then it is next year's, so 15/01 typed in December is the January to come. One
# a few days behind stays behind, since a task may be late the day it is written down.
#
# `past` reads the day a thing was done or decided, which looks back: "hoje", "ontem", an ISO date, "20/10/2025", a weekday,
# its last occurrence, or "20/10", the last such day. A day with its year is that day in both, whichever side of today.
module DueDate
  WEEKDAYS = {
    "seg" => 1, "segunda" => 1, "ter" => 2, "terca" => 2, "qua" => 3, "quarta" => 3, "qui" => 4, "quinta" => 4,
    "sex" => 5, "sexta" => 5, "sab" => 6, "sabado" => 6, "dom" => 7, "domingo" => 7
  }.freeze

  WEEKDAY = /\A(?<weekday>#{WEEKDAYS.keys.join("|")})(?:-feira)?\z/
  ISO = /\A(?<year>[0-9]{4})-(?<month>[0-9]{2})-(?<day>[0-9]{2})\z/
  DAY_MONTH = %r{\A(?<day>[0-9]{1,2})/(?<month>[0-9]{1,2})(?:/(?<year>[0-9]{4}))?\z}
  DAYS_AHEAD = /\A\+(?<days>[0-9]{1,3})d?\z/
  # How many days ago a due with no year may have passed and still be this year's.
  LATE = 30

  extend self

  def parse(text, today: Current.today)
    read(text, field: "due_on", refusal: "unreadable") { |folded| ahead(folded, today) }
  end

  def past(text, today: Current.today)
    read(text, field: "on", refusal: "unreadable_past") { |folded| behind(folded, today) }
  end

  # Whether a day and a month were typed with no year, which is when Brain chose one.
  def yearless?(text)
    text.is_a?(String) && DAY_MONTH.match(Folding.fold(text)).then { it.present? && it[:year].nil? }
  end

  private
    def read(text, field:, refusal:)
      if text.is_a?(Date)
        text
      elsif (folded = Folding.fold(text)).present?
        yield(folded) || raise(Brain::Error::Validation.new(I18n.t(refusal, scope: "due_dates", value: text.to_s.scrub), field:))
      end
    end

    def ahead(folded, today)
      case folded
      when "hoje" then today
      when "amanha" then today + 1
      when DAYS_AHEAD then today + $~[:days].to_i
      when WEEKDAY then today + days_between(today.cwday, WEEKDAYS.fetch($~[:weekday]))
      else calendar_day(folded, field: "due_on") { |month_day| year_ahead(month_day, today) }
      end
    end

    def behind(folded, today)
      case folded
      when "hoje" then today
      when "ontem" then today - 1
      when WEEKDAY then today - days_between(WEEKDAYS.fetch($~[:weekday]), today.cwday)
      else calendar_day(folded, field: "on") { |month_day| (month_day <=> [ today.month, today.day ]).positive? ? today.year - 1 : today.year }
      end
    end

    # From one day of the week to the next such day of another: a whole week when they are the same.
    def days_between(from, to) = (to - from - 1) % 7 + 1

    # The day a date names, its year asked of the block when it says none, or the refusal that says which one the calendar lacks.
    def calendar_day(folded, field:)
      if (written = ISO.match(folded) || DAY_MONTH.match(folded))
        month_day = [ written[:month].to_i, written[:day].to_i ]
        year = written[:year]&.to_i || yield(month_day)
        raise Brain::Error::Validation.new(I18n.t("due_dates.no_such_day", value: folded, year:), field:) unless Date.valid_date?(year, *month_day)

        Date.new(year, *month_day)
      end
    end

    # In January the days of last December are not this year's, so none of this year's has passed for long.
    def year_ahead(month_day, today)
      oldest = [ today - LATE, today.beginning_of_year ].max
      (month_day <=> [ oldest.month, oldest.day ]).negative? ? today.year + 1 : today.year
    end
end
