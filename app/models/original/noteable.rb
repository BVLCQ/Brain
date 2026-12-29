# The quick note (`n`, Documentos, P3-12b): what the owner types lands in the inbox as an original of kind `notes`,
# whose file is the text itself (C-02, ADR-0006) — one original like any other, so the same bytes are one original
# (E-16): the same note twice finds the first and records nothing, as the drop's duplicate does. It waits for the agent
# with everything else, and its `captured` event's undo discards it, which is the toast's Desfazer. That event says the text was
# typed here (`typed`), which no file that comes in has: only such a note may be edited (Original::NoteLocks).
module Original::Noteable
  extend ActiveSupport::Concern

  # The name on the folder is the note's first line, so the inbox row and the reader say what he wrote before the
  # agent names it; the day says when.
  TITLE_SLUG = 48

  class_methods do
    def note(text:, captured_at: nil, prov: "doc", source: nil)
      refuse_note(:note_text_blank, field: :text) if text.to_s.strip.blank?
      captured_at ||= Current.time

      capture io: StringIO.new(note_body(text)), filename: note_filename(text, captured_at), kind: "notes",
        captured_at:, origin: "enviado", prov:, source:, particulars: { typed: true }
    end

    def note_body(text) = text.end_with?("\n") ? text : "#{text}\n"

    # One line end for them all: a browser sends its own (\r\n), and makes one of a lone \r.
    def note_lines(text) = text.gsub(/\r\n?/, "\n")

    def note_filename(text, captured_at)
      day = captured_at.in_time_zone(Current.zone).strftime("%Y-%m-%d")
      # A first line without a letter the name can keep is named by a digest of its own text, so two such notes of one
      # day do not share a name and the same note still finds itself (E-16).
      name = slug(text.lines.first.to_s, TITLE_SLUG)
      name = Digest::SHA256.hexdigest(text.to_s).first(8) if name == "item"

      "nota-#{name}-#{day}.md"
    end

    private
      def refuse_note(key, **details) = raise refusal(:captured, key, **details)
  end
end
