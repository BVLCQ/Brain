# A stored text made safe to hand over (issue #80): the one place that decides what is left of it. What Brain stores and
# shows on the owner's pages stays as it was written; this is for the text Brain puts where a reader takes its shape for
# Brain's own words, first of all a prompt an agent reads.
#
# It works on what a reader sees, in this order, because each step can put back what the one after it looks for: the
# hidden characters go first (Brain::Invisible), then every space and line break is folded into one space, and only then
# the tags and Brain's own marks leave, again and again until nothing changes, as one inside another is whole once the
# inner one is gone.
#
# - `text` keeps the line breaks; `line` is the same on one line, for a title or a sentence among Brain's words;
# - `framed` is `line` with no tag and no mark of Brain's: for a prompt;
# - `whole` is `framed` for whoever decides or answers by the text: nil when anything but spacing was taken out of it.
#
# Taking words out is safe for the frame and not for a judgement: "Comprar <farinha>" and "Comprar <sal>" are both framed
# as "Comprar". So a text that lost words never goes on as if it were whole: `whole` refuses it, and the recall hook says
# that a part is missing (`same_words?`).
#
# The tags and the marks are looked for in a folded copy (compatibility forms, accents, case, and the look-alike letters
# of other alphabets) and taken out of the text itself, so everything else keeps the characters it was written with.
#
# Who reads a prompt is a model, not an HTML parser: `<system <>`, `<system$>` and `‹system ＜›` are no tags to a parser,
# and are to a model. So a bracket that is still glued to a word once the tags are gone is set apart from it (`< system$>`),
# which takes no word out.
module AgentText::Cleaning
  # How many times one may be nested in another before the text is taken for what it is, and dropped whole.
  PASSES = 8

  # Brain's marks, by the keys of their words: written in any spacing, punctuation, case or look-alike, they never stay.
  MARKS = %w[ memory.hook.open memory.hook.close ].freeze

  # A tag: HTML, XML, a model's own control token (`<|im_start|>`), or one a document invented. A name may have a space
  # before it or a sign (`/`, `!`, `?`, `|`), and what follows it may be of any length; `<https://…>` and `<voce@example.com>` are
  # not. After a space, only a name alone or one with a quoted value is: `farinha < 3 kg e sal > 2 kg` is a sentence.
  TAG_NAME = '\p{Alpha}[\p{Alnum}:_.|-]*+'
  TAG = /<(?:\s*+[\/|!?-]+\s*+#{TAG_NAME}(?:\s[^<>]*+)?|#{TAG_NAME}(?:\s[^<>]*+)?|\s++#{TAG_NAME}(?:(?=[^<>]*+>)\s[^<>]*=\s*["'][^<>]*)?\s*)\/?>/
  # An address between brackets, as a letter's head has it, and a bracket glued to a word that is no address: a tag left open, or
  # closed in a way no parser takes.
  ADDRESS = /https?:\/\/[^\s<>]+>|(?:mailto:)?[\p{Alnum}._%+-]+@[\p{Alnum}-]+(?:\.[\p{Alnum}-]+)+>/
  OPENING = /<(?=[^\s<>\p{Alpha}]*+\p{Alpha})(?!#{ADDRESS})/

  # The letters other alphabets draw like the marks' own, and the brackets drawn like a tag's (Unicode's confusables, the
  # ones that fold to nothing by themselves).
  LOOKALIKES = {
    "a" => "аαɑᴀ", "b" => "вьβʙ", "c" => "сϲᴄ", "d" => "ԁɗᴅ", "e" => "еεҽᴇ", "f" => "ғƒꜰ", "i" => "іιıɪ", "l" => "ӏʟ",
    "m" => "мμᴍ", "n" => "пηνոɴ", "o" => "оοσօᴏ", "r" => "гʀᴦ", "t" => "тτᴛ", "x" => "хχ", "<" => "⟨〈❬❮❰⦑⧼‹˂ᐸᚲ\u{1D236}", ">" => "⟩〉❭❯❱⦒⧽›˃ᐳ\u{16F3F}\u{1D237}"
  }.flat_map { |plain, others| others.chars.map { [ it, plain ] } }.to_h.freeze

  # Spaces to a reader: Unicode's, U+0085, U+2028 and U+2029 among them.
  SPACES = /[[:space:]]+/

  PATTERNS = Concurrent::Map.new
  private_constant :PATTERNS

  class << self
    # What a reader sees of the text, its lines kept: every kind of line break is one, and nothing hidden is left.
    def text(value)
      utf8(value).gsub(AgentText::ESCAPES, "").gsub(AgentText::LINE_BREAKS, "\n")
        .gsub("\u2029", "\n\n").gsub(Brain::Invisible::HIDDEN, "")
    end

    # The same on one line.
    def line(value)
      text(value).gsub(SPACES, " ").strip
    end

    # The same with nothing that poses as structure in a prompt: no tag, no mark of Brain's. Nothing at all is left of a
    # text that nests them past PASSES.
    def framed(value)
      text = line(value)

      PASSES.times do
        # As it is written first, with the accents after it: a bracket's look-alike inside a tag ends it in the folded copy alone.
        cleaned = without(text.gsub(/#{TAG}[\p{M}\u200C\u200D]*+/, " "), structure_pattern)
        return set_apart(text) if cleaned == text
        text = line(cleaned)
      end

      ""
    end

    # The framed text when it says all that `value` says, or nil: a tag, a mark or a hidden character left it, or there is
    # nothing to read in it.
    def whole(value)
      framed = framed(value)
      framed if framed.present? && same_words?(framed, value)
    end

    # Whether two texts are the same but for their spacing.
    def same_words?(text, other)
      utf8(text).gsub(SPACES, "") == utf8(other).gsub(SPACES, "")
    end

    private
      def utf8(value)
        value.to_s.dup.force_encoding(Encoding::UTF_8).scrub
      end

      # A tag, or the words of a mark with whatever is not a letter between them, the brackets beside them and the seal
      # inside those brackets (Memory::Hook). Built once for each locale, whose words the marks are.
      def structure_pattern
        PATTERNS.compute_if_absent(I18n.locale) do
          words = MARKS.map { |key| folded(I18n.t(key, seal: "")).first.scan(/\p{Alnum}/).join('[^\p{Alnum}]*+') }
          /#{TAG}|\p{Ps}{0,2}\s?(?:#{words.join("|")})(?:[^\p{Alnum}\p{Pe}]{0,3}\h{4,64}(?=\s?\p{Pe}))?\s?\p{Pe}{0,2}/
        end
      end

      # The text with a space where its folded copy matches the pattern.
      def without(text, pattern)
        copy, origins = folded(text)
        kept, from = +"", 0

        copy.to_enum(:scan, pattern).each do
          match = Regexp.last_match
          kept << text[from...[ origins[match.begin(0)], from ].max] << " "
          # Up to the next character that folds to something, so an accent does not outlive its letter.
          from = [ origins[match.end(0) - 1] + 1, origins.fetch(match.end(0), text.length) ].max
        end

        from.zero? ? text : (kept << text[from..]).squeeze(" ").strip
      end

      # The text with a space after each bracket, however it is drawn, that is glued to a word.
      def set_apart(text)
        copy, origins = folded(text)
        kept, from = +"", 0

        copy.to_enum(:scan, OPENING).each do
          word = origins[Regexp.last_match.end(0)]
          kept << text[from...word] << " "
          from = word
        end

        kept << text[from..]
      end

      # The text's folded copy, and for each of its characters the place in the text it comes from. Marks and joiners fold
      # to nothing, and so does the space an accent alone is drawn on: the ones the text keeps cannot shield a tag.
      def folded(text)
        copy, origins = +"", []

        text.each_char.with_index do |char, index|
          plain = char.ascii_only? ? char.downcase : char.unicode_normalize(:nfkd).downcase.gsub(/[\p{M}\u200C\u200D ]/, "").gsub(/./) { LOOKALIKES.fetch(it, it) }
          copy << plain
          plain.length.times { origins << index }
        end

        [ copy, origins ]
      end
  end
end
