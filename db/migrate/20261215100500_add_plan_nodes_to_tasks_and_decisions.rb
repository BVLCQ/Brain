class AddPlanNodesToTasksAndDecisions < ActiveRecord::Migration[8.1]
  def change
    add_reference :tasks, :project, foreign_key: true
    add_reference :tasks, :deliverable, foreign_key: true
    add_reference :decisions, :project, foreign_key: true
  end
end
