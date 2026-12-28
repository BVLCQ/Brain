# A one-pager's payload as he reads it before his yes (Doors::OnePager): what happens, in which folder, what the agent does first, and, to be made, all
# the text of it, a line of the Doc a line (`text`, which Gate::Document draws in a box of its own).
class Doors::OnePager::Sheet
  def initialize(payload)
    @payload = payload
  end

  def make? = @payload["act"] == Doors::OnePager::MAKE

  def lines
    first = make? ? (@payload["doc"] ? "check" : "make") : "trash"
    said = make? ? [ *("unsure" if @payload["unsure"]), *Doors::OnePager::WARNINGS.select { @payload[it] }, "looks_first", "yours_after", "sources" ] : %w[ only_as_left for_30_days ]
    [ say(first), *said.map { say(it) }, say("never"), say("knows") ]
  end

  # Each line of the Doc, in the order it is read: a row of the Resumo with its label, an item with its mark.
  def text
    title, head, body, detail = @payload.values_at(*Doors::OnePager::CONTENT)
    rows = (head + body).map { |_key, label, text| "#{label}: #{text}" }

    [ title, "", heading("summary"), *rows.flat_map { it.split("\n") }, "", heading("detail"), *detail.map { |kind, line| kind.in?(%w[ ul ol ]) ? "• #{line}" : line } ]
  end

  def destination
    agent = Harness.find_by(slug: @payload["agent"])&.name
    I18n.t(agent ? "by" : "nobody", scope: "doors.one_pager.sheet.destination", folder: @payload["folder"], agent:)
  end

  private
    def heading(key) = I18n.t(key, scope: "doors.one_pager.layout")

    def say(key)
      values = { name: @payload["name"], id: @payload["doc"], at: (moment(@payload[key]) if key.in?(Doors::OnePager::WARNINGS)) }
      Gate::Line.say("doors.one_pager.sheet.#{key}", **values.slice(*I18n.t!("doors.one_pager.sheet.#{key}").scan(/%\{(\w+)\}/).flatten.map(&:to_sym)))
    end

    # A day and its hour, as the payload's shape has them.
    def moment(at)
      Gate::Line.join([ Date.strptime(at, "%d/%m/%Y"), Gate::Line.id(at.last(5)) ], " ")
    rescue Date::Error
      at
    end
end
