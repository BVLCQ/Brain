# The canonical form names are compared in (Brain 2's util.fold): compatibility-decomposed, without accents,
# lowercase, with every run of whitespace (U+0085, U+2028 and U+2029 included) collapsed to one space. A byte that is no UTF-8 is U+FFFD.
module Folding
  extend self

  def fold(text)
    text.to_s.scrub.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").gsub(/[[:space:]]+/, " ").strip.downcase
  end

  # The same words, whatever their case, accents, spaces and punctuation: how Brain tells that an agent says again what the
  # owner turned down (D-11). A symbol is a word of its own (R$ is not US$, > is not <), and so is the minus of a number (-5
  # is not 5).
  def same_words?(one, other)
    words(one) == words(other)
  end

  def words(text)
    fold(text.to_s.scrub.gsub(/\p{Cf}/, "")).gsub(/(?<![\p{L}\p{N}])[-–](?=\d)/, "−").gsub(/(?:[^\p{L}\p{N}\p{S}]|[`^~|])+/, " ").strip
  end
end
