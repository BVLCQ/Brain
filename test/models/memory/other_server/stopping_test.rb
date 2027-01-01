require "test_helper"
require "support/other_memory_server"

# He can always stop the sending (P5-14, spec/05 §1b): going back, turning memory off, another address, or canceling the job, in the middle
# of a sync or a rebuild. The fakes count what arrives after his press: nothing, for what was on its way is the store he pressed during.
# He presses from a thread of his own, as his request is another than the job.
class Memory::OtherServer::StoppingTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper, OtherMemoryServer

  ANOTHER = "https://forno-demo.example"
  TEXTS = %r{/(?:memories|ingest)\z}

  setup do
    @another = FakeHindsight.new
    stub_request(:any, %r{\A#{ANOTHER}/}).to_rack(@another)
    more_decisions 60
  end

  WAYS = {
    "back" => -> { Memory::OtherServer.leave },
    "off" => -> { MemorySetup.current.configure(mode: "none") },
    "another address" => -> { Memory::OtherServer.new(address: ANOTHER).then { it.use(it.test.proof) } }
  }.freeze

  WAYS.each do |way, act|
    { "a sync" => :start_a_sync, "a rebuild" => :start_a_rebuild }.each do |job, start|
      test "#{way}, in the middle of #{job}, lets nothing more go, and the job ends" do
        here = held_here
        move_there
        sync_all
        more_decisions 60, from: 7_000
        run = send(start)

        press_during_the_first_store(act) { run.execute_now }

        assert_equal [ 1, [], [] ], [ stores(@there).size, stores(@here), stores(@another) ], "the one on its way, and no other"
        assert_equal Run::STATUSES[:canceled], run.reload.status
        assert_match "Parou: a memória não está mais no servidor", run.steps.first.message
        assert_equal way == "another address", MemorySetup.current.elsewhere?
        assert_equal (way == "another address" ? [] : here), Memory::Document.told.order(:document_id).pluck(:document_id, :state), "nothing of it is on the account of the one there is now"
        assert_not in_person { run.retry || run.resume }

        [ @there, @here, @another ].each { it.heard.clear }
        sync_all
        assert_empty @there.heard, "nor does the next sync ask anything there"
      end
    end
  end

  test "canceling the job stops it, keeps what went, and leaves the rest for the next sync" do
    move_there
    run = start_a_sync

    press_during_the_first_store(-> { run.class.find(run.id).cancel }) { run.execute_now }

    assert_equal 1, stores(@there).size
    assert_equal 25, Memory::Document.told.count, "the batch that went is on the account"
    assert_match "Parou, como você pediu, depois de mandar 25 documentos", run.reload.steps.first.message
    assert_enqueued_jobs(0, only: Memory::SyncJob) { run.execute_now }

    sync_all
    assert_equal 0, Memory::Sync.new.missing.values.sum
    sent = sent_there
    assert_equal sent.uniq, sent, "nothing goes twice"
  end

  test "canceling a rebuild stops it too, and the next sync ends what it began" do
    move_there
    sync_all
    run = start_a_rebuild

    press_during_the_first_store(-> { run.class.find(run.id).cancel }) { run.execute_now }

    assert_equal [ 1, Run::STATUSES[:canceled] ], [ stores(@there).size, run.reload.status ]
    sync_all
    assert_equal 0, Memory::Sync.new.missing.values.sum
    assert_equal Memory::Corpus.new.documents.select { it.bank == "memory" }.map(&:id).sort, @there.banks.fetch(MemorySetup.current.server_bank)[:documents].keys.sort
  end

  test "stops a sync that no job asked for" do
    move_there

    press_during_the_first_store(WAYS["back"]) { acting_as(:system) { Memory::Sync.run_requested(nil) } }

    assert_equal [ 1, [] ], [ stores(@there).size, stores(@here) ]
  end

  # The settings of the bank are read and written first, by calls of their own, each to the server there is as it is made: pressed during any of
  # them, the store that follows would go to the one he changed to.
  test "pressed during any call before the texts, no text goes, there or to the next one" do
    move_there
    before = calls_before_the_texts { acting_as(:system) { Memory::Sync.new.run } }
    assert_operator before, :>, 1

    WAYS.each do |way, act|
      before.times do |time|
        in_person { Memory::OtherServer.leave } if MemorySetup.current.elsewhere?
        move_there
        [ @there, @here, @another ].each { it.heard.clear }
        arrived = 0
        stub_there { press(act) if (arrived += 1) == time + 1 }

        acting_as(:system) { Memory::Sync.new.run }

        assert_operator arrived, :>, time, way
        assert_empty [ @there, @here, @another ].flat_map { stores(it) }, "#{way}, at the call #{time + 1}"
        assert_empty Memory::Document.told, "nor is a failure written on the account of the one there is now"
      end
    end
    assert EgressEntry.where(purpose: "memory.server", allowed: false, bytes_out: 0).exists?, "the register says what did not go"
  end

  test "canceled during any call before the texts, no text goes" do
    move_there
    before = calls_before_the_texts { acting_as(:system) { Memory::Sync.new.run } }

    before.times do |time|
      in_person { Memory::OtherServer.leave }
      move_there
      run = start_a_sync
      @there.heard.clear
      arrived = 0
      stub_there { press(-> { run.class.find(run.id).cancel }) if (arrived += 1) == time + 1 }

      run.execute_now

      assert_empty stores(@there), "at the call #{time + 1}"
      assert_equal I18n.t("runs.kinds.memory_sync.results.canceled", count: 0), run.reload.steps.first.message
    end
  end

  test "a call that was let go before he left and did not go yet does not go" do
    move_there
    @there.heard.clear
    address = "#{THERE}/v1/default/banks/#{MemorySetup.current.server_bank}/memories"

    assert_raises(Outbound::Refused) do
      Outbound.request("memory.server", address, method: :post, body: "fermento", payload_class: "owner_text", bearer: -> { press(WAYS["back"]).then { KEY } })
    end
    assert_empty @there.heard
    assert_equal [ false, 0 ], EgressEntry.order(:id).last.then { [ it.allowed, it.bytes_out ] }
  end

  test "a job left waiting, or cut by an update or a crash, runs against neither server once he left" do
    WAYS.each do |way, act|
      { "waiting" => :queued, "cut halfway" => :running }.each do |state, status|
        move_there
        run = start_a_sync
        run.update!(status: Run::STATUSES[status])
        [ @there, @here, @another ].each { it.heard.clear }

        in_person(&act)
        assert_equal Run::STATUSES[:canceled], run.reload.status, "#{way}, #{state}"
        Run.requeue_waiting
        run.execute_now
        assert_not in_person { run.resume || run.retry }
        assert_empty [ @there, @here, @another ].flat_map { stores(it) }, "#{way}, #{state}"
        in_person { Memory::OtherServer.leave } if MemorySetup.current.elsewhere?
      end
    end
  end

  test "one that failed there is not tried again against another" do
    move_there
    run = start_a_rebuild
    run.update!(status: Run::STATUSES[:failed])
    run.steps.first.update!(state: "falhou")
    in_person { Memory::OtherServer.leave }

    error = in_person { assert_raises(Brain::Error::Validation) { run.retry } }
    assert_match "era de outro servidor de memória", error.message
  end

  test "one of this computer's, cut before he went there, is not taken up against the other" do
    in_person { MemorySetup.current.configure(mode: "embed") }
    run = start_a_sync
    run.update!(status: Run::STATUSES[:running])
    move_there
    @there.heard.clear

    assert run.reload.canceled?
    assert_not in_person { run.resume }
    run.update!(status: Run::STATUSES[:queued], finished_at: nil)
    run.execute_now
    assert_empty stores(@there), "nor if its own job was still there"
  end

  test "a sync asked for while it was there does nothing against this computer's" do
    Memory::Sync.store = ActiveSupport::Cache::MemoryStore.new
    move_there
    asked = enqueued_jobs.select { it["job_class"] == "Memory::SyncJob" }.last["arguments"]
    assert_equal MemorySetup.current.server_bank, asked.last
    in_person { Memory::OtherServer.leave }
    Memory::Sync.store.clear

    Memory::SyncJob.perform_now(*asked)
    assert_empty stores(@here) + stores(@there)
  end

  test "changing the key alone goes on with the job at work" do
    move_there
    run = start_a_sync
    press_during_the_first_store(-> { other.then { it.use(it.test.proof) } }) { run.execute_now }

    assert_equal Run::STATUSES[:succeeded], run.reload.status
    assert_equal Memory::Corpus.new.documents.select { it.bank == "memory" }.map(&:id).sort, sent_there.sort
  end

  private
    def more_decisions(count, from: 5_000)
      like = decisions(:vespera_natal).attributes.except("id")
      Decision.insert_all!(count.times.map { |n| like.merge("code" => "DEC-#{from + n}", "title" => "Assar a fornada #{from + n}") })
    end

    # What this computer's server holds, by its account.
    def held_here
      in_person { MemorySetup.current.configure(mode: "embed") }
      sync_all
      @here.heard.clear
      Memory::Document.told.order(:document_id).pluck(:document_id, :state)
    end

    def start_a_sync = in_person { Memory::SetupJobs.sync_now }

    def start_a_rebuild
      digest = Memory::Sync.new.then { it.preview(strangers: it.strangers).digest }
      in_person { Memory::SetupJobs.rebuild(digest) }
    end

    def press(act) = Thread.new { in_person(&act) }.value

    def press_during_the_first_store(act)
      pressed = false
      [ @there, @here, @another ].each { it.heard.clear }
      stub_there do |env|
        if !pressed && env["REQUEST_METHOD"] == "POST" && env["PATH_INFO"].match?(TEXTS)
          pressed = true
          press act
        end
      end
      yield
      assert pressed, "nothing was sent to press during"
    end

    # How many calls a sync makes there before the first with texts.
    def calls_before_the_texts
      @there.heard.clear
      yield
      @there.heard.index { it[0] == "POST" && it[1].match?(TEXTS) }
    end

    # The other server, with the block called as each request arrives.
    def stub_there(&arrives)
      there = @there
      stub_request(:any, %r{\A#{Regexp.escape(THERE)}(?::443)?/}).to_rack(->(env) { arrives.(env).then { there.call(env) } })
    end

    # The documents of the memory bank that went: the first ones of the knowledge bank go twice, for the bank is made at the first refusal.
    def sent_there = stores(@there).select { it[1].end_with?("/memories") }.flat_map { JSON.parse(it.last)["items"].pluck("document_id") }

    def stores(fake) = fake.heard.select { it[0] == "POST" && it[1].match?(TEXTS) }
end
