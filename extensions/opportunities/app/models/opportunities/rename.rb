module Opportunities
  # The `opportunities.rename` command's class (P3-11b): the title's own editor, whose event is the one the Drive
  # folder and everything that follows the title hears (spec/11 §5.3). A rename to the same title records nothing and
  # says so.
  class Rename
    def self.call(params)
      opportunity = Opportunity.find_by_code!(params["code"])
      before = opportunity.title
      opportunity.rename(params["title"], prov: params["prov"], source: params["source"])

      { "code" => opportunity.code, "title" => opportunity.title, "changed" => (before == opportunity.title ? [] : %w[ title ]) }
    end
  end
end
