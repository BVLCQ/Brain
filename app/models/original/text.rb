require "pdf/reader"

# An original's text as the agent reads it (spec/07 §2, `brain_inbox.extract_text`): what was extracted from it or written
# back by the agent's transcription (N-11), else the file's own text when it is plain text, or a PDF's (G-11 as amended by
# N-11: PDF stays in the Core). It is read in slices of characters, so a text of any shape reads back whole, a transcript
# stored as one very long line included (Brain 2 2.66.0, whose readers cut it at the first line). Nothing is changed on the
# way, line breaks and controls included: the slices joined are the text, and the JSON that carries them escapes what a
# terminal would act on.
#
# Unlike the reader's text (Original::Reading), the file is not cut at a megabyte: only a file past FILE_BYTES is not
# read, and says so. A plain-text file is read in chunks for each slice, keeping only the slice (ADR-0018 item 3); a PDF is
# read with pdf-reader, pure Ruby, the same on every system (N-10), and once per file while it stays in memory.
class Original::Text
  DEFAULT_LIMIT = 20_000
  MAX_LIMIT = 100_000
  # Past any text Brain keeps (a file of FILE_BYTES, a transcription of 5 000 000 characters), and far inside a 32-bit
  # reader's count.
  MAX_OFFSET = 100_000_000
  FILE_BYTES = 32.megabytes
  # A plain-text file is read this much at a time, so a slice holds its own characters and no more of the file.
  CHUNK_BYTES = 1.megabyte

  PDF_TYPES = %w[ application/pdf ].freeze
  PDF_EXTENSIONS = %w[ .pdf ].freeze
  # The pages read of one PDF: a book's worth. A page's text is pdf-reader's, laid out as the page shows it.
  PDF_PAGES = 2_000
  PDF_PAGE_BREAK = "\n\n".freeze
  # The PDFs' texts already read, by the file's SHA-256 (an original's file is never replaced, ADR-0006 §3), so the slices
  # of one PDF read it once. In this process's memory, bounded: a read command writes nothing (F-03).
  PDF_TEXTS = ActiveSupport::Cache::MemoryStore.new(size: 64.megabytes)

  # The characters `blank?` reads as space (`[[:space:]]`), so that the list, which asks SQL whether there is extracted
  # text and leaves the text unread, and `extract_text`, which asks `present?`, agree on a text of spaces alone.
  BLANKS = [ 9, 10, 11, 12, 13, 32, 133, 160, 5760, *8192..8202, 8232, 8233, 8239, 8287, 12288 ].freeze
  EXTRACTED_SQL = "length(trim(coalesce(originals.extracted_text, ''), char(#{BLANKS.join(", ")}))) > 0".freeze

  Slice = Data.define(:text, :offset, :limit, :total, :next_offset)

  attr_reader :original

  # `extracted` says whether the original has extracted text, for a list that leaves the text itself unread.
  def initialize(original, extracted: original.extracted_text.present?)
    @original, @extracted = original, extracted
  end

  # Where the text comes from: `extracted` (extracted from the file, or the agent's transcription), `file` (the file is
  # plain text), `pdf` (a PDF Brain reads), or nil. Telling it reads no file, so a PDF counts until it is read; read, one
  # with no text in it (a scan) has none.
  def source
    if @extracted
      "extracted"
    elsif file_readable?
      "file"
    elsif pdf_readable? && (!defined?(@pdf_text) || @pdf_text.present?)
      "pdf"
    end
  end

  # Whether the file holds words Brain reads itself (plain text, or a PDF's text), which the agent's never stand in for.
  def own_text?
    file_readable? || (pdf_readable? && pdf_text.present?)
  end

  # The characters from `offset`, at most `limit` of them, and where the next slice starts (nil at the end). An offset
  # at or past the end reads an empty slice.
  def slice(offset: 0, limit: DEFAULT_LIMIT)
    offset, limit = offset.to_i, limit.to_i.clamp(1, MAX_LIMIT)
    text, total = !@extracted && file_readable? ? file_slice(offset, limit) : string_slice(offset, limit)
    after = offset + text.length

    Slice.new(text:, offset:, limit:, total:, next_offset: (after if after < total))
  end

  # Why there is no text: the file left its folder, it is audio or video waiting for the agent's transcription (N-11), an
  # image to look at, a PDF with no text in it or one the reader cannot open here (L-12), too large to read as text, or
  # not text Brain can read.
  def missing_reason
    return if source

    if in_folder.missing?
      :missing
    elsif original.kind == "videos"
      :transcription
    elsif original.kind == "images"
      :image
    elsif pdf?
      pdf_reason
    elsif plain_text?
      :too_large
    else
      :not_text
    end
  end

  # The reason in words for the agent, or nil when there is text.
  def note
    missing_reason&.then { I18n.t(it, scope: "originals.text", code: original.code, megabytes: FILE_BYTES / 1.megabyte) }
  end

  private
    def string_slice(offset, limit)
      content = (@extracted ? original.extracted_text : (pdf_text if pdf_readable?)).to_s

      [ content[offset, limit].to_s, content.length ]
    end

    # The slice of a plain-text file and the file's length in characters, read in chunks: only the slice is kept. A
    # character a chunk cuts in two waits for the rest of its bytes, so the characters are those of the whole file read at
    # once, a byte that is not UTF-8 read as U+FFFD in both.
    def file_slice(offset, limit)
      window, total, carry = +"", 0, "".b

      File.open(in_folder.path, "rb") do |file|
        while (chunk = file.read(CHUNK_BYTES))
          bytes, carry = split_incomplete_tail(carry + chunk)
          total = collect(decoded(bytes), total, offset, limit, window)
        end
      end

      [ window, collect(decoded(carry), total, offset, limit, window) ]
    end

    # The bytes, and the start of a character they end in the middle of (at most three bytes), which the next chunk ends.
    def split_incomplete_tail(bytes)
      size = bytes.bytesize

      1.upto([ 3, size ].min) do |back|
        byte = bytes.getbyte(size - back)

        if byte >= 0xC0
          needed = byte >= 0xF0 ? 4 : (byte >= 0xE0 ? 3 : 2)
          return [ bytes.byteslice(0, size - back), bytes.byteslice(size - back, back) ] if back < needed
          break
        elsif byte < 0x80
          break
        end
      end

      [ bytes, "".b ]
    end

    def decoded(bytes)
      bytes.force_encoding(Encoding::UTF_8).scrub("\u{FFFD}")
    end

    # Adds what of `text` falls in the slice to `window`, and answers the characters read so far.
    def collect(text, total, offset, limit, window)
      if window.length < limit && offset < total + text.length
        window << text[(offset - total).clamp(0, text.length), limit - window.length]
      end

      total + text.length
    end

    def file_readable?
      plain_text? && within_bytes? && !in_folder.missing?
    end

    def plain_text?
      Original::Reading::TEXT_TYPES.include?(original.file.blob.content_type.to_s) || Original::Reading::TEXT_EXTENSIONS.include?(extension)
    end

    def pdf_readable?
      pdf? && within_bytes? && !in_folder.missing?
    end

    def pdf?
      PDF_TYPES.include?(original.file.blob.content_type.to_s) || PDF_EXTENSIONS.include?(extension)
    end

    def pdf_reason
      if !within_bytes?
        :too_large
      elsif @pdf_unreadable
        :pdf_unavailable
      else
        :scanned
      end
    end

    # The PDF's text, page after page, or nil when the reader cannot open it (encrypted, damaged, a feature it lacks):
    # an honest answer, never an error.
    def pdf_text
      @pdf_text = PDF_TEXTS.fetch(original.sha256) { read_pdf } unless defined?(@pdf_text)
      @pdf_text
    rescue StandardError => error
      Rails.logger.info("#{original.code}: the PDF reader could not read the file (#{error.class})")
      @pdf_unreadable = true
      @pdf_text = nil
    end

    def read_pdf
      PDF::Reader.open(in_folder.path) do |reader|
        reader.pages.first(PDF_PAGES).map { it.text.to_s.encode(Encoding::UTF_8, invalid: :replace, undef: :replace) }.join(PDF_PAGE_BREAK)
      end
    end

    def within_bytes?
      original.file.blob.byte_size <= FILE_BYTES
    end

    def extension
      File.extname(original.file.filename.to_s).downcase
    end

    def in_folder
      @in_folder ||= Original::InFolder.new(original)
    end
end
