require "test_helper"

# The Core's side of the decider (P5-08, G-08): whether one is on, and asking it whether two tasks are the same, with
# only their codes, titles and people. Off, memory none, no consent or no provider: none is on. Down, refused or
# malformed: Memory::Decider::Unavailable, with the reason in PT-BR.
class Memory::DeciderTest < ActiveSupport::TestCase
  include TaskTestHelper

  CONSENT = "2026-12-14T10:00:00-03:00"
  SYSTEMONE = "https://inference.hindsight.vectorize.io/v1/systemone"

  # A memory provider that keeps the question it was asked, and answers yes.
  class Recorder
    cattr_accessor :questions, default: []

    def self.decide(question)
      questions << question
      Brain::Extensions::MemoryProvider::Verdict.new(answer: "yes", reason: "mesma vistoria", provider: question.slot.provider, model: question.slot.model)
    end
  end

  setup do
    Recorder.questions = []
  end

  test "is on with a hosted decider the owner consented to, memory on and its provider on" do
    assert_not Memory::Decider.new.available?, "the decider is off by default"

    decider_on
    assert Memory::Decider.new.available?

    MemorySetup.sole.update!(mode: "none")
    assert_not Memory::Decider.new.available?, "memory none"

    MemorySetup.sole.update!(mode: "embed", consents: {})
    assert_not Memory::Decider.new.available?, "no consent"

    MemorySetup.sole.update!(consents: { "decider" => CONSENT })
    extensions(:hindsight).update!(enabled: false)
    assert_not Memory::Decider.new.available?, "the memory provider off"
  end

  test "sends only the two tasks' codes, titles and people" do
    decider_on

    verdict = Memory::Decider.new(provider: recorder).same_task?(tasks(:forno_novo), tasks(:forno))

    assert verdict.yes?
    question = Recorder.questions.sole
    assert_equal "same_task", question.kind
    assert_equal %i[ code title people ], Brain::Extensions::MemoryProvider::Subject.members
    assert_equal [ [ "TASK-0902", "Encomendar o forno novo" ], [ "TASK-0901", "Conferir o forno a lenha" ] ], question.subjects.map { [ it.code, it.title ] }
    assert_equal [ tasks(:forno_novo), tasks(:forno) ].map { it.people.map(&:slug) }, question.subjects.map(&:people)
    assert_equal [ "hindsight", "hs-decide-1-flash", false ], [ question.slot.provider, question.slot.model, question.slot.local ]
  end

  test "asks the hosted decider through hindsight, and reads its verdict" do
    decider_on
    stub_request(:post, SYSTEMONE).to_return(body: JSON.generate(answers: { same_task: { answer: "no", reason: "uma é compra" } }))

    verdict = Memory::Decider.new.same_task?(tasks(:forno_novo), tasks(:forno))

    assert_equal [ "no", "uma é compra", "hindsight" ], [ verdict.answer, verdict.reason, verdict.provider ]
  end

  test "raises Unavailable, in PT-BR, when no decider is on, or the one on is down, refused or malformed" do
    error = assert_raises(Memory::Decider::Unavailable) { Memory::Decider.new.same_task?(tasks(:forno_novo), tasks(:forno)) }
    assert_match "decisor", error.message

    decider_on
    [ ->(stub) { stub.to_raise(Errno::ECONNREFUSED) }, ->(stub) { stub.to_return(body: "<html>") } ].each do |down|
      down.(stub_request(:post, SYSTEMONE))
      error = assert_raises(Memory::Decider::Unavailable) { Memory::Decider.new.same_task?(tasks(:forno_novo), tasks(:forno)) }
      assert_match "decisor", error.message
    end

    Credential.find_by!(key: "memory.decider").destroy!
    error = assert_raises(Memory::Decider::Unavailable) { Memory::Decider.new.same_task?(tasks(:forno_novo), tasks(:forno)) }
    assert_match "chave", error.message
  end

  private
    def decider_on
      extensions(:hindsight).update!(enabled: true)
      MemorySetup.create!(mode: "embed", providers: { "decider" => "hindsight" }, consents: { "decider" => CONSENT })
      Credential.create!(key: "memory.decider", value: "chave-decisor-demo-0003")
    end

    def recorder
      Brain::Extensions::Registry::Entry.new(point: :memory_provider, extension: "hindsight", key: "hindsight",
        attributes: { provider: "Memory::DeciderTest::Recorder" })
    end
end
