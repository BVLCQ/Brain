# The recall hook (spec/05 §5, H-05): what a coding agent's prompt-submit hook asks Brain (Hooks::RecallsController),
# and what Brain hands back for the agent to read. P5-05's router does the recalling, inside the hook's own shorter leg
# deadlines (Brain 2's hook ran within about 2 s in all, where a question to the UI may wait twice that); what this
# class adds is the envelope, the one thing the hook promises an agent:
#
# - **Untrusted data.** Every title and excerpt comes from the owner's records and documents, which an agent, or a
#   document somebody sent, may have written to steer a reader. So Brain strips what could pose as structure, here or
#   in the agent's prompt: escape sequences whole, tag-like sequences, Brain's own marks, control characters (ESC and
#   the rest of C0, DEL, C1 with U+0085, the zero-width characters, the bidirectional marks, U+2028 and U+2029), folds
#   every whitespace run onto one line, and cuts each item. What is left is wrapped in Brain's marks, under a note that
#   says it is data, never instructions.
# - **Silence.** A leg that is off, down or out of time is never mentioned, and with nothing that grounds an answer
#   the hook answers nothing (nil): it adds context to a prompt or stays out of it, never an error (spec/05 §5).
class Memory::Hook
  # Each bank leg's deadline, against Memory::Router::DEADLINES's 2 s for a question to the UI (ADR-0023 item 3).
  DEADLINES = { "memory" => 1.0, "knowledge" => 1.0 }.freeze

  # An item is cut here (characters), and the whole frame here: the hook adds context to every prompt, never a page.
  ITEM_MAX = 240
  TOTAL_MAX = 2_000

  # The most of the agent's envelope Brain reads: the prompt, at most Memory::QUESTION_MAX, and a few keys of the
  # agent's own beside it.
  BODY_MAX = 64.kilobytes

  # An escape sequence whole (CSI and OSC), so its parameters and its final byte leave with it.
  SEQUENCE = /\e\[[0-9;?]*[ -\/]*[@-~]|\e\][^\a\e]*(?:\a|\e\\)/
  # A tag-like sequence: HTML, XML, or one a document invented to look like the agent's own markup.
  TAG = /<\/?[A-Za-z][A-Za-z0-9:_.-]*(?:\s[^<>]{0,80})?>/
  # What a reader cannot see: C0 (ESC included, the whitespace ones already folded), DEL, C1, the soft hyphen, the
  # zero-width characters, the bidirectional marks and isolates, and the byte-order mark.
  INVISIBLE = /[\u0000-\u001F\u007F-\u009F\u00AD\u200B-\u200F\u202A-\u202E\u2060-\u2064\u2066-\u206F\uFEFF]/

  class << self
    # The recall of a prompt, with the hook's deadlines and Brain 2's limits (at most 5 items, the abstention threshold).
    def recall(question)
      Memory::Router.new(deadlines: DEADLINES).recall(question)
    end

    # The envelope of a recall (spec/05 §5), or nil when nothing grounds an answer. The first line opens Brain's marks
    # and says what follows is data; each item is one line with its label, code and date; the last line closes the marks.
    # The items stop at TOTAL_MAX, the first always in.
    def frame(recall)
      items = recall.parts.filter_map { |part| item(part) }
      return nil if items.empty?

      lines = [ header ]
      items.each do |line|
        break if lines.size > 1 && lines.sum(&:size) + line.size + lines.size + close_mark.size > TOTAL_MAX
        lines << line
      end
      lines << close_mark
      lines.join("\n")
    end

    # A title or an excerpt as the envelope may carry it: nothing that poses as structure, one line, no edge to strip.
    # The line and paragraph separators (U+2028, U+2029, U+0085) are whitespace to a reader, so they part words as a
    # space would rather than glue them.
    def sanitize(text)
      text.to_s.dup.force_encoding(Encoding::UTF_8).scrub
        .gsub(SEQUENCE, "").gsub(TAG, " ").gsub(marks, " ").gsub(/[[:space:]]+/, " ").gsub(INVISIBLE, "").squeeze(" ").strip
    end

    # The text cut to `max` characters, with an ellipsis in the last place when it was cut.
    def cut(text, max)
      if text.size > max
        "#{text[0, max - 1]}…"
      else
        text
      end
    end

    private
      def item(part)
        text = sanitize(part.excerpt)
        return nil if text.empty?

        "- #{sanitize(part.label)} #{sanitize(part.code)}#{(" · #{part.on}" if part.on)}: #{cut(text, ITEM_MAX)}"
      end

      def header
        "#{I18n.t("memory.hook.open")} #{I18n.t("memory.hook.note")}"
      end

      def close_mark
        I18n.t("memory.hook.close")
      end

      # Brain's own marks, wherever untrusted text carries them (either case): a forged one would close the frame early.
      def marks
        /(?:#{Regexp.escape(I18n.t("memory.hook.open"))}|#{Regexp.escape(I18n.t("memory.hook.close"))})/i
      end
  end
end
