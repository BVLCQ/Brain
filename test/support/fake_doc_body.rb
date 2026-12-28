# The body of a Google Doc as the Docs API's `batchUpdate` changes it, for the requests Doors::OnePager::Layout writes: what an index counts (UTF-16 units,
# and one for a table, each row and each cell), where text and a table may go, and the ranges that follow what they name. A request it does not know, or that
# lands where the API takes none, raises, and then nothing of the list is applied.
class FakeDocBody
  Unit = Struct.new(:value, :style, :bold, :bullet)

  attr_reader :revision

  def initialize(text = "")
    @units, @ranges, @revision = units("#{text}\n"), [], 1
  end

  def text = @units.filter_map { it.value if it.value.is_a?(Integer) }.pack("S*").force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8)
  def ranges = @ranges.map(&:first)
  # What a named range holds now.
  def in_range(name) = @ranges.assoc(name).then { |_, first, last| read(@units[index_of(first)..index_of(last)]) }
  # The lines of a style (`HEADING_1`, a bullet's preset), and the bold ones.
  def styled(style) = lines.select { |line| line.first.style == style || line.first.bullet == style }.map { read(it).chomp }
  def bold = lines.select { |line| line.any?(&:bold) }.map { read(it).chomp }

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
    def read(units) = units.filter_map { it.value if it.value.is_a?(Integer) }.pack("S*").force_encoding(Encoding::UTF_16LE).encode(Encoding::UTF_8)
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

    def insert_text(fields)
      at = place(fields.dig("location", "index"))
      raise "an empty text" if fields["text"].empty?
      written = units(fields["text"]).each { it.style = @units[at].style }
      @units.insert(at, *written)
    end

    def insert_table(fields)
      at = place(fields.dig("location", "index"))
      cells = Array.new(fields["rows"]) { [ Unit.new(:row), *Array.new(fields["columns"]) { [ Unit.new(:cell), Unit.new(10) ] }.flatten ] }.flatten
      @units.insert(at, Unit.new(10, @units[at].style), Unit.new(:table), *cells)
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
