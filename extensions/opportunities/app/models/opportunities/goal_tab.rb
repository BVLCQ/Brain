module Opportunities
  # "Do Portfólio" on a goal's page (P2-08 left it to this extension; a tab, the one point the Core offers there): the
  # opportunities that aim at the goal or were promoted into it, each with its stage and ICE, in code order.
  module GoalTab
    def self.call(code)
      Opportunity.where(goal_code: code).order(:code).to_a
    end
  end
end
