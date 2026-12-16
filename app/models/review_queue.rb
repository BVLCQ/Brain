# Everything waiting for the owner, in one queue with one item anatomy (E-09, spec/04 §5): Brain 2's review.queue, a
# query over every source and no record of its own. Open proposals, open questions and the duplicate pairs nobody
# judged come in that order; export requests, feedback drafts and focus plans join as their models land (P2, and the
# `focus` extension through its review item kind). Its top items are Início's "Precisa de você".
class ReviewQueue
  # Brain 2's queue kinds, the ones Brain 3 has so far.
  KINDS = %w[ proposal ask dupe ].freeze

  # The anatomy every item shares: kind and code, title, why it is here, the effect if accepted, the provenance and
  # the source, when, and whether it may go in a batch (proposals only, D-08) or is a door (approved alone).
  Item = Data.define(:kind, :code, :title, :why, :effect, :prov, :source, :occurred_on, :batch_acceptable, :door, :record) do
    # The gate the owner's decision goes through (spec/04 §5): a door's exact payload, a plan change's structural gate,
    # a question's answer, a duplicate pair's merge or keep, and a plain confirmation for the other proposals.
    def gate
      case kind
      when "ask" then "answer"
      when "dupe" then "merge"
      else
        if door
          "exact_payload"
        elsif record.kind == "mudar-plano"
          "structural"
        else
          "confirm"
        end
      end
    end
  end

  attr_reader :kind

  # `kind` filters the items; the counts stay the whole queue's, for the badges.
  def initialize(kind: nil)
    if kind && KINDS.exclude?(kind.to_s)
      raise Brain::Error::Validation.new(I18n.t("review_queue.kind_invalid", value: kind, kinds: KINDS.join(", ")), field: "kind")
    end

    @kind = kind&.to_s
  end

  def items
    kind ? all_items.select { it.kind == kind } : all_items
  end

  def top(limit = 5)
    items.first(limit)
  end

  def counts
    KINDS.index_with { |kind| all_items.count { it.kind == kind } }
  end

  def total
    all_items.size
  end

  def batch_acceptable
    all_items.count(&:batch_acceptable)
  end

  def doors
    all_items.count(&:door)
  end

  def empty?
    all_items.empty?
  end

  private
    def all_items
      @all_items ||= [
        *Proposal.pending.includes(:target, :into).order(:code).map(&:review_item),
        *Question.pending.order(:code).map(&:review_item),
        *DuplicatePair.unjudged.map(&:review_item)
      ]
    end
end
