# An original's text as the agent reads it (spec/07 §2, `brain_inbox.extract_text`): what was extracted from it or written
# back by the agent's transcription (N-11), else the file's own text when it is plain text, or a PDF's (G-11 as amended by
# N-11: PDF stays in the Core). It is read in slices of characters, so a text of any shape reads back whole, a transcript
# stored as one very long line included (Brain 2 2.66.0, whose readers cut it at the first line). Nothing is changed on the
# way, line breaks and controls included: the slices joined are the text, and the JSON that carries them escapes what a
# terminal would act on.
#
# Unlike the reader's text (Original::Reading), the file is not cut at a megabyte: only a file past FILE_BYTES is not
# read, and says so. A plain-text file is read in chunks for each slice, keeping only the slice (ADR-0018 item 3); a PDF is
# read by Original::PdfText, inside its budgets, and once per file while it stays in memory.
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
  # The PDFs' texts already read, by the file's SHA-256 (an original's file is never replaced, ADR-0006 §3), so the slices
  # of one PDF read it once. In this process's memory, bounded: a read command writes nothing (F-03).
  PDF_TEXTS = ActiveSupport::Cache::MemoryStore.new(size: 64.megabytes)
  # Why a PDF could not be read, by the same SHA-256, in the cache that outlives a restart (as Health::Report is): one that
  # broke the reader is not read again until the owner asks (ADR-0026).
  UNREADABLE = "originals/unreadable_pdf".freeze

  # The characters `blank?` reads as space (`[[:space:]]`), so that the list, which asks SQL whether there is extracted
  # text and leaves the text unread, and `extract_text`, which asks `present?`, agree on a text of spaces alone.
  BLANKS = [ 9, 10, 11, 12, 13, 32, 133, 160, 5760, *8192..8202, 8232, 8233, 8239, 8287, 12288 ].freeze
  EXTRACTED_SQL = "length(trim(coalesce(originals.extracted_text, ''), char(#{BLANKS.join(", ")}))) > 0".freeze

  # The words for each of them, in the notes and on the page: what the file did, and what did not.
  PDF_REASONS = { unreadable: :pdf_unreadable, memory: :pdf_memory, time: :pdf_time, too_long: :pdf_too_long }.freeze
  NOT_READ = { busy: :pdf_busy, slow: :pdf_slow, stopped: :pdf_stopped, missing: :missing, no_limit: :pdf_no_limit }.freeze
  KEPT = PDF_REASONS.keys.freeze
  # What they say of the PDF reader's limits.
  LIMITS = -> { { seconds: Original::PdfText.seconds, memory: Original::PdfText.memory / 1.megabyte, characters: ActiveSupport::NumberHelper.number_to_delimited(Original::PdfText::CHARACTERS, delimiter: ".") } }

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
    elsif pdf_readable? && (defined?(@pdf_text) ? @pdf_text.present? : pdf_unreadable.nil?)
      "pdf"
    end
  end

  # Whether the file holds words Brain reads itself (plain text, or a PDF's text), which the agent's never stand in for.
  # It is not known while a PDF could not be read this time, and then nothing takes its place.
  def own_text?
    own = file_readable? || (pdf_readable? && pdf_text.present?)
    raise Brain::Error::Validation.new(note, field: "text") if blocks_own_text?

    own
  end

  # Why the PDF could not be read, as it was found out before (unreadable, memory, time, too_long), or nil. It reads no PDF.
  def pdf_unreadable
    @pdf_unreadable = (Rails.cache.read(unreadable_key)&.to_sym if pdf?) unless defined?(@pdf_unreadable)
    @pdf_unreadable
  end

  # The owner asks for a PDF that could not be read to be read again, whatever was found out before. One the agent already gave
  # its own words is not: they stand, and nothing is read.
  def read_again
    return self if @extracted

    @pdf_unreadable = nil
    remove_instance_variable(:@pdf_text) if defined?(@pdf_text)
    Rails.cache.delete(unreadable_key) if pdf_readable? && pdf_text
    self
  end

  # Why the last read stopped, when it was not the file's doing (busy, slow, stopped, missing, no_limit), or nil.
  def pdf_not_read = @pdf_interrupted

  # Whether the agent's own words already stand for this file, which the owner's "Ler de novo" has to respect.
  def transcribed? = @extracted

  # Whether the agent's own words may stand in for this file now. They may not while the question is still open (another PDF is
  # being read, the reader was stopped), nor where no read will ever answer here: then the owner is told, once.
  def blocks_own_text? = @pdf_interrupted.in?([ :busy, :stopped, :no_limit ])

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

  # The reason in words for the agent, or nil when there is text. A PDF is known to have none only once it was read (`slice`).
  def note
    missing_reason&.then { I18n.t("originals.text.#{it}", code: original.code, megabytes: FILE_BYTES / 1.megabyte, **LIMITS.call) }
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
      elsif @pdf_interrupted
        NOT_READ.fetch(@pdf_interrupted, :pdf_busy)
      elsif pdf_unreadable
        PDF_REASONS.fetch(pdf_unreadable, :pdf_unreadable)
      else
        :scanned
      end
    end

    # The PDF's text, page after page, or nil when it cannot be read here (encrypted, damaged, a feature the reader lacks,
    # past a limit of Original::PdfText), which `note` says: an honest answer, never an error. What the file did is kept, so it
    # is not read again; what the computer did (a busy machine, one that slept, a reader the system closed) is not.
    def pdf_text
      return @pdf_text if defined?(@pdf_text)

      @pdf_interrupted = nil
      @pdf_text = (PDF_TEXTS.fetch(original.sha256) { Original::PdfText.new(in_folder.path).read } unless pdf_unreadable)
    rescue Original::PdfText::Unreadable => error
      Rails.logger.info("#{original.code}: the PDF could not be read (#{error.message})")
      Rails.cache.write(unreadable_key, error.why.to_s)
      @pdf_unreadable = error.why
      @pdf_text = nil
    rescue Original::PdfText::Interrupted => error
      Rails.logger.info("#{original.code}: the PDF was not read this time (#{error.message})")
      @pdf_interrupted = error.why
      @pdf_text = nil
    end

    def unreadable_key = "#{UNREADABLE}/#{original.sha256}"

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
