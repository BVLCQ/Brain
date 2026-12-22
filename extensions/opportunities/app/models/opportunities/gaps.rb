module Opportunities
  # Brain 2's portfolio.gaps (P4-04b): what the portfolio is missing — each area no active process covers, each active
  # process with an incomplete registration, the live opportunities with no ICE or with only the agent's suggestion
  # waiting for the owner, and the ones standing still for over a month. The processes side is handed in by the caller:
  # the registration is that extension's to read, and whether a playbook doc is linked is the Core's (DocLink); this
  # model holds the opportunities side and the totals. While `processes` is off, its two gaps are not answers — an
  # empty list would claim every area is covered — and the total sums what is here.
  class Gaps
    Process = Data.define(:id, :area, :gaps)

    STALE_DAYS = 30
    LIVE = (Opportunity::STATUSES - Opportunity::CLOSED - Opportunity::LATERALS).freeze

    def initialize(processes:, today:)
      @processes, @today = processes, today
    end

    def to_h
      gaps = { no_ice:, ice_suggested:, stale:, total: 0 }
      gaps = { areas_without_process:, processes: with_gaps, **gaps } if @processes
      gaps[:total] = gaps.values.sum { |value| value.is_a?(Array) ? value.size : 0 }
      gaps
    end

    private
      # Brain 2's entry: the id and its gaps; the area is this model's to place the area gaps with.
      def with_gaps
        @processes.reject { it.gaps.empty? }.map { { id: it.id, gaps: it.gaps } }
      end

      # The areas an active process covers; the rest, in the order the owner added them.
      def areas_without_process
        covered = @processes.map(&:area).to_set
        Brain::Extensions::Areas.all.reject { it.slug.in?(covered) }.map(&:slug)
      end

      def no_ice
        live.select { it.score.nil? }.map(&:code)
      end

      def ice_suggested
        live.select { it.score && it.ice_suggested }.map(&:code)
      end

      # Brain 2's `stale`: a live opportunity whose last day is more than a month behind, the stillest first, then by
      # code where Brain 2's stable sort kept the order the opportunities were added in.
      def stale
        live.filter_map do |opportunity|
          last = last_activity.fetch(opportunity.id) || added_on.fetch(opportunity.id)
          days = last ? (@today - last).to_i : nil
          if days && days > STALE_DAYS
            { id: opportunity.code, days: }
          end
        end.sort_by { [ -it.fetch(:days), it.fetch(:id) ] }
      end

      def live
        @live ||= Opportunity.includes(:events).order(:code).select { it.status.in?(LIVE) }
      end

      def last_activity
        @last_activity ||= events.transform_values { |records| records.last&.occurred_on }
      end

      def added_on
        @added_on ||= events.transform_values do |records|
          records.find { it.action.to_s.in?(%w[ opportunity_added v2_opportunity_added ]) }&.occurred_on
        end
      end

      def events
        @events ||= live.to_h { |opportunity| [ opportunity.id, opportunity.events.sort_by(&:id) ] }
      end
  end
end
