# The slips of one letter in the words that ask, put right before the question is read (issue #368): "atrazado", "qeu", "pendencas".
# Only towards those words, never from a word that is one already or that Brain's titles have, nor from one written as a name.
#
# In the thing itself only two slips are, which make no other Portuguese word (issue #421): a consonant doubled where the language never
# doubles it ("contratto") and "ge" for "gue" ("alugel"), when a title has the word so written. "Contato" is a word, and no slip of "contrato".
module Memory::Question::Spelling
  extend self

  # These words have real neighbours, which stay what they are.
  SHORT = %w[ vence vencem vencer venceu venceram vencendo vencido vencida vencidos vencidas prazo prazos ].freeze
  REAL = %w[ vende vendem vender vendeu venderam vendendo vendido vendida vendidos vendidas prato pratos prado prados semanal quinzenal ].to_set.freeze
  # From this length on, a word of state has no neighbour to be taken for.
  LONG = 7
  THING = 6
  DOUBLED = /([b-df-hj-np-qtv-z])\1|(?<![aeiou])([rs])\2|([rs])\3(?![aeiou])/

  def right(text, held:)
    shouted = !text.match?(/\p{Ll}/)
    text.gsub(Memory::Question::Words::TOKEN) do |word|
      next word if $~.begin(0).positive? && !shouted && word.match?(/\A\p{Lu}/)

      folded = Folding.fold(word)
      meant = meant_by(folded) || thing_meant_by(folded, held:)
      meant && !held.include?(word) ? (shouted ? meant.upcase : meant) : word
    end
  end

  # One letter too many, too few, another, or two in each other's place.
  def one_slip?(one, other)
    return false if one == other || (one.size - other.size).abs > 1

    from = one.each_char.zip(other.each_char).take_while { |a, b| a == b }.size
    rest, others = one[from..], other[from..]
    rest[1..] == others[1..] || rest[1..] == others || rest == others[1..] || (rest.size > 1 && rest[0, 2].reverse == others[0, 2] && rest[2..] == others[2..])
  end

  private
    def meant_by(word)
      return if word.size < 3 || word.match?(/[^a-z]/) || asking.include?(word) || REAL.include?(word) || Memory::Question::Subject::WEAK.include?(word)

      (by_sound[sound(word)] if word.size > 3) || (by_letters[word.chars.sort].to_a.find { it[0] == word[0] && one_slip?(word, it) } unless verb?(word)) ||
        (SHORT.find { it[0] == word[0] && one_slip?(word, it) } if word.size > 3) || (long.find { it[0] == word[0] && one_slip?(word, it) } if word.size >= LONG - 1)
    end

    def thing_meant_by(word, held:)
      return if word.size < THING || word.match?(/[^a-z]/) || asking.include?(word)

      single = word.gsub(DOUBLED, '\1\2\3')
      meant = [ single, single.gsub(/g(?=[ei])/, "gu") ].find { it != word && held.include?(it) }
      meant unless meant && held.past?(word)
    end

    # "Contar" is no "contra".
    def verb?(word) = word.size > 4 && word.match?(/[aei]r\z/)
    def asking = Memory::Question::Subject::GENERIC
    # "atrazado" and "vense" are written as they sound.
    def sound(word) = word.gsub(/ss|[cçz](?=[aeiou])|[sz]\z/, "s").squeeze
    def by_sound = @by_sound ||= asking.select { it.size > 3 }.index_by { sound(it) }
    def by_letters = @by_letters ||= asking.select { it.size > 2 }.group_by { it.chars.sort }
    def long = @long ||= asking.select { it.size >= LONG }
end
