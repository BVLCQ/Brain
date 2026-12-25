# An export's texts as its reader gets them: with nothing hidden in them (AgentText::Cleaning, #80), and with no code. A
# code means nothing without Brain, so it is written in the sources only (spec/06 §4): in a text, the code of one of the
# sources gives way to its title, and any other to words that name no record, since that one may be a task he only
# watches or a guess nobody confirmed.
class Export::Prose
  class << self
    def cleaned_line(value) = AgentText::Cleaning.line(value)
  end

  def initialize(sources)
    @titles = sources.to_h { [ it.code, without_codes(self.class.cleaned_line(it.title), {}) ] }
  end

  # Several lines, kept as they were broken.
  def text(value)
    without_codes(AgentText::Cleaning.text(value).strip, @titles)
  end

  def line(value)
    without_codes(self.class.cleaned_line(value), @titles)
  end

  private
    def without_codes(text, titles)
      text.gsub(codes) { titles.fetch(Codes.parse(it)) { I18n.t("exports.document.unnamed") } }
    end

    # Every code Brain writes, the loaded extensions' too, as a whole word.
    def codes
      @codes ||= /(?<!\p{Alnum})(?:#{Regexp.union(Codes.widths.keys).source})-[0-9]+(?:\.[0-9]+)?(?!\p{Alnum})/i
    end
end
