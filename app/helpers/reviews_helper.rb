# Revisão's words and paths (E-09, spec/04 §5), shared with Início's Precisa de você: an item's kind and age in words,
# where it opens, and the queue filtered by kind.
module ReviewsHelper
  def review_kind(item)
    item.label || t(item.kind, scope: "reviews.kinds")
  end

  # A filter chip's name: the Core's kinds in their plural, an extension's by its label, capitalised like them.
  def review_filter_name(kind)
    if ReviewQueue::KINDS.include?(kind)
      t(kind, scope: "reviews.index.filter_names")
    else
      t(Brain::Extensions.registry.entries(:review_item_kind).find { it.key == kind }.attributes[:label]).upcase_first
    end
  end

  # The kind chip's colour, as the owner's pick A of `revisao` draws it: a door in info, a question in warning, the
  # rest plain (ghost: pick A's soft neutral fails AA contrast in both themes).
  def review_kind_badge(item)
    if item.door
      "badge-info"
    elsif item.kind == "ask"
      "badge-warning"
    else
      "badge-ghost"
    end
  end

  # The days an item has waited in the queue.
  def review_age(days)
    if days
      days.zero? ? t("reviews.item.age_today") : t("reviews.item.age", count: days)
    end
  end

  # Where an item opens: its own page, or Revisão with it open (a duplicate pair has no page of its own).
  def review_item_path(item, filter: nil)
    Nav.record_path(item.code) || reviews_path(tipo: filter, item: item.code)
  end

  # The queue with one item open, under the filter the owner chose.
  def review_open_path(item, filter:)
    reviews_path(tipo: filter, item: item.code)
  end

  # The queue filtered by a kind, or the whole queue; `filters` has the extensions' kinds too (ReviewQueue#filters).
  def review_filter_path(kind, filters = ReviewQueue::FILTERS)
    reviews_path(tipo: kind && filters.fetch(kind))
  end

  # The `confirm` gate inline (spec/04 §4–5): the open item shows what its control does, so the control carries the
  # gate's one-time ticket for exactly that call, its payload and its address, and acts at once. A control whose call
  # the page cannot know (a field the owner fills, a row's one-line action) carries none, and opens the gate's dialog.
  def inline_gate_ticket(controller, path, payload = {})
    Gate.new(controller.command_declarations.fetch("create"), payload: payload.stringify_keys, destination: "POST #{path}").ticket
  end

  # What accepting the open item writes, for its control to show and its ticket to bind as one value: a pair's
  # merge, a proposal's acceptance. Nil when the model would refuse it: the control then carries no ticket, and pressing
  # it says why.
  def review_plan(item)
    if item.kind == "dupe"
      leaving, staying = review_merge(item.record)
      leaving.merge_plan(into: staying)
    else
      item.record.acceptance_plan
    end
  rescue Brain::Error::Validation
    nil
  end

  # The gate's own words for a plan's lines, so the open item and the dialog read the same.
  def review_plan_lines(lines)
    lines.map { Gate::Dialog.shown(it) }
  end

  # A duplicate pair as Revisão decides it: the newer task (the higher number) leaves, or is judged against the older
  # one, which stays.
  def review_merge(pair)
    [ pair.task, pair.other ].sort_by { Codes.split(it.code).last }.reverse
  end

  def reviews_purpose(total)
    total.positive? ? t("reviews.index.purpose", count: total) : t("reviews.index.purpose_empty")
  end
end
