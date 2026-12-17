# frozen_string_literal: true

require "json"

module Brain
  # JSON that is safe to land on a terminal or inside a script (spec/03 §4, "agent text is untrusted"): one line, with
  # every control character escaped. JSON already escapes C0 (ESC included); this escapes DEL and the C1 range too (a
  # terminal may read U+009B as CSI), and U+2028/U+2029, which end a line in JavaScript and in some readers. A decoder
  # reads the same text back, so nothing is lost: only how it travels changes.
  #
  # Stdlib only: the MCP server answers its tools with it, and bin/brain's stdio bridge (Brain::McpBridge) writes every
  # message with it.
  module SafeJson
    UNSAFE = /[\u007f-\u009f  ]/

    def self.generate(object)
      JSON.generate(object, script_safe: true).gsub(UNSAFE) { format("\\u%04x", it.ord) }
    end
  end
end
