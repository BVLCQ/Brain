# The dashboard snapshot (E-18; Brain 2's `share status`): the counts of `Counts` and how each goal stands, on the day it was taken.
class Extension::Snapshot::Overview < Extension::Snapshot
  COUNTS = %i[ mine_open mine_overdue mine_due_7d waiting_open wins_30d decisions_30d ].freeze

  def self.offered = nil

  def sections
    [ [ :numbers, list(Counts.new.slice(*COUNTS)) ],
      [ :goals, table(%i[ goal status progress health horizon ], PlanningTree.new.goals) { goal(it) } ] ]
  end

  private
    def goal(node)
      @sources[node.id] ||= cell(node.title)
      [ node.title, status(node.status), node.progress.label, node.health.label, node.horizon ? day(node.horizon) : I18n.t("exports.goal.no_horizon") ]
    end
end
