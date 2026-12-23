# One line of what a gate asks the owner to approve: Brain's words, and in them the values somebody else wrote (a title, a
# name, a reason, a link, a path). It is the one place such a line is made, so that he can always tell the two apart
# (ADR-0003, #72). A String given to `say` is somebody else's unless the caller says otherwise (`id`, or another line),
# and it is printed inside “ ” that it cannot end: a quotation mark, a line break, a control, a bidirectional or an
# invisible character, a run of blanks and a pile of accents are written out between [ ], and a long value is cut in the
# middle. What was marked or cut is said after the quotation, in Brain's words, where no value reaches.
#
#   Gate::Line.say("tasks.gates.drop", code: Gate::Line.id(task.code), title: task.title).to_s
#   # => TASK-0901 · “Trocar a luz[U+000A]de casa” (1 caractere marcado entre [ ]) sai do quadro…
#
# `to_s` is what every reader gets: the dialog, Revisão, the JSON, an agent that relays it. `as_json` is what a ticket
# binds, each value whole. `plain` is the same sentence with the values as they are, for the plan's history and events.
Gate::Line = Data.define(:parts, :nested) do
  def self.say(key, **values)
    marks = values.except(:count).keys.index_with { "\u0000#{it}\u0000" }
    text = I18n.t!(key, **marks, **values.slice(:count))

    new(parts: text.split(/\u0000(\w+)\u0000/).flat_map.with_index { |piece, index| index.odd? ? parts_of(values.fetch(piece.to_sym)) : piece })
  end

  # A word Brain gave: a code, a slug, a status, a tool's name. Anything that is not one word is somebody else's.
  def self.id(value)
    self::ID.match?(value) ? new(parts: [ value ]) : theirs(value)
  end

  def self.theirs(value) = new(parts: parts_of(value.to_s))

  # Several, with what Brain puts between them.
  def self.join(items, between = ", ")
    new(parts: items.flat_map { [ between, *parts_of(it) ] }.drop(1))
  end

  # A door's exact payload: somebody's text from its first letter to its last, so it is read as it will go, line by line,
  # in a box of its own; only what nobody sees is written out.
  def self.payload(text)
    text.to_s.split(/\r?\n/).map { new(parts: [ it ]) }
  end

  def self.parts_of(value)
    case value
    when self then value.parts
    when nil then []
    when Array then join(value).parts
    when Numeric then [ value.to_s ]
    when Date then [ value.strftime("%d/%m/%Y") ]
    when String then [ self::Value.new(value.dup.force_encoding(Encoding::UTF_8).scrub("\uFFFD")) ]
    else raise ArgumentError, "a gate's line holds no #{value.class}"
    end
  end

  def initialize(parts:, nested: false)
    super(parts: parts.reject { it == "" }.freeze, nested:)
  end

  # Under the line before it: a batch's item, an extension's own lines.
  def under = with(nested: true)

  def to_s = "#{"  " if nested}#{shown.join}"
  def plain = parts.map { it.is_a?(String) ? it : it.text }.join
  def blank? = plain.blank?
  def as_json(*) = parts.map { it.is_a?(String) ? it : { "value" => it.text } }

  # The pieces as they are read, a value's apart from Brain's words (Gate::Line::Shown), for the page to set them apart.
  def shown
    parts.flat_map { it.is_a?(String) ? self.class::Marks.unseen(it) : [ it.shown, it.told ] }.compact
  end
end

class Gate::Line
  ID = /\A[\p{Latin}0-9](?:[\p{Latin}0-9_.:-]{0,62}[\p{Latin}0-9])?\z/

  # A value's text as it is shown, inside its quotation.
  class Shown < String; end

  # What somebody else wrote.
  Value = Data.define(:text) do
    # The most characters shown of one, and how many of them are its end, which is what a path is known by.
    def self.limit = 500
    def self.ending = 150

    def shown = Shown.new("“#{marked.first}”")

    # What was done to it, in Brain's words.
    def told
      notes = [ (I18n.t("gates.line.cut", shown: self.class.limit, size: text.size) if cut?), (I18n.t("gates.line.marked", count: marked.last) if marked.last.positive?) ].compact
      " (#{notes.join("; ")})" if notes.any?
    end

    private
      def cut? = text.size > self.class.limit

      def marked
        cut? ? Marks.write("#{text.first(self.class.limit - self.class.ending)}[…]#{text.last(self.class.ending)}") : Marks.write(text)
      end
  end

  # The characters that would let a value pass for something else, written out.
  module Marks
    UNSEEN = /(?<unseen>[\t\n\r]|#{Brain::Invisible::HIDDEN})\k<unseen>*/
    # Every mark drawn as a double quotation mark, or two single ones side by side: any of them could seem to end the
    # value's own.
    QUOTE = /(?<quote>["“”„‟″‶〃＂❝❞❠〝〞〟ʺˮ˝״\u{1F676}-\u{1F678}]|['‘’‚‛′‵ʹʻʼ´`＇]{2,})/
    # Blanks enough to push what follows to where a line begins, and accents enough to be drawn over another line.
    BLANKS = /(?<blanks>\p{Zs}{2,})/
    PILE = /(?<pile>(?<=\p{M}{3})\p{M}+)/
    ALL = Regexp.union(UNSEEN, QUOTE, BLANKS, PILE)

    module_function

    # The text with them written out, and how many they were.
    def write(text)
      count = 0
      written = text.gsub(ALL) do |found|
        count += found.size
        match = Regexp.last_match

        if match[:quote] then "[#{found}]"
        elsif match[:blanks] then I18n.t("gates.line.blanks", count: found.size)
        else code_of(found)
        end
      end
      [ written, count ]
    end

    # Brain's own words, or an extension's: only what nobody sees is written out.
    def unseen(words) = words.gsub(UNSEEN) { code_of(it) }

    def code_of(run) = "[#{format("U+%04X", run.ord)}#{" ×#{run.size}" if run.size > 1}]"
  end
end
