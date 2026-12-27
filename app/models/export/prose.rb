# An export's texts as its reader gets them: with nothing hidden in them (AgentText::Cleaning, #80), and no code of Brain's
# in what they say. A code means nothing without Brain, so it is written in the sources only (spec/06 §4): in a text, the
# code of one of the sources gives way to its title, and any other to words that name no record, since that one may be a
# task he only watches or a guess nobody confirmed. An address (`https://…`) stays whole: changed, it would lead nowhere.
class Export::Prose
  # An address from its `://` to the next space: what stands before it is a scheme, never a code.
  ADDRESS = %r{://\S+}

  class << self
    def cleaned_line(value) = AgentText::Cleaning.line(value)

    # Every code in the form Brain writes today, the loaded extensions' too, as a whole word. Brain 2's old forms (`A-0146`,
    # `G1`, `P3.2`) are left as they are: they read as a paper size or a room as often as a code.
    def codes
      /(?<!\p{Alnum})(?:#{Regexp.union(Codes.widths.keys).source})-[0-9]+(?:\.[0-9]+)?(?!\p{Alnum})/i
    end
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
      text.gsub(told) do |found|
        found.start_with?(":") ? found : titles.fetch(Codes.parse(found)) { I18n.t("exports.document.unnamed") }
      end
    end

    # Read once for a document: a table has thousands of cells.
    def told = @told ||= Regexp.union(ADDRESS, self.class.codes)
end
