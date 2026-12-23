require "test_helper"

# What a reader cannot see (Brain::Invisible), and the JSON of the MCP answers and of the CLI, where it travels escaped:
# the data is the same for a parser, and nothing in it is hidden from whoever reads the answer's text (#80).
class Brain::InvisibleTest < ActiveSupport::TestCase
  HIDDEN = [ "\u0000", "\u001B", "\u007F", "\u0085", "\u00AD", "\u034F", "\u061C", "\u115F", "\u1160", "\u180E", "\u200B", "\u200D", "\u200E", "\u2028",
    "\u2029", "\u202E", "\u2060", "\u2069", "\u2800", "\u3164", "\uFE00", "\uFE0F", "\uFEFF", "\uFFA0", "\uFFFE", "\u{1D173}", "\u{E0001}", "\u{E0041}",
    "\u{E007F}", "\u{E0100}", "\u{E01EF}" ].freeze
  SEEN = [ "\t", "\n", "\r", " ", "\u00A0", "ç", "e\u0301", "…", "東", "😀", "❤️", "👩‍🍳", "👩🏽‍🍳", "❤️‍🔥", "1️⃣", "می\u200Cخ", "ك\u200Dم", "क\u094D\u200Dष",
    "ক\u09CD\u200Cষ", "ක\u0DCA\u200Dෂ" ].freeze

  test "tells the hidden characters from the ones a person types or sees" do
    HIDDEN.each { |char| assert_match Brain::Invisible::HIDDEN, "a#{char}b", char.dump }
    SEEN.each { |char| assert_no_match Brain::Invisible::HIDDEN, "a#{char}b", char.dump }
  end

  test "takes an emoji's own characters for hidden where they draw none" do
    [ "❤\uFE0F\uFE0F", "👩\u200D\u200D🍳", "👩\u200Dx", "x\u200D🍳", "\u200D🍳" ].each { assert_match Brain::Invisible::HIDDEN, it, it.dump }
  end

  test "takes a joiner for hidden but once between two letters of a script that uses it" do
    [ "می\u200C\u200Cخ", "م\u200Cx", "x\u200Cم", "م\u200C م", "a\u200Cb", "\u200Cم", "م\u200C", "ᠠ\u180B\u200C\u180Bᠠ", "ክ\u200Cክ" ].each do
      assert_match Brain::Invisible::HIDDEN, it, it.dump
    end
  end

  test "writes hidden characters as escapes in the JSON an agent reads, the same data for a parser" do
    value = { "title" => "Pão#{HIDDEN.join}❤️", "k\u200B" => [ "\u{E0041}" ] }

    [ Brain::SafeJson.generate(value), Brain::Cli::Terminal.json(value) ].each do |json|
      assert_equal value, JSON.parse(json)
      assert_no_match Brain::Invisible::HIDDEN, json
      [ '\u200b', '\udb40\udc41', '\ufe00', "❤️" ].each { assert_includes json, it }
    end
  end
end
