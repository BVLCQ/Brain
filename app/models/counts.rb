# The counts Brain 2's `brain status` and `brain_overview` answer (its model.counts): the owner's open tasks by what
# ails them, what others owe him and what he watches, the wins and decisions of the last 30 days, and what waits for
# his word. Keys are Brain 2's, in its order. Messages and feedback drafts do not exist in Brain (J-02, P-07), so those
# two are always zero: a count of zero is a fact, where a missing key would be a guess.
#
#   Counts.new.to_h                # the fourteen
#   Counts.new.slice(:mine_open)   # the ones a page shows, and only their queries
class Counts
  KEYS = %i[ mine_open mine_overdue mine_due_7d mine_blocked waiting_open watching_open wins_30d decisions_30d proposals_open
    questions_open outbox_pending feedback_pending mine_no_due mine_no_effort ].freeze

  DECISION_DAYS = 30
  DUE_SOON_DAYS = 7

  def to_h
    KEYS.to_h { |key| [ key, public_send(key) ] }
  end

  def slice(*keys)
    keys.to_h { |key| [ key, public_send(key) ] }
  end

  # Open, on the owner's list and not put off (Q-35, B): what Tarefas shows under Abertas (Task::Board#hit?), so the number
  # is what it opens. Brain 2's `mine_open` counted the parked ones too; `mine_no_due`,
  # `mine_no_effort` and `mine_blocked` still count them, as it did.
  def mine_open = mine.count { |task| !task.parked? }

  def mine_overdue = mine.count(&:late?)

  def mine_due_7d = mine.count { |task| !task.parked? && task.due_on && (task.due_on - Current.today).to_i.between?(0, DUE_SOON_DAYS) }

  def mine_blocked = mine.count { |task| blocked.include?(task.id) }

  def waiting_open = Task.active.where(list: "waiting").count

  def watching_open = Task.active.where(list: "watching").count

  def wins_30d = Win::Weeks.new.last_30d

  # A decision dated in the future counts too, as in Brain 2: the test is how far back, not how far ahead.
  def decisions_30d = Decision.where(decided_on: (Current.today - DECISION_DAYS)..).count

  def proposals_open = Proposal.pending.count

  def questions_open = Question.where(status: "aberta").count

  def outbox_pending = 0

  def feedback_pending = 0

  def mine_no_due = mine.count { |task| task.due_on.nil? }

  def mine_no_effort = mine.count { |task| task.effort_minutes.to_i.zero? }

  private
    def mine
      @mine ||= Task.active.mine.to_a
    end

    def blocked
      @blocked ||= Task.blocked.where(id: mine.map(&:id)).pluck(:id).to_set
    end
end
