module Processes
  # A process of one of the owner's areas (`PROC-0091`; Brain 2's `process` commands and state.Process): who owns it, who
  # runs it, how often and for how long. Its hours per month are computed, never taken as input: executions per month ×
  # the duration of one run × the number of executors, at least one (portfolio.py). Areas and people are kept by their
  # slugs. Recording one is a fact, so an agent names its source; retiring one is the owner's act, with a reason.
  class Process < Brain::Extensions::Record
    STATUSES = %w[ ativo aposentado ].freeze
    ACTIVE = "ativo"
    RETIRED = "aposentado"

    # Brain 2's state.RUNS_PER_MONTH. On demand and per event, the process says how many times a month it runs.
    RUNS_PER_MONTH = { "diaria" => 21, "semanal" => 4.33, "quinzenal" => 2.17, "mensal" => 1, "trimestral" => 1.0 / 3 }.freeze
    RECURRENCES_COUNTED = %w[ sob-demanda por-evento ].freeze
    RECURRENCES = (RUNS_PER_MONTH.keys + RECURRENCES_COUNTED).freeze

    MATURITIES = (1..5)
    LINE_BREAK = /[\r\n\u0085\u2028\u2029]/
    EDITABLE = %i[ title area owner executors recurrence per_month duration tools io pains maturity note ].freeze
    # What the events record as its state, and what a revert puts back.
    STATE_FIELDS = %w[ title area owner executors recurrence per_month duration_minutes tools io pains maturity notes ].freeze

    facts :added
    # Each verb's class and inverse (ADR-0003, the undo registry), as the catalog declares the commands': the undo of an
    # added process is its retirement (a record is never removed), of a revision the state before it, and retirement and
    # reinstatement take each other back, the reason kept.
    acts :added, as: :fact, undo: ->(event, **provenance) { retire(reason: event.undo_reason) }
    brain2_words({ v2_process_updated: :revised, v2_process_added: "what a process was added with is no decision on each field (ADR-0003)",
      v2_process_retired: "its title's ending reads it, and only the owner reinstates" },
      fields: { title: "title", area: "area", owner: "owner", executors: "executors", recurrence: "recurrence", per_month: "per_month",
        duration_min: "duration_minutes", tools: "tools", io: "io", pains: "pains", maturity: "maturity" })
    acts :revised, as: :fact, opposite: :revised, undo: ->(event, **provenance) { revert(event.particulars["before"], **provenance) }
    acts :retired, as: :owner_act, undo: ->(event, **provenance) { reinstate }
    acts :reinstated, as: :owner_act, undo: ->(event, **provenance) { retire(reason: event.particulars.dig("before", "retired_reason") || event.undo_reason) }

    ends_titles RETIRED, ends: %w[ process_retired v2_process_retired ], backs: %w[ process_added process_reinstated v2_process_added ]

    # His word on a title is by the area it was retired in (D-11, #70): a process of the same name in another area never
    # kept the retirement from standing, and his word there never holds this one.
    def title_siblings = self.class.where(area_slug:)

    validates :title, :area_slug, presence: true
    validates :status, inclusion: { in: STATUSES }

    scope :active, -> { where(status: ACTIVE) }

    class << self
      # Brain 2's `process add`: the area and people by any name the Core resolves, the duration as people type it.
      def add(title:, area:, prov: nil, source: nil, occurred_on: nil, **fields)
        fields.assert_valid_keys(*EDITABLE - %i[ title area ])

        transaction do
          process = new(status: ACTIVE)
          process.assign_fields(:added, title:, area:, **fields)
          process.save!

          event = process.track_event :added, prov:, source:, occurred_on:, particulars: { after: process.state.compact_blank }
          process.update!(prov: event.prov, source: event.source)
          process
        end
      end
    end

    # Executions per month: the recurrence's, or the count the process gives when it runs on demand or per event.
    def runs_per_month
      RUNS_PER_MONTH.fetch(recurrence) { per_month if recurrence.in?(RECURRENCES_COUNTED) }
    end

    # Brain 2's Process.hours_month, rounded to two places as Python's round() does. None while the recurrence or the
    # duration is missing.
    def hours_per_month
      if (runs = runs_per_month) && duration_minutes
        (runs * duration_minutes / 60.0 * [ executor_slugs.size, 1 ].max).round(2, half: :even)
      end
    end

    # Brain 2's portfolio.process_gaps: what an active process's registration is missing, in his order. Whether a
    # playbook document is linked is the Core's fact (DocLink); the rest of the registration is this row's.
    def registration_gaps(playbook: false)
      gaps = []
      gaps << "sem playbook" unless playbook
      gaps << "sem responsável" if owner_slug.blank?
      gaps << "sem recorrência/duração" if recurrence.blank? || duration_minutes.nil? || runs_per_month.nil?
      gaps
    end

    def active?
      status == ACTIVE
    end

    # Brain 2's `process update`: what changed goes in the event, before and after; a note is added to the notes. A
    # revision that changes nothing records nothing. Its inverse is the revision back to the `before` it records.
    def revise(prov: nil, source: nil, occurred_on: nil, **fields)
      fields.assert_valid_keys(*EDITABLE)
      refuse_to(:revised, :retired) unless active?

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

    # The inverse of a revision (ADR-0003): the fields a `process_revised` event changed, back to the state it recorded
    # before it, the notes list included (a note the revision added goes). Refused on a retired process, as a revision is.
    def revert(before, prov: nil, source: nil, occurred_on: nil)
      refuse_to(:revised, :retired) unless active?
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

    # Brain 2's `process retire`, as the owner's act (ADR-0003 class 3: dropping with a reason). Its inverse is reinstate.
    # A process already retired is refused before the gate is asked: that refusal needs nobody's yes, so whoever asks
    # reads it as it is, and is not sent to the owner's gate for an act that cannot happen.
    def retire(reason:, occurred_on: nil)
      refuse_to(:retired, :retired) unless active?
      require_owner_gate(:retired, :gate)
      reason = reason.to_s.squish.presence || refuse_to(:retired, :reason_required, field: :reason)

      transaction do
        update!(status: RETIRED, retired_reason: reason)
        track_event :retired, occurred_on:, particulars: { reason: }
      end
    end

    def reinstate(occurred_on: nil)
      require_owner_gate(:reinstated, :gate)
      refuse_to(:reinstated, :not_retired) if active?

      transaction do
        before = { status:, retired_reason: }
        update!(status: ACTIVE, retired_reason: nil)
        track_event :reinstated, occurred_on:, particulars: { before: }
      end
    end

    # What the events record as its state.
    def state
      { title:, area: area_slug, owner: owner_slug, executors: executor_slugs, recurrence:, per_month:, duration_minutes:, tools:, io:,
        pains:, maturity:, notes: }
    end

    def assign_fields(verb, **fields)
      self.title = clean_title(verb, fields[:title]) if fields.key?(:title)
      self.area_slug = Brain::Extensions::Areas.resolve(fields[:area]) if fields.key?(:area)
      self.owner_slug = fields[:owner].presence && Brain::Extensions::People.resolve(fields[:owner]) if fields.key?(:owner)
      self.executor_slugs = Array(fields[:executors]).compact_blank.map { Brain::Extensions::People.resolve(it) }.uniq if fields.key?(:executors)
      self.recurrence = clean_recurrence(verb, fields[:recurrence]) if fields.key?(:recurrence)
      self.per_month = clean_per_month(verb, fields[:per_month]) if fields.key?(:per_month)
      self.duration_minutes = clean_duration(verb, fields[:duration]) if fields.key?(:duration)
      self.tools = clean_list(fields[:tools]) if fields.key?(:tools)
      self.io = fields[:io].to_s.strip.presence if fields.key?(:io)
      self.pains = clean_list(fields[:pains]) if fields.key?(:pains)
      self.maturity = clean_maturity(verb, fields[:maturity]) if fields.key?(:maturity)
      self.notes = notes + [ fields[:note].to_s.strip ] if fields[:note].to_s.strip.present?
      refuse_to(verb, :count_required, field: :per_month, recurrence:) if recurrence.in?(RECURRENCES_COUNTED) && per_month.nil?
    end

    private
      def clean_title(verb, value)
        title = value.to_s.strip
        title.present? && !title.match?(LINE_BREAK) ? title : refuse_to(verb, :title_invalid, field: :title)
      end

      def clean_recurrence(verb, value)
        value.blank? || value.to_s.in?(RECURRENCES) ? value.presence : refuse_to(verb, :recurrence_invalid, field: :recurrence, value:, recurrences: RECURRENCES.join(", "))
      end

      # Brain 2: a number above zero.
      def clean_per_month(verb, value)
        number = Float(value, exception: false) unless value.nil? || value == true || value == false
        value.nil? || number&.positive? ? number : refuse_to(verb, :per_month_invalid, field: :per_month)
      end

      def clean_duration(verb, value)
        minutes = Brain::Extensions.minutes(value)
        minutes.nil? || minutes.positive? ? minutes : refuse_to(verb, :duration_invalid, field: :duration)
      end

      def clean_maturity(verb, value)
        value.nil? || (value.is_a?(Integer) && value.in?(MATURITIES)) ? value : refuse_to(verb, :maturity_invalid, field: :maturity)
      end

      def clean_list(values)
        Array(values).map { it.to_s.strip }.compact_blank.uniq
      end

      # Puts back a state the events recorded (revert): each field already as the row keeps it.
      def assign_state(fields)
        self.title = fields["title"] if fields.key?("title")
        self.area_slug = fields["area"] if fields.key?("area")
        self.owner_slug = fields["owner"] if fields.key?("owner")
        self.executor_slugs = fields["executors"] if fields.key?("executors")
        self.recurrence = fields["recurrence"] if fields.key?("recurrence")
        self.per_month = fields["per_month"] if fields.key?("per_month")
        self.duration_minutes = fields["duration_minutes"] if fields.key?("duration_minutes")
        self.tools = fields["tools"] if fields.key?("tools")
        self.io = fields["io"] if fields.key?("io")
        self.pains = fields["pains"] if fields.key?("pains")
        self.maturity = fields["maturity"] if fields.key?("maturity")
        self.notes = fields["notes"] if fields.key?("notes")
      end
  end
end
