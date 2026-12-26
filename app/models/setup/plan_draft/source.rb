# What he gave for the draft, as the agent reads it, and the judge of what in the draft is his: words that are in it in the
# same order, whatever their case, accents and punctuation, and days written in it.
class Setup::PlanDraft::Source
  MONTHS = %w[ janeiro fevereiro marco abril maio junho julho agosto setembro outubro novembro dezembro ].freeze
  ISO = /(?<!\d)(?<year>\d{4})-(?<month>\d{2})-(?<day>\d{2})(?!\d)/
  NUMBERED = %r{(?<![\d/.-])(?<day>\d{1,2})(?<sep>[/.-])(?<month>\d{1,2})\k<sep>(?<year>\d{4}|\d{2})(?![\d/-]|\.\d)}
  # With no year it may as well be a fraction ("1/2 do salão"), so only after a word that brings a day, and before none that
  # says what it is a part of.
  YEARLESS = %r{\b(?:ate|dia|em|para|prazo|desde|antes de|depois de)[: ]+(?:o )?(?:dia )?(?<day>\d{1,2})/(?<month>\d{1,2})(?![\d/]| d[aeo]s?\b)}
  SPELLED = %r{(?<!\d)(?<day>\d{1,2})o?(?: de |/)(?<month>#{MONTHS.join("|")}|#{MONTHS.map { it.first(3) }.join("|")})\b\.?(?:(?: de |/| )(?<year>\d{4}))?}
  # The words after which he says what he does not want.
  DENIAL = /\b(?:nao|nem|sem|nunca|jamais|deixar de|parar de)\b/
  # What another try may read.
  PASSING = %i[ pdf_busy pdf_slow pdf_stopped ].freeze

  attr_reader :text

  class << self
    # The text of the original with this code, whole, or the words that say why the agent was not asked (Run::Warning).
    def of(code)
      original = Original.find_by_code!(code)
      reader = Original::Text.new(original)
      slice = reader.slice(limit: Original::Text::MAX_LIMIT)
      text = strip(garbled?(slice.text) && reader.source == "file" ? decoded(original) : slice.text)
      count = slice.next_offset ? slice.total : text.length

      why = if original.discarded? then :discarded
      elsif count > Setup::PlanDraft::SOURCE_MAX then :too_long
      elsif reader.missing_reason.in?(PASSING) then :not_now
      elsif garbled?(text) then :garbled
      elsif (text = strip(AgentText::Cleaning.text(text))).empty? then :no_text
      end
      why ? raise(Run::Warning, I18n.t(why, scope: "setup.plan_drafts.unread", code:, max: Setup::PlanDraft.count(Setup::PlanDraft::SOURCE_MAX), count: Setup::PlanDraft.count(count))) : new(text)
    end

    # What counts as his text, here and where he types it (Setup::PlanRequest).
    def strip(text) = text.gsub(/\A[[:space:]]+|[[:space:]]+\z/, "")

    private
      # A letter that was not read, or a byte no text has.
      def garbled?(text) = text.match?(/[\u0000\uFFFD]/)

      # A text file that is not UTF-8, as the programs of a Windows computer write them. One with some letters in UTF-8 is no
      # Windows-1252, which would take any byte for a letter.
      def decoded(original)
        bytes = original.file.download
        form = if bytes.start_with?("\xFF\xFE".b) then "UTF-16LE"
        elsif bytes.start_with?("\xFE\xFF".b) then "UTF-16BE"
        elsif bytes.dup.force_encoding(Encoding::UTF_8).scrub("").ascii_only? then "Windows-1252"
        end
        form ? bytes.force_encoding(form).encode(Encoding::UTF_8).delete_prefix("\uFEFF") : "\uFFFD"
      rescue EncodingError
        "\uFFFD"
      end
  end

  def initialize(text)
    @text = text
    @words = " #{Folding.words(text)} "
    @sentences = text.split(/[.!?;\n]+/).map { " #{Folding.words(it)} " }
  end

  def says?(words)
    said = Folding.words(words)
    said.present? && @words.include?(" #{said} ")
  end

  # Whether every sentence that says it says it after a "não".
  def denies?(words)
    said = " #{Folding.words(words)} "
    before = @sentences.filter_map { it.partition(said).then { |start, found, _| start if found.present? } }
    before.any? && before.all? { it.match?(DENIAL) }
  end

  # Whether this day is written in it. One written with no year is the next such day.
  def names?(date) = days.include?(date)

  private
    def days
      @days ||= Folding.fold(text).then do |folded|
        [ ISO, NUMBERED, YEARLESS, SPELLED ].flat_map { |form| folded.to_enum(:scan, form).map { day_in(Regexp.last_match.named_captures) } }.compact.to_set
      end
    end

    def day_in(written)
      day, month, year = written["day"].to_i, month_in(written["month"]), written["year"]

      if year
        year = year.length == 2 ? 2000 + year.to_i : year.to_i
        Date.new(year, month, day) if Date.valid_date?(year, month, day)
      else
        (Current.today.year..Current.today.year + 8).filter_map { Date.new(it, month, day) if Date.valid_date?(it, month, day) }.find { it >= Current.today }
      end
    end

    def month_in(written)
      MONTHS.index { it.start_with?(written) }&.succ || written.to_i
    end
end
