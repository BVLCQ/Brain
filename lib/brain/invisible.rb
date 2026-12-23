# frozen_string_literal: true

module Brain
  # What a reader cannot see in a text, though a program reads it: control and format characters, the ones Unicode says to
  # draw as nothing (`Default_Ignorable_Code_Point`: the zero-width and bidirectional marks, the variation selectors, the
  # Hangul fillers, the tag block U+E0000–U+E0FFF), the noncharacters, and U+2028 and U+2029, which end a line without
  # being the line break a person types. It is told by Unicode's own properties, never by a list of the cases met so far,
  # so the next one is in it already.
  #
  # Two things are not hidden: a tab and an ordinary line break, and what draws an emoji, one U+FE0F after a pictograph
  # and a U+200D between two of them ("❤️", "👩‍🍳").
  #
  # Stdlib only: bin/brain and the MCP bridge load it with no Rails. In the app, AgentText::Cleaning is what uses it.
  module Invisible
    PICTOGRAPH = '\p{Extended_Pictographic}'
    EMOJI = "(?<=#{PICTOGRAPH})\\uFE0F|\\uFE0F\\u20E3|(?<=#{PICTOGRAPH}|\\p{Emoji_Modifier}|#{PICTOGRAPH}\\uFE0F)\\u200D#{PICTOGRAPH}"

    # The class is asked first, so a long answer of plain text (brain_query's 16 MiB) costs one look per character.
    HIDDEN = /(?=[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Default_Ignorable_Code_Point}\p{Noncharacter_Code_Point}])(?![\t\n\r]|#{EMOJI})./

    module_function

    # A JSON text with every hidden character written as its escape: a parser reads the same string back, and whoever
    # reads the text itself, a person or a model, sees that something is there.
    def escape(json)
      json.gsub(HIDDEN) { |char| char.encode(Encoding::UTF_16BE).unpack("n*").map { format("\\u%04x", it) }.join }
    end
  end
end
