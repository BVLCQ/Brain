# Blockers (G-10). One TaskBlock row says both sides: this task is blocked by that one, and that one unblocks it. A
# task is blocked while any of its blockers is open.
module Task::Blockable
  extend ActiveSupport::Concern

  included do
    has_many :blocker_links, class_name: "TaskBlock", foreign_key: :blocked_id, inverse_of: :blocked, dependent: :destroy
    has_many :blocked_links, class_name: "TaskBlock", foreign_key: :blocker_id, inverse_of: :blocker, dependent: :destroy
    has_many :blocked_by, through: :blocker_links, source: :blocker
    has_many :unblocks, through: :blocked_links, source: :blocked

    scope :blocked, -> { active.where(id: TaskBlock.where(blocker_id: Task.active.select(:id)).select(:blocked_id)) }
  end

  def blocked?
    open? && blocked_by.active.exists?
  end

  def add_blocker(task, prov: nil, source: nil, occurred_on: nil)
    blocker = self.class.find_task(task)
    refuse_to(:blocked, :self_block) if blocker == self

    transaction do
      blocker_links.create!(blocker:)
      track_event :blocked, particulars: { blocked_by: blocker.code }, prov:, source:, occurred_on:
    end
  end

  def remove_blocker(task, prov: nil, source: nil, occurred_on: nil)
    blocker = self.class.find_task(task)
    link = blocker_links.find_by(blocker:) || refuse_to(:unblocked, :not_blocked_by, blocker: blocker.code)

    transaction do
      link.destroy!
      track_event :unblocked, particulars: { blocked_by: blocker.code }, prov:, source:, occurred_on:
    end
  end

  # The system's note on a task one of whose blockers just closed (Brain 2's `action close` cascade).
  def note_unblocked_by(closed)
    if (still = blocked_by.active.order(:code).pluck(:code)).any?
      body = I18n.t("tasks.notes.still_blocked", code: closed.code, blockers: still.join(", "))
    else
      body = I18n.t("tasks.notes.unblocked", code: closed.code)
    end

    Current.set(presence: "system", actor_kind: nil, actor_name: nil, quote: nil) { add_note(body) }
  end
end
