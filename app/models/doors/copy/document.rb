# Whether an original may go up to `Fontes` as a copy (Doors::Copy), and what goes: a document he or somebody else wrote, whole. A meeting, a conversation, a
# note, a video and what an agent read from a connector never do, whoever asks (J-05). One still in the inbox has its kind only from its file's name, and
# may be a transcript, so it waits until it is read.
class Doors::Copy::Document
  # More bytes than this are no text one request takes, whatever they say.
  BYTES_MAX = Harness::Restriction::LINE_MAX * 4
  # The ids of a payload are not known yet when he asks: the longest there may be.
  LONGEST = { "shelf" => "x" * 64 }.freeze

  # A text that goes as it is read: with nothing in it that nobody sees.
  def self.plain?(text) = text.valid_encoding? && text.present? && text.gsub("\r\n", "\n") == AgentText::Cleaning.text(text)

  def self.of(code) = new(Original.find_by(code:))

  attr_reader :original

  def initialize(original)
    @original = original
  end

  # Whether it is one that never goes up, whatever its file is.
  def never? = original.kind != "documents" || original.origin == "instantaneo"

  # Why it does not go, or nil.
  def refusal
    return @refusal if defined?(@refusal)

    @refusal = if original.nil? || original.status == "descartado" then :discarded
    elsif never? then :never
    elsif original.status != "processed" then :unread
    elsif type.nil? then :not_text
    elsif Original::InFolder.new(original).missing? then :missing
    elsif original.file.blob.byte_size > BYTES_MAX then :too_long
    elsif text.valid_encoding? && text.blank? then :blank
    elsif !self.class.plain?(text) then :hidden
    elsif !Doors::AgentRun.fits?({ **fields, **LONGEST, "act" => Doors::Copy::COPY }, kind: Doors::Copy::KIND) then :too_long
    end
  end

  # With each accent and its letter as one, however the computer it came from wrote them: the agent compares names too.
  def title = AgentText::Cleaning.line(original.file.filename.to_s).unicode_normalize(:nfc)
  # A long one is cut before its extension, which says what the file is.
  def name
    code, ending = "#{original.code} — ", File.extname(title)
    "#{code}#{title.delete_suffix(ending).truncate(Doors::Folder::NAME_MAX - code.length - ending.length)}#{ending}"
  end
  def type = Doors::Copy::TYPES[File.extname(title).downcase]
  def text = @text ||= File.binread(Original::InFolder.new(original).path).force_encoding(Encoding::UTF_8)

  # What the payload says of the document itself.
  def place = { "original" => original.code, "title" => title, "name" => name }
  def fields = { **place, "type" => type, "text" => text }
end
