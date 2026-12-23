# frozen_string_literal: true

require "json"
require_relative "invisible"

module Brain
  # JSON that is safe to land on a terminal or inside a script (spec/03 §4, "agent text is untrusted"): one line, with
  # every character its reader cannot see escaped (Brain::Invisible). JSON already escapes C0 (ESC included); this escapes
  # DEL and the C1 range too (a terminal may read U+009B as CSI), U+2028/U+2029, which end a line in JavaScript and in some
  # readers, and the zero-width, bidirectional and tag characters, in which a stored text could carry words the owner never
  # saw to the model that reads the answer (issue #80). A decoder reads the same text back, so nothing is lost: only how it
  # travels changes.
  #
  # Stdlib only: the MCP server answers its tools with it, and bin/brain's stdio bridge (Brain::McpBridge) writes every
  # message with it.
  module SafeJson
    def self.generate(object)
      Invisible.escape(JSON.generate(object, script_safe: true))
    end
  end
end
