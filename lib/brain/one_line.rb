module Brain
  # The one rule for a text that is one line (a title, a summary): none of the characters some reader ends a line at, be it
  # a document, a terminal or another program: \n, \r, \v, \f, U+0085, U+2028 and U+2029. An extension asks it by
  # `Brain::Extensions.one_line?`.
  module OneLine
    BREAK = /[\n\r\v\f\u0085\u2028\u2029]/

    # Whether there is something written, on one line.
    def self.of?(text) = written?(text) && !text.match?(BREAK)

    # Whether a reader sees anything: spaces and the characters that only shape a text (a zero width space, a direction mark) are nothing.
    def self.written?(text) = text.to_s.match?(/[^[:space:]\p{Cf}]/)
  end
end
