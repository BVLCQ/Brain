# Decisões (K-03; Brain 2's model.decisions): every decision, the newest first by date and then code. A superseded
# one stays in the log, struck through, naming the decision that replaced it and why. Keys are Brain 2's, and the
# reason.
class Decision::Log
  Row = Data.define(:id, :title, :date, :decided_by, :decided_by_names, :project, :project_title, :goal, :context, :rationale, :status,
    :supersedes, :superseded_by, :supersede_reason, :source, :prov)

  # Every decision, or those of `decisions`.
  def initialize(decisions = Decision.all)
    @decisions = decisions
  end

  def rows
    @decisions.includes(:decided_by, :superseded_by, :supersedes, project: :goal).order(decided_on: :desc, code: :desc).map do |decision|
      Row.new(id: decision.code, title: decision.title, date: decision.decided_on, decided_by: decision.decided_by.map(&:slug),
        decided_by_names: decision.decided_by.map(&:name), project: decision.project&.code, project_title: decision.project&.title,
        goal: decision.project&.goal&.code, context: decision.context, rationale: decision.rationale, status: decision.status,
        supersedes: decision.supersedes.map(&:code).sort, superseded_by: decision.superseded_by&.code,
        supersede_reason: decision.supersede_reason, source: decision.source, prov: decision.prov)
    end
  end
end
