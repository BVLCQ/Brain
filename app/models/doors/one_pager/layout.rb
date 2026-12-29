# What Brain writes in an empty Google Doc (Doors::OnePager), worked out from the payload alone: the requests of the Docs API's `batchUpdate`, the text
# they leave there, and the ranges they name. The agent passes the requests on and adds nothing (Brain 2's `oppdrive build`).
#
# The Doc is built from its end to its start, always at index 1, so what is already there only moves down and every index is known beforehand. An
# index counts UTF-16 units, as the Docs API does.
class Doors::OnePager::Layout
  # A Doc keeps none of the private use area, and a character that vanished would put every index after it out of place. What nobody sees leaves too.
  DROPPED = /[\ue000-\uf8ff]/
  HEADINGS = { "h3" => "HEADING_3", "h4" => "HEADING_4" }.freeze
  BULLETS = { "ul" => "BULLET_DISC_CIRCLE_SQUARE", "ol" => "NUMBERED_DECIMAL_ALPHA_ROMAN" }.freeze

  class << self
    # One line of text as a Doc takes it.
    def plain(value) = AgentText::Cleaning.line(AgentText::Cleaning.text(value).gsub(DROPPED, ""))

    # A cell: its lines, none empty, or nil.
    def cell(value) = AgentText::Cleaning.text(value).gsub(DROPPED, "").split("\n").map { plain(it) }.compact_blank.join("\n").presence

    # The simple Markdown of a Detalhamento as the lines that go: headings, items and paragraphs. Emphasis has no place in it, so its marks leave, and
    # an address is written out beside its words: what he reads before his yes is what is written.
    def lines(markdown)
      AgentText::Cleaning.text(markdown).gsub(DROPPED, "").split("\n").filter_map do |line|
        kind, text = case (line = plain(line))
        when /\A(\#{1,6})\s+(.+)\z/ then [ $1.size <= 3 ? "h3" : "h4", $2 ]
        when /\A[-*•]\s+(.+)\z/ then [ "ul", $1 ]
        when /\A\d+[.)]\s+(.+)\z/ then [ "ol", $1 ]
        else [ "p", line ]
        end
        text = plain(text.gsub(/\[([^\]]+)\]\(([^)\s]+)\)/, '\1 (\2)').gsub(/\*\*(.+?)\*\*/, '\1').gsub(/`([^`]+)`/, '\1'))
        [ kind, text ] if text.present?
      end
    end

    # Those lines as somebody types them, with no style: an item with its mark or its number. The Doc numbers each run of numbered lines from 1, whatever number he typed.
    def typed(lines)
      number = 0
      lines.map do |kind, line|
        number = kind == "ol" ? number + 1 : 0
        case kind
        when "ol" then "#{number}. #{line}"
        when "ul" then "• #{line}"
        else line
        end
      end
    end

    # The rows of a table with these after the ones they follow (`[key, label, text, the key of the row above, or nil]`): one may follow another of them.
    def joined(body, adds) = adds.reduce(body) { |rows, (*row, above)| rows.dup.insert(place(rows, adds, above), row) }

    # The place in the table for a row that follows `above`, or, while that one is not there either, the one that one follows.
    def place(rows, adds, above)
      above = adds.assoc(above)&.last while above && !rows.assoc(above)
      above ? rows.index { it[0] == above } + 1 : 0
    end
  end

  def initialize(payload)
    @title, @head, @body, @detail = payload.values_at(*Doors::OnePager::CONTENT)
  end

  # All the text of the Doc, in the order it is read.
  def text
    return "" unless @title

    [ @title, summary, *@head.map { it[1] }, *@head.map { it[2] }, *@body.flat_map { it[1..] }, detailing, *@detail.map(&:last) ].join("\n")
  end

  def ranges = [ Doors::OnePager::TITLE, *(@head + @body).map(&:first) ].map { "#{Doors::OnePager::RANGE}#{it}" }

  def requests
    @requests = []
    write_detail
    write_table(@body.map { |key, label, text| [ [ label, nil ], [ text, key ] ] })
    write_table([ @head.map { [ it[1], nil ] }, @head.map { [ it[2], it[0] ] } ])
    write_top
    @requests
  end

  # Where each row of the second table begins, and the text in it, counted from where that table does; and where the table ends. The table, each row, each cell and the end of the table take
  # one index, and a cell ends in a line end.
  def offsets = @body.each_with_index.to_h { |(key, label, _), at| [ key, [ row_offset(at), row_offset(at) + 4 + size(label) ] ] }
  def ending = row_offset(@body.size) + 1

  # The requests that put rows in the second table of a Doc that has it as Brain left it, from the last to the first, so that none moves the place of the next. `table` is where it begins.
  def adding(adds, table:)
    @requests = []
    adds.map { [ it, self.class.place(@body, adds, it.last) ] }.each_with_index.sort_by { |(_, place), at| [ place, at ] }.reverse_each do |((key, label, text), place), _|
      ask "insertTableRow", tableCellLocation: { tableStartLocation: { index: table }, rowIndex: [ place - 1, 0 ].max, columnIndex: 0 }, insertBelow: place.positive?

      at = table + row_offset(place)
      insert at + 4, text
      name key, at + 4, size(text)
      embolden at + 4, size(text), false
      insert at + 2, label
      embolden at + 2, size(label), true
    end
    @requests
  end

  private
    def row_offset(at) = 1 + @body.first(at).sum { |_, label, text| 5 + size(label) + size(text) }
    def summary = I18n.t("doors.one_pager.layout.summary")
    def detailing = I18n.t("doors.one_pager.layout.detail")

    def write_detail
      insert 1, "#{[ detailing, *@detail.map(&:last) ].join("\n")}\n"
      style 1, size(detailing), "HEADING_2"

      at = 1 + size(detailing) + 1
      @detail.chunk_while { |one, other| one[0] == other[0] && BULLETS.key?(one[0]) }.each do |run|
        length = run.sum { size(it[1]) + 1 }
        style at, length - 1, HEADINGS[run[0][0]] if HEADINGS.key?(run[0][0])
        ask "createParagraphBullets", range: range(at, length - 1), bulletPreset: BULLETS[run[0][0]] if BULLETS.key?(run[0][0])
        at += length
      end
    end

    # In a paragraph of its own, above what is there. The Docs API puts a line break before a table, so the table begins at 2, and each row and
    # each cell takes one index before what is in it.
    def write_table(rows)
      insert 1, "\n"
      style 1, 1, "NORMAL_TEXT"
      ask "insertTable", rows: rows.size, columns: rows[0].size, location: { index: 1 }

      (rows.size - 1).downto(0) do |row|
        (rows[row].size - 1).downto(0) do |column|
          text, key = rows[row][column]
          at = 5 + row * (2 * rows[row].size + 1) + 2 * column
          insert at, text
          key ? name(key, at, size(text)) : embolden(at, size(text), true)
        end
      end
    end

    def write_top
      insert 1, "#{@title}\n#{summary}\n"
      style 1, size(@title), "HEADING_1"
      style 1 + size(@title) + 1, size(summary), "HEADING_2"
      name Doors::OnePager::TITLE, 1, size(@title)
    end

    def insert(at, text) = ask("insertText", location: { index: at }, text:)
    def style(at, length, named) = ask("updateParagraphStyle", range: range(at, length), paragraphStyle: { namedStyleType: named }, fields: "namedStyleType")
    def name(key, at, length) = ask("createNamedRange", name: "#{Doors::OnePager::RANGE}#{key}", range: range(at, length))
    def embolden(at, length, bold) = ask("updateTextStyle", range: range(at, length), textStyle: { bold: }, fields: "bold")
    def range(at, length) = { startIndex: at, endIndex: at + length }
    def ask(request, **fields) = @requests << { request => fields }
    def size(text) = text.encode(Encoding::UTF_16LE).bytesize / 2
end
