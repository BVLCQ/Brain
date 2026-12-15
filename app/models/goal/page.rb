# A goal's page (K-01; Brain 2's model.build, per goal): its progress beside what the owner declared, its health with
# the project it comes from, its projects, the last day anything moved in them, and the history of its plan: the
# changes to the goal and to its projects, oldest first. Keys are Brain 2's (`to_h`), with `plan_history` added.
class Goal::Page
  Change = Data.define(:node_code, :date, :kind, :diff, :reason, :evidence, :approval)

  attr_reader :goal

  def initialize(goal)
    @goal = Goal.find_node(goal)
  end

  def projects
    @projects ||= PlanningTree.new(goal:).goals.sole.projects
  end

  def health
    Health.worst(projects.map { [ it.id, it.health ] }) || Health.new(level: "em-dia", reason: "")
  end

  def last_activity
    projects.filter_map(&:last_activity).max
  end

  def plan_history
    PlanChange.where(node_code: [ goal.code, *goal.projects.map(&:code) ]).chronologically.map do |change|
      Change.new(node_code: change.node_code, date: change.changed_on, kind: change.kind, diff: change.diff, reason: change.reason,
        evidence: change.evidence, approval: change.approval)
    end
  end

  delegate :progress, to: :goal

  def declared
    PlanningTree.declared(goal)
  end

  def to_h
    health = self.health

    { id: goal.code, title: goal.title, status: goal.status, horizon: goal.horizon_on, why: goal.why, progress:, declared:, projects:,
      health: health.level, health_label: health.label, health_from: health.from, health_reason: health.reason, last_activity:, plan_history: }
  end
end
