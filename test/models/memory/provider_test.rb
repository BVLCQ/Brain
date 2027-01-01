require "test_helper"
require "support/broken_providers"

# Each call of the memory contract is asked, with nothing written, or acted, always in the extension's voice (issue 464, spec/11 §5.4).
class Memory::ProviderTest < ActiveSupport::TestCase
  NAMES = [ *Memory::Provider::QUESTIONS, *Memory::Provider::ACTS ].freeze

  # Keeps how each call was made, and whether a row could be written from inside.
  class Heard
    ANSWERS = { facts: 3, usage: Brain::Extensions::MemoryProvider::UsageLog.new(rows: []), bank_documents: [], knowledge_listing: [], status: {}, store: {}, transfer_operation: {},
      examine_server: Brain::Extensions::MemoryProvider::ServerExamination.new(state: "ready", version: "1.3.0", open: false) }.freeze

    class << self
      attr_reader :last

      [ *Memory::Provider::QUESTIONS, *Memory::Provider::ACTS, :check ].each do |name|
        define_method(name) do |*given, **options, &block|
          @last = { given:, options:, block: block&.call, voice: Current.voice, extension: Current.acting_extension, quote: Current.quote, held: ActiveRecord::Base.current_preventing_writes }
          ANSWERS[name]
        end
      end
    end
  end

  test "asks what changes nothing and acts what changes the server, in the extension's voice whoever wanted it" do
    %i[ owner agent unattended ].each do |who|
      acting_as(who) do
        NAMES.each do |name|
          heard = heard_from(name, "a", b: 1) { :given }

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
      def self.recall(*) = answer
      def self.settle_bank(*) = answer
    end
    provider = Memory::Provider.new("hindsight", late)

    acting_as(:owner) do
      assert_equal [ [ "extension", true ] ], provider.recall
      assert_kind_of Enumerator::Lazy, provider.settle_bank
    end
  end

  test "checks whether the server is up as a question, and makes its bank as an act" do
    held = Brain::Extensions::MemoryProvider::CHECKS.index_with { heard_from(:check, it, server: "http://127.0.0.1:1")[:held] }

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
    assert_raises(Memory::Provider::Broken) { bare.usage }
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

  BrokenProviders::LOADED.without("Soro::Recusado", "Soro::Torto", "Soro::Mudo").each do |name|
    test "raises what the contract says in place of what it does not, and reports it, whatever is called: #{name}" do
      broken = Memory::Provider.new("soro", name.constantize)

      BrokenProviders::CALLS.each do |call|
        reports = capture_error_reports(Exception) do
          error = assert_raises(Exception) { broken.public_send(call, "health") }
          own = call.in?(%i[ store forget ]) && name != "Soro::Emperrado"
          assert_equal !own, error.is_a?(Memory::Provider::Broken), call
          assert_equal I18n.t("memory.provider.broken", extension: "soro"), error.message unless own
        end
        assert_equal reports.any? ? [ [ true, call ] ] : [], reports.map { [ it.handled, it.context[:call] ] }, call
      end
    end
  end

  test "takes for no answer what is not one, or what no page could draw" do
    torto = Memory::Provider.new("soro", Soro::Torto)
    (Memory::Provider::ANSWERS.keys - %i[ mental_models mental_model store ]).each { |call| assert_raises(Memory::Provider::Broken) { torto.public_send(call) } }

    model = Brain::Extensions::MemoryProvider::MentalModel.new(id: "mm-a", name: "a", content: "b", refreshed_at: "ontem", refresh_failed: false)
    usage = Brain::Extensions::MemoryProvider::Usage.new(kind: "llm", operation: nil, model: "m", requests: 1, input_tokens: 1, output_tokens: 1, price: "barato")
    found = Brain::Extensions::MemoryProvider::Recollection.new(bank: "memory", code: "SRC-0901", label: "[doc]", excerpt: "forno\xFF", score: 1)
    { mental_model: model, mental_models: [ model ], usage: Brain::Extensions::MemoryProvider::UsageLog.new(rows: [ usage ]), recall: [ found ], version: "é".encode("ISO-8859-1") }.each do |call, answer|
      assert_raises(Memory::Provider::Broken) { answering(call, answer).public_send(call) }
    end
  end

  test "passes a refusal of Brain's own on in its words, reported, and to the decider as it is" do
    refused = Brain::Error::DoorClosed.new("não vai a esse endereço")

    reports = capture_error_reports(Brain::Error) do
      assert_equal [ Brain::Extensions::MemoryProvider::Unavailable, refused.message ], assert_raises(StandardError) { answering(:facts, refused).facts }.then { [ it.class, it.message ] }
    end
    assert_same refused, reports.sole.error
    assert_same refused, assert_raises(Brain::Error) { answering(:decide, refused).decide }
  end

  test "lets by what the contract raises and a full disk, with nothing reported" do
    [ Brain::Extensions::MemoryProvider::Unavailable.new("fora do ar"), Outbound::TooLarge.new, Errno::ENOSPC.new ].each do |error|
      reports = capture_error_reports(Exception) { assert_same error, assert_raises(error.class) { answering(:facts, error).facts } }
      assert_empty reports
    end
  end

  test "seems to have every call when its class does not load, and each is broken" do
    entry = Data.define(:extension, :attributes).new("soro", { provider: "Soro::Sumiu" })
    absent = Memory::Provider.of(entry)

    assert Memory::Provider.broken?(entry)
    assert_equal "Soro::Sumiu", absent.to_s
    BrokenProviders::CALLS.each do |call|
      assert_respond_to absent, call
      assert_raises(Memory::Provider::Broken) { absent.public_send(call) }
    end
    assert_not Memory::Provider.broken?(nil)
    assert_not Memory::Provider.broken?(Brain::Extensions.registry.memory_provider_of("hindsight"))
  end

  private
    def provider = Memory::Provider.new("hindsight", Heard)

    def heard_from(...) = provider.public_send(...).then { Heard.last }

    # One that answers that call so, or raises it.
    def answering(call, answer)
      Memory::Provider.new("soro", Class.new { define_singleton_method(call) { |*, **| answer.is_a?(Exception) ? raise(answer) : answer } })
    end
end
