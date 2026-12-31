require "test_helper"
require_relative "../../../support/generated"

# What the CLI prints of somebody else's words, under generated input (spec/03 §4, U13, P10-01b).
class Brain::Cli::TerminalGeneratedTest < ActiveSupport::TestCase
  include Generated

  SEQUENCES = [ "\e[", "\e]", "\eP", "\eX", "\e^", "\e_", "\e(", "\e\\", "\e", "\a", "31;1", "m", "0;", "\u009B", "\u009D", "\u009C", "\u0090", "forno", " ", "\n", "\t", "👩", "🍳", "\u200D", "\uFE0F", "🏽", "می", "خ", "\u200C", "क्", "ष" ].freeze
  SHOWN = "o fim da linha"

  test "leaves nothing a terminal acts on or a reader cannot see, at once and for good" do
    for_generated(600, ->(random) { strange_text(random, SEQUENCES, most: 20) }) do |text|
      clean = Brain::Cli::Terminal.clean(text)

      assert clean.valid_encoding?
      assert_no_match(/[[:cntrl:]&&[^\t\n]]/, clean)
      assert_no_match Brain::Invisible::HIDDEN, clean
      assert_equal clean, Brain::Cli::Terminal.clean(clean)
      assert Brain::Cli::Terminal.clean("#{text}\n#{SHOWN}").end_with?(SHOWN)
    end
  end

  test "prints an answer of any words as one line for each thing, and as JSON that reads back the same" do
    words = ->(random) { strange_text(random, SEQUENCES + [ "**", "- ", "Erro (usage): " ], most: 6).scrub }

    for_generated(300, ->(random) { Array.new(random.rand(4)) { { "code" => words[random], "title" => words[random], words[random] => [ words[random], random.rand(9) ] } } }) do |records|
      printed = Brain::Cli::Markdown.success({ "data" => records })
      assert_equal records.size, printed.lines.size
      assert_equal records, JSON.parse(json = Brain::Cli::Terminal.json(records))
      assert_no_match Brain::Invisible::HIDDEN, json
    end
  end
end
