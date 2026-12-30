# The QR code of the address that lets a phone in (ADR-0035 item 7), drawn here: what it says is a secret, so no service and no page of
# somebody else's sees it. ISO/IEC 18004 with the text as bytes, at error correction M, up to version 12, which holds the longest address
# there may be (Phone::Way::ADDRESS). Nothing more of the standard is here.
class Phone::Qr
  # For each version: the correction bytes of a block, and how many blocks.
  VERSIONS = { 1 => [ 10, 1 ], 2 => [ 16, 1 ], 3 => [ 26, 1 ], 4 => [ 18, 2 ], 5 => [ 24, 2 ], 6 => [ 16, 4 ], 7 => [ 18, 4 ], 8 => [ 22, 4 ], 9 => [ 22, 5 ], 10 => [ 26, 5 ],
    11 => [ 30, 5 ], 12 => [ 22, 8 ] }.freeze
  # The light edge a camera needs around it, in modules.
  QUIET = 4
  MASKS = [ ->(x, y) { (x + y) % 2 }, ->(_, y) { y % 2 }, ->(x, _) { x % 3 }, ->(x, y) { (x + y) % 3 }, ->(x, y) { (x / 3 + y / 2) % 2 }, ->(x, y) { x * y % 2 + x * y % 3 },
    ->(x, y) { (x * y % 2 + x * y % 3) % 2 }, ->(x, y) { ((x + y) % 2 + x * y % 3) % 2 } ].freeze
  # What a reader could take for one of the three corners.
  LIKE_A_CORNER = [ "00001011101", "10111010000" ].freeze

  # The field's powers and logarithms (GF(256), 0x11D).
  EXP = (1..254).each_with_object([ 1 ]) { |_, powers| powers << (powers.last << 1).then { it > 255 ? it ^ 0x11D : it } }.freeze
  LOG = EXP.each_with_index.to_h.freeze

  attr_reader :size

  def initialize(text)
    @bytes = text.b.bytes
    @version = VERSIONS.keys.find { @bytes.size <= room(it) } or raise ArgumentError, "too long for a QR code"
    @size = 17 + 4 * @version
    @drawn = Array.new(@size) { Array.new(@size) }
    draw
  end

  # The dark modules by row, as true and false.
  def rows = @rows

  # The side of the drawing, the light edge included.
  def side = size + 2 * QUIET

  # The dark modules as one SVG path, a run of them at a time.
  def path
    rows.each_with_index.map do |row, y|
      row.each_with_index.slice_when { |(one, _), (other, _)| one != other }.filter_map { |run| "M#{run.first.last + QUIET} #{y + QUIET}h#{run.size}v1h-#{run.size}z" if run.first.first }.join
    end.join
  end

  # The text is a secret: an error or a log that prints this object says nothing of it.
  def inspect = "#<#{self.class.name} version=#{@version}>"

  private
    def length_bits(version) = version < 10 ? 8 : 16

    # How many bytes of text a version holds, past the four bits of the mode and the length.
    def room(version) = data_size(version) - (4 + length_bits(version)).fdiv(8).ceil

    def data_size(version) = capacity(version) - VERSIONS[version].reduce(:*)

    # Every byte of a version, the correction's included: the modules that are not a pattern's.
    def capacity(version)
      side = 17 + 4 * version
      marks = centers(version).size
      patterns = 3 * 64 + 2 * (side - 16) + 31 + (version > 1 ? 25 * (marks**2 - 3) - 10 * (marks - 2) : 0) + (version > 6 ? 36 : 0)
      (side**2 - patterns) / 8
    end

    # Where the alignment marks stand, on both axes.
    def centers(version)
      return [] if version == 1

      last, between = 10 + 4 * version, version / 7 + 1
      step = ((last - 6).fdiv(between) / 2).ceil * 2
      [ 6, *(0...between).map { last - it * step }.reverse ]
    end

    def draw
      patterns
      free = @drawn.map { |row| row.map(&:nil?) }
      place codewords
      @rows = MASKS.each_index.map { |mask| masked(mask, free) }.min_by { penalty(it) }
      @drawn = nil
    end

    def patterns
      size.times { |at| @drawn[6][at] = @drawn[at][6] = at.even? }
      [ [ 3, 3 ], [ size - 4, 3 ], [ 3, size - 4 ] ].each { |x, y| square(x, y, 4) { it != 2 && it != 4 } }
      marks = centers(@version)
      marks.product(marks).each { |x, y| square(x, y, 2) { it != 1 } unless [ x, y ].count(6) == 2 || [ x, y ].sort == [ 6, size - 7 ] }
      write_format(@drawn, 0)
      write_version if @version > 6
    end

    # Rings around a center, dark or light by their distance from it.
    def square(center_x, center_y, reach)
      (-reach..reach).to_a.product((-reach..reach).to_a).each do |x, y|
        next unless (center_x + x).between?(0, size - 1) && (center_y + y).between?(0, size - 1)

        @drawn[center_y + y][center_x + x] = yield([ x.abs, y.abs ].max)
      end
    end

    # The correction level (M is 00) and the mask, twice, with their own check.
    def write_format(rows, mask)
      bits = checked(mask, 10, 0x537) ^ 0x5412
      dark = ->(at) { bits[at] == 1 }
      6.times { |at| rows[at][8] = dark[at] }
      rows[7][8], rows[8][8], rows[8][7] = dark[6], dark[7], dark[8]
      (9..14).each { |at| rows[8][14 - at] = dark[at] }
      8.times { |at| rows[8][size - 1 - at] = dark[at] }
      (8..14).each { |at| rows[size - 15 + at][8] = dark[at] }
      rows[size - 8][8] = true
    end

    def write_version
      bits = checked(@version, 12, 0x1F25)
      18.times { |at| @drawn[at / 3][size - 11 + at % 3] = @drawn[size - 11 + at % 3][at / 3] = bits[at] == 1 }
    end

    def checked(value, length, divisor)
      rest = length.times.reduce(value) { |left, _| (left << 1) ^ ((left >> (length - 1)) * divisor) }
      value << length | rest
    end

    # The text with its mode and length, filled up, cut in blocks and woven with each block's correction.
    def codewords
      total = data_size(@version)
      bits = "0100" + @bytes.size.to_s(2).rjust(length_bits(@version), "0") + @bytes.map { format("%08b", it) }.join
      bits += "0" * [ 4, total * 8 - bits.size ].min
      bytes = [ bits ].pack("B*").bytes
      bytes += [ 0xEC, 0x11 ].cycle.first(total - bytes.size)

      degree, count = VERSIONS[@version]
      short, long = total.divmod(count)
      blocks = Array.new(count) { |at| bytes.shift(short + (at >= count - long ? 1 : 0)) }
      woven(blocks) + woven(blocks.map { correction(it, degree) })
    end

    def woven(blocks) = (0...blocks.map(&:size).max).flat_map { |at| blocks.filter_map { it[at] } }

    def correction(block, degree)
      divisor = degree.times.reduce([ 1 ]) { |terms, power| [ *terms, 0 ].zip([ 0, *terms ]).map { |one, other| one ^ times(other, EXP[power]) } }.drop(1)
      block.reduce([ 0 ] * degree) do |rest, byte|
        factor = byte ^ rest.first
        [ *rest.drop(1), 0 ].zip(divisor).map { |one, term| one ^ times(term, factor) }
      end
    end

    def times(one, other) = one.zero? || other.zero? ? 0 : EXP[(LOG[one] + LOG[other]) % 255]

    # Up and down in columns of two, from the right, past the column of the timing.
    def place(bytes)
      bits = bytes.flat_map { |byte| 7.downto(0).map { byte[it] == 1 } }
      columns = (size - 1).step(1, -2).map { it <= 6 ? it - 1 : it }
      columns.each_with_index do |right, turn|
        (turn.even? ? (size - 1).downto(0) : (0...size)).each do |y|
          [ right, right - 1 ].each { |x| @drawn[y][x] = bits.shift || false if @drawn[y][x].nil? }
        end
      end
    end

    def masked(mask, free)
      rows = @drawn.each_with_index.map { |row, y| row.each_with_index.map { |dark, x| free[y][x] && MASKS[mask].call(x, y).zero? ? !dark : dark } }
      rows.tap { write_format(it, mask) }
    end

    # How hard a reader would find it, by the standard's four counts.
    def penalty(rows)
      lines = [ *rows, *rows.transpose ].map { |line| line.map { it ? "1" : "0" }.join }
      runs = lines.sum { |line| line.scan(/0{5,}|1{5,}/).sum { it.size - 2 } }
      corners = lines.sum { |line| (0..size - 11).count { LIKE_A_CORNER.include?(line[it, 11]) } } * 40
      blocks = rows.each_cons(2).sum { |above, below| (0...size - 1).count { |x| [ above[x + 1], below[x], below[x + 1] ].all? { it == above[x] } } } * 3
      share = rows.flatten.count(true) * 100.0 / size**2
      runs + corners + blocks + ((share - 50).abs / 5).floor * 10
    end
end
