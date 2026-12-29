# What was done from one day to another: the wins, the deliverables done, the owner's tasks closed and the decisions, as Conquistas has
# them (Win::Weeks).
class Extension::Snapshot::Span < Extension::Snapshot
  def initialize(days)
    super()
    @days = days
    @subject = days.first.iso8601
  end

  def sections
    [ [ :numbers, list(wins: wins_told.size, deliverables: deliverables.size, closed: closed.size, decisions: decided.size) ],
      [ :wins, wins(wins_told) ],
      [ :deliverables, table(%i[ day deliverable project ], deliverables) { [ it.done_on, named(it), named(it.project) ] } ],
      [ :closed, table(%i[ day task project ], closed) { [ it.closure.closed_on, named(it), it.project && named(it.project) ] } ],
      [ :decisions, decisions(decided) ] ]
  end

  def future? = @days.first > Current.today

  private
    # The newest text of the kind dated in these days, and who wrote it: a person, or an agent by the name it signs with.
    def written(kind)
      narrative = Narrative.latest(kind, on: @days) or return
      event = narrative.events.order(:id).first
      whole = narrative.body.strip
      body = whole.truncate(TEXT, separator: "\n", omission: "")
      { "day" => narrative.written_on.iso8601, "by" => event&.actor_kind, "name" => event&.actor_name, "body" => body, "cut" => (true if body != whole) }.compact
    end

    def wins_told = @wins_told ||= told(Win.where(delivered_on: @days).order(delivered_on: :desc, code: :desc).to_a)
    def deliverables = @deliverables ||= Deliverable.where(state: "feito", done_on: @days).includes(:project).order(:done_on, :code).to_a
    def decided = @decided ||= Decision.where(decided_on: @days).order(decided_on: :desc, code: :desc).to_a

    def closed
      @closed ||= Task.where(status: "fechada", owner: ::Person.where(owner: true)).joins(:closure).where(closures: { closed_on: @days })
        .includes(:closure, :project).order(:code).to_a
    end
end
