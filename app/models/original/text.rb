# An original's text as the agent reads it (spec/07 §2, `brain_inbox.extract_text`): what was extracted from it or written
# back by the agent's transcription (N-11), else the file's own text when it is plain text. It is read in slices of
# characters, so a text of any shape reads back whole, a transcript stored as one very long line included (Brain 2 2.66.0,
# whose readers cut it at the first line). Nothing is changed on the way, line breaks and controls included: the slices
# joined are the text, and the JSON that carries them escapes what a terminal would act on.
#
# Unlike the reader's text (Original::Reading), the file is not cut at a megabyte: only a file past FILE_BYTES is not
# read, and says so.
class Original::Text
  DEFAULT_LIMIT = 20_000
  MAX_LIMIT = 100_000
  # Past any text Brain keeps (a file of FILE_BYTES, a transcription of 5 000 000 characters), and far inside a 32-bit
  # reader's count.
  MAX_OFFSET = 100_000_000
  FILE_BYTES = 32.megabytes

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

  # The whole text, or nil when there is none to read.
  def content
    @content = (@extracted ? original.extracted_text : file_text) unless defined?(@content)
    @content
  end

  # Where the text comes from: `extracted` (extracted from the file, or the agent's transcription), `file` (the file is
  # plain text), or nil. Telling it reads no file.
  def source
    if @extracted
      "extracted"
    elsif file_readable?
      "file"
    end
  end

  def length
    content&.length || 0
  end

  # The characters from `offset`, at most `limit` of them, and where the next slice starts (nil at the end). An offset
  # at or past the end reads an empty slice.
  def slice(offset: 0, limit: DEFAULT_LIMIT)
    offset, limit = offset.to_i, limit.to_i.clamp(1, MAX_LIMIT)
    text = content.to_s[offset, limit].to_s
    after = offset + text.length

    Slice.new(text:, offset:, limit:, total: length, next_offset: (after if after < length))
  end

  # Why there is no text: the file left its folder, it is audio or video waiting for the agent's transcription (N-11), an
  # image to look at, too large to read as text, or not text Brain can read.
  def missing_reason
    return if source

    if in_folder.missing?
      :missing
    elsif original.kind == "videos"
      :transcription
    elsif original.kind == "images"
      :image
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
    def file_text
      File.binread(in_folder.path).force_encoding(Encoding::UTF_8).scrub("\u{FFFD}") if file_readable?
    end

    def file_readable?
      plain_text? && original.file.blob.byte_size <= FILE_BYTES && !in_folder.missing?
    end

    def plain_text?
      Original::Reading::TEXT_TYPES.include?(original.file.blob.content_type.to_s) ||
        Original::Reading::TEXT_EXTENSIONS.include?(File.extname(original.file.filename.to_s).downcase)
    end

    def in_folder
      @in_folder ||= Original::InFolder.new(original)
    end
end
