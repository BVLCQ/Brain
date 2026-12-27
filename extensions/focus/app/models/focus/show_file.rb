module Focus
  # `focus.file`: the plan as the file his calendar imports, for an agent to hand him. Nothing leaves the machine by it.
  class ShowFile
    def self.call(params)
      plan = params["plan"] ? Plan.find_by_code!(params["plan"]) : Plan.proposed
      file = CalendarFile.new(plan) if plan

      { "plan" => plan&.code, "name" => (file.name if file&.any?), "events" => file ? file.entries.size : 0, "content" => (file.to_s if file&.any?) }
    end
  end
end
