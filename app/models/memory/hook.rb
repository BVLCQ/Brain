# The recall hook (spec/05 §5, H-05): what a coding agent's prompt-submit hook asks Brain (Hooks::RecallsController),
# and what Brain hands back for the agent to read. P5-05's router does the recalling, inside the hook's own shorter leg
# deadlines (Brain 2's hook ran within about 2 s in all, where a question to the UI may wait twice that); what this
# class adds is the envelope, the one thing the hook promises an agent:
#
# - **Untrusted data.** Every title and excerpt comes from the owner's records and documents, which an agent, or a
#   document somebody sent, may have written to steer a reader. So each item is cleaned of what could pose as structure,
#   here or in the agent's prompt (AgentText::Cleaning.framed: hidden characters, tags, Brain's own marks), is one line
#   that starts with a dash of Brain's, and is cut. What is left is wrapped in Brain's marks, under a note that says it is
#   data, never instructions. An item that lost words says so, and one that lost them all keeps its label and code: the
#   agent answers from what it reads, so it is told when that is less than what is stored.
# - **A seal.** Both marks carry the same random number, drawn for this answer alone, and the note says only the line with
#   that number ends the block. No list of forged marks is ever complete; a number the stored text cannot know needs none.
# - **Silence.** A leg that is off, down or out of time is never mentioned, and with nothing that grounds an answer
#   the hook answers nothing (nil): it adds context to a prompt or stays out of it, never an error (spec/05 §5).
class Memory::Hook
  # Each bank leg's deadline, against Memory::Router::DEADLINES's 2 s for a question to the UI (ADR-0023 item 3).
  DEADLINES = { "memory" => 1.0, "knowledge" => 1.0 }.freeze

  # An item is cut here (characters), and the whole frame here: the hook adds context to every prompt, never a page.
  ITEM_MAX = 240
  TOTAL_MAX = 2_000
  # How much of an excerpt is looked through for tags and marks: an item shows ITEM_MAX, and a title of 10 000 characters
  # that each fold to many would otherwise take the hook past the agent's patience, five times over.
  READ_MAX = 4 * ITEM_MAX

  # The most of the agent's envelope Brain reads: the prompt, at most Memory::QUESTION_MAX, and a few keys of the
  # agent's own beside it.
  BODY_MAX = 64.kilobytes

  # The seal's bytes: random, once per answer, so no stored text can carry the mark that ends the block it is in.
  SEAL_BYTES = 6

  class << self
    # The recall of a prompt, with the hook's deadlines and Brain 2's limits (at most 5 items, the abstention threshold).
    def recall(question)
      Memory::Router.new(deadlines: DEADLINES).recall(question)
    end

    # The envelope of a recall (spec/05 §5), or nil when nothing grounds an answer. The first line opens Brain's marks
    # and says what follows is data; each item is one line with its label, code and date; the last line closes the marks
    # with the first one's seal. The items stop at TOTAL_MAX, the first always in.
    def frame(recall, seal: SecureRandom.hex(SEAL_BYTES))
      items = recall.parts.filter_map { |part| item(part) }
      return nil if items.empty?

      close = I18n.t("memory.hook.close", seal:)
      lines = [ "#{I18n.t("memory.hook.open", seal:)} #{I18n.t("memory.hook.note")}" ]
      items.each do |line|
        break if lines.size > 1 && [ *lines, line, close ].sum(&:size) + lines.size + 1 > TOTAL_MAX
        lines << line
      end
      lines << close
      lines.join("\n")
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
      # The item's fields are cleaned together too, so nothing split between two of them is whole once they are joined.
      # nil for an excerpt with nothing in it to read.
      def item(part)
        seen = AgentText::Cleaning.line(part.excerpt)[0, READ_MAX]
        return nil if seen.empty?

        text = AgentText::Cleaning.framed(seen)
        joined = "#{part.label} #{part.code}#{(" · #{part.on}" if part.on)}#{(" (#{I18n.t("memory.hook.hint")})" if part.note)}: #{cut(text, ITEM_MAX)}"
        shown = AgentText::Cleaning.framed(joined)

        [ "-", shown.presence, omission(text) { kept?(text, seen) && kept?(shown, joined) } ].compact.join(" ")
      end

      # What the item says of the words the cleaning took out: nothing, when it took none.
      def omission(text)
        if text.empty?
          I18n.t("memory.hook.omitted")
        elsif !yield
          I18n.t("memory.hook.partly_omitted")
        end
      end

      # Whether the cleaning left every word of a text a reader sees (a joiner the cut left alone at its end is none).
      def kept?(cleaned, text)
        AgentText::Cleaning.same_words?(cleaned, AgentText::Cleaning.line(text))
      end
  end
end
