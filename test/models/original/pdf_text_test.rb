require "test_helper"

# The PDF read's memory budget (ADR-0018 item 8, #57) at its edge: a filter that makes more than it takes is refused
# before it decodes a byte. The whole read, its bomb and its answer over the JSON face are in
# test/integration/pipeline_commands_test.rb.
class Original::PdfTextTest < ActiveSupport::TestCase
  BUDGET = Original::PdfText::DECODED_BYTES

  # Every name pdf-reader's Filter.with takes, and how many bytes of the budget one of its input counts for.
  FILTERS = { ASCIIHexDecode: 40, AHx: 40, ASCII85Decode: 4, A85: 4, LZWDecode: 4_096, LZW: 4_096, RunLengthDecode: 128, RL: 128,
    CCITTFaxDecode: 1, CCF: 1, DCTDecode: 1, DCT: 1, JBIG2Decode: 1, JPXDecode: 1, FlateDecode: nil, Fl: nil }.freeze

  # The gem's decoder, seen: it counts the calls and decodes nothing.
  class Decoder
    attr_reader :calls

    def filter(_data)
      @calls = calls.to_i + 1
      ""
    end
  end

  # Rails' one-second Regexp.timeout stopped a large hex stream by chance, by how fast the machine is; the budget does not
  # need it.
  test "refuses a hex stream past the budget before it is decoded, whatever Regexp.timeout is" do
    stream = "20" * (BUDGET / 40 / 2) + "20>"

    [ nil, 1.0, 60.0 ].product(%w[ ASCIIHexDecode AHx ]).each do |timeout, name|
      decoder = Decoder.new

      with_regexp_timeout(timeout) do
        decoding_with(PDF::Reader::Filter::AsciiHex, decoder) do
          error = assert_raises(Original::PdfText::Unreadable, "#{name}, #{timeout.inspect}") { read(BakeryPdf.filtered(stream, [ name ])) }
          assert_equal "a stream that could decode past the budget", error.message
        end
      end
      assert_nil decoder.calls, "#{name} was decoded before it was refused (Regexp.timeout #{timeout.inspect})"
    end
  end

  test "reads a hex stream inside the budget" do
    stream = "BT ET".unpack1("H*")

    %w[ ASCIIHexDecode AHx ].each { |name| assert_equal "", read(BakeryPdf.filtered("#{stream}>", [ name ])), name }
  end

  # A stream may stack its filters under any of their names, and each is counted on its own.
  test "refuses a hex or an ASCII85 stream past the budget anywhere in a stack of filters" do
    hex = Zlib::Deflate.deflate("20" * (BUDGET / 40 / 2 + 1), Zlib::BEST_SPEED)
    zeros = Zlib::Deflate.deflate("z" * (BUDGET / 4), Zlib::BEST_SPEED)

    { [ hex, %w[ Fl AHx ] ] => PDF::Reader::Filter::AsciiHex, [ hex, %w[ FlateDecode ASCIIHexDecode Fl ] ] => PDF::Reader::Filter::AsciiHex,
      [ zeros, %w[ Fl A85 ] ] => PDF::Reader::Filter::Ascii85, [ zeros, %w[ FlateDecode ASCII85Decode LZW ] ] => PDF::Reader::Filter::Ascii85 }.each do |(stream, names), filter|
      decoder = Decoder.new

      decoding_with(filter, decoder) do
        error = assert_raises(Original::PdfText::Unreadable, names.join(" ")) { read(BakeryPdf.filtered(stream, names)) }
        assert_equal "a stream that could decode past the budget", error.message
      end
      assert_nil decoder.calls, names.join(" ")
    end
  end

  # Flate is counted as it inflates (CappedInflate), so it has no factor. A name the gem learns with a bump and this table
  # does not hold would count as 1:1 without anyone deciding it (review pitfall 59).
  test "counts every filter name the gem takes" do
    known = File.read(PDF::Reader::Filter.method(:with).super_method.source_location.first)[/def self\.with.*?^    end/m].scan(/when (.+?) *then/).flatten
      .flat_map { it.scan(/:(\w+)/) }.flatten.map(&:to_sym)

    assert_equal FILTERS.keys.sort, known.sort
    assert_equal FILTERS.select { |_, factor| factor.to_i > 1 }, Original::PdfText::EXPANSION
    assert_equal FILTERS.select { |_, factor| factor.nil? }.keys, Original::PdfText::FLATE
  end

  private
    def read(pdf)
      Tempfile.create([ "orcamento", ".pdf" ], binmode: true) do |file|
        file.write(pdf)
        file.flush
        Original::PdfText.new(file.path).read
      end
    end

    # Puts the decoder in place of the gem's for the block.
    def decoding_with(filter, decoder)
      filter.define_singleton_method(:new) { |*| decoder }
      yield
    ensure
      filter.singleton_class.remove_method(:new)
    end

    def with_regexp_timeout(seconds)
      before = Regexp.timeout
      Regexp.timeout = seconds
      yield
    ensure
      Regexp.timeout = before
    end
end
