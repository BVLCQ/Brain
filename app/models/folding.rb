# The canonical form names are compared in (Brain 2's util.fold): compatibility-decomposed, without accents,
# lowercase, with every run of whitespace (U+0085, U+2028 and U+2029 included) collapsed to one space.
module Folding
  extend self

  def fold(text)
    text.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").gsub(/[[:space:]]+/, " ").strip.downcase
  end
end
