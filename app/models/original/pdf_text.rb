require "pdf/reader"
require "timeout"

# A PDF's text, read with pdf-reader (pure Ruby, the same on every system, N-10; ADR-0018 item 8) inside budgets, since
# the file is whatever an agent or an unattended run saved: a few megabytes of stacked filters
# (`/ASCIIHexDecode /FlateDecode /FlateDecode`) inflate to gigabytes, and a parse with no bound would take the process,
# Solid Queue with it, down on every read (pitfall 23).
#
# - What the filters decode is counted while it is decoded: Flate through a capped inflate (Zlib's chunks, counted as
#   they come, so a bomb stops at the cap and never sits whole in memory), the rest after their own decoding, and those
#   that make more than they take (EXPANSION) refused before it, when what they could make of their input would pass the
#   cap. Past DECODED_BYTES the read stops.
# - Pages are read one by one, by index, up to PAGES, and the text stops at CHARACTERS.
# - The whole read stops at SECONDS.
#
# Past any budget, or on anything the reader raises, the PDF is unreadable here, an honest answer (L-12), never an error.
# The budgets are counted for the thread doing the read alone: nothing else that inflates in the process is touched.
class Original::PdfText
  PAGES = 2_000
  PAGE_BREAK = "\n\n".freeze
  CHARACTERS = Original::Transcribable::TEXT_LIMIT
  # Far past a long document's content streams and fonts, and far inside what the machine holds.
  DECODED_BYTES = 128.megabytes
  SECONDS = 30
  # The most each of these filters makes of one input byte, by both of its names: a 12-bit LZW code stands for up to
  # 4 096 bytes, a run-length pair for 128, and an ASCII85 `z` for 4. Hex makes half a byte, but the gem's decoder holds
  # one String for each, about 40 bytes of memory for one of input (#57). A filter not here makes no more than it takes.
  EXPANSION = { LZWDecode: 4_096, LZW: 4_096, RunLengthDecode: 128, RL: 128, ASCIIHexDecode: 40, AHx: 40, ASCII85Decode: 4, A85: 4 }.freeze
  FLATE = %i[ FlateDecode Fl ].freeze

  BUDGET_KEY = :brain_pdf_budget

  class Unreadable < StandardError; end

  # The bytes the filters may still decode in this read.
  class Budget
    def initialize(bytes)
      @left = bytes
    end

    def spend(bytes)
      @left -= bytes
      raise Unreadable, "decoded past #{DECODED_BYTES} bytes" if @left.negative?
    end

    def afford?(bytes)
      bytes <= @left
    end
  end

  # Zlib's inflate, counted chunk by chunk while a PDF is being read on this thread. Both
  # forms: the one-shot call (no block, the decoded string comes back) and the streaming one
  # (a block — pdf-reader 2.17.0 inflates this way to hold its own 200 MB ceiling, which is
  # the second belt; this thread's budget is the tighter one).
  module CappedInflate
    def inflate(*arguments, &block)
      budget = Thread.current[BUDGET_KEY]
      return super if budget.nil?

      if block
        super(*arguments) { |chunk| budget.spend(chunk.bytesize); block.call(chunk) }
      else
        decoded = "".b
        super(*arguments) { |chunk| budget.spend(chunk.bytesize); decoded << chunk }
        decoded
      end
    end
  end

  # pdf-reader's filters (PDF::Reader::Filter.with), counted while a PDF is being read on this thread.
  module CappedFilters
    # 2.17.0 widened `with` to take the gem's own output ceiling (`max_bytes`, 200 MB by
    # default, the fix for the 2026-12 advisories). It is forwarded untouched: it is the gem's
    # belt; the thread's budget is the tighter one that this class promises.
    def with(name, options = {}, max_bytes = PDF::Reader::Filter::MAX_OUTPUT_BYTES)
      filter = super
      budget = Thread.current[BUDGET_KEY]

      budget && FLATE.exclude?(name) ? CappedFilter.new(filter, EXPANSION.fetch(name, 1), budget) : filter
    end
  end

  class CappedFilter
    def initialize(filter, expansion, budget)
      @filter, @expansion, @budget = filter, expansion, budget
    end

    def filter(data)
      raise Unreadable, "a stream that could decode past the budget" unless @budget.afford?(data.bytesize * @expansion)

      @filter.filter(data).tap { @budget.spend(it.bytesize) }
    end
  end

  # Once per process: a reload in development defines the modules again, and a second layer would count twice.
  { Zlib::Inflate => CappedInflate, PDF::Reader::Filter.singleton_class => CappedFilters }.each do |target, hook|
    target.prepend(hook) unless target.ancestors.any? { it.name == hook.name }
  end

  def initialize(path)
    @path = path
  end

  # The text, page after page; raises Unreadable (or whatever the reader raises) when the PDF cannot be read in budget.
  def read
    Timeout.timeout(SECONDS, Unreadable) do
      within_budget do
        PDF::Reader.open(@path) { pages_of(it) }
      end
    end
  end

  private
    def within_budget
      Thread.current[BUDGET_KEY] = Budget.new(DECODED_BYTES)
      yield
    ensure
      Thread.current[BUDGET_KEY] = nil
    end

    def pages_of(reader)
      pages, characters = [], 0

      1.upto([ reader.page_count, PAGES ].min) do |number|
        page = reader.page(number).text.to_s.dup.force_encoding(Encoding::UTF_8).scrub("\u{FFFD}")
        pages << page
        characters += page.length + PAGE_BREAK.length
        break if characters >= CHARACTERS
      end

      pages.join(PAGE_BREAK)[0, CHARACTERS]
    end
end
