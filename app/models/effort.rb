# An effort as people type it (Brain 2's util.parse_duration), in minutes: "90m", "2h", "1h30", "1h30m", "1d" (a working
# day of 480 minutes) or "45". A number is already minutes.
module Effort
  MINUTES_PER_DAY = 480
  FORM = /\A(?:(?<days>[0-9]+)d|(?<hours>[0-9]+)h(?:(?<and_minutes>[0-9]+)m?)?|(?<minutes>[0-9]+)m?)\z/

  extend self

  def parse(value)
    if value.is_a?(Integer)
      value
    elsif (text = value.to_s.strip.downcase).empty?
      nil
    elsif (form = FORM.match(text))
      form[:days].to_i * MINUTES_PER_DAY + form[:hours].to_i * 60 + form[:and_minutes].to_i + form[:minutes].to_i
    else
      raise Brain::Error::Validation.new(I18n.t("effort.unreadable", value:), field: "effort")
    end
  end
end
