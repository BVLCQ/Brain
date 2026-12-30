require "test_helper"

# Each call of the memory contract is asked, with nothing written, or acted, always in the extension's voice (issue 464, spec/11 §5.4).
class Memory::ProviderTest < ActiveSupport::TestCase
  NAMES = [ *Memory::Provider::QUESTIONS, *Memory::Provider::ACTS ].freeze

  # Answers every call with how it was made, and says whether a row could be written from inside.
  class Heard
    class << self
      [ *Memory::Provider::QUESTIONS, *Memory::Provider::ACTS, :check ].each do |name|
        define_method(name) do |*given, **options, &block|
          { given:, options:, block: block&.call, voice: Current.voice, extension: Current.acting_extension, quote: Current.quote, held: ActiveRecord::Base.current_preventing_writes }
        end
      end
    end
  end

  test "asks what changes nothing and acts what changes the server, in the extension's voice whoever wanted it" do
    %i[ owner agent unattended ].each do |who|
      acting_as(who) do
        NAMES.each do |name|
          heard = provider.public_send(name, "a", b: 1) { :given }

          assert_equal [ [ "a" ], { b: 1 }, :given ], heard.values_at(:given, :options, :block), name
          assert_equal [ (who == :unattended ? "unattended" : "extension"), "hindsight", nil ], heard.values_at(:voice, :extension, :quote), "#{name} as #{who}"
          assert_equal name.in?(Memory::Provider::QUESTIONS), heard[:held], name
        end
      end
    end
  end

  test "walks a lazy answer inside the question, and leaves an act's as it is" do
    late = Class.new do
      def self.answer = [ 1 ].lazy.map { [ Current.voice, ActiveRecord::Base.current_preventing_writes ] }
      def self.facts(*) = answer
      def self.store(*) = answer
    end
    provider = Memory::Provider.new("hindsight", late)

    acting_as(:owner) do
      assert_equal [ [ "extension", true ] ], provider.facts
      assert_kind_of Enumerator::Lazy, provider.store
    end
  end

  test "checks whether the server is up as a question, and makes its bank as an act" do
    held = Brain::Extensions::MemoryProvider::CHECKS.index_with { provider.check(it, server: "http://127.0.0.1:1")[:held] }

    assert_equal({ "health" => true, "bank" => false, "store" => false, "recall" => true, "forget" => false }, held)
  end

  test "knows every call of the contract, by its page and by Hindsight's class, and answers no other" do
    page = Rails.root.join("lib/brain/extensions/memory_provider.rb").read
    told = page.scan(/^ *#(?: {2,4}|.*?)?- `(\w+)(?:\([^`]*)?`/).flatten | page.scan(/`(store|status|recall|forget|price|mental_model|knowledge_listing)\(/).flatten
    assert_equal [ *NAMES, :check ].map(&:to_s).sort, told.sort

    assert_empty Hindsight::Provider.singleton_methods(false) - NAMES - %i[ check ]
    assert_empty Memory::Provider::QUESTIONS & Memory::Provider::ACTS
    assert_raises(NoMethodError) { provider.name }
  end

  test "has the calls its class has, and is none with no provider on" do
    bare = Memory::Provider.new("hindsight", Class.new { def self.recall(*, **) = [] })

    assert_respond_to bare, :recall
    assert_not_respond_to bare, :usage
    assert_raises(NoMethodError) { bare.usage }
    assert_nil Memory::Provider.of(nil)
    assert_equal "Hindsight::Provider", Memory::Provider.of(Brain::Extensions.registry.memory_provider_of("hindsight")).to_s
  end

  test "reaches a server from a question with its call in the register, and leaves the deadline as it was given" do
    extensions(:hindsight).update!(enabled: true)
    stub_request(:any, %r{\Ahttp://127\.0\.0\.1:8890/}).to_rack(FakeHindsight.new)
    hindsight = Memory::Provider.of(Memory.provider)

    assert_difference("EgressEntry.count") { assert_equal "1.3.0", hindsight.version }
    assert_raises(Brain::Extensions::MemoryProvider::Unavailable, Brain::Extensions::DeadlinePassed) do
      Brain::Extensions.deadline(0.001) { sleep 0.01; hindsight.recall("forno", bank: "memory", limit: 1) }
    end
  end

  private
    def provider = Memory::Provider.new("hindsight", Heard)
end
