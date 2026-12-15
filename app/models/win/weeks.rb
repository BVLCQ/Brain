# Conquistas by week (K-03; Brain 2's model._wins): the last eight ISO weeks, the newest first, each labelled
# `semana 48 · 23/11–29/11` with its wins, the deliverables done, the owner's closed tasks and the decisions made in it;
# and the counts of the last 30 days. Keys are Brain 2's.
class Win::Weeks
  WEEKS = 8
  RECENT_DAYS = 30

  Week = Data.define(:key, :label, :deliveries, :deliverables, :closed, :decisions)

  def weeks
    week_starts.map do |monday|
      Week.new(key: key_of(monday), label: label_of(monday), deliveries: codes_in(monday, wins, :delivered_on),
        deliverables: codes_in(monday, deliverables_done, :done_on), closed: codes_in(monday, closed_tasks) { it.closure.closed_on },
        decisions: codes_in(monday, decisions, :decided_on))
    end
  end

  # Wins and deliverables done since 30 days ago.
  def last_30d
    wins.count { it.delivered_on >= since } + deliverables_done.count { it.done_on >= since }
  end

  def closed_30d
    closed_tasks.count { it.closure.closed_on >= since }
  end

  def to_h
    { weeks:, last_30d:, closed_30d: }
  end

  private
    def week_starts
      today = Current.today
      (0...WEEKS).map { today.beginning_of_week - it.weeks }
    end

    def key_of(monday)
      format("%d-W%02d", monday.cwyear, monday.cweek)
    end

    def label_of(monday)
      I18n.t("wins.weeks.label", week: monday.cweek, from: monday.strftime("%d/%m"), to: monday.end_of_week.strftime("%d/%m"))
    end

    def codes_in(monday, records, attribute = nil, &date)
      records.select { (date ? date.(it) : it.public_send(attribute)).between?(monday, monday.end_of_week) }.map(&:code)
    end

    def since
      Current.today - RECENT_DAYS
    end

    def oldest
      Current.today.beginning_of_week - (WEEKS - 1).weeks
    end

    def wins
      @wins ||= Win.where(delivered_on: [ oldest, since ].min..).order(delivered_on: :desc, code: :desc).to_a
    end

    def deliverables_done
      @deliverables_done ||= Deliverable.where(state: "feito", done_on: [ oldest, since ].min..).order(:done_on, :code).to_a
    end

    # The owner's tasks he closed (Brain 2's `mine` and `fechada`).
    def closed_tasks
      @closed_tasks ||= Task.where(status: "fechada", owner: Person.owner).closed_since([ oldest, since ].min).includes(:closure).order(:code).to_a
    end

    def decisions
      @decisions ||= Decision.where(decided_on: oldest..).order(decided_on: :desc, code: :desc).to_a
    end
end
