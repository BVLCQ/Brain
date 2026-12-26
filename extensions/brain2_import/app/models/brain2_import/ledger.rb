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
      # Messages are history only: there is no messages feature (J-02).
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
      "doc.linked" => "core", "doc.unlinked" => "core", "doc.suggested" => "core", "doc.synced" => "core",
      "doc.close_approved" => "core", "doc.closed" => "core"
    }.freeze

    # The extensions whose import entries receive records, in the order they are written: processes before the
    # opportunities that name them.
    EXTENSIONS = %w[ processes opportunities ].freeze

    # schema.REF_FIELDS and schema.ID_ENTITIES (by the type's first word): what names a record, and so may carry a
    # legacy code.
    REF_FIELDS = %w[ project deliverable goal ref link target blocked_by unblocks supersedes by process projects context not_dup not_dup_add
      duplicate_of ].freeze
    ID_TYPES = %w[ action decision delivery proposal message share focus process opportunity question progress deliverable doc feedback ].freeze

    # The verbs of the types that create a record (schema.TYPES `new`).
    CREATES = %w[ .added .opened .made .recorded .drafted .requested .planned .asked ].freeze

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
