module Brain2Import
  # What he marked on Brain 2's own screens that it has not taken into its history (harvest.py): a box of FRESH/todo.md, and the
  # `status` of a task's or an opportunity's sheet. Brain 2 takes them in when it opens and then writes its screens again, so what
  # is still only there is lost with the folder. `.render-state.json` says how Brain 2 wrote each one: what differs from it is his.
  class Marks
    TODO = "todo.md"
    SHEETS = %w[ records/actions records/opportunities ].freeze
    STATE = ".render-state.json"

    BOX = /^\s*-\s+\[( |x|X)\]\s+.*?\b(TASK-\d{4,}|A-\d{4,})\b/
    STATUS = /^status:\s*"?([^"\n]+?)"?\s*$/
    CLOSED = %w[ feita descartada ].freeze

    def initialize(folder, ledger)
      @folder, @ledger = folder, ledger
    end

    # Each `{ "record", "rule" }`: the codes marked, and the screens themselves when they do not read or do not say how they were written.
    def left
      return [] if screens.empty?

      codes = (boxes + sheets).uniq.map { { "record" => it, "rule" => "marks_uncollected" } }
      sure? ? codes : [ *codes, { "record" => Folder::FRESH.delete_prefix("vault/"), "rule" => "marks_unsure" } ]
    end

    private
      def screens
        @screens ||= [ TODO, *SHEETS.flat_map { @folder.screens(it) } ].index_with { @folder.screen(it) }.reject { |_, text| text == "" }
      end

      def sure? = written.is_a?(Hash) && screens.values.all?

      # What Brain 2 wrote: `{ "todo" => { code => ticked }, "records" => { code => status } }`.
      def written
        return @written if defined?(@written)

        @written = JSON.parse(@folder.screen(STATE).presence || "null")
      rescue JSON::ParserError
        @written = nil
      end

      def written_as(part, code)
        written[part][code] if written.is_a?(Hash) && written[part].is_a?(Hash)
      end

      # A box that is not as it was written, nor as the history has the task.
      def boxes
        screens[TODO].to_s.split("\n").filter_map do |line|
          next unless (match = BOX.match(line))

          code, ticked = Brain::Extensions.code(match[2]), match[1] != " "
          code if states.key?(code) && ticked == states[code] && written_as("todo", code) != ticked
        end
      end

      def sheets
        screens.except(TODO).filter_map do |path, text|
          code, status = File.basename(path, ".md"), fold(text.to_s[STATUS, 1])
          before = written_as("records", code)
          code if states.key?(code) && status.present? && status != fold(before) && !as_in_history?(states[code], status, known: before.present?)
        end
      end

      # A task's sheet has more words than its history has states, so one Brain 2 did not say how it wrote is compared by open or closed.
      def as_in_history?(state, status, known:)
        case state
        when String then fold(state) == status
        when true then !known && CLOSED.exclude?(status)
        else CLOSED.include?(status)
        end
      end

      # Each task, open or not, and each opportunity's status, as the history leaves them.
      def states
        @states ||= @ledger.records.each_with_object({}) do |record, states|
          code, data = Brain::Extensions.code(record["id"].to_s), record["data"]
          case record["type"]
          when "action.opened", "action.reopened" then states[code] = true
          when "action.closed", "action.dropped" then states[code] = false
          when "opportunity.added", "opportunity.status" then states[code] = (data["status"].to_s if data.is_a?(Hash)).presence || "ideia"
          end
        end
      end

      def fold(value) = value.to_s.unicode_normalize(:nfkd).gsub(/\p{Mn}/, "").squish.downcase
  end
end
