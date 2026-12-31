require "test_helper"
require_relative "../support/generated"

# The generator itself: a property that holds nothing would pass as well as one that holds.
class GeneratedTest < ActiveSupport::TestCase
  include Generated

  test "makes the input that falls as small as it falls, and says how to have it again" do
    fallen = -> { fall(->(random) { strange_text(random, %w[ pão forno ], most: 30) }) { |text| assert_not text.include?("forno"), "tem forno" } }
    told = fallen.call
    seed = told[/GENERATED_SEED=(\d+)/, 1]

    assert_match(/The smallest that falls:\n"forno"\nMinitest::Assertion: tem forno/, told)
    assert_equal told.lines.first(3), with_seed(seed, &fallen).lines.first(3)
  end

  test "makes lists and tables smaller by what is inside them" do
    told = fall(->(random) { { "a" => [ 1, "farinha #{random.rand}", nil ], "b" => "sal" } }) { |input| assert_not input.to_s.include?("farinha") }

    assert_includes told, %({"a" => ["farinha"]})
  end

  test "keeps to the first fault, and passes over what falls another way" do
    told = fall(->(_random) { "xxab" }) { |text| text.include?("a") ? flunk("tem a") : Integer(text) }

    assert_includes told, %("a"\nMinitest::Assertion: tem a)
  end

  test "falls for what never ends, and for what takes too long" do
    assert_includes fall(->(_random) { 1 }) { |_| def self.deeper = deeper; deeper }, "SystemStackError"
    assert_match(/kept the processor for 0\.\d+ s/, fall(->(_random) { 1 }, within: 0.01) { |_| 20.times { Digest::SHA256.hexdigest("x" * 1_000_000) } })
  end

  private
    def fall(from, **, &)
      assert_raises(Minitest::Assertion) { for_generated(20, from, **, &) }.message
    end

    def with_seed(seed)
      before = ENV["GENERATED_SEED"]
      ENV["GENERATED_SEED"] = seed
      yield
    ensure
      ENV["GENERATED_SEED"] = before
    end
end
