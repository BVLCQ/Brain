module Opportunities
  # An improvement opportunity (`OPP-0012`; Brain 2's `opportunity` commands, schema._validate_portfolio and
  # state.Opportunity). It runs through the stages, ideia → triagem → priorizada → em-andamento → piloto → validando →
  # entregue, with the laterals em-espera and descartada, which need a reason. Anyone present records an idea, and an
  # agent records nothing else: every other stage is the owner's to choose, and em-andamento comes only with promotion
  # into the plan (Promotable). ICE is suggested by an agent and confirmed by the owner (Rateable). The gain in hours is
  # what was declared, and nothing estimates it. The process it would improve shows only while `processes` is on.
  class Opportunity < Brain::Extensions::Record
    include Duplicable, Promotable, Rateable

    STATUSES = %w[ ideia triagem priorizada em-andamento piloto validando entregue em-espera descartada ].freeze
    FIRST = "ideia"
    LATERALS = %w[ em-espera descartada ].freeze
    PROMOTED = "em-andamento"
    CLOSED = %w[ entregue descartada ].freeze
    KINDS = %w[ melhoria-de-processo novo-processo estruturante ].freeze

    PROCESSES = "processes"
    EDITABLE = %i[ area process kind problem suggestion gain hours_saved goal people ].freeze
    # What the events record as its state, and what a revert puts back.
    STATE_FIELDS = %w[ area process kind problem suggestion gain hours_saved goal people ].freeze

    # What puts it in a stage: it may be recorded as already discarded. One he delivered is done, not refused.
    MOVES = %w[ opportunity_added opportunity_status_changed v2_opportunity_added v2_opportunity_status ].freeze

    facts :added, :evidenced
    # Each verb's class and inverse (ADR-0003, the undo registry), as the catalog declares the commands': the undo of an
    # added opportunity is its way out of the flow (descartada, with the undo's reason; the redo brings it back to
    # ideia), of a revision the state before it, of a rename the title before, of a move the stage before, and of a
    # rating the axes, the suggestion and the reason before. Evidence only accumulates, and the promotion's node stays
    # in the plan: both are irreversible, with their reasons in the locale.
    acts :added, as: :fact, undo: ->(event, **provenance) { change_status("descartada", reason: event.undo_reason, **provenance) }
    # The promotion he made in Brain 2 decided the aim it gave (`goal`, the node it lives in now): what an agent takes
    # off takes his promotion back. What the promotion wrote of the plan itself is said where it is (the node).
    brain2_words({ v2_opportunity_updated: :revised, v2_opportunity_added: "what one was added with is no decision on each field (ADR-0003)",
      v2_opportunity_status: "every move of its stage is the owner's", v2_opportunity_scored: "Opportunity::Rateable reads it",
      v2_opportunity_evidence: "a source seen", v2_opportunity_promoted: :revised },
      fields: { title: "title", area: "area", process: "process", kind: "kind", problem: "problem", suggestion: "suggestion", gain: "gain",
        hours_saved: "hours_saved", goal: "goal", people: "people" })
    acts :revised, as: :fact, opposite: :revised, undo: ->(event, **provenance) { revert(event.particulars["before"], **provenance) }
    acts :renamed, as: :fact, opposite: :renamed, undo: ->(event, **provenance) { rename(event.particulars["before"], **provenance) }
    acts :status_changed, as: :fact, undo: ->(event, **provenance) { change_status(event.particulars["before"], reason: event.undo_reason, **provenance) }
    ends_titles "descartada", ends: MOVES, backs: MOVES

    # His word on a title is by the area it was discarded in (D-11, #70): one of the same name in another area never kept
    # the discard from standing, and his word there never holds this one.
    def title_siblings = self.class.where(area_slug:)
    acts :scored, as: :fact, undo: ->(event, **provenance) { unrate(event.particulars["before"], **provenance) }
    acts :evidenced, as: :fact, irreversible: "a evidência só se acumula: cada fonte vista fica registrada"
    # `promoted` is declared beside the promotion itself (Opportunity::Promotable).

    validates :title, :area_slug, presence: true
    validates :status, inclusion: { in: STATUSES }
    validates :kind, inclusion: { in: KINDS }

    class << self
      # Brain 2's `opportunity add`: in ideia unless the owner's voice chooses another stage. `judged` are the codes of
      # the ones like it that whoever records it said are others (Duplicable).
      def add(title:, area:, status: FIRST, reason: nil, judged: [], prov: nil, source: nil, occurred_on: nil, **fields)
        fields.assert_valid_keys(*EDITABLE)

        transaction do
          opportunity = new(title: clean_title(:added, title), evidence: [], people: [])
          opportunity.assign_fields(:added, area:, **fields)
          opportunity.status = opportunity.next_status(:added, status, reason)
          opportunity.save!

          event = opportunity.track_event :added, prov:, source:, occurred_on:,
            particulars: { after: opportunity.state.merge(status: opportunity.status).compact_blank, reason: reason.to_s.squish.presence, not_duplicate_of: judged.presence }.compact
          opportunity.update!(prov: event.prov, source: event.source)
          opportunity
        end
      end

      def clean_title(verb, value)
        title = value.to_s.strip
        Brain::Extensions.one_line?(title) ? title : raise(refusal(verb, :title_invalid, field: :title))
      end

      # What Brain 2 recorded of one, for its history (Brain::Extensions.histories).
      def retell(event) = Opportunity::Retold.events(event)
    end

    # Brain 2's `opportunity update`: what changed goes in the event, before and after. The plan nodes come only from
    # the promotion, and the title from rename. A revision that changes nothing records nothing. Its inverse is the
    # revision back to the `before` it records.
    def revise(prov: nil, source: nil, occurred_on: nil, **fields)
      fields.assert_valid_keys(*EDITABLE)

      transaction do
        before = state
        assign_fields(:revised, **fields)

        if changed?
          save!
          after = state
          changed = before.keys.reject { before[it] == after[it] }
          track_event :revised, prov:, source:, occurred_on:, particulars: { before: before.slice(*changed), after: after.slice(*changed) }
        end
      end
    end

    # A new title, with its own event, so what follows the title (the opportunity's Drive folder, spec/11 §5.3) hears
    # it. Its inverse is renaming it back.
    def rename(title, prov: nil, source: nil, occurred_on: nil)
      title = self.class.clean_title(:renamed, title)

      if title != self.title
        transaction do
          before = self.title
          update!(title:)
          track_event :renamed, prov:, source:, occurred_on:, particulars: { before:, after: title }
        end
      end
    end

    # The inverse of a revision (ADR-0003): the fields an `opportunity_revised` event changed, back to the state it
    # recorded before it. A revision's undo restores only what that event records; a field changed since stays.
    def revert(before, prov: nil, source: nil, occurred_on: nil)
      fields = before.to_h.transform_keys(&:to_s).slice(*STATE_FIELDS)

      transaction do
        prior = state.transform_keys(&:to_s)
        assign_state(fields)
        save!

        after = state.transform_keys(&:to_s)
        changed = fields.keys.select { |field| prior[field] != after[field] }
        track_event :revised, prov:, source:, occurred_on:, particulars: { before: prior.slice(*changed), after: after.slice(*changed) } if changed.any?
      end
    end

    # The inverse of a rating (ADR-0003): the axes, the suggestion flag and the reason an `opportunity_scored` event
    # recorded as its `before` go back; a first rating is undone to no rating at all. It would take the owner's
    # confirmation away, or bring one back with nobody confirming, so it takes his voice when either side is confirmed
    # (#55); an agent alone undoes only a suggestion.
    def unrate(before, prov: nil, source: nil, occurred_on: nil)
      before = before.to_h.symbolize_keys
      require_owner_gate(:scored, :unrate_gate) if [ rating, before ].any? { confirmed_rating?(it) }

      transaction do
        prior = rating
        restore_rating(before)
        save!

        after = rating
        track_event :scored, prov:, source:, occurred_on:, particulars: { before: prior.compact.presence, after: after.compact }.compact if prior != after
      end
    end

    def title_lives?(since) = status != "entregue" || events.where(action: MOVES, id: since.id..).exists?

    # Brain 2's `opportunity status`. A move to where it already is records nothing. Its inverse is the move back. One side
    # of every move is a stage only the owner chooses, so a move is his, back to ideia included (#55, D-11).
    def change_status(status, reason: nil, prov: nil, source: nil, occurred_on: nil)
      status = next_status(:status_changed, status, reason)

      if status != self.status
        refuse_over_owner(:status_changed, :status_gate) unless owner_voice?

        transaction do
          before = self.status
          update!(status:)
          track_event :status_changed, prov:, source:, occurred_on:, particulars: { before:, after: status, reason: reason.to_s.squish.presence }.compact
        end
      end
    end

    # Brain 2's `opportunity evidence`: one more source that backs the opportunity. Each source is kept once, and every
    # sighting counts. Evidence only accumulates, so it has no inverse.
    def add_evidence(source:, prov: nil, occurred_on: nil)
      source = source.to_s.strip.presence || refuse_to(:evidenced, :source_required, field: :source)

      transaction do
        update!(evidence: (evidence + [ source ]).uniq, evidence_count: evidence_count + 1)
        track_event :evidenced, prov:, source:, occurred_on:, particulars: { evidence: source, count: evidence_count }
      end
    end

    # The process it would improve, as `processes` exports it, while that extension is on (spec/11 §5.2): the link is
    # kept while it is off, and shows again when it comes back.
    def linked_process
      Brain::Extensions.find_record(process_code) if process_code
    end

    # The stage a move lands on, or the refusal (schema._validate_portfolio): a stage that exists, em-andamento only
    # once promoted, a reason for the laterals, and any stage but ideia in the owner's voice only.
    def next_status(verb, status, reason)
      status = status.to_s
      refuse_to(verb, :status_invalid, field: :status, value: status, statuses: STATUSES.join(", ")) unless status.in?(STATUSES)
      refuse_to(verb, :promotion_required, field: :status) if status == PROMOTED && !promoted?
      # The refusal names the stage as the owner reads it (pitfall 9): the same label the select and the cards show,
      # from the one source (`opportunities.stages`), never the raw enum key.
      refuse_to(verb, :reason_required, field: :reason, status: I18n.t(status, scope: "opportunities.stages")) if status.in?(LATERALS) && reason.blank?
      require_owner_gate(verb, :status_gate) unless status == FIRST
      status
    end

    # What the events record as its state.
    def state
      { title:, area: area_slug, process: process_code, kind:, problem:, suggestion:, gain:, hours_saved:, goal: goal_code, people: }
    end

    def assign_fields(verb, **fields)
      self.area_slug = Brain::Extensions::Areas.resolve(fields[:area]) if fields.key?(:area)
      self.process_code = linkable_process(verb, fields[:process]) if fields.key?(:process)
      self.kind = clean_kind(verb, fields[:kind]) if fields.key?(:kind)
      self.problem = fields[:problem].to_s.strip.presence if fields.key?(:problem)
      self.suggestion = fields[:suggestion].to_s.strip.presence if fields.key?(:suggestion)
      self.gain = fields[:gain].to_s.strip.presence if fields.key?(:gain)
      self.hours_saved = declared_hours(verb, fields[:hours_saved]) if fields.key?(:hours_saved)
      self.goal_code = intended_goal(verb, fields[:goal]) if fields.key?(:goal)
      self.people = Array(fields[:people]).compact_blank.map { Brain::Extensions::People.resolve(it) }.uniq if fields.key?(:people)
    end

    private
      # Puts back a state the events recorded (revert): each field already as the row keeps it.
      def assign_state(fields)
        self.area_slug = fields["area"] if fields.key?("area")
        self.process_code = fields["process"] if fields.key?("process")
        self.kind = fields["kind"] if fields.key?("kind")
        self.problem = fields["problem"] if fields.key?("problem")
        self.suggestion = fields["suggestion"] if fields.key?("suggestion")
        self.gain = fields["gain"] if fields.key?("gain")
        self.hours_saved = fields["hours_saved"] if fields.key?("hours_saved")
        self.goal_code = fields["goal"] if fields.key?("goal")
        self.people = fields["people"] if fields.key?("people")
      end

      # Puts back a rating the events recorded (unrate): the axes, the suggestion flag and its reason, or none of them.
      def restore_rating(before)
        self.impact = before[:impact]
        self.confidence = before[:confidence]
        self.ease = before[:ease]
        self.ice_suggested = before.fetch(:suggested, false)
        self.ice_reason = before[:reason]
      end

      # Another extension's record, by its code, only while that extension is on (spec/11 §5.4).
      def linkable_process(verb, value)
        if value.present?
          refuse_to(verb, :processes_off, field: :process) unless Brain::Extensions.on?(PROCESSES)
          Brain::Extensions.find_record(value)&.fetch("code") || refuse_to(verb, :process_missing, field: :process, value:)
        end
      end

      def clean_kind(verb, value)
        value.to_s.in?(KINDS) ? value.to_s : refuse_to(verb, :kind_invalid, field: :kind, value:, kinds: KINDS.join(", "))
      end

      # The gain in hours a month is declared, never estimated (portfolio.gain_hours): a number from zero, or nothing.
      def declared_hours(verb, value)
        hours = Float(value, exception: false) unless value.nil? || value == true || value == false
        value.nil? || (hours && hours >= 0) ? hours : refuse_to(verb, :hours_invalid, field: :hours_saved)
      end

      # The goal an idea aims at, before any promotion: it must exist.
      def intended_goal(verb, value)
        if value.present?
          node = Brain::Extensions::Planning.node(value)
          node&.level == "goal" ? node.code : refuse_to(verb, :goal_missing, field: :goal, value:)
        end
      end
  end
end
