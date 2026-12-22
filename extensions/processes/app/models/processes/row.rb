module Processes
  # One process as Brain 2's model.process (its `portfolio.processes[]`), for the reads that answer one whole
  # (`process`, and the gaps `portfolio_overview` sums): every field, the hours a month computed, where it came from,
  # and its registration gaps. The documents linked to it arrive mapped by the caller (DocLink is the Core's), so do
  # the codes of the opportunities that would improve it (another extension's records). Keys are Brain 2's, in their
  # order.
  class Row
    ADDED = %w[ process_added v2_process_added ].freeze

    def self.for(processes, docs: {}, opportunities: {})
      processes.includes(:events).to_a.map do |process|
        new(process, events: process.events.sort_by(&:id), docs: docs.fetch(process.code, []),
          opportunities: opportunities.fetch(process.code, [])).to_h
      end
    end

    def initialize(process, events: [], docs: [], opportunities: [])
      @process, @events, @docs, @opportunities = process, events, docs, opportunities
    end

    def to_h
      { id: process.code, title: process.title, area: process.area_slug, status: process.status,
        owner: process.owner_slug, owner_name: (names[process.owner_slug] if process.owner_slug),
        executors: process.executor_slugs, executor_names: process.executor_slugs.map { names.fetch(it, it) },
        recurrence: process.recurrence, per_month: process.per_month, duration_min: process.duration_minutes,
        hours_month: process.hours_per_month, tools: process.tools, io: process.io, pains: process.pains,
        maturity: process.maturity, notes: process.notes, docs: @docs, playbook:, gaps:,
        retired_reason: process.retired_reason, source: process.source, prov: process.prov,
        added:, last_activity:, opportunities: @opportunities }
    end

    private
      attr_reader :process, :events

      # Brain 2's `p.playbook`: the linked document of kind playbook, or none.
      def playbook
        @docs.find { it["kind"] == "playbook" }
      end

      # Brain 2 reads a process's gaps only while it is active: a retired one answers none.
      def gaps
        process.active? ? process.registration_gaps(playbook: playbook.present?) : []
      end

      def names
        @names ||= Brain::Extensions::People.names([ process.owner_slug, *process.executor_slugs ])
      end

      def added
        events.find { it.action.to_s.in?(ADDED) }&.occurred_on&.iso8601
      end

      # Brain 2's `last_activity`: the day of the last event the process got, in the order they were kept — not the
      # latest day. The documents' activity lives on their links (DocLink's history).
      def last_activity
        events.last&.occurred_on&.iso8601
      end
  end
end
