# An effort as people type it (Brain 2's util.parse_duration), in minutes: "90m", "2h", "1h30", "1h30m", "1d" (a working
# day of 480 minutes), "45", or "45 min", as the cards write it. A number is already minutes. The text is read as names are (Folding: any space, U+0085,
# U+2028 and U+2029 included, is trimmed), and a duration longer than a working year is refused, so no number the
# database cannot keep comes through (E-15).
module Effort
  MINUTES_PER_DAY = 480
  MAX_MINUTES = 365 * MINUTES_PER_DAY
  FORM = /\A(?:(?<days>[0-9]+)d|(?<hours>[0-9]+)h(?:(?<and_minutes>[0-9]+)m?)?|(?<minutes>[0-9]+)(?:m| ?min)?)\z/

  extend self

  def parse(value)
    if value.is_a?(Integer)
      within_limit(value, value)
    elsif (text = Folding.fold(value)).empty?
      nil
    elsif (form = FORM.match(text))
      within_limit(form[:days].to_i * MINUTES_PER_DAY + form[:hours].to_i * 60 + form[:and_minutes].to_i + form[:minutes].to_i, value)
    else
      raise unreadable(value)
    end
  end

  # The minutes as they are typed back into a field: 480 → "1d", 90 → "1h30", 120 → "2h", 45 → "45m".
  def format(minutes)
    hours, rest = minutes.divmod(60)

    if minutes.positive? && (minutes % MINUTES_PER_DAY).zero?
      "#{minutes / MINUTES_PER_DAY}d"
    elsif hours.zero?
      "#{rest}m"
    else
      rest.zero? ? "#{hours}h" : "#{hours}h#{rest.to_s.rjust(2, "0")}"
    end
  end

  private
    def within_limit(minutes, value)
      minutes.between?(0, MAX_MINUTES) ? minutes : raise(unreadable(value))
    end

    def unreadable(value)
      Brain::Error::Validation.new(I18n.t("effort.unreadable", value: value.to_s.scrub), field: "effort")
    end
end
