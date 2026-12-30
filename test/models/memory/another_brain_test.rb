require "test_helper"

# After an import into a Brain that had records, or the way back from one (P9-01c), the server still has what the other Brain handed
# it, under codes that are other records here: none of it answers until this Brain's own is there.
class Memory::AnotherBrainTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  QUESTION = "quando o forno a lenha foi conferido pela equipe?"

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@fake)
    2.times { Memory::Sync.new.run }
    @theirs = Memory::Document.order(:id).map { it.attributes.except("id") }
  end

  teardown { Memory::Sync.store = nil }

  test "asks the server nothing, and says why, until each document of the other Brain was replaced or taken back" do
    taken = @theirs.map { it.merge("signature" => "de outro") } + [ @theirs.first.merge("document_id" => "SRC-9999", "signature" => "de outro") ]
    Memory::Document.take_over(taken, another: true)
    WebMock.reset_executed_requests!

    assert_equal({ "memory" => "another", "knowledge" => "another" }, Memory::Router.new.recall(QUESTION).legs.slice("memory", "knowledge"))
    assert_equal "another", Memory::Dossier.new("PROJ-91").memory
    assert_equal :another, Memory::Overview.recall_state
    assert_nil Memory::Overview.new.banks["memory"].last_sync_at, "none of this Brain's yet"
    assert_not_requested :any, /#{Regexp.escape(FakeHindsight::ROOT.to_s)}|8890/

    report = Memory::Sync.new.run
    assert_equal [ @theirs.size, 1 ], [ report.sent, report.forgotten ]
    assert Memory.of_another?, "sent, and the server has not said it has them"
    assert_not_equal 0, report.pending
    Memory::Sync.new.run
    assert_not Memory.of_another?
    assert_not_equal "another", Memory::Router.new.recall(QUESTION).legs["memory"]
  end

  test "keeps as its own what it had stored itself and the other Brain never touched, so the way back sends nothing again" do
    Memory::Document.where(document_id: "DEC-0902").update_all(signature: "outra")
    Memory::Document.take_over(@theirs.map { it.merge("stored_at" => Memory::Document::ANOTHERS) }, another: true)

    assert_equal %w[ DEC-0902 ], Memory::Document.of_another.pluck(:document_id)
    assert_equal 1, Memory::Sync.new.run.sent
  end

  test "the pages the server's LLM wrote of the other Brain go before anything is sent" do
    MemorySetup.create!(mode: "full", mental_models: true)
    Credential.create!(key: "memory.llm", value: "chave-demo-0514") # secret-scan: allow
    @fake.banks["brain"][:mental_models] = %w[ mm-proj-91 modelo-do-servidor ].to_h { [ it, { "id" => it, "name" => it, "content" => "do outro Brain" } ] }
    Memory::Document.take_over(@theirs.map { it.merge("signature" => "de outro") }, another: true)

    assert_nil Memory::Dossier.new("PROJ-91").as_json["model"]
    assert_equal "another", Memory::Reflection.new("onde estamos com a reforma?").state
    assert_equal I18n.t("memory.another"), assert_raises(Brain::Error::Validation) { acting_as(:owner) { Memory::MentalModels.new.sync } }.message
    pages = @fake.banks["brain"][:mental_models].dup
    Memory::Sync.new.run
    assert_equal %w[ modelo-do-servidor ], @fake.banks["brain"][:mental_models].keys

    @fake.banks["brain"][:mental_models] = pages
    Memory::Document.take_over(@theirs.map { it.merge("signature" => "de outro") }, another: true)
    rebuild
    assert_equal %w[ modelo-do-servidor ], @fake.banks["brain"][:mental_models].keys, "and before a rebuild"
  end

  test "is behind while a document of its own words is the other Brain's still" do
    Memory::Document.where(document_id: "DEC-0902").update_all(stored_at: Memory::Document::ANOTHERS)
    stub_request(:any, FakeHindsight::ROOT).to_raise(Errno::ECONNREFUSED)

    assert_equal 1, Memory::Sync.new.run.pending
  end

  test "asks nothing of a server nobody told it of, says so on Memória, and a rebuild clears what the server says it has" do
    MemorySetup.create!(mode: "full")
    Credential.create!(key: "memory.llm", value: "chave-demo-0515") # secret-scan: allow
    @fake.banks["brain"][:documents]["TASK-9999"] = { text: "do outro Brain", tags: [] }
    @fake.banks["brain"][:mental_models] = { "mm-proj-91" => { "id" => "mm-proj-91", "name" => "mm-proj-91", "content" => "do outro Brain" } }
    2.times { Memory::Document.lose_track }
    before = @theirs.size

    2.times { Memory::Sync.new.run }
    assert_equal [ "untold", :untold, 0 ], [ Memory.silence, Memory::Overview.recall_state, Memory::Sync.new.run.pending ], "a sync does not end it, nor waits for it"
    assert_equal "untold", Memory::Reflection.new("onde estamos com a reforma?").state
    assert_nil Memory::Dossier.new("PROJ-91").as_json["model"]
    assert_equal before, Memory::Overview.new.banks.values.sum { it.documents + it.pending }
    Memory::Document.take_over(Memory::Document.order(:id).map { it.attributes.except("id") }, another: true)
    assert_equal "untold", Memory.silence, "the next Brain is not told either"
    Memory::Sync.new.run
    assert_empty Memory::Document.of_another, "nor does it wait for a document that is none"

    rebuild
    2.times { Memory::Sync.new.run }
    assert_not_includes @fake.banks["brain"][:documents].keys, "TASK-9999"
    assert_empty @fake.banks["brain"][:mental_models]
    assert_nil Memory.silence
  end

  test "every state a leg or a reflection may be in has its words" do
    (Memory::Reflection::STATES - %w[ answered ]).each { |state| %w[ title detail ].each { assert I18n.exists?("conversations.answer.reflection_states.#{state}.#{it}"), state } }
    Memory::Recall::STATES.each { assert I18n.exists?("conversations.answer.states.#{it}"), it }
  end

  test "is asked for again every five minutes, whenever memory is on" do
    Memory::Sync.store = ActiveSupport::Cache::MemoryStore.new
    job = Data.define(:read).new(read: { "settled" => true })
    assert_no_enqueued_jobs(only: Memory::SyncJob) { Backup::Restore::Outcome.ask_again(job) }
    Memory::Document.take_over(@theirs.map { it.merge("signature" => "de outro") }, another: true)
    assert_enqueued_jobs(1, only: Memory::SyncJob) { Backup::Restore::Outcome.ask_again(job) }
    extensions(:hindsight).update!(enabled: false)
    assert_no_enqueued_jobs(only: Memory::SyncJob) { Backup::Restore::Outcome.ask_again(job) }
  end

  private
    def rebuild = acting_as(:owner) { Memory::Sync.new.then { it.rebuild(digest: it.preview(strangers: it.strangers).digest) } }
end
