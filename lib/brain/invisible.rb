# frozen_string_literal: true

module Brain
  # What a reader cannot see in a text, though a program reads it: control and format characters, the ones Unicode says to
  # draw as nothing (`Default_Ignorable_Code_Point`: the zero-width and bidirectional marks, the variation selectors, the
  # Hangul fillers, the tag block U+E0000–U+E0FFF), the noncharacters, U+2028 and U+2029, which end a line without being
  # the line break a person types, U+2800, the Braille pattern with no dots, and U+FFFC, the place of an object that is not there. All but those last two are told by
  # Unicode's own properties, never by a list of the cases met so far, so the next one is in it already.
  #
  # Three things are not hidden: a tab and an ordinary line break; what draws an emoji, one U+FE0F after a pictograph and
  # a U+200D between two of them ("❤️", "👩‍🍳"); and one U+200C or U+200D between two letters of a script that spells with
  # them, as Persian ("می‌خواهم") and Hindi ("क्‍ष") do.
  #
  # Stdlib only: bin/brain and the MCP bridge load it with no Rails. In the app, AgentText::Cleaning is what uses it.
  module Invisible
    PICTOGRAPH = '\p{Extended_Pictographic}'
    EMOJI = "(?<=#{PICTOGRAPH})\\uFE0F|\\uFE0F\\u20E3|(?<=#{PICTOGRAPH}|\\p{Emoji_Modifier}|#{PICTOGRAPH}\\uFE0F)\\u200D#{PICTOGRAPH}"

    # The scripts whose letters join, by Unicode's own names. A letter that is itself hidden (Mongolian and Khmer have
    # some) holds no joiner: it leaves, and the joiner would be left between two that are not letters of the script.
    JOINING = "[[\\p{Arabic}\\p{Syriac}\\p{Mongolian}\\p{Devanagari}\\p{Bengali}\\p{Gurmukhi}\\p{Gujarati}\\p{Oriya}\\p{Tamil}\\p{Telugu}" \
      "\\p{Kannada}\\p{Malayalam}\\p{Sinhala}\\p{Khmer}\\p{Myanmar}]&&[\\p{L}\\p{M}]&&[^\\p{Default_Ignorable_Code_Point}]]"
    JOINER = "(?<=#{JOINING})[\\u200C\\u200D]#{JOINING}"

    # The class is asked first, so a long answer of plain text (brain_query's 16 MiB) costs one look per character.
    HIDDEN = /(?=[\p{Cc}\p{Cf}\p{Zl}\p{Zp}\p{Default_Ignorable_Code_Point}\p{Noncharacter_Code_Point}\u2800\uFFFC])(?![\t\n\r]|#{EMOJI}|#{JOINER})./

    # Each hidden character's escape, kept once it was written: a long answer may be made of nothing else.
    ESCAPED = Hash.new { |escapes, char| escapes[char] = char.encode(Encoding::UTF_16BE).unpack("n*").map { format("\\u%04x", it) }.join }

    module_function

    # A JSON text with every hidden character written as its escape: a parser reads the same string back, and whoever
    # reads the text itself, a person or a model, sees that something is there.
    def escape(json)
      json.gsub(HIDDEN, ESCAPED)
    end
  end
end
