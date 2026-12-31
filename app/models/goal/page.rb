# A goal's page (K-01; Brain 2's model.build, per goal): its progress beside what the owner declared, its health with
# the project it comes from, its projects, the last day anything moved in them, and the history of its plan: the
# changes to the goal and to its projects, oldest first. Keys are Brain 2's (`to_h`), with `plan_history` added.
class Goal::Page
  Change = Data.define(:node_code, :date, :kind, :diff, :reason, :evidence, :approval)

  attr_reader :goal

  def initialize(goal)
    @goal = Goal.find_node(goal)
  end

  # From the tree, which reads every project's deliverables at once.
  delegate :projects, :progress, to: :node

  def health
    Health.worst(projects.map { [ it.id, it.health ] }) || Health.new(level: "em-dia", reason: "")
  end

  def last_activity
    projects.filter_map(&:last_activity).max
  end

  # The changes to the goal, to every project it has had (a removed one's too, which its events name) and to their
  # deliverables added behind the gate, oldest first.
  def plan_history
    codes = [ goal.code, *project_codes ]
    changes = codes.drop(1).reduce(PlanChange.where(node_code: codes)) { |scope, code| scope.or(PlanChange.where("node_code LIKE ?", "#{code}.%")) }

    changes.chronologically.map do |change|
      Change.new(node_code: change.node_code, date: change.changed_on, kind: change.kind, diff: change.diff, reason: change.reason,
        evidence: change.evidence, approval: change.approval)
    end
  end

  # The decisions made in its projects, the newest first, superseded ones included.
  def decisions
    @decisions ||= Decision.where(project: goal.projects).includes(:project, :superseded_by).order(decided_on: :desc, code: :desc).to_a
  end

  # The wins in its projects (on a project, one of its deliverables or one of its tasks), the newest first.
  def wins
    @wins ||= begin
      projects = goal.projects.to_a
      Win.where(ref: projects).or(Win.where(ref_type: "Deliverable", ref_id: Deliverable.where(project: projects).select(:id)))
        .or(Win.where(ref_type: "Task", ref_id: Task.where(project: projects).select(:id))).order(delivered_on: :desc, code: :desc).to_a
    end
  end

  # Each deliverable's own documents, one row per document, from one look at the goal's (L-05).
  def files_by_deliverable
    @files_by_deliverable ||= LinkedFiles.new(goal.code).files.select(&:deliverable).group_by(&:deliverable)
  end

  def declared
    PlanningTree.declared(goal)
  end

  def to_h
    health = self.health

    { id: goal.code, title: goal.title, status: goal.status, horizon: goal.horizon_on, why: goal.why, progress:, declared:, projects:,
      health: health.level, health_label: health.label, health_from: health.from, health_reason: health.reason, last_activity:, plan_history: }
  end

  private
    def node
      @node ||= PlanningTree.new(goal:).goals.sole
    end

    # The projects it has now, and those it had: each project's addition and removal name the goal it was under.
    def project_codes
      named = Event.where(action: %w[ project_added project_removed ])
        .where("json_extract(particulars, '$.after.goal') = :goal OR json_extract(particulars, '$.before.goal') = :goal", goal: goal.code)

      (goal.projects.map(&:code) + named.distinct.pluck(:code).compact).uniq
    end
end
