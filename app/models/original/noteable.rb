# The quick note (`n`, Documentos, P3-12b): what the owner types lands in the inbox as an original of kind `notes`,
# whose file is the text itself (C-02, ADR-0006) — one original like any other, so the same bytes are one original
# (E-16): the same note twice finds the first and records nothing, as the drop's duplicate does. It waits for the agent
# with everything else, and its `captured` event's undo discards it, which is the toast's Desfazer.
module Original::Noteable
  extend ActiveSupport::Concern

  # The name on the folder is the note's first line, so the inbox row and the reader say what he wrote before the
  # agent names it; the day says when.
  TITLE_SLUG = 48

  class_methods do
    def note(text:, captured_at: nil, prov: "doc", source: nil)
      refuse_note(:note_text_blank, field: :text) if text.to_s.strip.blank?
      captured_at ||= Current.time
      day = captured_at.in_time_zone(Current.zone).strftime("%Y-%m-%d")
      filename = "nota-#{slug(text.lines.first.to_s, TITLE_SLUG)}-#{day}.md"

      capture io: StringIO.new(text.end_with?("\n") ? text : "#{text}\n"), filename:, kind: "notes",
        captured_at:, origin: "enviado", prov:, source:
    end

    private
      def refuse_note(key, **details) = raise refusal(:captured, key, **details)
  end
end
