# The planning tree as an agent reads it (`plan.tree`, spec/03 §5): the nodes Planejamento's page is built from, whole, or
# one goal's or one project's branch. A tree past the limits is cut, never in silence: what is over (closed, done,
# cancelled) is let go of first, the order stays the tree's, and every node says how many it has under it.
class PlanningTree::Listing
  # How many of each an answer holds, for an agent to read in one go: many times the plan of one person.
  LIMITS = { goals: 50, projects: 150, deliverables: 400, outside_plan: 100 }.freeze
  # The goals left out that an answer names, by code.
  CODES_LISTED = 200
  # The statuses and states that ask for no more work.
  OVER = %w[ finalizado feito cancelado ].freeze

  def initialize(goal: nil, project: nil, limits: {})
    @goal, @project = goal || project&.goal, project
    @limits = LIMITS.merge(limits)
  end

  def goals
    @goals ||= begin
      kept = first_of(:goals, tree_goals)
      projects = first_of(:projects, kept.flat_map(&:projects))
      deliverables = first_of(:deliverables, projects.flat_map(&:deliverables)).to_set(&:id)
      projects = projects.index_by(&:id)

      kept.map do |goal|
        goal.with(projects: goal.projects.filter_map { projects[it.id] }.map { |project|
          project.with(deliverables: project.deliverables.select { it.id.in?(deliverables) })
        })
      end
    end
  end

  # The owner's open tasks in no project, beside the whole tree only.
  def outside_plan
    @outside_plan ||= first_of(:outside_plan, tree_outside_plan)
  end

  # What the tree holds, and what of it is not in this answer.
  def totals
    @totals ||= counts(tree_goals, tree_outside_plan)
  end

  def left_out
    counts(goals, outside_plan).to_h { |kind, listed| [ kind, totals[kind] - listed ] }
  end

  def cut?
    left_out.values.any?(&:positive?)
  end

  # The codes to ask for one by one, as many as an answer names.
  def goals_left_out
    (tree_goals.map(&:id) - goals.map(&:id)).first(CODES_LISTED)
  end

  # How to read each kind that was cut.
  def ways_to_the_rest
    cut = left_out.select { |_, count| count.positive? }.keys
    [ (:plan if cut.intersect?(%i[ goals projects deliverables ])), (:outside_plan if cut.include?(:outside_plan)) ].compact
  end

  # How many projects a goal has, or deliverables a project, whatever this answer shows.
  def children_of(code)
    @children ||= tree.goals.flat_map { |goal| [ [ goal.id, goal.projects.size ], *goal.projects.map { [ it.id, it.deliverables.size ] } ] }.to_h
    @children.fetch(code)
  end

  private
    def tree
      @tree ||= PlanningTree.new(goal: @goal)
    end

    def tree_goals
      @tree_goals ||= @project ? tree.goals.map { |goal| goal.with(projects: goal.projects.select { it.id == @project.code }) } : tree.goals
    end

    def tree_outside_plan
      @tree_outside_plan ||= @goal ? [] : tree.outside_plan
    end

    def first_of(kind, nodes)
      return nodes if nodes.size <= @limits.fetch(kind)

      kept = nodes.partition { OVER.exclude?(it.status) }.flatten(1).first(@limits.fetch(kind)).to_set(&:id)
      nodes.select { it.id.in?(kept) }
    end

    def counts(goals, outside)
      projects = goals.flat_map(&:projects)
      { goals: goals.size, projects: projects.size, deliverables: projects.sum { it.deliverables.size }, outside_plan: outside.size }
    end
end
