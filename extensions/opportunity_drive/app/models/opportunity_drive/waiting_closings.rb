module OpportunityDrive
  # The closings in Revisão (E-09): each one that waits for him and that he did not put aside, while the door could carry one out. Every page counts them, so nothing
  # is read of the one-pagers' texts or of the copies.
  class WaitingClosings
    def self.call
      ended = Brain::Extensions.records("opportunities.opportunity").select { it["status"].in?(Entry::ENDED) }
      closings = ended.any? ? Entry.closings_of(ended) : {}
      waiting = ended.filter_map { |opportunity| [ opportunity, Entry::ClosingPlan.new(payload: closings[opportunity["code"]].payload) ] if closings[opportunity["code"]]&.waits? }
      return [] if waiting.empty? || waiting.first.last.trouble

      waiting.map do |opportunity, plan|
        Brain::Extensions::ReviewItem.new(code: opportunity["code"], title: I18n.t("opportunity_drive.review.title", title: opportunity["title"]), why: I18n.t(plan.act, scope: "opportunity_drive.review.why"),
          effect: plan.lines.map(&:to_s).join("\n"), door: true)
      end
    end
  end
end
