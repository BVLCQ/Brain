module Opportunities
  # The import entry (spec/09, spec/11 §3): Brain 2's `opportunity.*` records, folded as state._apply_portfolio folds
  # them — stages, ICE (suggested only when an agent scored it), evidence, promotion — and written once as the
  # opportunities they ended as, under their Brain 2 codes (C-04). Their events stay Brain 2's, kept by the importer as
  # `v2_opportunity_*` history; the status history, the notes and the reasons live
  # there, and the opportunity's page reads them (Opportunity::Page#history).
  class Importer
    TEXTS = { "title" => :title, "area" => :area_slug, "process" => :process_code, "kind" => :kind, "problem" => :problem,
      "suggestion" => :suggestion, "gain" => :gain, "goal" => :goal_code, "project" => :project_code }.freeze
    NUMBERS = { hours_saved: :number, impact: :whole, confidence: :whole, ease: :whole }.freeze

    def self.call(records)
      new.call(records)
    end

    def call(records)
      folded = records.each_with_object({}) { |record, opportunities| apply(opportunities, record) }
      folded.each_value { Opportunity.create!(**it, **numbers(it)) }
    end

    private
      def apply(opportunities, record)
        data = record.data
        if record.type == "opportunity.added"
          opportunities[record.id] = { code: record.id, title: data["title"], area_slug: data["area"], status: data["status"].presence || Opportunity::FIRST,
            prov: record.prov.presence, source: Brain::Extensions::CoreImport.source(record.source), people: [], evidence: [], evidence_count: 0 }
        end

        opportunity = opportunities.fetch(record.id) { Brain::Extensions::CoreImport.refuse_broken(record) }
        case record.type
        when "opportunity.added", "opportunity.updated" then revise(opportunity, record)
        when "opportunity.status" then opportunity[:status] = data["status"]
        when "opportunity.scored" then score(opportunity, record)
        when "opportunity.evidence"
          opportunity[:evidence_count] += 1
          opportunity[:evidence] |= [ data["source"] ]
        when "opportunity.promoted" then promote(opportunity, data)
        end
      end

      # As they ended, each read once: one that does not read is blank, and named.
      def numbers(opportunity)
        NUMBERS.to_h do |column, as|
          [ column, Brain::Extensions::CoreImport.number(opportunity[column], as:, record: opportunity[:code], field: I18n.t(column, scope: "opportunities.page.fields")) ]
        end
      end

      def revise(opportunity, record)
        data = record.data
        TEXTS.each { |field, column| opportunity[column] = data[field] if data[field].present? }
        opportunity[:hours_saved] = data["hours_saved"] unless data["hours_saved"].nil?
        opportunity[:people] |= known(opportunity, :people) { (Array(data["people"]) + Array(data["people_add"])).map { Brain::Extensions::People.resolve(it) } }
        opportunity[:area_slug] = known(opportunity, :area) { Brain::Extensions::Areas.resolve(opportunity[:area_slug]) }
        score(opportunity, record) if record.type == "opportunity.added" && data["impact"].present?
      end

      def known(opportunity, field, &)
        Brain::Extensions::CoreImport.known(record: opportunity[:code], field: I18n.t(field, scope: "opportunities.page.fields"), &)
      end

      # state._score: the ICE an agent suggests stays a suggestion, with its reason, until the owner scores it.
      def score(opportunity, record)
        data = record.data
        suggested = Brain::Extensions::CoreImport.on?(data["ice_suggested"]) && record.by == "agent"
        opportunity.merge!(impact: data["impact"], confidence: data["confidence"], ease: data["ease"], ice_suggested: suggested,
          ice_reason: (data["reason"].presence if suggested))
      end

      def promote(opportunity, data)
        opportunity[:goal_code] = data["goal"].presence || opportunity[:goal_code]
        opportunity[:project_code] = data["project"].presence
        opportunity[:deliverable_code] = data["deliverable"].presence
        opportunity[:promoted_level] = if opportunity[:deliverable_code] then "deliverable" elsif opportunity[:project_code] then "project" else "goal" end
      end
  end
end
