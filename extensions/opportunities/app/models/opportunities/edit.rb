module Opportunities
  # The `opportunities.update` command's class (P3-11b), named `Edit` because the Core has an Update of its own: Brain
  # 2's `opportunity update`, an edit that sends only what changed (U11) — a key it does not send stays, a blank one
  # clears where the field may be empty, and a revision that changes nothing records nothing. Its answer names what
  # changed, and its `code` is where the owner's page lands. The title is rename's, never a field of this edit.
  class Edit
    def self.call(params)
      opportunity = Opportunity.find_by_code!(params["code"])
      before = opportunity.state
      opportunity.revise(**params.except("code").transform_keys(&:to_sym))

      { "code" => opportunity.code, "title" => opportunity.title,
        "changed" => before.keys.select { |field| before[field] != opportunity.state[field] }.map(&:to_s) }
    end

    # The record as its edit form opens with it (ADR-0002's P3-11a amendment): each field in the form's own names;
    # nothing for a code no opportunity has.
    def self.form_values(params)
      return {} unless (opportunity = Opportunity.find_by(code: Brain::Extensions.code(params["code"])))

      { "code" => opportunity.code, "area" => opportunity.area_slug, "process" => opportunity.process_code,
        "kind" => opportunity.kind, "problem" => opportunity.problem, "suggestion" => opportunity.suggestion,
        "gain" => opportunity.gain, "hours_saved" => opportunity.hours_saved&.to_s&.delete_suffix(".0"),
        "goal" => opportunity.goal_code, "people" => opportunity.people }.compact
    end
  end
end
