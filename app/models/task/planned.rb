# Where a task sits in the plan (Brain 2's action `project` and `deliverable`): a project, and maybe one of its
# deliverables, which brings its project along. An open `mine` task in no project is "Fora do plano" (E-08).
module Task::Planned
  extend ActiveSupport::Concern

  included do
    belongs_to :project, optional: true
    belongs_to :deliverable, optional: true

    validate :deliverable_within_project

    scope :outside_plan, -> { active.mine.where(project_id: nil) }
  end

  class_methods do
    # The project and deliverable given by record or by any form of their code. A deliverable names its project; a
    # project given beside it must be the same one.
    def plan_nodes_for(verb, project, deliverable)
      deliverable = deliverable.presence && Deliverable.find_deliverable(deliverable)
      project = project.presence && Project.find_node(project)

      if deliverable && project && deliverable.project != project
        raise refusal(verb, :deliverable_outside_project, field: :deliverable, deliverable: deliverable.code, project: project.code)
      end

      [ deliverable&.project || project, deliverable ]
    end
  end

  private
    # A new deliverable brings its project; a new project (or none) takes the task off a deliverable of another.
    def assign_plan(changes)
      if changes[:deliverable].present?
        self.project, self.deliverable = self.class.plan_nodes_for(:updated, changes[:project], changes[:deliverable])
      else
        self.deliverable = nil if changes.key?(:deliverable)
        self.project, = self.class.plan_nodes_for(:updated, changes[:project], nil) if changes.key?(:project)
        self.deliverable = nil unless deliverable.nil? || deliverable.project == project
      end
    end

    def deliverable_within_project
      if deliverable && deliverable.project_id != project_id
        errors.add(:deliverable, :outside_project, project: deliverable.project.code)
      end
    end
end
