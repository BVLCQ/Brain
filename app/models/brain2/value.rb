# How a value Brain 2 kept reads (spec/09 §2), by Brain 2's own rules (util.py, schema.py), or nil when it does not read: never a
# guess. Whoever asks leaves the field blank and names it (Brain2::Writer.unread), since the owner may delete Brain 2 afterwards.
module Brain2::Value
  extend self

  DATE = /\A\d{4}(-?)\d{2}\1\d{2}\z/
  DURATION = /\A(?:(\d+)d)?(?:(\d+)h)?(?:(\d+)(?:m|min)?)?\z/
  WORKDAY = 480
  # More than anybody counts, and well within what a column holds.
  MOST = 1_000_000_000_000

  # util.parse_date: the first ten characters.
  def date(value)
    text = value.to_s[0, 10]
    Date.iso8601(text) if text.match?(DATE)
  rescue Date::Error
    nil
  end

  # When something of a day was written down: the time Brain 2 recorded, when that was the same day, or the day's end, after the rest of
  # it. With no day that reads it is now, and so is the end of a day that is not over.
  def moment(day, recorded)
    at = time(recorded)
    if day.nil? || (day == Current.today && at&.to_date != day) then Time.current
    elsif at&.to_date == day then at
    else day.in_time_zone(Current.zone).end_of_day
    end
  end

  def time(value)
    Time.iso8601(value.to_s).in_time_zone(Current.zone)
  rescue ArgumentError
    nil
  end

  # util.parse_duration: `90m`, `2h`, `1h30`, `1d` (a day's work), or minutes; none is no duration.
  def minutes(value)
    if value.is_a?(String) && (match = DURATION.match(value.downcase.delete(" \t\n")))
      days, hours, minutes = match.captures.map(&:to_i)
      total = days * WORKDAY + hours * 60 + minutes
    else
      total = whole(value)
    end
    total if total&.between?(1, MOST)
  end

  def whole(value)
    read = number(value)
    read.to_i if read && read == read.to_i
  end

  def percent(value) = whole(value)&.then { it if it.between?(0, 100) }

  def number(value)
    value = value.to_f if value.is_a?(String) && value.match?(/\A\s*-?\d+(?:\.\d+)?\s*\z/)
    value if value.is_a?(Numeric) && value.abs <= MOST
  end

  # What Python takes for true.
  def on?(value)
    ![ nil, false, 0, "", [], {} ].include?(value)
  end
end
