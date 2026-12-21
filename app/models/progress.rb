# How far a plan node has come (Brain 2's planning.Plan.progress, K-01): the summed weight of its done deliverables over
# the summed weight of those not cancelled. The percentage is by weight, rounded half to even as Python's round(); the
# fraction is by count. With nothing left to count (no deliverables, or every one cancelled) there is no percentage.
# The model computes it, never the input; a declared percentage (ProgressDeclaration) is shown beside it.
class Progress < Data.define(:done, :total, :weight_done, :weight_total)
  def self.of(deliverables)
    counted = deliverables.reject(&:cancelled?)
    done = counted.select(&:done?)

    new(done: done.size, total: counted.size, weight_done: done.sum(&:weight), weight_total: counted.sum(&:weight))
  end

  def pct
    (100r * weight_done / weight_total).round(half: :even) if weight_total.positive?
  end

  def complete?
    total.positive? && done == total
  end

  # Brain 2's progress dict, for the reads that answer a plan node whole (P4-04): the counts and the percentage.
  def as_json(*)
    { "done" => done, "total" => total, "weight_done" => weight_done, "weight_total" => weight_total, "pct" => pct }
  end

  # Brain 2's format_progress: `67% (1/2), peso 2/3`. The weight shows only when it differs from the count.
  def label
    if pct.nil?
      I18n.t("planning.progress.none")
    elsif weight_done == done && weight_total == total
      I18n.t("planning.progress.label", pct:, done:, total:)
    else
      I18n.t("planning.progress.weighted", pct:, done:, total:, weight_done:, weight_total:)
    end
  end
end
