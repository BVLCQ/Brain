module Opportunities
  # An opportunity's own page, `/portfolio/OPP-0012` (spec/04 §4 › Record pages; the owner's pick A of `oportunidade`,
  # "Ficha com painel lateral"): every field, its ICE read against the rubric, the suggested one apart (U15), its
  # promotion into the plan, where it came from, and its history from the events, Brain's own and those the import kept
  # from Brain 2 (`v2_opportunity_*`, Brain2::History). The process shows while `processes` is on, as that extension
  # exports it (spec/11 §5.2). Read in a fixed number of queries.
  class Opportunity::Page
    Axis = Data.define(:name, :score, :label)
    Entry = Data.define(:on, :verb, :detail, :who, :prov, :source)
    Node = Data.define(:code, :title)

    # Brain 2's event types (docs/reference/v2/A-event-types.md, 56–61) as the verbs of Brain's own events; any other
    # reads as "other".
    V2 = "v2_opportunity_"
    V2_VERBS = { "added" => "added", "updated" => "revised", "status" => "status_changed", "scored" => "scored", "evidence" => "evidenced",
      "promoted" => "promoted" }.freeze
    VERBS = %w[ added revised renamed status_changed scored evidenced promoted ].freeze
    # Brain 2's names for the fields Brain names otherwise (Opportunities::Importer).
    V2_FIELDS = { "people_add" => "people" }.freeze

    attr_reader :opportunity

    delegate :code, :title, :status, to: :opportunity

    def initialize(opportunity)
      @opportunity = opportunity
    end

    def area_name
      @area_name ||= Brain::Extensions::Areas.all.find { it.slug == opportunity.area_slug }&.name || opportunity.area_slug
    end

    # The documents linked to it, through the public read (DocLink is the Core's, N-02, P3-11c).
    def docs
      @docs ||= Brain::Extensions::Docs.of(code)
    end

    def processes_on?
      @processes_on = Brain::Extensions.on?(Opportunity::PROCESSES) if @processes_on.nil?
      @processes_on
    end

    # The process it would improve, as `processes` exports it, while that extension is on; nil otherwise.
    def process
      @process = (opportunity.linked_process if processes_on?) unless defined?(@process)
      @process
    end

    def goal
      node(opportunity.goal_code)
    end

    # Where the promotion put it in the plan: the deepest node it lives in now.
    def promoted_into
      node(opportunity.deliverable_code || opportunity.project_code || opportunity.goal_code) if opportunity.promoted?
    end

    def people
      names = Brain::Extensions::People.names(opportunity.people)
      opportunity.people.map { Node.new(code: it, title: names[it] || it) }
    end

    def axes
      Opportunity::Rubric::AXES.map do |name|
        score = opportunity.public_send(name)
        level = Opportunity::Rubric.axis(name)[:levels].find { it[:n] == score } if score
        Axis.new(name: Opportunity::Rubric.axis(name)[:name], score:, label: level&.fetch(:label))
      end
    end

    def quadrant
      Matrix.new.quadrant_key_of(opportunity)
    end

    # The reason it was set aside, while it is in em-espera or descartada.
    def reason
      self.class.reason_in(events) if status.in?(Opportunity::LATERALS)
    end

    # What happened to it, the newest first: the day, what was done, who did it and on what provenance.
    def history
      events.reverse.map do |event|
        verb, particulars = verb_of(event), particulars_of(event)
        detail = [ detail_of(verb, particulars), *said_in_brain2(event) ].compact.join(" · ").presence
        Entry.new(on: event.occurred_on, verb:, detail:, who: event.actor_kind, prov: event.prov, source: event.source)
      end
    end

    # The reason the last move that gave one gave, among an opportunity's events: Brain's own adding or moving it, or
    # Brain 2's `opportunity.status`, which keeps it in its data (docs/reference/v2/E-forms-map.md, 52).
    def self.reason_in(events)
      events.sort_by(&:id).filter_map do |event|
        case event.action
        when "opportunity_added", "opportunity_status_changed" then event.particulars["reason"]
        when "#{V2}status" then event.particulars.dig("v2", "data", "reason")
        end.presence
      end.last
    end

    private
      def events
        @events ||= opportunity.events.order(:id).to_a
      end

      def verb_of(event)
        if event.action.start_with?(V2)
          V2_VERBS.fetch(event.action.delete_prefix(V2), "other")
        else
          event.action.delete_prefix("opportunity_").presence_in(VERBS) || "other"
        end
      end

      # The note and the reason a Brain 2 event carries, which are written nowhere else.
      def said_in_brain2(event)
        event.particulars.dig("v2", "data").to_h.values_at("note", "reason").compact_blank if event.action.start_with?(V2)
      end

      # A Brain 2 event's data in the shape of Brain's own particulars, so one reading serves both.
      def particulars_of(event)
        if event.action.start_with?(V2)
          data = event.particulars.dig("v2", "data") || {}
          case event.action.delete_prefix(V2)
          when "added" then { "after" => data.slice("status") }
          when "updated" then { "after" => data.transform_keys { V2_FIELDS.fetch(it, it) } }
          when "status" then { "after" => data["status"] }
          when "scored" then { "after" => data.slice("impact", "confidence", "ease") }
          when "evidence" then { "evidence" => data["source"] }
          when "promoted" then { "node" => data.values_at("deliverable", "project", "goal").compact_blank.first }
          else {}
          end
        else
          event.particulars
        end
      end

      def node(code)
        if code.present?
          found = Brain::Extensions::Planning.node(code)
          Node.new(code: found&.code || code, title: found&.title)
        end
      end

      # One line of the event's particulars, as the owner reads them: the stages it moved between, the scores, the fields
      # that changed. Everything here is data, escaped by the page.
      def detail_of(verb, particulars)
        case verb
        when "added" then stage_name(particulars.dig("after", "status"))
        when "status_changed" then [ stage_name(particulars["before"]), stage_name(particulars["after"]) ].compact.join(" → ")
        when "scored" then particulars["after"]&.values_at("impact", "confidence", "ease")&.compact&.join(" · ")
        when "renamed" then particulars["after"]
        when "revised" then particulars["after"]&.keys&.filter_map { I18n.t(it, scope: "opportunities.page.fields", default: nil) }&.join(", ")
        when "evidenced" then particulars["evidence"]
        when "promoted" then particulars["node"]
        end.presence
      end

      def stage_name(status)
        I18n.t(status, scope: "opportunities.stages", default: nil) if status.present?
      end
  end
end
