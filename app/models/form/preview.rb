# What a date or a duration typed in a form says it is, in words, as the server reads it (E-15, L-06): the live note
# beside the field ("sex 18/12 · em 4 dias", "1h30") and, when the text cannot be read, the refusal itself. The browser
# only asks and shows; it has no parser of its own, so the preview can never disagree with what the save will do.
class Form::Preview
  KINDS = %w[ due effort ].freeze

  # `status` is `ok`, `blank` (nothing typed: no due date, no estimate) or `error`; `value` is the ISO date or the
  # minutes the save would keep.
  Result = Data.define(:kind, :text, :status, :value, :label) do
    def ok? = status == "ok"
    def error? = status == "error"
  end

  # The longest text read; anything longer cannot be a date or a duration, and is refused without being parsed.
  MAX_TEXT = 200

  def self.read(kind, text, today: Current.today)
    new(kind, text, today:).read
  end

  def initialize(kind, text, today: Current.today)
    @kind = kind.to_s
    @text = text.to_s.scrub
    @today = today
  end

  def read
    raise ArgumentError, "kind is one of #{KINDS.join(", ")}" unless KINDS.include?(kind)

    return result("error", nil, refusal_for(:unreadable)) if text.length > MAX_TEXT

    value = kind == "due" ? DueDate.parse(text, today:) : Effort.parse(text)
    value.nil? ? result("blank", nil, I18n.t("forms.preview.blank.#{kind}")) : result("ok", value, describe(value))
  rescue Brain::Error::Validation => error
    result("error", nil, error.message)
  end

  private
    attr_reader :kind, :text, :today

    def result(status, value, label)
      Result.new(kind:, text:, status:, value: value.respond_to?(:iso8601) ? value.iso8601 : value, label:)
    end

    def describe(value)
      kind == "due" ? describe_day(value) : describe_effort(value)
    end

    def describe_day(date)
      days = (date - today).to_i
      day = "#{I18n.t("records.weekdays")[date.wday]} #{date.strftime("%d/%m")}"
      day += date.strftime("/%Y") if date.year != today.year

      "#{day} · #{relative(days)}"
    end

    def relative(days)
      case days
      when 0 then I18n.t("forms.preview.due.today")
      when 1 then I18n.t("forms.preview.due.tomorrow")
      when -1 then I18n.t("forms.preview.due.yesterday")
      else days.positive? ? I18n.t("forms.preview.due.ahead", days:) : I18n.t("forms.preview.due.past", days: -days)
      end
    end

    # 90 → "1h30", 45 → "45 min", 480 → "8h": the words the cards use.
    def describe_effort(minutes)
      hours, rest = minutes.divmod(60)

      if hours.zero?
        I18n.t("tasks.effort.minutes", minutes:)
      elsif rest.zero?
        I18n.t("tasks.effort.hours", hours:)
      else
        I18n.t("tasks.effort.hours_minutes", hours:, minutes: format("%02d", rest))
      end
    end

    def refusal_for(key)
      I18n.t(kind == "due" ? "due_dates.#{key}" : "effort.#{key}", value: text.truncate(40))
    end
end
