# What the owner said of two tasks that look like one, which a decider's yes never settles against him (D-11, G-08): that
# they are two (`apart?`: an agent alone does not merge them), that they are not (`together?`: it does not judge them
# different again), or something of his that a merge would take away (`left_to_owner`: the agent proposes it instead).
class Task::PairRuling
  def initialize(leaving, staying)
    @leaving, @staying = leaving, staying
  end

  # He judged them different, took their merge back, or rejected it as a proposal.
  def apart?
    judged_different? || unmerged? || merge_rejected?
  end

  def together?
    judgements.select(&:by_owner?).last&.action == "task_not_duplicate_retracted"
  end

  # Why only he settles this merge, in words, or nil.
  def left_to_owner
    dues = [ @leaving, @staying ].filter_map(&:firm_due_on)

    if dues.uniq.many?
      I18n.t("tasks.duplicates.left_to_owner.dues", leaving: dues.first.strftime("%d/%m/%Y"), staying: dues.last.strftime("%d/%m/%Y"))
    elsif @leaving.list == "watching"
      I18n.t("tasks.duplicates.left_to_owner.watching", code: @leaving.code)
    elsif @leaving.owner_events("task_reopened").any?
      I18n.t("tasks.duplicates.left_to_owner.reopened", code: @leaving.code)
    end
  end

  private
    # A judgement that no event explains (an import's) is his.
    def judged_different?
      pair = [ @leaving, @staying ]
      return false unless DuplicatePair.exists?(task: pair, other: pair)

      judgements.empty? || judgements.select(&:by_owner?).last&.action.in?(%w[ task_not_duplicate task_opened ])
    end

    def unmerged?
      either { |task, other| task.owner_events("task_unmerged").any? { it.particulars["from"] == other.code } }
    end

    def merge_rejected?
      Proposal.where(kind: Proposal::DUPLICATE_KINDS, target: [ @leaving, @staying ], into: [ @leaving, @staying ]).any?(&:rejected_by_owner?)
    end

    # What was said of the pair on either task, the oldest first; a task may be opened with its candidates judged.
    def judgements
      @judgements ||= [ [ @leaving, @staying ], [ @staying, @leaving ] ].flat_map { |task, other|
        task.events.where(action: %w[ task_not_duplicate task_not_duplicate_retracted task_opened ]).select do
          it.particulars["other"] == other.code || Array(it.particulars["not_duplicate_of"]).include?(other.code)
        end
      }.sort_by(&:id)
    end

    def either
      yield(@leaving, @staying) || yield(@staying, @leaving)
    end
end
