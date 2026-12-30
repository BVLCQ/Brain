require "test_helper"

# His yes to the LLM reading his memory (P5-13, Memory::Agreement), on the fake Hindsight in its worst case (`llm_reads`): which LLM it is
# for, when it ends, what a cut leaves of it, and that nothing he agreed to delete is read. What every sender does with it.
class Memory::AgreementTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  RETAIN = "http://127.0.0.1:8890/v1/default/banks/brain/memories"

  setup do
    extensions(:hindsight).update!(enabled: true)
    @fake = FakeHindsight.new
    answering
  end

  # Proven in review: anthropic, embed, full by openai, and the next decision went to openai's LLM with no notice.
  test "is for one LLM: with another provider, address or model nothing is read, and the page names both" do
    read_by_llm
    mode "embed"
    mode "full", "provider" => "openai"
    write_one
    before = Memory::Agreement.named(Memory::Agreement.current.terms)
    assert_match(/\Aanthropic · /, before)
    assert_equal changed(before), standing
    2.times { sync }
    assert_empty @fake.llm_reads
    assert_equal I18n.t("memory.bank_reading.full", count: 1), standing, "with a text kept whole that yes is over"

    rebuild
    assert_equal memory_ids, @fake.llm_reads.uniq.sort
    { "a model" => { models: { "consolidation" => "outro-modelo-demo" } }, "his own address" => { providers: { "llm" => "custom" }, base_urls: { "llm" => "http://127.0.0.1:11434/v1" }, models: { "default" => "modelo-demo" } } }.each do |what, change|
      before = Memory::Agreement.named(Memory::Agreement.current.terms)
      MemorySetup.current.update!(change)
      assert_equal changed(before), standing, what
      assert_equal "embed", Memory::Reading.new.current, what
    end
    assert_equal "127.0.0.1 · modelo-demo", Memory::Agreement.named(Memory::Agreement.terms)
  end

  test "stands while he changes what is not the LLM that reads: the key, the reflection's model" do
    read_by_llm
    mode "full", "key" => "chave-demo-0514" # secret-scan: allow
    MemorySetup.current.update!(models: { "reflect" => "outro-modelo-demo", "mental_models" => "outro-modelo-demo" })
    assert_nil standing
    assert_equal "full", Memory::Reading.new.current
  end

  test "is bound to the LLM the preview showed, even with no price to tell two apart" do
    mode "full"
    MemorySetup.current.update!(models: { "default" => "sem-preco-a" })
    seen = Memory::Sync.new.preview
    mode "full", "provider" => "openai", "model" => "sem-preco-b"

    assert_equal seen.cost_label, Memory::Sync.new.preview.cost_label
    assert_equal I18n.t("memory.rebuild.stale"), refused { rebuild(seen.digest) }
    assert_empty @fake.llm_reads
  end

  test "ends with the first text kept whole, and does not come back when that one's record goes" do
    read_by_llm
    mode "embed"
    write_one
    2.times { sync }
    mode "full"
    Memory::Document.find_by!(document_id: "DEC-0903").destroy!

    assert_equal [ 0, "embed", I18n.t("memory.bank_reading.first") ], Memory::Reading.new.then { [ it.behind, it.current, it.standing ] }
    2.times { sync }
    assert_empty @fake.llm_reads
  end

  test "is kept with no document to read, and the first he writes is read" do
    mode "full"
    empty = Object.new
    def empty.documents = []
    def empty.digest = "vazio"
    def empty.skipped = 0
    acting_as(:owner) { Memory::Sync.new(corpus: empty).then { it.rebuild(digest: it.preview.digest) } }
    assert_nil standing

    sync
    assert_equal memory_ids, @fake.llm_reads.uniq.sort
  end

  # Proven in review: 36 reads for 18.
  test "tried again after a cut, the same job goes on; another one, at his new yes, starts over" do
    2.times { sync }
    mode "full"
    seen = digest
    answering { it["PATH_INFO"].include?("knowledge-banks") && it["REQUEST_METHOD"] == "POST" }
    run = acting_as(:owner) { Run.start(:memory_rebuild, arguments: { "digest" => seen }) }
    run.execute_now
    assert_match "com o sim que você já deu", run.reload.steps.first.message
    assert_equal memory_ids.index_with { 2 }, @fake.llm_reads.tally.sort.to_h

    answering
    write_one
    acting_as(:owner) { run.retry }
    run.reload.execute_now
    assert run.reload.succeeded?, run.steps.first.message
    assert_equal memory_ids.index_with { it == "DEC-0903" ? 4 : 2 }, @fake.llm_reads.tally.sort.to_h, "only what he wrote since is read again"
    assert_equal Memory::Corpus.new.documents.size, Memory::Document.told.count

    @fake.llm_reads.clear
    rebuild
    assert_equal memory_ids, @fake.llm_reads.uniq.sort
  end

  test "a job whose yes ended buys nothing more when it is tried again" do
    mode "full"
    run = acting_as(:owner) { Run.start(:memory_rebuild, arguments: { "digest" => digest }) }
    answering { it["PATH_INFO"].include?("knowledge-banks") && it["REQUEST_METHOD"] == "POST" }
    run.execute_now
    answering
    read = @fake.llm_reads.size
    assert_operator read, :>, 0

    mode "embed"
    rebuild
    mode "full"
    acting_as(:owner) { run.retry }
    run.reload.execute_now
    assert_equal I18n.t("memory.rebuild.stale"), run.reload.steps.first.message
    assert_equal read, @fake.llm_reads.size

    rebuild
    assert Memory::Agreement.current.stands?, "a new yes is another job's"
    assert_not Memory::Agreement.spent?(nil)
  end

  test "is not consolidated by the LLM of before, when the server still has it" do
    2.times { sync }
    stranger "alheio-1"
    mode "full"
    answering { :failed if it["REQUEST_METHOD"] == "DELETE" && it["PATH_INFO"].end_with?("alheio-1") }
    rebuild
    2.times { sync }
    @fake.llm_reads.clear
    answering
    made_with(MemorySetup.current.dup.tap { it.models = { "default" => "outro-modelo-demo" } })
    travel 13.hours
    sync
    assert_empty strangers
    assert_empty @fake.llm_reads
    made_with(MemorySetup.current)
    sync
    assert_equal memory_ids, @fake.llm_reads.uniq.sort
  end

  test "a retry says no yes for another LLM" do
    mode "full"
    run = acting_as(:owner) { Run.start(:memory_rebuild, arguments: { "digest" => digest }) }
    answering { it["REQUEST_METHOD"] == "POST" && it["PATH_INFO"].end_with?("/memories") }
    run.execute_now
    answering
    mode "full", "provider" => "openai"
    acting_as(:owner) { run.retry }
    run.reload.execute_now

    assert_equal I18n.t("memory.rebuild.stale"), run.reload.steps.first.message
    assert_empty @fake.llm_reads
  end

  # Proven in review: two of three stayed for good, read, with nothing said.
  test "deletes what only the server knew before the LLM reads anything, whatever cuts it" do
    2.times { sync }
    3.times { stranger "alheio-#{it}" }
    mode "full"
    gone, known = 0, Memory::Document.count
    answering { it["REQUEST_METHOD"] == "DELETE" && (gone += 1) > known + 1 }
    refused { rebuild }
    assert_operator strangers.size, :<, 3
    assert_not_empty strangers

    answering
    2.times { sync }
    assert_empty strangers
    assert_equal memory_ids.index_with { 2 }, @fake.llm_reads.tally.sort.to_h
    assert_nil standing
  end

  test "goes on without the one the server fails to delete, says so, and consolidates once it is gone" do
    2.times { sync }
    %w[ alheio-1 alheio-2 ].each { stranger it }
    mode "full"
    answering { :failed if it["REQUEST_METHOD"] == "DELETE" && it["PATH_INFO"].end_with?("alheio-1") }
    rebuild
    2.times { sync }

    assert_equal %w[ alheio-1 ], strangers
    assert_equal memory_ids.index_with { 1 }, @fake.llm_reads.tally.sort.to_h, "extracted, and not consolidated"
    assert_equal [ I18n.t("memory.bank_reading.to_go", count: 1), I18n.t("memory.bank_reading.in_short.to_go") ], Memory::Reading.new.then { [ it.standing, it.in_short ] }
    Memory::Runtime.new.check("bank")
    assert_equal false, settings["enable_auto_consolidation"], "nor by Reparar"

    answering
    travel 13.hours
    sync
    assert_empty strangers
    assert_nil standing
    assert_equal memory_ids.index_with { 2 }, @fake.llm_reads.tally.sort.to_h
  end

  # Proven in review: eight extra reads.
  test "holds the consolidation in a repair between the cut and what is still to go" do
    2.times { sync }
    mode "full"
    gone = 0
    answering { it["REQUEST_METHOD"] == "DELETE" && (gone += 1) > 2 }
    refused { rebuild }
    answering
    Memory::Runtime.new.check("bank")
    assert_empty @fake.llm_reads

    2.times { sync }
    assert_equal memory_ids.index_with { 2 }, @fake.llm_reads.tally.sort.to_h
  end

  test "does not go from one Brain to another, and is none while nobody knows what the server has" do
    read_by_llm
    rows = Memory::Document.order(:id).map { it.attributes.except("id") }
    Memory::Document.take_over(rows)
    assert_equal "full", Memory::Reading.new.current, "the way back of the same Brain"

    Memory::Document.lose_track
    assert_equal "embed", Memory::Reading.new.current
    write_one
    sync
    assert_empty @fake.llm_reads

    Memory::Document.take_over(rows, another: true)
    assert_nil Memory::Agreement.last
  end

  # As the rows are in the runtime's file (a renewal's way back) and in a kept Brain's database (a restore).
  { "a file" => :iso8601.to_proc, "a database" => ->(at) { at.strftime("%Y-%m-%d %H:%M:%S.%6N") } }.each do |where, written|
    test "comes back from a saved copy as it was, and one that ended meanwhile comes back ended, whichever way it did: #{where}" do
      freeze_time
      mode "full"
      Memory::Agreement.give(run: 7)
      rows = Memory::Document.order(:id).map { |row| row.attributes.except("id").merge("stored_at" => row.stored_at&.utc&.then(&written)) }
      stands = -> { Memory::Document.take_over(rows).then { Memory::Agreement.current.present? } }
      restore = ->(at) { Event.create!(action: "restore_applied", eventable_type: "Backup::Restore", prov: "sistema", occurred_on: Current.today, presence: "system", actor_kind: "system", particulars: {}, created_at: at) }

      Memory::Document.delete_all
      restore.(1.minute.ago)
      assert stands.call, "nothing ended it"

      Memory::Agreement.withdraw
      assert_not stands.call, "this Brain says that it ended"
      assert Memory::Agreement.spent?(7)
      Memory::Document.where(Memory::Document::AGREED).update_all(signature: JSON.generate("terms" => Memory::Agreement.terms, "jobs" => [ 6 ]))
      assert stands.call, "what ended was another"

      { 1.minute.from_now => false, 1.minute.ago => true }.each do |brought, stood|
        Memory::Document.delete_all
        import = Run.create!(kind: Brain2::Import::KIND, status: Run::STATUSES[:succeeded], presence: "owner", actor_kind: "owner", arguments: { "report" => { "brought_at" => brought.iso8601(6) } })
        assert_equal stood, stands.call, "a Brain 2 that came at #{brought}"
        import.delete
      end

      Memory::Document.delete_all
      restore.(1.minute.from_now)
      assert_not stands.call, "this database took the place of the one it was given in"
      Memory::Document.delete_all
      Memory::Agreement.give(run: 7)
      assert stands.call, "and has it still"
    end
  end

  test "covers in a restore every text the bank has as it is here, and none it has otherwise" do
    read_by_llm
    rows = Memory::Document.order(:id).map { it.attributes.except("id") }
    ends = ->(given) { Memory::Agreement.covering(given).find { it["document_id"] == "!" }["state"] == "failed" }
    assert_not ends.(rows)
    write_one
    assert ends.(rows), "one that is written otherwise here"
    assert_equal rows.reject { it["document_id"] == "!" }, Memory::Agreement.covering(rows).reject { it["document_id"] == "!" }

    without = rows.reject { it["document_id"] == "!" }
    assert_same without, Memory::Agreement.covering(without)
  end

  test "ends where another process ended it, and only the yes that was read is marked" do
    mode "full"
    Memory::Agreement.give(run: 7)
    seen = Memory::Agreement.current
    Memory::Agreement.withdraw
    seen.consolidating!
    assert_not Memory::Agreement.current

    Memory::Agreement.give(run: 8)
    seen.consolidating!
    assert_not Memory::Agreement.current.consolidating?
    Memory::Agreement.current.consolidating!
    assert Memory::Agreement.current.consolidating?
  end

  test "says that an import of a Brain 2 ends it to who may bring one, and to nobody else" do
    mode "full"
    said = -> { Memory::Agreement.lines.map(&:to_s) }
    acting_as(:owner) { Extension.turn_on("brain2_import") }
    assert_equal I18n.t("memory.agreement.importing"), said.call.last
    acting_as(:owner) { Extension.find_by!(name: "brain2_import").turn_off }
    assert_equal I18n.t("memory.agreement.from_then_on"), said.call.last
  end

  test "asks again after an older Brain, which knows no mark, sent a text whole" do
    read_by_llm
    Memory::Document.find_by!(document_id: "DEC-0903").then { it.update!(signature: Memory::Reading.text_of(it.signature)) }
    assert_equal I18n.t("memory.bank_reading.full", count: 1), standing
    write_one
    2.times { sync }
    assert_empty @fake.llm_reads
  end

  test "clears another Brain's documents under the yes he gave, whatever cuts it" do
    2.times { sync }
    mode "full"
    Memory::Document.take_over(Memory::Document.order(:id).map { it.attributes.except("id").merge("signature" => "outra") }, another: true)
    gone = 0
    answering { it["REQUEST_METHOD"] == "DELETE" && (gone += 1) > 2 }
    refused { rebuild }
    assert_equal "full", Memory::Reading.new.current
    answering
    2.times { sync }
    assert_equal memory_ids.index_with { 2 }, @fake.llm_reads.tally.sort.to_h
    assert_not Memory.of_another?
  end

  test "waits for the server to have the LLM he chose: neither a rebuild nor a sync hands it to the one before" do
    MemorySetup.current
    mode "full"
    made_with(MemorySetup.current)
    rebuild
    MemorySetup.current.update!(models: { "default" => "outro-modelo-demo" })
    assert_equal I18n.t("memory.rebuild.another_llm"), refused { rebuild }

    made_with(MemorySetup.current)
    rebuild
    made_with(MemorySetup.current.dup.tap { it.models = {} })
    @fake.llm_reads.clear
    write_one
    assert sync.held
    assert_empty @fake.llm_reads

    kept = Memory::ServerSetup.record(MemorySetup.current).then { it.merge("llm" => it["llm"].except("models")) }
    Memory::Runtime.new.state.update(made_with: [ kept ])
    assert_not Memory::ServerSetup.new.stale?, "a record from before the models were in it says nothing of them"
    sync
    assert_equal %w[ DEC-0903 ], @fake.llm_reads.uniq
  end

  test "is asked of nobody while the server would send to one he refused" do
    mode "full"
    made_with(MemorySetup.current)
    mode "full", "provider" => "openai"
    assert_equal I18n.t("memory.withheld"), refused { rebuild }
    assert_empty @fake.llm_reads
  end

  test "a store the server failed is still one the LLM was to read" do
    mode "full"
    answering { :failed if it["REQUEST_METHOD"] == "POST" && it["PATH_INFO"].end_with?("/memories") }
    rebuild
    assert_equal [ 0, nil ], Memory::Reading.new.then { [ it.behind, it.standing ] }

    answering
    travel 13.hours
    sync
    assert_equal memory_ids, @fake.llm_reads.uniq.sort
  end

  test "no sync he or a relay of his words asks for, no check of the server and no test of a part stands for it" do
    mode "full"
    %i[ owner relay ].each { |who| acting_as(who) { Memory::SetupJobs.sync_now }.then { it.execute_now; assert it.reload.succeeded? } }
    Memory::Runtime::Kinds::VERIFY.each { Memory::Runtime.new.check(it) }
    acting_as(:owner) { Memory::SetupJobs.start_slot_test("embeddings") }.execute_now
    assert_empty @fake.llm_reads
    assert_equal "chunks", settings["retain_extraction_mode"]
    assert_equal I18n.t("memory.bank_reading.full", count: memory_ids.size), standing
  end

  test "stands through the extension off and on, and what he wrote meanwhile is read then, once" do
    read_by_llm
    extensions(:hindsight).update!(enabled: false)
    write_one
    sync
    assert_empty @fake.llm_reads
    extensions(:hindsight).update!(enabled: true)
    2.times { sync }
    assert_equal({ "DEC-0903" => 2 }, @fake.llm_reads.tally)
  end

  test "a process that dies in the middle leaves the rest to whoever comes next, under the same yes" do
    2.times { sync }
    stranger "alheio-1"
    mode "full"
    gone = 0
    stub_request(:any, FakeHindsight::ROOT).to_rack(->(env) { env["REQUEST_METHOD"] == "DELETE" && (gone += 1) > 3 ? raise(Interrupt) : @fake.call(env) })
    assert_raises(Interrupt) { rebuild }
    answering
    2.times { sync }
    assert_empty strangers
    assert_equal memory_ids.index_with { 2 }, @fake.llm_reads.tally.sort.to_h
    assert_nil standing
  end

  test "is no document: not counted, not sent, not forgotten" do
    read_by_llm
    assert_equal Memory::Corpus.new.documents.size, Memory::Overview.new.documents.total
    assert_equal memory_ids.size, Memory::Overview.new.banks["memory"].documents
    WebMock.reset_executed_requests!
    assert_equal 0, sync.pending
    assert_not_requested :delete, /documents/
  end

  test "writes a cost as he reads one" do
    preview = Memory::Sync.new.preview.with(mode: "full", cost: BigDecimal("1234.5"))
    assert_equal I18n.t("memory.rebuild.cost", cost: "1.234,50"), preview.cost_label
  end

  private
    # The fake, but for the calls the block names: refused, or answered with an error of the server's own (`:failed`).
    def answering(&broken)
      stub_request(:any, FakeHindsight::ROOT).to_rack(lambda do |env|
        case broken&.call(env)
        when :failed then [ 500, { "content-type" => "application/json" }, [ "{}" ] ]
        when true then raise Errno::ECONNREFUSED
        else @fake.call(env)
        end
      end)
    end

    def sync = Memory::Sync.new.run
    def digest = Memory::Sync.new.then { it.preview(strangers: it.strangers) }.digest
    def rebuild(seen = digest) = acting_as(:owner) { Memory::Sync.new.rebuild(digest: seen) }
    def refused(&) = assert_raises(Brain::Error::Validation, &).message

    def mode(name, llm = {})
      llm = { "provider" => "anthropic", "key" => "chave-demo-0513" }.merge(llm) # secret-scan: allow
      acting_as(:owner) { MemorySetup.current.configure(mode: name, slots: name == "full" ? { "llm" => llm } : {}) }
    end

    def read_by_llm
      mode "full"
      rebuild
      2.times { sync }
      @fake.llm_reads.clear
    end

    def write_one = acting_as(:owner) { decisions(:vespera_natal).update!(rationale: "Os padeiros passam a noite com as famílias, #{SecureRandom.hex(4)}.") }
    def stranger(id) = @fake.banks["brain"][:documents][id] = { text: "De outro programa.", tags: [] }
    def strangers = @fake.banks["brain"][:documents].keys.grep(/alheio/)
    def made_with(setup) = Memory::Runtime.new.state.update(made_with: [ Memory::ServerSetup.record(setup) ])
    def changed(before) = I18n.t("memory.bank_reading.changed", before:, now: Memory::Agreement.named(Memory::Agreement.terms))
    def standing = Memory::Reading.new.standing
    def settings = @fake.banks.dig("brain", :config)
    def memory_ids = Memory::Corpus.new.documents.select { it.bank == "memory" }.map(&:id).sort
end
