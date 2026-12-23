# The text the agent writes back for an original Brain cannot read itself (G-11 as amended by N-11): Brain does not
# transcribe; the owner's agent transcribes audio and video with its own tools and sends the text with the artifact
# (`brain_inbox.artifact_write`), and Brain keeps both, the original as it came and the text beside it, where the reader,
# search, the memory and `extract_text` read it.
#
# The text is kept as written, and only for an original Brain has no text for: one whose file Brain reads itself is
# refused, so the agent's words never stand in for the source's. A second text for an original that has one is refused
# unless it is the same text, which changes nothing, so a transcription is never replaced in silence. Its inverse takes the
# text away again, back to the original alone.
module Original::Transcribable
  extend ActiveSupport::Concern

  # Brain 2 had no cap on a transcript; a day-long recording runs to a few hundred thousand characters.
  TEXT_LIMIT = 5_000_000

  included do
    acts :transcribed, as: :fact, undo: ->(event, **provenance) {
      keep_what_the_owner_did(event, :transcription_forgotten)
      forget_transcription(**provenance)
    }
    acts :transcription_forgotten, as: :fact, undo: ->(event, **provenance) {
      keep_what_the_owner_did(event, :transcribed)
      transcribe(event.particulars["text"], **provenance)
    }
  end

  # Keeps the agent's text for the original, recorded with its provenance; the same text again records nothing.
  def transcribe(text, prov: nil, source: nil, occurred_on: nil)
    refuse_to(:transcribed, :text_blank, field: :text) if text.blank?
    refuse_to(:transcribed, :text_too_long, field: :text, max: TEXT_LIMIT) if text.length > TEXT_LIMIT
    return if extracted_text == text
    refuse_to(:transcribed, :text_present, field: :text) if extracted_text.present?
    # A file Brain reads itself (plain text, a PDF's text) keeps its own words: the agent's text never stands in for the
    # source. A scanned PDF has none, and the agent's reading of its pages is the text.
    refuse_to(:transcribed, :text_readable, field: :text) if Original::Text.new(self).own_text?

    transaction do
      update!(extracted_text: text)
      track_event :transcribed, particulars: { characters: text.length }, prov:, source: source || code, occurred_on:
    end
  end

  # Takes the agent's text away; the event keeps it, so undoing this brings it back.
  def forget_transcription(prov: nil, source: nil, occurred_on: nil)
    refuse_to(:transcription_forgotten, :text_absent) if extracted_text.blank?

    transaction do
      text = extracted_text
      update!(extracted_text: nil)
      track_event :transcription_forgotten, particulars: { text: }, prov:, source:, occurred_on:
    end
  end
end
