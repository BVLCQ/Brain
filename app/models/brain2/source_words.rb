# What Brain 2 read in a source, as the one line Brain 3 keeps of it (`Source#target`, ADR-0019 item 34): the fields of
# `watch.toml` that say it, each whole and with a word of Brain's for what it is. What must not be read (`exclude`) is written
# first when there is no room for all. What does not fit, has no text in it, or says something else is in `left`, by its name,
# for the report. A local folder is never given: Repositórios holds it, and no agent is told it (L-07).
class Brain2::SourceWords
  FIELDS = %w[ channel user query jql cloud mode folder doc exclude ].freeze
  # Not a source's reading, and imported elsewhere: the record a watched document is of is on its link.
  ELSEWHERE = %w[ link ].freeze
  # What may be left out and the agent still reads no more than he wanted. Any other field, one nobody here knows too, may have
  # narrowed what is read.
  HARMLESS = %w[ note path fetch mode ].freeze
  BETWEEN = "; "

  attr_reader :left

  def initialize(fields)
    @fields = fields.to_h.except(*ELSEWHERE).reject { |_, value| value.nil? || value == "" || value == [] }
    @left = @fields.keys - FIELDS
    @said = {}
    [ "exclude", *FIELDS ].uniq.each { say(it) if @fields.key?(it) }
  end

  # Nil when no field says what is read.
  def line = joined(@said).presence

  # The fields left out that may have narrowed what is read: with any, the source comes switched off.
  def narrowing_lost = left - HARMLESS

  private
    def say(field)
      said = @said.merge(field => worded(field))
      said[field] && joined(said).size <= Source::TARGET_LIMIT ? @said = said : @left << field
    end

    def worded(field)
      values = Array.wrap(@fields[field])
      text = AgentText::Cleaning.line(values.join(", ")) if values.all? { it.is_a?(String) || it.is_a?(Numeric) }
      I18n.t(field, scope: "sources.imported", value: text) if text.present?
    end

    def joined(said) = said.values_at(*FIELDS).compact.join(BETWEEN)
end
