# A pair of tasks judged different (G-08): `task` is not a duplicate of `other`, for the reason given, and the pair
# leaves the scan. A pair without a row is not judged yet: `unjudged` scores those among the open tasks on demand,
# for the review queue.
class DuplicatePair < ApplicationRecord
  belongs_to :task
  belongs_to :other, class_name: "Task"

  # What the scan found, on the unsaved pairs `unjudged` returns.
  attr_accessor :score, :why

  validates :reason, presence: true
  validates :other_id, uniqueness: { scope: :task_id }
  validate :not_itself

  class << self
    # Brain 2's dupes.pairs: open tasks alike from the threshold on, not judged either way round, best first.
    def unjudged(threshold: Task::Similarity::CANDIDATE)
      index = Task::Similarity.new(Task.pluck(:title))
      judged = judged_pairs
      profiles = Task.active.includes(:people).order(:code).to_h { [ it, it.similarity_profile ] }

      profiles.keys.combination(2).filter_map { |task, other|
        unless judged.include?(Set[task.id, other.id])
          score, why = index.score(profiles[task], profiles[other])
          new(task:, other:, score:, why:) if score >= threshold
        end
      }.sort_by { [ -it.score, it.task.code, it.other.code ] }
    end

    # The pairs judged different, either way round. Brain 2 also counts its duplicate proposals of any status as
    # judged: P1-11 adds them here.
    def judged_pairs
      pluck(:task_id, :other_id).to_set { Set[*it] }
    end
  end

  private
    def not_itself
      errors.add(:other, :itself) if task_id && task_id == other_id
    end
end
