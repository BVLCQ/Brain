module Brain2Import
  # Brain 2's ledger, `vault/PROCESSED/_ledger/events.jsonl` (spec/09 §2, core.read_events): one JSON object per line,
  # split on "\n" only, because strings keep U+2028, U+2029, U+0085 and U+000C raw and `lines`/`splitlines` would cut
  # them. A blank line is skipped, as Brain 2 skips it. A line that is not UTF-8, not JSON, or not an object stops the
  # whole import, naming its line number: there is no partial import.
  class Ledger
    PATH = "vault/PROCESSED/_ledger/events.jsonl"

    # Every Brain 2 event type at the oracle's pin (schema.TYPES, 67 since `cedf8dd`, Q-08) and where its records go:
    # the Core's import, an extension's import entry, or nowhere but history. Every event, whatever its destination,
    # is also kept as `v2_<type>` history; a type not listed here (a newer Brain 2's) is kept as history only.
    TYPES = {
      "person.added" => "core", "person.updated" => "core", "person.merged" => "core",
      "action.opened" => "core", "action.updated" => "core", "action.closed" => "core", "action.dropped" => "core",
      "action.reopened" => "core",
      "decision.made" => "core", "decision.superseded" => "core",
      "delivery.recorded" => "core",
      # The deliverable's state is goals.md's (planning.py reads the checkbox); the event is its history.
      "deliverable.updated" => "history",
      "artifact.added" => "core",
      "proposal.opened" => "core", "proposal.accepted" => "core", "proposal.rejected" => "core", "proposal.superseded" => "core",
      "progress.declared" => "core", "plan.changed" => "core",
      "onboarding.finished" => "history",
      # Messages, shares, focus plans, connectors' and agents' runs are history only: there is no messages feature (J-02).
      "message.drafted" => "history", "message.approved" => "history", "message.sent" => "history", "message.failed" => "history",
      "message.cancelled" => "history",
      "share.requested" => "history", "share.approved" => "history", "share.published" => "history", "share.cancelled" => "history",
      "focus.planned" => "history", "focus.approved" => "history", "focus.applied" => "history", "focus.removed" => "history",
      "connector.pulled" => "history", "connector.failed" => "history", "connector.forgotten" => "history",
      "run.completed" => "history",
      "question.asked" => "core", "question.answered" => "core", "question.applied" => "core", "question.dropped" => "core",
      # Feedback to the framework is the Core's feedback door, which keeps no state of its own yet: history only.
      "feedback.added" => "history", "feedback.revised" => "history", "feedback.approved" => "history", "feedback.pushed" => "history",
      "feedback.synced" => "history", "feedback.failed" => "history", "feedback.withdrawn" => "history",
      "feedback.retracted" => "history",
      "ids.migrated" => "history",
      "area.added" => "core", "area.updated" => "core",
      "process.added" => "processes", "process.updated" => "processes", "process.retired" => "processes",
      "opportunity.added" => "opportunities", "opportunity.updated" => "opportunities", "opportunity.status" => "opportunities",
      "opportunity.scored" => "opportunities", "opportunity.evidence" => "opportunities", "opportunity.promoted" => "opportunities",
      "doc.linked" => "core", "doc.unlinked" => "core",
      # What the agent proposed for a document, and its closing in Drive. The links are written from the whole history (CoreImport.finish).
      "doc.suggested" => "history", "doc.synced" => "history", "doc.close_approved" => "history", "doc.closed" => "history"
    }.freeze

    # The extensions whose import entries receive records, in the order they are written: processes before the
    # opportunities that name them.
    EXTENSIONS = %w[ processes opportunities ].freeze

    # schema.REF_FIELDS and schema.ID_ENTITIES (by the type's first word): what names a record, and so may carry a
    # legacy code.
    REF_FIELDS = %w[ project deliverable goal ref link target blocked_by unblocks supersedes by process projects context not_dup not_dup_add
      duplicate_of ].freeze
    ID_TYPES = %w[ action decision delivery proposal message share focus process opportunity question progress deliverable doc feedback ].freeze

    # The types whose id is a slug, a path or a run's own name, though it may read as a code (`p5511999998888`): nothing is numbered after it.
    OTHER_IDS = %w[ person area artifact connector run onboarding ].freeze

    # The verbs of the types that create a record (schema.TYPES `new`).
    CREATES = %w[ .added .opened .made .recorded .drafted .requested .planned .asked ].freeze

    # The rule that names each kind of event that becomes no record, by the first word of its types.
    HISTORY = { "deliverable" => "history_deliverable", "onboarding" => "history_onboarding", "message" => "history_message", "share" => "history_share",
      "focus" => "history_focus", "connector" => "history_connector", "run" => "history_run", "feedback" => "history_feedback", "ids" => "history_ids",
      "doc" => "history_doc" }.freeze

    # What Brain 2 writes on an event (core.FIELD_ORDER). History keeps these alone (L-20), so any other is named.
    FIELDS = %w[ seq ts type id date actor by prov source data ].freeze

    # The types whose record is made or found by the event's own `id`.
    NAMED = TYPES.reject { |type, to| to == "history" || type == "plan.changed" || type.start_with?("doc.") }.keys.to_set.freeze

    # A code with a number nobody reached: the next one of its kind comes after it, and would have none.
    ENDLESS = /\d{10}/

    attr_reader :records

    def self.read(path)
      new(File.binread(path))
    end

    def initialize(bytes)
      @records = parse(bytes.to_s.b)
    end

    def destination(record)
      TYPES.fetch(record["type"].to_s, "history")
    end

    # The records of a destination as Brain 2 folds them (schema.normalize_event): legacy codes in the id and in the
    # fields that name records read as the current ones. History keeps the envelope as it was written.
    def for(destination)
      records.select { self.destination(it) == destination }.map { normalized(it) }
    end

    def counts
      records.map { it["type"].to_s }.tally.sort.to_h
    end

    # The types of event this Brain does not know: theirs stay in the history alone.
    def unknown_types
      records.map { it["type"].to_s }.uniq - TYPES.keys
    end

    # What the events say that no record of Brain takes, each `{ "record", "rule" }`: his page says it before his yes.
    def left
      [ *only_in_history, *approvals_of_promotions, *unknown_types.map { { "record" => it, "rule" => "event_type_unknown" } }, *unknown_fields ]
    end

    # An event that makes or changes a record and does not say which, or that does not say what it is, stops the import before he is asked. So
    # does one written as Brain 2 writes none, by its record and what of it is not: no record is made of that.
    def refuse_unfit
      records.each do |record|
        if !record["type"].is_a?(String) || record["type"].blank? || (NAMED.include?(record["type"]) && record["id"].blank?)
          type = record["type"].presence_in(TYPES.keys) || I18n.t("brain2_import.no_type")
          raise Brain::Extensions::Refused.new(:import_event_unnamed, field: "ledger", seq: (record["seq"] || "?").to_s, type:)
        elsif (field = unfit(record))
          raise Brain::Extensions::Refused.new(:import_value_unknown, field: "ledger", record: name_of(record).truncate(60), name: I18n.t(field, scope: "brain2_import.fields"))
        end
      end
    end

    # A person's name as the history leaves it, or nil when it never added them.
    def name_of_person(slug)
      records.select { it["type"].in?(%w[ person.added person.updated ]) && it["id"] == slug && it["data"].is_a?(Hash) }.filter_map { it["data"]["name"].presence }.last
    end

    # How many records name a record by a legacy code (`A-0146`, `G1`, `P3.2`): read as the current one (C-04).
    def legacy_codes
      records.count { it != normalized(it) }
    end

    # Codes two records created (none expected): the check report lists them.
    def conflicts
      created = records.select { it["type"].to_s.end_with?(*CREATES) }.map { normalized(it)["id"] }.compact
      created.tally.select { |_, count| count > 1 }.keys
    end

    private
      def unfit(record)
        type, id, data = record.values_at("type", "id", "data")

        if !OTHER_IDS.include?(type.split(".").first) && Brain::Extensions.code(id.to_s).to_s.match?(ENDLESS) then :id
        elsif (NAMED.include?(type) || type == "plan.changed" || type.start_with?("doc.")) && !(data.nil? || data.is_a?(Hash)) then :data
        elsif type == "doc.linked" then %w[ target ref ].find { !data.to_h[it].is_a?(String) || data[it].blank? }
        end
      end

      def only_in_history
        kept = records.select { TYPES[it["type"].to_s] == "history" }
        [ *kept.map { { "record" => name_of(it), "rule" => HISTORY.fetch(it["type"].split(".").first) } },
          *kept.select { evidence_of_deliverable?(it) }.map { { "record" => name_of(it), "rule" => "history_deliverable_evidence" } } ].uniq
      end

      # The state is the plan's, and the plan has no place for what was written beside it.
      def evidence_of_deliverable?(record)
        record["type"] == "deliverable.updated" && record["data"].is_a?(Hash) && record["data"]["evidence"].present?
      end

      # Brain 2 keeps his yes to a promotion with the plan's change, which the plan's history shows; one written here is on no page.
      def approvals_of_promotions
        records.select { it["type"] == "opportunity.promoted" && it["data"].is_a?(Hash) && it["data"]["approval"].present? }
          .map { { "record" => name_of(it), "rule" => "promotion_approval" } }.uniq
      end

      def unknown_fields
        records.flat_map { |record| (record.keys - FIELDS).map { { "record" => "#{name_of(record)}: #{it}", "rule" => "event_fields" } } }.uniq
      end

      def name_of(record) = code(record["id"]).presence&.to_s || I18n.t("brain2_import.event", seq: record["seq"])

      def normalized(record)
        data = record["data"].is_a?(Hash) ? record["data"].to_h { |key, value| [ key, REF_FIELDS.include?(key) ? code(value) : value ] } : record["data"]
        id = ID_TYPES.include?(record["type"].to_s.split(".").first) ? code(record["id"]) : record["id"]

        record.merge("id" => id, "data" => data)
      end

      def code(value)
        case value
        when Array then value.map { code(it) }
        when String then Brain::Extensions.code(value) || value
        else value
        end
      end

      # Split as bytes, so a line that is not UTF-8 is found and named instead of breaking the split.
      def parse(bytes)
        bytes.split("\n".b).each_with_index.filter_map do |line, index|
          line.force_encoding(Encoding::UTF_8)
          read_line(line, index + 1) unless line.valid_encoding? && line.match?(/\A[[:space:]]*\z/)
        end
      end

      def read_line(line, number)
        unreadable(number, "UTF-8") unless line.valid_encoding?
        JSON.parse(line, allow_nan: true).tap { unreadable(number, "objeto") unless it.is_a?(Hash) }
      rescue JSON::ParserError
        unreadable(number, "JSON")
      end

      def unreadable(number, reason)
        raise Brain::Extensions::Refused.new(:import_line_unreadable, field: "ledger", line: number, reason:)
      end
  end
end
