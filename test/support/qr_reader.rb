# Reads a QR code of Phone::Qr's back from its modules alone, by the standard and with none of the encoder's code or tables: a mask from the
# format, the zigzag, the blocks, and the text. It checks each block's correction too: its syndromes are zero.
module QrReader
  MASKS = { 0 => ->(r, c) { (r + c) % 2 == 0 }, 1 => ->(r, _) { r % 2 == 0 }, 2 => ->(_, c) { c % 3 == 0 }, 3 => ->(r, c) { (r + c) % 3 == 0 }, 4 => ->(r, c) { (r / 2 + c / 3) % 2 == 0 },
    5 => ->(r, c) { (r * c) % 2 + (r * c) % 3 == 0 }, 6 => ->(r, c) { ((r * c) % 2 + (r * c) % 3) % 2 == 0 }, 7 => ->(r, c) { ((r + c) % 2 + (r * c) % 3) % 2 == 0 } }.freeze
  # Level M, as the standard's table 9 lists it: the correction bytes of a block, then each block's data bytes.
  BLOCKS = { 1 => [ 10, [ 16 ] ], 2 => [ 16, [ 28 ] ], 3 => [ 26, [ 44 ] ], 4 => [ 18, [ 32 ] * 2 ], 5 => [ 24, [ 43 ] * 2 ], 6 => [ 16, [ 27 ] * 4 ], 7 => [ 18, [ 31 ] * 4 ],
    8 => [ 22, [ 38 ] * 2 + [ 39 ] * 2 ], 9 => [ 22, [ 36 ] * 3 + [ 37 ] * 2 ], 10 => [ 26, [ 43 ] * 4 + [ 44 ] ], 11 => [ 30, [ 50 ] + [ 51 ] * 4 ], 12 => [ 22, [ 36 ] * 6 + [ 37 ] * 2 ] }.freeze
  ALIGNED = { 1 => [], 2 => [ 6, 18 ], 3 => [ 6, 22 ], 4 => [ 6, 26 ], 5 => [ 6, 30 ], 6 => [ 6, 34 ], 7 => [ 6, 22, 38 ], 8 => [ 6, 24, 42 ], 9 => [ 6, 26, 46 ], 10 => [ 6, 28, 50 ],
    11 => [ 6, 30, 54 ], 12 => [ 6, 32, 58 ] }.freeze

  extend self

  def read(rows)
    size = rows.size
    version = (size - 17) / 4
    format = [ *(0..5), 7, 8 ].map { rows[8][it] } + [ 7, *5.downto(0) ].map { rows[it][8] }
    said = format.map { it ? 1 : 0 }.join.to_i(2) ^ 0b101010000010010
    raise "not level M" unless said >> 13 == 0

    mask, free = MASKS.fetch((said >> 10) & 7), free_modules(size, version)
    bits = zigzag(size).select { |r, c| free[r][c] }.map { |r, c| rows[r][c] ^ mask.call(r, c) ? "1" : "0" }.join
    text_of blocks(bits.scan(/.{8}/).map { it.to_i(2) }, version), version
  end

  # The modules of the path the camera read, from the drawing on the page.
  def rows_of(path, side)
    dark = path.scan(/M(\d+) (\d+)h(\d+)v1h-\d+z/).flat_map { |x, y, run| (x.to_i...x.to_i + run.to_i).map { |at| [ y.to_i, at ] } }.to_set
    (4...side - 4).map { |r| (4...side - 4).map { |c| dark.include?([ r, c ]) } }
  end

  private
    def free_modules(size, version)
      free = Array.new(size) { Array.new(size, true) }
      take = ->(rs, cs) { rs.each { |r| cs.each { |c| free[r][c] = false } } }
      take.(0..8, 0..8)
      take.(0..8, size - 8...size)
      take.(size - 8...size, 0..8)
      take.([ 6 ], 0...size)
      take.(0...size, [ 6 ])
      ALIGNED[version].product(ALIGNED[version]).each { |r, c| take.(r - 2..r + 2, c - 2..c + 2) unless [ [ 6, 6 ], [ 6, size - 7 ], [ size - 7, 6 ] ].include?([ r, c ]) }
      if version > 6
        take.(0..5, size - 11..size - 9)
        take.(size - 11..size - 9, 0..5)
      end
      free
    end

    def zigzag(size)
      up = true
      [ *(size - 1).step(7, -2), 5, 3, 1 ].flat_map do |right|
        rows = up ? (size - 1).downto(0) : 0.upto(size - 1)
        up = !up
        rows.flat_map { |r| [ [ r, right ], [ r, right - 1 ] ] }
      end
    end

    def blocks(bytes, version)
      correction, sizes = BLOCKS.fetch(version)
      data = sizes.map { [] }
      sizes.max.times { |at| sizes.each_with_index { |size, block| data[block] << bytes.shift if at < size } }
      rest = sizes.map { [] }
      correction.times { sizes.each_index { |block| rest[block] << bytes.shift } }
      data.zip(rest) { |one, other| raise "a block does not check" unless checks?(one + other, correction) }
      data.flatten
    end

    def checks?(block, correction)
      root = 1
      correction.times.all? do
        sum = block.reduce(0) { |total, byte| multiplied(total, root) ^ byte }
        root = multiplied(root, 2)
        sum.zero?
      end
    end

    def multiplied(one, other)
      0.then do |product|
        while other.positive?
          product ^= one if other.odd?
          one = one << 1
          one ^= 0x11D if one > 255
          other >>= 1
        end
        product
      end
    end

    def text_of(bytes, version)
      bits = bytes.map { format("%08b", it) }.join
      raise "not bytes" unless bits.start_with?("0100")

      width = version < 10 ? 8 : 16
      count = bits[4, width].to_i(2)
      bits[4 + width, count * 8].scan(/.{8}/).map { it.to_i(2) }.pack("C*").force_encoding("UTF-8")
    end
end
