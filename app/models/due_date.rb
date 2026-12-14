# A due date as people type it (Brain 2's dates.parse_due), read on the server (E-15, L-06): an ISO date, "hoje",
# "amanhã", "+3d", "20/10" (this year) or "20/10/2027", or a weekday ("sex", "sexta-feira"), which is its next
# occurrence, a week ahead when it is today. Accents and letter case do not matter.
module DueDate
  WEEKDAYS = {
    "seg" => 1, "segunda" => 1, "ter" => 2, "terca" => 2, "qua" => 3, "quarta" => 3, "qui" => 4, "quinta" => 4,
    "sex" => 5, "sexta" => 5, "sab" => 6, "sabado" => 6, "dom" => 7, "domingo" => 7
  }.freeze

  WEEKDAY = /\A(?<weekday>#{WEEKDAYS.keys.join("|")})(?:-feira)?\z/
  DAY_MONTH = %r{\A(?<day>[0-9]{1,2})/(?<month>[0-9]{1,2})(?:/(?<year>[0-9]{4}))?\z}
  DAYS_AHEAD = /\A\+(?<days>[0-9]{1,3})d?\z/

  extend self

  def parse(text, today: Current.today)
    if text.is_a?(Date)
      text
    elsif (folded = Folding.fold(text)).present?
      read(folded, today) || raise(unreadable(text))
    end
  rescue Date::Error
    raise unreadable(text)
  end

  private
    def read(folded, today)
      case folded
      when /\A[0-9]{4}-[0-9]{2}-[0-9]{2}\z/ then Date.iso8601(folded)
      when "hoje" then today
      when "amanha" then today + 1
      when DAYS_AHEAD then today + $~[:days].to_i
      when DAY_MONTH then Date.new(($~[:year] || today.year).to_i, $~[:month].to_i, $~[:day].to_i)
      when WEEKDAY then next_weekday(today, WEEKDAYS.fetch($~[:weekday]))
      end
    end

    def next_weekday(today, cwday)
      today + ((cwday - today.cwday - 1) % 7 + 1)
    end

    def unreadable(text)
      Brain::Error::Validation.new(I18n.t("due_dates.unreadable", value: text), field: "due_on")
    end
end
