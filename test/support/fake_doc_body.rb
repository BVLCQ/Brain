# The body of a Google Doc as the Docs API's `batchUpdate` changes it, for the requests Doors::OnePager::Layout writes: what an index counts (UTF-16 units,
# and one for a table, each row, each cell and the end of a table), where text and a table may go, and the ranges that follow what they name. A request it does not know, or that
# lands where the API takes none, raises, and then nothing of the list is applied.
class FakeDocBody
  Unit = Struct.new(:value, :style, :bold, :bullet)
  # A picture in a line takes one index, and is in no text.
  PICTURE = 0xFFFC

  attr_reader :revision
  # The insertions that are only suggested, by their texts: none of them is in the text of the Doc.
  attr_reader :suggested, :struck

  def initialize(text = "")
    @units, @ranges, @revision, @suggested, @struck = units("#{text}\n"), [], 1, [], []
  end

  # What `batchUpdate` does in suggest mode with a text for the end of the body, and what somebody does with one that waits.
  def suggest(requests)
    @suggested += requests.map { |request| request.fetch("insertText").then { it.fetch("endOfSegmentLocation") && it.fetch("text") } }
    @revision += 1
  end

  def accept(text) = apply([ { "insertText" => { "endOfSegmentLocation" => {}, "text" => take_out(text) } } ])

  def refuse(text)
    take_out(text)
    @revision += 1
  end

  def text = @units.filter_map { it.value if it.value.is_a?(Integer) && it.value != PICTURE }.pack("S*").force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8)
  def ranges = @ranges.map(&:first)
  # What a named range holds now.
  def in_range(name) = @ranges.assoc(name).then { |_, first, last| read(@units[index_of(first)..index_of(last)]) }
  # The lines of a style (`HEADING_1`, a bullet's preset), and the bold ones.
  def styled(style) = lines.select { |line| line.first.style == style || line.first.bullet == style }.map { read(it).chomp }
  def bold = lines.select { |line| line.any?(&:bold) }.map { read(it).chomp }

  def bold_in?(name) = @ranges.assoc(name).then { |_, first, last| @units[index_of(first)..index_of(last)].any?(&:bold) }

  # The marked places as an agent reads them: each range's text, whether it is all there is in its cell (the title's, in its line), and the label beside or above.
  def marked
    @ranges.map do |name, first, last|
      text, cell = read(@units[index_of(first)..index_of(last)]), cell_of(index_of(first))
      around = cell ? cell_text(cell) : read(lines.find { |line| line.any? { it.equal?(first) } })
      { name:, text:, whole: around.chomp == text, label: (label_of(cell) if cell), start: index_of(first) + 1, **(cell ? { row: row_of(cell) + 1, table: table_of(cell) + 1, table_end: end_of(table_of(cell)) + 2 } : { row: nil, table: nil, table_end: nil }) }
    end
  end

  # Somebody types inside a named range, takes its name away, or has the name on the last line of the Doc.
  def type_in(name, text) = apply([ { "insertText" => { "location" => { "index" => index_of(@ranges.assoc(name)[1]) + 2 }, "text" => text } } ])

  def type_at_end(text) = apply([ { "insertText" => { "location" => { "index" => @units.size }, "text" => text } } ])

  # Somebody puts a picture inside a named range, takes the first of a character out of it, or makes its whole row bold, line ends included.
  def picture_in(name)
    @units.insert(index_of(@ranges.assoc(name)[1]) + 1, Unit.new(PICTURE))
    @revision += 1
  end

  def take_from(name, character)
    from, to = @ranges.assoc(name).last(2).map { index_of(it) }
    @units.delete_at((from..to).find { @units[it].value == character.ord })
    @revision += 1
  end

  def take_picture_from(name) = take_from(name, [ PICTURE ].pack("U"))

  def embolden_row(name)
    row = row_of(cell_of(index_of(@ranges.assoc(name)[1])))
    @units[(row + 1)..].take_while { !it.value.in?(%i[ row end ]) }.each { it.bold = true }
    @revision += 1
  end

  # Somebody takes out a line of the Doc's text.
  def erase(line)
    gone = lines.find { read(it).chomp == line }
    @units = @units.reject { |unit| gone.any? { it.equal?(unit) } }
    @revision += 1
  end

  def unname(name)
    @ranges = @ranges.reject { it.first == name }
    @revision += 1
  end

  def displace(name)
    line = lines.reverse.find { read(it).strip.present? }
    unname name
    @ranges += [ [ name, line.first, line[-2] ] ]
  end

  def type(text) = apply([ { "insertText" => { "location" => { "index" => 1 }, "text" => text } } ])

  def apply(requests)
    units, ranges = @units.map(&:dup), @ranges
    twins = @units.zip(units).to_h { |old, new| [ old.object_id, new ] }
    before = [ @units, @ranges ]
    @units, @ranges = units, ranges.map { |name, first, last| [ name, twins[first.object_id], twins[last.object_id] ] }
    requests.each { |request| request.each { |name, fields| send(name.underscore, fields) } }
    @revision += 1
  rescue StandardError
    @units, @ranges = before
    raise
  end

  private
    def units(text) = text.encode(Encoding::UTF_16LE).unpack("S*").map { Unit.new(it) }
    def read(units) = units.filter_map { it.value if it.value.is_a?(Integer) && it.value != PICTURE }.pack("S*").force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8)
    def lines = @units.select { it.value.is_a?(Integer) }.slice_after { it.value == 10 }.to_a
    def index_of(unit) = @units.index { it.equal?(unit) }

    # Only inside a paragraph: before a character, never where a table, a row or a cell begins.
    def place(index)
      at = index - 1
      raise "no paragraph at #{index}" unless at >= 0 && @units[at] && @units[at].value.is_a?(Integer)
      at
    end

    def span(range)
      from, to = range.values_at("startIndex", "endIndex")
      raise "a range of nothing at #{from}" unless from >= 1 && to > from && to <= @units.size + 1
      @units[(from - 1)...(to - 1)]
    end

    def take_out(text) = @suggested.delete_at(@suggested.index { it.include?(text) })

    # The end of the body is before its last line end. What goes in is bold as what is immediately before it, a line end included.
    def insert_text(fields)
      at = place(fields.key?("endOfSegmentLocation") ? @units.size : fields.dig("location", "index"))
      raise "an empty text" if fields["text"].empty?
      before = @units.first(at).reverse.find { it.value.is_a?(Integer) }
      written = units(fields["text"]).each { it.style, it.bold = @units[at].style, before&.bold }
      @units.insert(at, *written)
    end

    def insert_table(fields)
      at = place(fields.dig("location", "index"))
      cells = Array.new(fields["rows"]) { [ Unit.new(:row), *Array.new(fields["columns"]) { [ Unit.new(:cell), Unit.new(10) ] }.flatten ] }.flatten
      @units.insert(at, Unit.new(10, @units[at].style), Unit.new(:table), *cells, Unit.new(:end))
    end

    # The rows of the table that begins at an index, and no other place, are counted from 0. What is put there is empty.
    def insert_table_row(fields)
      cell = fields.fetch("tableCellLocation")
      from = cell.dig("tableStartLocation", "index") - 1
      raise "no table begins at #{from + 1}" unless from >= 0 && @units[from]&.value == :table
      rows = (from...end_of(from)).select { @units[it].value == :row }
      raise "no such cell" unless cell["rowIndex"].in?(0...rows.size) && cell["columnIndex"].in?(0...cells_of(rows[0]).size)

      at = fields.fetch("insertBelow") ? (rows[cell["rowIndex"] + 1] || end_of(from)) : rows[cell["rowIndex"]]
      bold = @units.first(at).reverse.find { it.value.is_a?(Integer) }&.bold
      @units.insert(at, Unit.new(:row), *Array.new(cells_of(rows[0]).size) { [ Unit.new(:cell), Unit.new(10, nil, bold) ] }.flatten)
    end

    # The cell a unit is in, by its marker, or nil outside a table.
    def cell_of(at)
      marker = at.downto(0).find { !@units[it].value.is_a?(Integer) }
      marker if marker && @units[marker].value == :cell
    end

    def cell_text(cell) = read(@units[(cell + 1)..].slice_when { |_, other| !other.value.is_a?(Integer) }.first)
    def table_of(cell) = cell.downto(0).find { @units[it].value == :table }
    def end_of(table) = @units.each_index.drop(table).find { @units[it].value == :end }
    def row_of(cell) = cell.downto(0).find { @units[it].value == :row }
    def cells_of(row) = @units.each_index.drop(row + 1).take_while { !@units[it].value.in?(%i[ row table end ]) }.select { @units[it].value == :cell }

    # At the left in a row of two, above in a row of more.
    def label_of(cell)
      row = row_of(cell)
      across = cells_of(row)
      named = across.size == 2 ? across.first : cells_of(row_of(row - 1))[across.index(cell)]
      cell_text(named).chomp
    end

    # What takes the place of a range keeps its name and its style.
    def replace_named_range_content(fields)
      raise "an empty text" if fields["text"].empty?
      held = @ranges.select { it.first == fields["namedRangeName"] }.presence || raise("no range #{fields["namedRangeName"]}")

      held.each do |range|
        from, to = range.last(2).map { index_of(it) }
        written = units(fields["text"]).each { it.style = @units[from].style }
        @units[from..to] = written
        range[1], range[2] = written.first, written.last
      end
    end

    # The whole of every paragraph it touches.
    def update_paragraph_style(fields)
      touched = span(fields["range"])
      lines.each { |line| line.each { it.style = fields.dig("paragraphStyle", "namedStyleType") } if line.any? { |unit| touched.any? { it.equal?(unit) } } }
    end

    def create_paragraph_bullets(fields)
      touched = span(fields["range"])
      lines.each { |line| line.each { it.bullet = fields["bulletPreset"] } if line.any? { |unit| touched.any? { it.equal?(unit) } } }
    end

    def update_text_style(fields) = span(fields["range"]).each { it.bold = fields.dig("textStyle", "bold") }

    def create_named_range(fields)
      named = span(fields["range"])
      @ranges += [ [ fields["name"], named.first, named.last ] ]
    end
end
