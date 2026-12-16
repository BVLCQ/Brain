module Opportunities
  # How the portfolio's numbers read on its screens: hours as Brazilians write them ("4,5"), without a trailing zero.
  module Format
    extend self

    def hours(value)
      ActiveSupport::NumberHelper.number_to_rounded(value.to_f, precision: 1, strip_insignificant_zeros: true, separator: ",", delimiter: ".")
    end
  end
end
