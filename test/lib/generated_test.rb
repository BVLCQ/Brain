require "test_helper"
require_relative "../support/generated"

# The generator itself: a property that holds nothing would pass as well as one that holds.
class GeneratedTest < ActiveSupport::TestCase
  include Generated

  test "makes the input that falls as small as it falls, and says how to have it again" do
    fallen = -> { fall(->(random) { strange_text(random, %w[ pão forno ], most: 30) }) { |text| assert_not text.include?("forno"), "tem forno" } }
    told = with(seed: nil, &fallen)
    seed = told[/GENERATED_SEED=(\d+)/, 1]

    assert_match(/The smallest that falls:\n"forno"\nMinitest::Assertion: tem forno/, told)
    assert_equal told.lines.first(3), with(seed:, runs: 1, &fallen).lines.first(3)
  end

  test "tries the same inputs in every run of the suite, and new ones, whose seed it prints, in a campaign" do
    tried = -> { [].tap { |inputs| for_generated(3, ->(random) { random.rand(10**9) }) { inputs << it } } }
    suite = 2.times.map { with(seed: nil, &tried) }
    campaigns = 2.times.map { inputs = nil; printed, = capture_io { inputs = with(seed: nil, runs: 5, &tried) }; [ printed[/GENERATED_SEED=(\d+) GENERATED_RUNS=5$/, 1], inputs ] }

    assert_equal [ 3, 1 ], [ suite.first.size, suite.uniq.size ]
    assert_equal [ 5, 2 ], [ campaigns.first.last.size, campaigns.uniq.size ]
    campaigns.each { |seed, inputs| assert_equal inputs, with(seed:, runs: 5, &tried) }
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

    def with(seed:, runs: nil)
      before = ENV.to_h.slice("GENERATED_SEED", "GENERATED_RUNS")
      ENV.update("GENERATED_SEED" => seed, "GENERATED_RUNS" => runs&.to_s)
      yield
    ensure
      ENV.update({ "GENERATED_SEED" => nil, "GENERATED_RUNS" => nil }.merge(before))
    end
end
