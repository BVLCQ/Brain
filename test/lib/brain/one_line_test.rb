require "test_helper"

# What one line is, once for Brain and its extensions (pitfall 189).
class Brain::OneLineTest < ActiveSupport::TestCase
  BREAKS = { "line feed" => "\n", "carriage return" => "\r", "vertical tab" => "\v", "form feed" => "\f", "next line" => "\u0085", "line separator" => "\u2028", "paragraph separator" => "\u2029" }.freeze

  test "takes a text with something written and refuses a blank one, and each character some reader ends a line at" do
    [ "Forno a lenha", "Pão\tde queijo", " Broa " ].each { assert Brain::OneLine.of?(it), it.inspect }
    [ nil, "", "  ", "\u00a0", "\u200b", "\u2060 \ufeff\u202e" ].each { assert_not Brain::OneLine.of?(it), it.inspect }
    BREAKS.each { |name, char| assert_not Brain::OneLine.of?("Forno#{char}a lenha"), name }
    assert_not Brain::Extensions.one_line?("Forno\va lenha")
  end

  test "refuses it in every title that is one line, and in a manifest's summary" do
    manifest = ->(summary) { Brain::Extensions::Manifest.parse("name" => "fornadas", "version" => "1.0.0", "requires_brain" => ">=3.0 <4", "summary" => summary) }
    assert_equal "Fornadas do dia", manifest.("Fornadas do dia").summary

    BREAKS.each do |name, char|
      title = "Forno#{char}a lenha"
      acting_as(:owner) do
        [ -> { Goal.add(title:) }, -> { goals(:produtores).add_project(title:) }, -> { projects(:reforma).add_deliverable(title:) } ].each { |add| assert_raises(Brain::Error::Validation, name, &add) }
      end
      assert_raises(Brain::Extensions::Refused, name) { manifest.(title) }
    end
  end

  # The rule is one: a copy of it misses the next character somebody finds.
  test "has no copy in the code" do
    copies = Rails.root.glob("{app,lib,extensions}/**/*.rb").select { |file| file.read.lines.any? { |line| line[/\/\[((?:\\[nrvf]|\\u0085|\\u202[89])+)\]\//, 1].to_s.then { it.include?("\\n") && it.include?("2028") } } }

    assert_equal [ "lib/brain/one_line.rb" ], copies.map { it.relative_path_from(Rails.root).to_s }
  end
end
