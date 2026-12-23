# What the owner said of two tasks that look like one, which a decider's yes never settles against him (D-11, G-08): that
# they are two (`apart?`: an agent alone does not merge them), that they are not (`together?`: it does not judge them
# different again), or something of his that a merge would take away (`left_to_owner`: the agent proposes it
# instead).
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

  # Why only he settles this merge, in words, or nil. What the merge would write is its plan's to say (Task::Merge), and each
  # of its changes answers to his word as the task's own command does.
  def left_to_owner
    dues = [ @leaving, @staying ].filter_map(&:firm_due_on)

    if dues.uniq.many?
      why :dues, leaving: dues.first.strftime("%d/%m/%Y"), staying: dues.last.strftime("%d/%m/%Y")
    elsif (watching = [ @leaving, @staying ].find { it.list == "watching" })
      why :watching, code: watching.code
    elsif @leaving.kept_open_by_owner?
      why :kept_open, code: @leaving.code
    elsif (apart = kept_apart_by_another)
      why :through, one: apart.first.code, other: apart.last.code
    elsif (his = taken_back)
      why :taken_back, code: his.code, event: his.id
    end
  end

  # Whether an agent's title would take the place of one he gave the task that stays.
  def title_his?(title)
    title.present? && title != @staying.title &&
      @staying.owner_events("task_updated", "task_merged").any? { it.particulars.values_at("before", "after").map { |side| side.to_h["title"] }.uniq.many? }
  end

  private
    def why(key, **words) = I18n.t(key, scope: "tasks.duplicates.left_to_owner", **words)

    # The event of his that the merge would take back.
    def taken_back
      plan = @leaving.merge_plan(into: @staying)

      plan.acts.lazy.filter_map { |code, verb, particulars| Task.find_by!(code:).owner_word_against(verb, particulars.as_json) }.first ||
        (@staying.owner_due_changes.last if plan.changes.key?(:due_on) && @staying.owner_due_changes.any?)
    end

    # Two he judged different that would end in one task through this merge, one of them merged into it before.
    def kept_apart_by_another
      merged_into(@leaving).product(merged_into(@staying)).drop(1).find { |one, other| self.class.new(one, other).apart? }
    end

    # The task and every one that ended in it, however many merges back.
    def merged_into(task)
      ended = [ task ]
      while (more = Task.where(duplicate_of: ended).where.not(id: ended).to_a).any?
        ended += more
      end
      ended
    end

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
