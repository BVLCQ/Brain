module Focus
  # `focus.plan` (Brain 2's `focus plan`): works the owner's focus week out again. It takes nothing: the schedule is the model's
  # (spec/02 §6).
  class MakePlan
    def self.call(_params)
      before = Plan.proposed
      plan = Plan.make

      ShowPlan.of(plan).merge("changed" => plan == before ? [] : [ "plan" ])
    end
  end
end
