module Processes
  # A process's own page, `/portfolio/processos/PROC-0091`, and the detail beside Processos' bars (spec/04 §4 › Record
  # pages): every field, how its hours a month are computed, where it came from and its history from the events, Brain's
  # own and those the import kept from Brain 2 (`v2_process_*`, Brain2::History). The people are shown by name. Read in
  # a fixed number of queries.
  class Process::Page
    Entry = Data.define(:on, :verb, :detail, :who, :prov, :source)

    # Brain 2's event types (docs/reference/v2/A-event-types.md, 53–55) as the verbs of Brain's own events; any other
    # reads as "other".
    V2 = "v2_process_"
    V2_VERBS = { "added" => "added", "updated" => "revised", "retired" => "retired" }.freeze
    # Brain 2's names for the fields Brain names otherwise (Processes::Importer).
    V2_FIELDS = { "duration_min" => "duration_minutes", "note" => "notes", "pains_add" => "pains", "tools_add" => "tools",
      "executors_add" => "executors" }.freeze
    VERBS = %w[ added revised retired reinstated ].freeze

    attr_reader :process

    delegate :code, :title, :status, :hours_per_month, :runs_per_month, :duration_minutes, :recurrence, :maturity, :tools, :io, :pains,
      :notes, :retired_reason, :prov, :source, :active?, to: :process

    def initialize(process, names: nil)
      @process = process
      @names = names
    end

    def area_name
      @area_name ||= Brain::Extensions::Areas.all.find { it.slug == process.area_slug }&.name || process.area_slug
    end

    # The documents linked to it, through the public read (DocLink is the Core's, N-02, P3-11c).
    def docs
      @docs ||= Brain::Extensions::Docs.of(code)
    end

    def owner
      name_of(process.owner_slug) if process.owner_slug
    end

    def executors
      process.executor_slugs.map { name_of(it) }
    end

    # How many run it, at least one, as the hours count them.
    def executor_count
      [ process.executor_slugs.size, 1 ].max
    end

    def history
      process.events.order(:id).to_a.reverse.map do |event|
        verb = verb_of(event)
        Entry.new(on: event.occurred_on, verb:, detail: detail_of(verb, particulars_of(event)), who: who_of(event), prov: event.prov,
          source: event.source)
      end
    end

    # Portfólio's other tabs, and the crumb that opens them, are the `opportunities` extension's page.
    def portfolio_on?
      @portfolio_on = Brain::Extensions.on?(ProcessesPage::PORTFOLIO) if @portfolio_on.nil?
      @portfolio_on
    end

    private
      def names
        @names ||= Brain::Extensions::People.names([ process.owner_slug, *process.executor_slugs ])
      end

      def name_of(slug)
        names[slug] || slug
      end

      # A served command records with the extension as the actor, under the caller's presence (R7): the history names who
      # drove it, the owner at his page, an agent, the Auto-sync, and the extension itself for the rest.
      def who_of(event)
        return event.actor_kind unless event.actor_kind == "extension"

        { "owner" => "owner", "agent" => "agent", "unattended" => "autosync" }.fetch(event.presence, "extension")
      end

      def verb_of(event)
        if event.action.start_with?(V2)
          V2_VERBS.fetch(event.action.delete_prefix(V2), "other")
        else
          event.action.delete_prefix("process_").presence_in(VERBS) || "other"
        end
      end

      # A Brain 2 event's data in the shape of Brain's own particulars, so one reading serves both.
      def particulars_of(event)
        if event.action.start_with?(V2)
          data = event.particulars.dig("v2", "data") || {}
          { "after" => data.transform_keys { V2_FIELDS.fetch(it, it) }, "reason" => data["reason"] }
        else
          event.particulars
        end
      end

      # Only the fields the page names: a field Brain 2 kept under another name is left out, never shown as its key.
      def detail_of(verb, particulars)
        case verb
        when "revised" then particulars["after"]&.keys&.filter_map { I18n.t(it, scope: "processes.page.fields", default: nil) }&.join(", ")
        when "retired" then particulars["reason"]
        end.presence
      end
  end
end
