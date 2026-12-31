require "test_helper"

# What a command declares it takes, every door lets by (spec/01 §8): in bytes of JSON, where a character is up to 12, and not in characters.
class DeclaredSizesTest < ActiveSupport::TestCase
  # The longest ways of writing one character: an emoji's two escapes, and a letter of Portuguese as it is.
  ESCAPED, PLAIN = '\\ud83c\\udf5e'.bytesize, "ç".bytesize

  test "lets by each command with its longest text escaped to the last character, and the rest of it full" do
    heavy = Brain::Commands::Catalog.entries.to_h { [ it.name, bytes_of(it.declaration.params) ] }.select { |_, bytes| bytes > Brain::Commands::Declaration::BODY_MAX }

    assert_empty heavy
    assert_operator bytes_of(Brain::Commands::Catalog.find("inbox.snapshot_save").declaration.params), :>, 60_000_000, "the measure sees the text"
  end

  test "is one number on every door" do
    most = Brain::Commands::Declaration::BODY_MAX

    assert_equal most, BrainMcp::Endpoint.transport.instance_variable_get(:@max_request_bytes)
    assert_equal most, Brain::McpBridge::LINE_LIMIT
  end

  test "is asked of an extension's command too, as it declares itself" do
    declare = ->(**spec) { Brain::Commands::Declaration.build("fornadas.note", controller_path: "x", action: "create", kind: "read", example: {}, ui: true, params: { text: spec }) }
    longest = Brain::Commands::Declaration::LONGEST_TEXT

    assert_equal longest, declare.(type: :string, max: longest).params.dig("text", :max)
    assert_operator longest * ESCAPED, :<, Brain::Commands::Declaration::BODY_MAX, "the longest text of all, with room for the rest"
    [ { type: :string }, { type: :secret }, { type: :strings } ].each { |spec| assert_match "any door", assert_raises(ArgumentError) { declare.(**spec, max: longest + 1) }.message }
    assert_equal longest + 1, declare.(type: :integer, max: longest + 1).params.dig("text", :max)
  end

  private
    def bytes_of(params)
      texts = params.values.map { characters_of(it) }
      texts.max.to_i * ESCAPED + (texts.sum - texts.max.to_i) * PLAIN + 1.kilobyte
    end

    def characters_of(spec)
      longest = spec[:max] || Brain::Commands::Declaration::MAX_LENGTH

      case spec[:type]
      when :string, :secret then longest
      when :strings then longest * (spec[:max_items] || Brain::Commands::Declaration::MAX_ITEMS)
      when :objects then spec[:fields].values.sum { characters_of(it) } * (spec[:max_items] || Brain::Commands::Declaration::MAX_ITEMS)
      else 100
      end
    end
end
