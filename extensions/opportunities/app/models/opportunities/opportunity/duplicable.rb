module Opportunities
  # An opportunity like another one still open is refused with its candidates, as a task is (P4-19, G-08): whoever records
  # it says which of them are other ideas, and the event keeps those of the codes named that are alike. Open is every stage
  # but entregue and descartada, em-espera included: an idea that waits is the one to add to. Only the titles are compared.
  # Two ideas of one area, or about one person, are no more alike for it, and the same one is told from two areas.
  #
  # It stands at the command, and not in `add`: the import and the demo bring the ideas there are, and judge none.
  module Opportunity::Duplicable
    extend ActiveSupport::Concern

    included do
      scope :unfinished, -> { where.not(status: Opportunity::CLOSED) }
    end

    class_methods do
      # Records it unless one still open is too like it. One recorded as already over stands in nobody's way.
      def add_unlike(title:, not_duplicate_of: [], status: Opportunity::FIRST, **fields)
        title = clean_title(:added, title)
        named = where(code: Array(not_duplicate_of).map { find_by_code!(it).code })
        among = (status.in?(Opportunity::CLOSED) ? named : unfinished.or(named)).order(:code).pluck(:code, :title, :status)
        judged = Brain::Extensions::Lookalikes.refuse(title, among: among.map { |code, other, stage| { code:, title: other, status: stage } },
          titles: pluck(:title), words: "opportunities.duplicates", judged: named.pluck(:code))

        add(title:, status:, judged:, **fields)
      end
    end

    # The codes of the ones like it that whoever recorded it said are other ideas.
    def told_apart = Array(events.find_by(action: "opportunity_added")&.particulars&.dig("not_duplicate_of"))
  end
end
