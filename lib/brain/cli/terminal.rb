# frozen_string_literal: true

require "json"
require_relative "../invisible"

module Brain
  module Cli
    # What the CLI prints is safe for a terminal (spec/03 §4, U13): untrusted text (titles, notes, briefs, messages, file
    # snippets) loses every control sequence before `--md` or any terminal view shows it, so a note cannot move the
    # cursor, retitle the window, hide a line or write a link, and keeps its tabs, newlines and UTF-8 text.
    #
    # Plain Ruby, no Rails: bin/brain loads it with the standard library alone.
    module Terminal
      # Whole sequences first, so none leaves its tail behind: CSI (`ESC [`), OSC (`ESC ]`, ended by BEL or ST), the
      # string controls DCS, SOS, PM and APC (`ESC P`, `ESC X`, `ESC ^`, `ESC _`, ended by ST), and the two-character ESC
      # sequences (with their intermediate bytes, as `ESC ( B`). None takes more than its own line.
      SEQUENCES = /
        \e\[[\x30-\x3F]*[\x20-\x2F]*[\x40-\x7E]? |
        \e\][^\a\e\n\r\v\f\u0085\u2028\u2029]*(?:\a|\e\\)? |
        \e[PX^_][^\e\n\r\v\f\u0085\u2028\u2029]*(?:\e\\)? |
        \e[\x20-\x2F]*[\x30-\x7E]
      /x

      # What is left: a lone ESC, C0 controls but tab and newline (carriage return included, which rewrites a line), DEL,
      # C1 controls (U+0080–U+009F, U+0085 NEL among them, and U+009B, which some terminals take as a CSI), the line and
      # paragraph separators U+2028 and U+2029, and the bidirectional marks, embeddings, overrides and isolates that
      # reorder what is shown (U+061C, U+200E, U+200F, U+202A–U+202E, U+2066–U+2069). Every invisible one is written as an
      # escape, so a reader of this file sees what it strips. Beside these goes whatever else a reader cannot see
      # (Brain::Invisible), so `--md` never hands an agent words the owner's screen does not show.
      CONTROLS = /[\x00-\x08\x0B-\x1F\x7F\u0080-\u009F\u061C\u200E\u200F\u2028\u2029\u202A-\u202E\u2066-\u2069]/

      module_function

      def clean(text)
        text.to_s.dup.force_encoding(Encoding::UTF_8).scrub("").gsub(SEQUENCES, "").gsub(CONTROLS, "").gsub(Invisible::HIDDEN, "")
      end

      # The JSON the CLI prints: the envelope as Brain sent it, every string intact, and every character a terminal would
      # act on or a reader cannot see written as its escape, so the data is unchanged for a parser.
      def json(value)
        Invisible.escape(JSON.generate(value))
      end
    end
  end
end
