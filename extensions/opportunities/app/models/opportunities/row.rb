module Opportunities
  # One opportunity as Brain 2's model.opportunity (its `portfolio.opportunities[]`), for the reads that answer one
  # whole (`opportunity`, `opportunities`, and `portfolio_overview`'s ranking): every field, the ICE with its quadrant,
  # the promotion into the plan, where it came from, and the status history, the notes and the dates from its events —
  # Brain's own and those the import kept from Brain 2 (`v2_opportunity_*`). The documents linked to it arrive mapped
  # by the caller (DocLink is the Core's), so does the progress of the project it was promoted into (Planning names the
  # node, not its numbers). Keys are Brain 2's, in their order.
  class Row
    # How Brain 2 named whoever made an event (`by`), as Task::Row does: the owner, an agent, or the system.
    BY_OF = { "owner" => "owner", "agent" => "agent", "autosync" => "agent" }.freeze

    ADDED = %w[ opportunity_added v2_opportunity_added ].freeze
    NOTE_EVENTS = %w[ opportunity_added opportunity_updated v2_opportunity_added v2_opportunity_updated ].freeze

    def self.for(opportunities, docs: {}, progress: {})
      records = opportunities.is_a?(ActiveRecord::Relation) ? opportunities.includes(:events).to_a : opportunities.to_a
      records.map do |opportunity|
        new(opportunity, events: opportunity.events.sort_by(&:id), docs: docs.fetch(opportunity.code, []),
          progress: progress[opportunity.project_code]).to_h
      end
    end

    def initialize(opportunity, events: [], docs: [], progress: nil)
      @opportunity, @events, @docs, @progress = opportunity, events, docs, progress
    end

    def to_h
      { id: opportunity.code, title: opportunity.title, area: opportunity.area_slug, process:, kind: opportunity.kind,
        kind_label: I18n.t(opportunity.kind, scope: "opportunities.kinds", default: opportunity.kind),
        problem: opportunity.problem, suggestion: opportunity.suggestion, gain: opportunity.gain,
        hours_saved: opportunity.hours_saved, status: opportunity.status, impact: opportunity.impact,
        confidence: opportunity.confidence, ease: opportunity.ease, score: opportunity.score,
        ice_suggested: opportunity.ice_suggested, ice_reason: opportunity.ice_reason,
        quadrant: matrix.quadrant_label_of(opportunity), goal: opportunity.goal_code, goal_title: nodes[goal]&.title,
        project: opportunity.project_code, project_title: nodes[project]&.title, project_progress: @progress,
        deliverable: opportunity.deliverable_code, deliverable_title: nodes[deliverable]&.title,
        promoted: opportunity.promoted_level.to_s, people: opportunity.people,
        people_names: opportunity.people.map { names.fetch(it, it) }, notes:, evidence: opportunity.evidence,
        evidence_count: opportunity.evidence_count, docs: @docs, status_history:, source: opportunity.source,
        prov: opportunity.prov, by:, added:, last_activity: }
    end

    private
      attr_reader :opportunity, :events

      # The process it would improve, as `processes` exports it, while that extension is on: nil otherwise, as the
      # page's is (spec/11 §5.2).
      def process
        @process = opportunity.linked_process&.fetch("code") unless defined?(@process)
        @process
      end

      def matrix
        @matrix ||= Matrix.new
      end

      # The plan nodes it names, read together, whatever it names.
      def nodes
        @nodes ||= Brain::Extensions::Planning.nodes([ goal, project, deliverable ])
      end

      def goal = opportunity.goal_code
      def project = opportunity.project_code
      def deliverable = opportunity.deliverable_code

      def names
        @names ||= Brain::Extensions::People.names(opportunity.people)
      end

      # Brain 2's notes: every note an added or an updated event carried. Brain 3 writes none of its own, so they come
      # from the events the import kept.
      def notes
        events.filter_map do |event|
          event.particulars.dig("v2", "data", "note") if event.action.to_s.in?(NOTE_EVENTS)
        end
      end

      # Brain 2's status_history: every stage move with the day, where it came from, where it landed and the reason it
      # gave. Brain's own event records both stages; the import's names the landing one only, so the walk carries where
      # the opportunity stood.
      def status_history
        current = added_status
        events.filter_map do |event|
          entry = status_entry_of(event, current)
          if entry
            current = entry[:to]
            entry
          end
        end
      end

      def status_entry_of(event, current)
        case event.action.to_s
        when "opportunity_status_changed"
          particulars = event.particulars
          { date: day_of(event), from: particulars["before"], to: particulars["after"], reason: particulars["reason"].to_s }
        when "v2_opportunity_status"
          data = event.particulars.dig("v2", "data") || {}
          { date: day_of(event), from: current, to: data["status"], reason: data["reason"].to_s }
        end
      end

      # Where the walk starts: the stage the added event gave, ideia when it named none.
      def added_status
        if (added = event_of("v2_opportunity_added"))
          added.particulars.dig("v2", "data", "status")
        elsif (added = event_of("opportunity_added"))
          added.particulars.dig("after", "status")
        end || "ideia"
      end

      # Brain 2's `by`: whoever added it, in his word for each voice.
      def by
        if (added = event_of("v2_opportunity_added"))
          added.particulars.dig("v2", "by")
        elsif (added = event_of("opportunity_added"))
          BY_OF.fetch(added.actor_kind, "system")
        end
      end

      def added
        event_of("v2_opportunity_added")&.occurred_on&.iso8601 || event_of("opportunity_added")&.occurred_on&.iso8601
      end

      # Brain 2's `last_activity`: the day of the last event the record got, in the order they were kept — not the
      # latest day. The documents' activity lives on their links (DocLink's history).
      def last_activity
        events.last&.occurred_on&.iso8601
      end

      def event_of(action)
        events.find { it.action.to_s == action }
      end

      def day_of(event)
        event.occurred_on&.iso8601
      end
  end
end
