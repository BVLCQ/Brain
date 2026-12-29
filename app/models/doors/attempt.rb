# The door run's record (P6-01b, spec/06 §2, ADR-0007): one immutable row per run of a door through the agent — the
# first and each retry — written when the agent has answered (Doors::AgentRun). It keeps what the owner needs to trust
# the run: the door, the payload's kind and digest (the approval's: the prompt is built from the approved payload
# alone), the approval and the agent it ran under, the tools the agent was allowed, the voice that ran it, the agent's
# own report as data (never markup), the harness's denials (each refused tool, as data), the read-back's comparison
# (sizes and digests, never the text) and the verdict with Brain's words. Never the payload's content: the approval
# holds its digest, and the door's own record holds the content (pitfall 58).
#
# `ok` only when the agent exited cleanly, its answer is one JSON document saying `ok`, and every compare of the
# payload's kind matches (KINDS); anything else is `falhou`, with Brain's words — never what the agent printed (L-07)
# — and the agent's own message kept as data in the report, capped. A failed attempt that named the file it left has a
# retry (#retry): a NEW run under the same approval and payload, never a silent second write.
class Doors::Attempt < ApplicationRecord
  include Eventable

  STATUSES = %w[ ok falhou ].freeze

  # The payload kinds the runner knows, each with the tools that read its write back, by operation (the segment after
  # the last `__` of the connector's name, as Connections::Probe reads capabilities): a door whose list lacks one of
  # them cannot read its write back, and refuses before anything starts. `drive_file` (`title`, `content`): P0-07
  # rule 1 — the reported `size` (get_file_metadata) with the content's bytes, the reported `text`
  # (download_file_content) with the content. `drive_doc` (`title`, `content`, `folder`, `document`, `expects`,
  # `create_if_gone`): a Google Doc created once and rewritten in place (J-09), its text (read_doc) with the content. The agent looks before it writes
  # (get_file_metadata says it is in the trash), and writes over no revision but the one expected.
  DRIVE_FILE, DRIVE_DOC = "drive_file", "drive_doc"
  # `calendar_events`, `calendar_look` and `calendar_removal` are the calendar's (Doors::Calendar): a turn that writes, one that only looks, and
  # one with nobody present that only takes out.
  # `drive_folder`, `drive_folder_look` and `drive_folder_name` are an opportunity's folder's (Doors::Folder), in turns too.
  # `one_pager`, `one_pager_text`, `one_pager_rows`, `one_pager_suggestion` and `one_pager_look` are an opportunity's one-pager's (Doors::OnePager): created empty, then written, its Resumo kept in step, and a suggestion left in it.
  # `source_copy`, `source_copy_shelf` and `source_copy_look` are of the copy of a document of an opportunity's in the Fontes of its folder (Doors::Copy).
  IN_TURNS = [ Doors::Calendar, Doors::Folder, Doors::OnePager, Doors::Copy ].freeze
  KINDS = { DRIVE_FILE => %w[ get_file_metadata download_file_content ],
    DRIVE_DOC => %w[ get_file_metadata read_doc update_doc create_file ] }.merge(*IN_TURNS.map { it::KINDS }).freeze
  # What each kind's payload carries, as text, for its write to be one: refused before anything starts when missing.
  REQUIRED = { DRIVE_FILE => %w[ title content ], DRIVE_DOC => %w[ title content ] }.freeze
  # Why a Doc was left as it is, as the agent answers it: another revision than the expected one, or no Doc there.
  LEFT = %w[ mudou sumiu ].freeze
  # A Google file's id. It goes into the next payload and into a link, so nothing else is taken for one.
  DOC_ID = /\A[A-Za-z0-9_-]{10,200}\z/
  # The tool a retry replaces the failed attempt's file with, before writing again (a Drive create is not idempotent).
  RETRY_TOOL = "trash_file"

  # What the agent's answer may carry: an id, a link, its own message — each capped, so an answer that rambles is no
  # answer Brain reads whole, and none with a control character (C0, DEL) is taken for one.
  ID_MAX = 200
  LINK_MAX = 500
  MESSAGE_MAX = 500
  UNPRINTABLE = /[\u0000-\u0008\u000b-\u001f\u007f]/
  # The scan of an answer for its document is capped (Connections::Probe::SCAN_MAX): an answer that pads the
  # document past it is no answer Brain reads, so the work on agent-controlled text stays bounded.
  SCAN_MAX = Connections::Probe::SCAN_MAX

  acts :succeeded, :failed, as: :fact

  # The turns he may ask for with no yes to them apart (J-08, Doors::AgentRun.interactive): one that gives another name to what Brain named, and the looks around it.
  FREE = [ Doors::Folder::NAME, Doors::Folder::LOOK ].freeze

  # Every run is approved item by item, but the one Auto-sync does by itself (P-11, Doors::Calendar::Removal) and those of FREE. A door under a standing
  # approval (J-05, P6-06b) relaxes this too.
  belongs_to :approval, optional: true
  belongs_to :harness
  belongs_to :retry_of, class_name: "Doors::Attempt", optional: true
  # The run's declaration in the egress register (P6-01c), written before the agent started: the attempt names it.
  # nil only on attempts written before the register carried door runs.
  belongs_to :egress_entry, optional: true

  scope :ok, -> { where(status: "ok") }
  scope :looks, -> { where(kind: IN_TURNS.map { it::LOOK }) }
  # The runs that did what he approved: one that only looked did nothing yet, and one with more turns to come did a part.
  scope :sent, -> { ok.where.not(kind: IN_TURNS.map { it::LOOK }).where("json_extract(read_back, '$.more') IS NULL") }

  validates :door, :kind, :payload_digest, :status, presence: true
  validates :status, inclusion: { in: STATUSES }
  validates :presence, inclusion: { in: Current::PRESENCES }
  validates :approval, presence: true, unless: -> { presence == "unattended" || kind.in?(FREE) }
  validate :tools_are_a_list, :report_is_a_mapping, :denials_are_a_list, :read_back_is_a_mapping

  class << self
    # The module of the kinds a payload takes turns through, or nil.
    def in_turns(kind) = IN_TURNS.find { it.kind?(kind) }

    # The tools of the door's list that the one turn of a file or of a Doc needs, and no other. A file is trashed only to replace what a failed
    # attempt left (`again`); a Doc never is (J-09): it is made, or the one there is is rewritten.
    def tools(listed, payload, again: false)
      needed =
        case payload["kind"]
        when DRIVE_FILE then [ "create_file", *KINDS[DRIVE_FILE], *(RETRY_TOOL if again) ]
        when DRIVE_DOC then [ "read_doc", *(%w[ get_file_metadata update_doc ] if payload["document"]), *("create_file" if payload["document"].nil? || payload["create_if_gone"]) ]
        end
      listed.select { it.to_s.split("__").last.in?(needed) }
    end

    # Whether the runner knows how to hand this over: a kind he can approve, with what it carries.
    def payload?(payload, by_id: [])
      return false unless payload.is_a?(Hash)
      return Doors::Calendar.shaped?(payload, by_id:) if payload["kind"] == Doors::Calendar::KIND
      return Doors::Folder.shaped?(payload) if payload["kind"] == Doors::Folder::KIND
      return Doors::OnePager.shaped?(payload) if payload["kind"] == Doors::OnePager::KIND
      return Doors::Copy.shaped?(payload) if payload["kind"] == Doors::Copy::KIND

      REQUIRED.key?(payload["kind"]) && REQUIRED[payload["kind"]].all? { payload[it].is_a?(String) && payload[it].present? }
    end

    # Reads the session's result into the row, with its event, in one transaction. `payload` is the approved payload
    # (the digest is the approval's), `tools` the list the agent ran under, `retry_of` the attempt this one takes
    # up. The answer is the agent's text: parsed tolerantly (prose and fences around the document are fine), judged
    # strictly (a `status`, and for a written file the id, the size and the text it read back), and never trusted:
    # `ok` only when the agent exited cleanly and every compare matches. `kind` is the turn's, when it is not the payload's, and `more` says that other turns of the same yes follow it. `wary` is a look's with nobody present (Doors::Calendar.judge).
    def read(result, door:, payload:, approval:, harness:, tools:, kind: payload.fetch("kind"), retry_of: nil, more: false, wary: false, prov: nil, source: nil, egress_entry: nil, payload_digest: approval.payload_digest)
      new(door: door.door, kind:, payload_digest:, approval:, harness:, tools:, egress_entry:,
        presence: Current.presence, actor_kind: Current.actor_kind, actor_name: Current.actor_name, session: result.session,
        retry_of:, **judgement(result, payload, kind, door.door, wary:)).tap do |attempt|
        attempt.read_back = attempt.read_back.merge("more" => true) if more
        attempt.transaction do
          attempt.save!
          # The drawer words a retry apart (activities.variants attempt_failed retry, attempt_succeeded retry), by the
          # event's `retry`; the event carries the door and the kind, never the payload's content (pitfall 58).
          particulars = { door: attempt.door, kind: attempt.kind, retry: retry_of.present? }
          if attempt.ok?
            attempt.track_event :succeeded, prov:, source:, particulars:
          else
            attempt.track_event :failed, prov:, source:, particulars:
          end
        end
      end
    end

    # Of these events of his calendar (Doors::Calendar), by their ids: those some run of the door read there, and those one wrote as it was
    # asked to, which alone are Brain's to take out. `by` is the agent that read them, or any.
    def read_there(door, ids, by: Harness.all)
      told("$.events").where(door:, harness: by).where("json_extract(told.value, '$.id') IN (?)", ids).distinct.pluck(Arel.sql("json_extract(told.value, '$.id')"))
    end

    def written_there(door, ids) = told("$.written").where(door:).where("told.value IN (?)", ids).distinct.pluck(Arel.sql("told.value"))

    # Of these folders, one-pagers or copies, by their ids: those some look of the door read there (Doors::Folder, Doors::OnePager, Doors::Copy).
    def folders_there(door, ids) = listed_there("$.folders", door, ids)
    def docs_there(door, ids) = listed_there("$.docs", door, ids)
    def copies_there(door, ids) = %w[ $.shelves $.files ].flat_map { listed_there(it, door, ids) }

    private
      def listed_there(list, door, ids) = told(list).where(door:).where("json_extract(told.value, '$.id') IN (?)", ids).distinct.pluck(Arel.sql("json_extract(told.value, '$.id')"))

      # The runs, each with every item of this list of its report.
      def told(list) = from(sanitize_sql([ "doors_attempts, json_each(doors_attempts.report, ?) AS told", list ]))

      # The verdict on a result: Brain's words for a failure, the report as data, the denials as data, the compare.
      def judgement(result, payload, kind, door, wary: false)
        denials = result.denials.map { { "tool" => it.tool, "detail" => it.detail }.compact }
        return judgement_in_turns(result, payload, door, kind:, wary:).merge(denials:) if in_turns(kind)

        unless result.ok
          return failed(I18n.t(result.timed_out ? "doors.agent_run.failures.timed_out" : "doors.agent_run.failures.exit", code: result.exit_code), denials:)
        end

        document = document_in(result.text)
        unless document.is_a?(Hash) && STATUSES.include?(document["status"])
          return failed(I18n.t("doors.agent_run.failures.unreadable"), denials:)
        end

        if payload["kind"] == DRIVE_DOC && (document["status"] == "ok" || LEFT.include?(document["reason"]))
          compared_doc(document, payload, denials)
        elsif document["status"] == "falhou"
          failed(I18n.t("doors.agent_run.failures.agent_failed"), denials:,
            report: { "status" => "falhou", "message" => text_in(document["message"], MESSAGE_MAX) }.compact)
        else
          compared(document, payload.fetch("content"), denials)
        end
      end

      def judgement_in_turns(result, payload, door, kind:, wary:)
        turns = in_turns(kind)
        if result.ok
          document = document_in(result.text)
          document = nil unless document.is_a?(Hash) && STATUSES.include?(document["status"])
          if turns == Doors::Folder
            turns.judge(document, payload, kind:, known: ->(ids) { folders_there(door, ids) })
          elsif turns == Doors::OnePager
            turns.judge(document, payload, kind:, known: ->(ids) { docs_there(door, ids) })
          elsif turns == Doors::Copy
            turns.judge(document, payload, kind:, known: ->(ids) { copies_there(door, ids) })
          else
            turns.judge(document, payload, kind:, wary:, known: ->(ids) { read_there(door, ids) })
          end
        else
          reasons = kind == turns::LOOK ? %i[ look_timed_out look_exit ] : %i[ timed_out exit ]
          turns.failed(result.timed_out ? reasons.first : reasons.last, code: result.exit_code)
        end
      end

      # A Doc, read back after the write, or as the agent found it when it left it alone. Its text is compared whole but for
      # the line ends at its end, which a Doc always has one of; what is no text of it (its look, its comments, somebody's
      # suggestions) is not compared, and the row says so. One left alone that holds the content already is what an earlier
      # run wrote and never got to say.
      def compared_doc(document, payload, denials)
        file, left = document["file"].is_a?(Hash) ? document["file"] : {}, (document["reason"] if document["status"] == "falhou")
        id, revision, text = text_in(file["id"], ID_MAX), text_in(file["revision"], ID_MAX), file["text"]
        report = { "status" => document["status"], "reason" => left, "file" => { "id" => (id if id&.match?(DOC_ID)), "revision" => revision }.compact.presence }.compact
        words = ->(key) { I18n.t("doors.agent_run.failures.doc.#{key}") }

        return failed(words.(:gone), denials:, report: report.except("file")) if left == "sumiu"
        return failed(words.(:other), denials:, report: report.except("file")) if payload["document"] && !payload["create_if_gone"] && report.dig("file", "id") != payload["document"]
        return failed(words.(:unread), denials:, report:) unless report.dig("file", "id") && text.is_a?(String)

        expected, found = [ payload.fetch("content"), text ].map { it.sub(/\n+\z/, "") }
        read_back = { "text" => { "match" => found == expected, "expected_digest" => Approval.digest(expected), "found_digest" => Approval.digest(found) },
          "not_compared" => %w[ formatting comments suggestions ] }

        if found != expected
          failed(words.(left ? :changed : :mismatch), denials:, report:, read_back:)
        elsif revision.nil?
          failed(words.(:unread), denials:, report:, read_back:)
        else
          { status: "ok", message: nil, denials:, report: report.merge("status" => "ok"), read_back: }
        end
      end

      # A write the agent says went well, read back and compared with the content (P0-07 rule 1). The read-back text
      # is never kept: the sizes, and each text's digest.
      def compared(document, content, denials)
        file = document["file"]
        id, link, size, text = (file.is_a?(Hash) ? [ file["id"], file["link"], file["size"], file["text"] ] : nil)
        report = { "status" => "ok", "file" => { "id" => text_in(id, ID_MAX), "link" => text_in(link, LINK_MAX) }.compact }

        unless report["file"]["id"] && size.is_a?(Integer) && size >= 0 && text.is_a?(String)
          return failed(I18n.t("doors.agent_run.failures.no_read_back"), denials:, report:)
        end

        read_back = { "size" => { "expected" => content.bytesize, "found" => size },
          "text" => { "match" => text == content, "expected_digest" => Approval.digest(content), "found_digest" => Approval.digest(text) } }

        if size != content.bytesize
          failed(I18n.t("doors.agent_run.failures.size_mismatch", expected: content.bytesize, found: size), denials:, report:, read_back:)
        elsif text != content
          failed(I18n.t("doors.agent_run.failures.text_mismatch"), denials:, report:, read_back:)
        else
          report["file"]["size"] = size
          { status: "ok", message: nil, denials:, report:, read_back: }
        end
      end

      def failed(message, denials:, report: {}, read_back: {})
        { status: "falhou", message:, denials:, report:, read_back: }
      end

      # A string of the answer Brain keeps: whole, within the cap, with no control character — or nothing.
      def text_in(value, max)
        value if value.is_a?(String) && value.present? && value.length <= max && !value.match?(UNPRINTABLE)
      end

      # The document in the answer, whole or inside the prose and fences around it: the first `{` whose braces close
      # into something that parses as one JSON object (Connections::Probe#document_in's twin; a third use extracts
      # it, the evidence rule). The scan works on the first SCAN_MAX characters only.
      def document_in(answer)
        return unless answer.valid_encoding?

        answer = answer.first(SCAN_MAX)
        answer.length.times do |at|
          next unless answer[at] == "{"

          depth = 0
          in_string = false
          escaped = false
          answer[at..].each_char.with_index do |char, offset|
            if in_string
              if escaped then escaped = false
              elsif char == "\\" then escaped = true
              elsif char == "\"" then in_string = false
              end
              next
            end

            case char
            when "{" then depth += 1
            when "}" then depth -= 1
            when "\"" then in_string = true
            end

            next unless depth.zero?

            parsed = parse(answer[at, offset + 1])
            return parsed if parsed
          end
        end

        nil
      end

      def parse(candidate)
        JSON.parse(candidate) if candidate
      rescue JSON::ParserError
        nil
      end
  end

  # Like every event, an attempt's row is never changed once written: a retry is a new row.
  def readonly?
    persisted? || super
  end

  def ok? = status == "ok"
  def falhou? = status == "falhou"

  # The file the agent reported it wrote, if it named one.
  def file_id
    report.dig("file", "id")
  end

  # The digest of the text the agent read there, if it read one.
  def found_text = read_back.dig("text", "found_digest")

  # Whether Tentar de novo has something to take up: a failed attempt that named the file it left. One that named
  # none cannot be retried — a second create could duplicate what Brain cannot name (J-09) — and the owner checks
  # Drive and sends again. The retry of a retry is the new attempt's. A Doc has none: a retry trashes what was left, and a
  # Doc keeps its link (J-09), so it is sent again on a new yes, over what the last run found (Export::Drive).
  def retryable?
    falhou? && kind == DRIVE_FILE && file_id.present?
  end

  # The retry (spec/06 §2): a NEW run with the same payload, under the same approval, whose prompt names this
  # attempt's file. `payload` is handed again, and the runner refuses one whose digest is not this attempt's. Answers
  # the new attempt.
  def retry(payload:, **options)
    Doors::AgentRun.call(door, payload:, retry_of: self, **options)
  end

  private
    def tools_are_a_list
      errors.add(:tools, :invalid) unless tools.is_a?(Array) && tools.all?(String)
    end

    def report_is_a_mapping
      errors.add(:report, :invalid) unless report.is_a?(Hash)
    end

    def denials_are_a_list
      errors.add(:denials, :invalid) unless denials.is_a?(Array) && denials.all? { it.is_a?(Hash) && it["tool"].is_a?(String) }
    end

    def read_back_is_a_mapping
      errors.add(:read_back, :invalid) unless read_back.is_a?(Hash)
    end
end
