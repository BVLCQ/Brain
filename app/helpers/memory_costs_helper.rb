# The cost card's numbers (P5-09), in PT-BR: dollars with a comma and tokens with dots, as Brain 2 printed them
# (`US$ 1,25`, `12.500`), and the words of a row's price.
module MemoryCostsHelper
  # A dollar amount to the cent; under a cent, four places, so a cheap month never reads as zero.
  def usd_amount(value)
    precision = value.nonzero? && value < 0.01 ? 4 : 2
    "US$ #{ActiveSupport::NumberHelper.number_to_rounded(value, precision:, separator: ",", delimiter: ".")}"
  end

  # A rate a provider charges by (per million tokens, per call), as its page writes it: cents when it has them, four
  # places when it is finer (0,002 a search).
  def usd_rate(value)
    digits = (value * 100).frac.zero? ? 2 : 4
    "US$ #{ActiveSupport::NumberHelper.number_to_rounded(value, precision: digits, separator: ",", strip_insignificant_zeros: digits == 4)}"
  end

  def token_count(count)
    ActiveSupport::NumberHelper.number_to_delimited(count, delimiter: ".")
  end

  # "em dezembro de 2026 · 12 chamadas", or the month alone when the calls could not be read: zero is a reading too,
  # and a server that did not answer has none to show.
  def cost_this_month_label(meter)
    return t("settings.memory.cost.in_month", month: meter.month_label) unless meter.total

    t("settings.memory.cost.this_month", month: meter.month_label, calls: t("settings.memory.cost.calls", count: meter.calls))
  end

  # The month's figure, or a dash where nothing could be read: never a number in place of one.
  def cost_total_label(meter)
    meter.total ? usd_amount(meter.total) : t("settings.memory.cost.unread")
  end

  # What a row was priced at and where that price was read, or why it was not estimated.
  def cost_price_line(row)
    price = row.price

    if price.nil?
      t("settings.memory.cost.price_unknown")
    elsif price.local?
      t("settings.memory.cost.price_local")
    elsif price.request
      t("settings.memory.cost.price_request", request: usd_rate(price.request), date: price.measured_on.strftime("%d/%m/%Y"))
    else
      t("settings.memory.cost.price_tokens", input: usd_rate(price.input || 0), output: usd_rate(price.output || 0),
        date: price.measured_on.strftime("%d/%m/%Y"))
    end
  end

  # The page the price was read on, when there is one.
  def cost_price_link(row)
    if (source = row.price&.source)
      link_to t("settings.memory.cost.price_page"), source, class: "link", target: "_blank", rel: "noopener"
    end
  end
end
