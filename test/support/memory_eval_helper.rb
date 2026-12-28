require_relative "memory_eval"

# What the eval's test and its live run share: Brain with the memory on, holding the documents the server was given.
module MemoryEvalHelper
  CASSETTE = "hindsight/recall_eval"

  # The day P0-05 first sent the documents: each is an original of that day.
  SENT_ON = Time.utc(2026, 12, 1, 23, 45)

  def remember_the_documents
    extensions(:hindsight).update!(enabled: true)

    MemoryEval.documents.each do |document|
      original = acting_as(:owner) do
        Original.capture(io: StringIO.new(document.content), filename: "#{document.code}.md", kind: "documents", reference: document.reference, captured_at: SENT_ON)
      end
      assert_equal document.code, original.code
    end
  end

  # The port of a development Hindsight, or an error: with none given, Brain's side would ask the installed Brain's (8890),
  # and the eval empties the server it asks.
  def development_port(given)
    port = Integer(given.to_s, exception: false)
    Memory::Runtime::DEVELOPMENT.ports.cover?(port) ? port : raise(ArgumentError, "not a development Hindsight's port: #{given.inspect}")
  end

  def ask_at(port) = Memory::Runtime::State.new(Memory::Runtime.machine.data_dir).update(port:)

  def gold(answered_by) = MemoryEval.gold.select { it.answered_by == answered_by }
  def ask(question) = Memory::Router.new.recall(question)
end
