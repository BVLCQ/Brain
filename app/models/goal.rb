# A goal (`GOAL-1`, no padding): what the owner wants, by when (the horizon) and why, with the folder its export goes
# to (C-09). Its progress counts the deliverables of all its projects, and its health is its worst project's (K-01).
# Adding, revising, closing (`finalizado`) and removing one are structural: behind the gate (PlanNode).
class Goal < ApplicationRecord
  include Codeable, Eventable, Refusable
  include PlanNode, Exportable

  self.code_prefix = "GOAL"

  EDITABLE = %i[ title status horizon why ].freeze

  has_many :projects, dependent: :destroy

  class << self
    # Brain 2's `plan add-goal`. Without a reason, the why stands for it.
    def add(title:, horizon: nil, why: nil, reason: nil, evidence: nil)
      PlanChange.gate("goal_added")

      transaction do
        goal = create!(title: planned_title(:added, title), horizon_on: DueDate.parse(horizon), why: why.to_s.strip.presence)
        goal.record_structure :added, diff: I18n.t("planning.diff.goal_added", code: goal.code, title: goal.title),
          reason: reason.presence || goal.why || I18n.t("planning.reasons.goal_added"), evidence:, particulars: { after: goal.state.compact }
        goal
      end
    end

    # What adding a goal would record, written nowhere: the structural gate's dialog shows its fields before the owner
    # approves, and refuses what `add` would refuse. Its code is given only when it is made.
    def addition(title:, horizon: nil, why: nil)
      title = planned_title(:added, title)
      horizon_on = DueDate.parse(horizon)
      fields = { horizon: horizon_on, why: why.to_s.strip.presence }.compact

      PlanChange::Draft.new(diff: nil, lines: [ Gate::Line.say("planning.preview.goal_added", title:), *preview_lines(fields) ])
    end

    # One line per field the new node is given: `horizonte: 31/03/2027`.
    def preview_lines(fields)
      fields.map do |field, value|
        Gate::Line.say("planning.preview.field", field: Gate::Line.say("planning.diff.fields.#{field}"), value: field == :why || value.is_a?(Date) ? value : Gate::Line.id(value))
      end
    end

    # The goal as its removal kept it, with its projects (PlanNode::Restorable.put_back). Its folder comes back unless another
    # goal has it by now (Goal::Exportable).
    def create_kept(kept)
      folder = kept["export_folder"]
      create!(**kept.slice("id", "code", "title", "status", "why"), horizon_on: kept["horizon"],
        export_folder: (folder unless folder && with_export_folder(folder))).tap do |goal|
        Array(kept["projects"]).each { Project.create_kept(it, goal:) }
      end
    end
  end

  # Brain 2's `plan add-project`, under this goal. `tree` is the event of the goal it was typed with (Setup::Tree).
  def add_project(title:, owner: nil, reason: nil, evidence: nil, tree: nil)
    PlanChange.gate("project_added")

    transaction do
      project = projects.create!(title: Project.planned_title(:added, title), owner: owner.presence && Person.resolve(owner))
      project.record_structure :added, diff: I18n.t("planning.diff.project_added", code: project.code, goal: code, title: project.title),
        reason: reason.presence || I18n.t("planning.reasons.project_added", goal: code), evidence:, particulars: { after: project.state.compact, tree: }
      project
    end
  end

  # What adding a project under this goal would record, written nowhere (Goal.addition). The goal is named as it stands: the
  # owner approves where the project goes too.
  def project_addition(title:, owner: nil)
    title = Project.planned_title(:added, title)
    owner = owner.presence && Person.resolve(owner)

    PlanChange::Draft.new(diff: nil, lines: [ Gate::Line.say("planning.preview.project_added", goal: Gate::Line.id(code), title:),
      Gate::Line.say("planning.preview.under_goal", code: Gate::Line.id(code), title: self.title, status: Gate::Line.say("agent_text.statuses.#{status}")),
      *self.class.preview_lines({ owner: owner&.slug }.compact) ])
  end

  # What its removal takes, and its event keeps.
  def inside
    { projects: projects.includes(:owner, :deliverables).sort_by(&:code_number).map(&:kept) }
  end

  def projects_in_order
    projects.sort_by(&:code_number)
  end

  def plan_deliverables
    projects_in_order.flat_map(&:plan_deliverables)
  end

  # The worst of its projects' health, and which project it came from; a goal with no projects is on track. A reader of many
  # goals passes what all their projects share (Project::Movement).
  def health(movement: Project::Movement.new(projects))
    Health.worst(projects_in_order.map { [ it.code, it.health(movement.last_activity_on(it), movement:) ] }) || Health.new(level: "em-dia", reason: "")
  end

  # What its export says (J-03, C-09), which the Core writes as Markdown and as the offline page (Export::Document#files).
  def export_document
    Goal::Report.new(self).document
  end

  # What the events record as before and after. The folder is in it for a removal's undo (Goal.create_kept).
  def state
    { title:, status:, horizon: horizon_on&.iso8601, why:, export_folder: }
  end

  private
    def subtree
      projects = self.projects.to_a
      [ projects, Deliverable.where(project: projects).to_a ]
    end

    def assign_revision(changes)
      self.title = self.class.planned_title(:revised, changes[:title]) if changes.key?(:title)
      self.status = revised_status(changes[:status]) if changes.key?(:status)
      self.horizon_on = DueDate.parse(changes[:horizon]) if changes.key?(:horizon)
      self.why = changes[:why].to_s.strip.presence if changes.key?(:why)
    end
end
