# A one-pager's payload as he reads it before his yes (Doors::OnePager): what happens, in which folder, what the agent does first, and, to be made, all
# the text of it, a line of the Doc a line (`text`, which Gate::Document draws in a box of its own). Of a sync, the text is each line that changes, before and after; of an upgrade, each new row and where it goes; of a suggestion, the suggestion.
class Doors::OnePager::Sheet
  def initialize(payload)
    @payload = payload
  end

  def make? = @payload["act"] == Doors::OnePager::MAKE

  def sync? = @payload["act"] == Doors::OnePager::SYNC
  def upgrade? = @payload["act"] == Doors::OnePager::UPGRADE
  def suggest? = @payload["act"] == Doors::OnePager::SUGGEST
  # Whether it has a text to read apart: one to write, whole or some lines of it.
  def text? = make? || (sync? && writing.any?) || (suggest? && @payload.key?("suggestion")) || (upgrade? && !@payload["sent"])

  def lines
    return sync_lines if sync?
    return suggest_lines if suggest?
    return upgrade_lines if upgrade?

    first = make? ? (@payload["doc"] ? "check" : "make") : "trash"
    said = make? ? [ *("unsure" if @payload["unsure"]), *("unsettled" if @payload["unsettled"]), *Doors::OnePager::WARNINGS.select { @payload[it] }, "looks_first", "yours_after", "sources" ] : [ *("unsettled_trash" if @payload["unsettled"]), *%w[ only_as_left for_30_days still_a_source ] ]
    [ say(first), *said.map { say(it) }, say("never"), say("knows") ]
  end

  # Each line of the Doc, in the order it is read: a row of the Resumo with its label, an item with its mark or its number.
  def text
    return changes if sync?
    return @payload["suggestion"] if suggest?
    return new_rows if upgrade?

    title, head, body, detail = @payload.values_at(*Doors::OnePager::CONTENT)
    rows = (head + body).map { |_key, label, text| "#{label}: #{text}" }

    [ title, "", heading("summary"), *rows.flat_map { it.split("\n") }, "", heading("detail"), *Doors::OnePager::Layout.typed(detail) ]
  end

  def destination
    agent = Harness.find_by(slug: @payload["agent"])&.name
    I18n.t(agent ? "by" : "nobody", scope: "doors.one_pager.sheet.destination", folder: @payload["folder"], agent:)
  end

  private
    def writing = @writing ||= Doors::OnePager.written(@payload)

    def sync_lines
      said = writing.any? ? %w[ sync only_marked all_or_none old_text ] : %w[ sync_reads ]
      [ *said.map { say(it) }, *([ say("watched") ] if writing.any? && @payload["watched"].any?), say("never"), say("knows") ]
    end

    def suggest_lines
      said = text? ? [ "suggest", *("unsure_suggestion" if @payload["unsure"]), *("restored_suggestion" if @payload["restored"]), *%w[ only_suggests at_the_end your_name ], *("suggests_watched" if @payload["watched"].any?) ] : %w[ suggest_reads ]
      [ *said, "never", "knows" ].map { say(it) }
    end

    def upgrade_lines = [ *(text? ? %w[ upgrade upgrade_only_whole upgrade_after upgrade_no_undo ] : %w[ upgrade_reads ]), "never", "knows" ].map { say(it) }

    # Each new row, where it goes, and its text, a line of it a line.
    def new_rows
      labels = (@payload["rows"] + @payload["adds"]).to_h { [ it[0], it[1] ] }
      @payload["adds"].flat_map.with_index do |(_key, label, text, above), at|
        [ *("" if at.positive?), label, above ? I18n.t("doors.one_pager.sheet.below", row: labels[above]) : I18n.t("doors.one_pager.sheet.on_top"), *text.split("\n") ]
      end
    end

    def changes
      writing.flat_map.with_index do |(_key, label, left, now), at|
        before = left.many? ? I18n.t("doors.one_pager.sheet.either", one: flat(left[0]), other: flat(left[1])) : flat(left[0])
        [ *("" if at.positive?), label, I18n.t("doors.one_pager.sheet.before", text: before), I18n.t("doors.one_pager.sheet.after", text: flat(now)) ]
      end
    end

    # A line of the Resumo with several of its own is read in one.
    def flat(text) = text.split("\n").join(" / ")

    def heading(key) = I18n.t(key, scope: "doors.one_pager.layout")

    def say(key)
      values = { name: @payload["name"], id: @payload["doc"], at: @payload[key.delete_suffix("_suggestion")].then { moment(it) if it.is_a?(String) && key.start_with?(*Doors::OnePager::WARNINGS) } }
      Gate::Line.say("doors.one_pager.sheet.#{key}", **values.slice(*I18n.t!("doors.one_pager.sheet.#{key}").scan(/%\{(\w+)\}/).flatten.map(&:to_sym)))
    end

    # A day and its hour, as the payload's shape has them.
    def moment(at)
      Gate::Line.join([ Date.strptime(at, "%d/%m/%Y"), Gate::Line.id(at.last(5)) ], " ")
    rescue Date::Error
      at
    end
end
