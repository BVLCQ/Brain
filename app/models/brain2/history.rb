# Every Brain 2 event, kept as history (ADR-0001 §7, spec/02 §3): one Event per ledger line, action `v2_<type>` (the
# dot an underscore), its envelope in `particulars.v2` — the fields Brain 2 writes, with every key of `data`, known or
# not (L-20) — and the record it is about, when Brain has it: so a task's history and its age read from its Brain 2
# events. Messages, shares, focus plans, connectors, runs and feedback have no record and keep their code (J-02). The
# actor is the import; the presence is whoever ran it.
class Brain2::History
  # What the history of a task holds of Brain 2.
  ACTIONS = %w[ v2_action_opened v2_action_updated v2_action_closed v2_action_dropped v2_action_reopened ].freeze
  # The events whose id is a slug, a path or a run's own name, and no code though it may read as one: `p5` is a person, not PROJ-5.
  OTHER_IDS = %w[ person area artifact connector run onboarding ].freeze
  ENVELOPE = %w[ seq ts type id date actor by prov source data ].freeze

  def initialize(records)
    @records = records
    @records_by_code = {}
  end

  def write
    @records.each do |record|
      envelope = record.to_h.transform_keys(&:to_s).slice(*ENVELOPE).reject { |_, value| value.nil? }
      eventable = eventable_of(record)
      name_unread(record)

      Event.create!(action: "v2_#{record.type.to_s.tr(".", "_")}", eventable:, code: code_of(record), particulars: { "v2" => envelope },
        occurred_on: Brain2::Fold.day_of(envelope) || Current.today, prov: (record.prov if Event::PROVENANCES.include?(record.prov)),
        source: record.source&.to_s, presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name, quote: Current.quote)
    end
    claim_codes
  end

  private
    # A day that does not read is the one Brain 2 recorded, or this one where a date is needed: an event's, and its record's with it.
    def name_unread(record)
      name = record.id.presence || I18n.t("imports.fields.event", seq: record.seq)

      Brain2::Writer.unread(name, :date, rule: "date_unread") unless Brain2::Value.date(record.date.presence || record.ts)
      Brain2::Writer.unread(name, :prov) unless record.prov.blank? || Event::PROVENANCES.include?(record.prov)
    end

    def code_of(record)
      Codes.parse(record.id) if record.id.is_a?(String) && !record.type.to_s.split(".").first.in?(OTHER_IDS)
    end

    def eventable_of(record)
      family, = record.type.to_s.split(".")
      id = record.id

      case family
      when "person" then Person.find_by(slug: id.to_s)
      when "artifact" then artifact(id)
      when "area" then Area.find_by(slug: id.to_s)
      when "doc" then DocLink.find_by(target_code: Brain2::Fold.code(record.data["target"]), ref: record.data["ref"])
      else coded(code_of(record))
      end
    end

    # An artifact is named by its vault path in Brain 2, and by its original in Brain.
    def artifact(path)
      Original.find_by(code: Brain2::Writer.sources[Brain2::Writer.path_key(path.to_s)])&.artifact
    end

    def coded(code)
      return unless code

      sequence, = Codes.split(code)
      (@records_by_code[code] ||= [ model_of(sequence)&.find_by(code:) ]).first
    end

    def model_of(sequence)
      case sequence
      when "TASK" then Task
      when "DEC" then Decision
      when "WIN" then Win
      when "PROP" then Proposal
      when "ASK" then Question
      when "SRC" then Original
      when "GOAL" then Goal
      when "PROJ" then Project
      when Codes::DELIVERABLE_SEQUENCE then Deliverable
      else Brain::Extensions.registry.record_type_with_prefix(sequence)&.attributes&.fetch(:model)&.constantize
      end
    end

    # Each sequence continues after Brain 2's highest code, even for what Brain does not keep (MSG-, PUB-, FB-…): a code
    # is never handed out twice (C-04).
    def claim_codes
      @records.filter_map { code_of(it) }.uniq.each { IdSequence.claim(it) if Codes.sequence?(Codes.split(it).first) }
    end
end
