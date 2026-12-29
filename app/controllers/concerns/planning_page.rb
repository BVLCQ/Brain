# What Planejamento's page needs, for the controllers that draw it: its own, and those whose form opens over it (the
# branch materialises every part, so the page asks no query of its own).
module PlanningPage
  private
    def load_planning(chosen)
      branch = PlanningTree::Branch.new(**{ goal: params[:objetivo] }.merge(chosen))

      @goals = branch.goals
      @goal, @project, @deliverable = branch.goal, branch.project, branch.deliverable
      @totals = branch.totals
      @project_counts = @goal ? @goal.projects.to_h { [ it.id, branch.project_count(it.id) ] } : {}
      @owners = PlanningTree.owner_names(@goal ? @goal.projects : [])
      @deliverable_counts = @project ? @project.deliverables.to_h { [ it.id, branch.deliverable_count(it.id) ] } : {}
      @loose_tasks = branch.loose_tasks
      @tasks = branch.deliverable_tasks
      @files = branch.files
      @outside_plan = branch.tree.outside_plan
      @plan_history = PlanChange.latest
      @project_offers = @project ? Extension::PageActs.of("project", @project.id) : []
      # The chosen project's dossier ("Leitura atual" and "Da memória", P5-07c), only while a memory provider is on, so
      # a memory-off planning asks nothing of memory. The branch's node carries the project's code as its id.
      @project_dossier = Memory::Dossier.new(@project.id) if @project && Memory.provider
    end
end
