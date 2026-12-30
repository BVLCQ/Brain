module Brain
  # The one rule for a text that is one line (a title, a summary): none of the characters some reader ends a line at, be it
  # a document, a terminal or another program: \n, \r, \v, \f, U+0085, U+2028 and U+2029. An extension asks it by
  # `Brain::Extensions.one_line?`.
  module OneLine
    BREAK = /[\n\r\v\f\u0085\u2028\u2029]/

    # Whether there is something written, on one line.
    def self.of?(text) = text.present? && !text.match?(BREAK)
  end
end
