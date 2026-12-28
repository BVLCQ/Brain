# A pair of tasks judged different (G-08): `task` is not a duplicate of `other`, for the reason given, if one was (Q-38;
# an empty text when none), and the pair leaves the scan. A pair without a row, and without a duplicate
# proposal, is not judged yet: `unjudged` scores those
# among the open tasks on demand, for the review queue.
class DuplicatePair < ApplicationRecord
  belongs_to :task
  belongs_to :other, class_name: "Task"

  # What the scan found, on the unsaved pairs `unjudged` returns.
  attr_accessor :score, :why

  validates :other_id, uniqueness: { scope: :task_id }
  validate :not_itself

  class << self
    # Brain 2's dupes.pairs: open tasks alike from the threshold on, not judged either way round, best first.
    def unjudged(threshold: Task::Similarity::CANDIDATE)
      index = Task::Similarity.new(Task.pluck(:title))
      judged = judged_pairs
      profiles = Task.active.includes(:people, :project, :deliverable).order(:code).to_h { [ it, it.similarity_profile ] }

      tasks = profiles.invert
      index.pairs(profiles.values, threshold:).filter_map { |profile, other_profile|
        task, other = tasks.fetch(profile), tasks.fetch(other_profile)
        unless judged.include?(Set[task.id, other.id])
          score, why = index.score(profile, other_profile)
          new(task:, other:, score:, why:) if score >= threshold
        end
      }.sort_by { [ -it.score, it.task.code, it.other.code ] }
    end

    # The pairs judged, either way round: those judged different, and, as Brain 2's dupes.judged counts them, those a
    # duplicate proposal of any status already put to the owner.
    def judged_pairs
      pluck(:task_id, :other_id).to_set { Set[*it] } | Proposal.duplicate_pairs
    end
  end

  # The pair as Revisão decides it: the newer task (the higher number) leaves, or is judged against the older one, which
  # stays.
  def leaving_and_staying
    [ task, other ].sort_by { Codes.split(it.code).last }.reverse
  end

  # The note the judgement leaves on the task, by which taking it back finds it.
  def note
    if reason.present?
      I18n.t("tasks.notes.not_duplicate_because", code: other.code, reason:)
    else
      I18n.t("tasks.notes.not_duplicate", code: other.code)
    end
  end

  # What Unir writes (Task::Merge), as the owner's act.
  def merge_plan
    leaving, staying = leaving_and_staying
    leaving.merge_plan(into: staying, by_owner: true)
  end

  # The unjudged pair as a Revisão item (E-09): merged or kept apart one by one, never in a batch.
  def review_item
    ReviewQueue::Item.new(kind: "dupe", code: "DUPE:#{task.code}:#{other.code}",
      title: Gate::Line.say("duplicate_pairs.review.title", task: Gate::Line.id(task.code), task_title: task.title, other: Gate::Line.id(other.code),
        other_title: other.title, score: Gate::Line.id(format("%.2f", score.to_f))),
      why: why_line, effect: nil, prov: nil, source: nil, occurred_on: nil, batch_acceptable: false,
      door: false, record: self)
  end

  private
    # Why they look the same: Brain's words, and the link they share, which is somebody else's.
    def why_line
      if task.link.present? && task.link == other.link
        Gate::Line.say("tasks.duplicates.why.same_link", link: task.link)
      elsif why.present?
        Gate::Line.ours(Array(why).join("; "))
      end
    end

    def not_itself
      errors.add(:other, :itself) if task_id && task_id == other_id
    end
end
