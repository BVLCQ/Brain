module Focus
  # `focus.take_out`: a block leaves the plan, by the owner's hand. The plan keeps that he took it out, and the task stays his.
  class TakeOutBlock
    def self.call(params)
      plan = Plan.find_by_code!(params["plan"])
      plan.take_out(params["block"], seal: params["seal"])

      { "plan" => plan.code, "seal" => plan.digest, "changed" => [ "blocks" ] }
    end
  end
end
