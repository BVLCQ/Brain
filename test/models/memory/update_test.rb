require "test_helper"

# The memory server's update (P5-10g, spec/05 §1) on the fake runtime machine and the fake Hindsight: the archive before
# anything changes, the pin pulled and the server recreated on it, the banks verified document by document, and the way
# back from a failure after the recreate. The archive is the fake's tiny ZIP, checked whole by its end records. The bank
# is never deleted on the strength of a file nobody checked, nor on a previous server that did not come up (the driver's
# D1): each half has its test, and the fake records every mutating call.
class Memory::UpdateTest < ActiveSupport::TestCase
  include ActiveJob::TestHelper

  MODEL = Memory::Runtime::LmStudio::MODEL
  PINNED = Memory::Runtime::Compose::PINNED_IMAGE
  OLDER = "ghcr.io/vectorize-io/hindsight@sha256:#{("b" * 64)}"
  HEALTHY = %({"Service":"hindsight","State":"running","Health":"healthy"})
  API = "http://127.0.0.1:8890/v1/default"
  DOWN = Memory::Runtime::Machine::Result.new(ok: false, out: "", code: 1, timed_out: false)

  setup do
    @machine = FakeRuntimeMachine.new.installed!
    Memory::Runtime.machine = @machine
    extensions(:hindsight).update!(enabled: true)
    @hindsight = FakeHindsight.new
    stub_request(:any, FakeHindsight::ROOT).to_rack(@hindsight)
    stub_request(:get, Memory::Runtime::LmStudio::MODELS_URL).to_return(body: { data: [ { id: MODEL } ] }.to_json)
    @machine.answer(/ compose .* ps /, HEALTHY)
    @runtime = Memory::Runtime.new
    @runtime.state.update(port: 8890, image: OLDER)
    acting_as(:owner) { Memory::Sync.new.run }
    @memory_ids = @hindsight.banks.fetch("brain")[:documents].keys
    @knowledge_ids = @hindsight.knowledge_banks.fetch("brain-knowledge").keys
    @embeddings = MemorySetup.current.vendor("embeddings").name
  end

  teardown do
    Memory::Runtime.machine = RefusingRuntimeMachine.new
    FileUtils.rm_rf(@machine.data_dir)
  end

  test "exports the memory bank to the data folder and lists the knowledge bank, before anything is pulled" do
    run = start
    archive_on_disk_at = []
    @machine.on_run = ->(call) { archive_on_disk_at << archive_of(run).exist? if call.line.match?(/ compose .* (pull|up) /) }

    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.state, it.message ] }.inspect
    assert_equal [ true ], archive_on_disk_at.uniq, "the archive is on disk before the first pull or up"
    archive = archive_of(run)
    assert_equal @hindsight.archives.values.sole, archive.binread, "the bytes are the server's archive"
    assert_equal 0o600, archive.stat.mode & 0o777
    assert Memory::Update.whole_zip?(archive)
    assert_empty archive.dirname.glob("*.part"), "no draft is left behind"

    listing = JSON.parse(archive.dirname.join("knowledge.json").read)
    assert_equal [ "knowledge", @knowledge_ids ], [ listing["bank"], listing["documents"].map { it["document_id"] } ]

    bytes = @hindsight.archives.values.sole
    assert_equal [ { "memory" => @memory_ids.size, "knowledge" => @knowledge_ids.size }, OLDER, bytes.bytesize, Digest::SHA256.hexdigest(bytes), archive.dirname.to_s ],
      run.arguments.fetch("update").values_at("before", "image_before", "byte_size", "sha256", "folder")
    assert_equal I18n.t("runs.kinds.memory_update.results.export", memory: @memory_ids.size, knowledge: @knowledge_ids.size), step(run, "export").message
    assert_equal [ "memory.server", "none" ], EgressEntry.order(:id).last.then { [ it.purpose, it.payload_class ] }, "the download carries nothing out"
  end

  test "waits for the export's operation to complete, and saves what its download_url serves with or without Content-Length" do
    @hindsight.no_content_length = true
    run = start

    acting_as(:owner) { Memory::Update.new(run).export }

    assert_operator @hindsight.operations.dig("brain", @hindsight.archives.keys.sole)[:reads], :>, 1, "the operation was read until it ended"
    assert_equal @hindsight.archives.values.sole, archive_of(run).binread
    assert_requested :get, %r{\Ahttp://127\.0\.0\.1:8890/v1/default/files/download/banks/brain/exports/\h{8}-\h{4}-\h{4}-\h{4}-\h{12}/transfer\.zip\z}
    assert_predicate step(run, "pull"), :pending?
  end

  test "fails an export whose operation failed, with the server's cause, changing nothing on the server" do
    @hindsight.fail_next_export!("embeddings provider offline")
    run = start

    run.execute_now

    assert_equal "falhou", run.reload.status
    assert_equal export_failed(cause: "embeddings provider offline"), step(run, "export").message
    assert_predicate step(run, "pull"), :pending?
    assert_nothing_changed
  end

  test "fails an export that does not finish in time, changing nothing on the server" do
    @hindsight.hold_next_export!
    run = start

    run.execute_now

    assert_equal "falhou", run.reload.status
    assert_equal export_failed(cause: I18n.t("runs.kinds.memory_update.causes.operation_unfinished")), step(run, "export").message
    assert_nothing_changed
  end

  # D2: the download is checked where it lands, at step 1, where nothing on the server has changed.
  test "fails the export where the archive that lands is not what the server announced, and names the archive" do
    @hindsight.size_drift = 1
    run = start

    run.execute_now

    assert_equal "falhou", run.reload.status
    assert_equal export_failed(cause: not_whole(run)), step(run, "export").message
    assert archive_of(run).exist?, "what landed stays where the words say it is, and the next export writes over it"
    assert_empty archive_of(run).dirname.glob("*.part")
    assert_nothing_changed
  end

  test "pulls the pinned image, not the image a rollback left" do
    @runtime.state.update(image: OLDER, previous_image: nil)

    run = start
    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    assert_equal [ PINNED ], pulls.map { it.env["BRAIN_HINDSIGHT_IMAGE"] }.uniq, "the pull names the file's pin"
    assert_equal [ PINNED ], ups.map { it.env["BRAIN_HINDSIGHT_IMAGE"] }.uniq
  end

  test "recreates the server on the pin and records the previous image" do
    run = start
    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    up = ups.sole
    assert_equal PINNED, up.env["BRAIN_HINDSIGHT_IMAGE"]
    assert_includes up.argv, "--force-recreate"
    assert_equal [ PINNED, OLDER ], [ @runtime.state.image, @runtime.state.previous_image ]
  end

  test "verifies the counts and every document id, and succeeds with both equal" do
    run = start
    run.execute_now

    assert run.reload.succeeded?, run.steps.map { [ it.key, it.message ] }.inspect
    assert_equal [ "feito" ] * 4, run.steps.map(&:state)
    assert_equal I18n.t("runs.kinds.memory_update.results.verify", memory: @memory_ids.size, knowledge: @knowledge_ids.size), step(run, "verify").message
    assert_requested :get, "#{API}/banks/brain/documents?limit=1000&offset=0", times: 2
    assert_requested :get, "#{API}/knowledge-banks/brain-knowledge/documents?limit=500&offset=0", times: 2
  end

  test "rolls back, restores the memory bank into a fresh bank through an anchor, and rebuilds the knowledge bank, when the new image is unhealthy" do
    recreate_fails
    run = start

    run.execute_now

    assert_equal "falhou", run.reload.status
    failed = step(run, "server")
    assert_equal "falhou", failed.state
    assert_equal words(:rolled_back, step: place("server"), memory: @memory_ids.size, knowledge: @knowledge_ids.size), failed.message
    assert_equal [ PINNED, OLDER ], ups.map { it.env["BRAIN_HINDSIGHT_IMAGE"] }, "the recreate, then the up on the previous image"
    assert_equal [ OLDER, nil ], [ @runtime.state.image, @runtime.state.previous_image ]
    assert_equal @memory_ids.sort, @hindsight.banks.fetch("brain")[:documents].keys.sort, "the bank is back from the archive"
    assert_equal @knowledge_ids.sort, @hindsight.knowledge_banks.fetch("brain-knowledge").keys.sort

    assert_requested :put, "#{API}/banks/#{anchor_of(run)}"
    assert_requested :delete, "#{API}/banks/brain", times: 1
    assert_not_requested :post, "#{API}/banks/brain/transfer/import?mode=restore&target_bank_id=brain"
    assert_requested :post, "#{API}/banks/#{anchor_of(run)}/transfer/import?mode=restore&target_bank_id=brain"
    imported = @hindsight.operations.fetch(anchor_of(run)).keys.sole
    assert_requested :get, "#{API}/banks/#{anchor_of(run)}/operations/#{imported}", times: 2
    assert_not_requested :get, "#{API}/banks/brain/operations/#{imported}"
    assert_not @hindsight.banks.key?(anchor_of(run)), "the anchor goes after"
    assert archive_of(run).exist?, "the archives stay"
  end

  test "rolls back and restores when a document is missing after the update, with the counts equal" do
    swap_a_document_on_recreate
    run = start

    run.execute_now

    assert_equal "falhou", run.reload.status
    verify = step(run, "verify")
    assert_equal "falhou", verify.state
    assert_equal words(:rolled_back, step: place("verify"), memory: @memory_ids.size, knowledge: @knowledge_ids.size), verify.message
    assert_equal [ PINNED, OLDER ], ups.map { it.env["BRAIN_HINDSIGHT_IMAGE"] }
    assert_equal @memory_ids.sort, @hindsight.banks.fetch("brain")[:documents].keys.sort, "the document that went missing is back"
    assert_requested :post, %r{knowledge-banks/brain-knowledge/ingest}, times: 2
  end

  test "gives a bank that came back the settings of now, not those of the export" do
    acting_as(:owner) do
      MemorySetup.current.configure(mode: "full", slots: { "llm" => { "provider" => "anthropic", "key" => "chave-demo-0513" } }) # secret-scan: allow
      Memory::Sync.new.then { |sync| sync.rebuild(digest: sync.preview(strangers: sync.strangers).digest) }
    end
    2.times { Memory::Sync.new.run }
    swap_a_document_on_recreate
    swap = @machine.on_run
    @machine.on_run = ->(call) { swap.call(call).tap { MemorySetup.current.update!(mode: "embed") if call.line.match?(/ compose .* up /) } }
    run = start.tap(&:execute_now)

    assert_equal "falhou", run.reload.status
    assert_equal [ "chunks", false, false ], @hindsight.banks["brain"][:config].values_at("retain_extraction_mode", "enable_auto_consolidation", "enable_observations")
  end

  test "names the embeddings provider when the restore fails on it" do
    recreate_fails
    @hindsight.fail_next_import!("embeddings: connection refused by the provider")
    run = start

    run.execute_now

    message = step(run.reload, "server").message
    assert_equal words(:restore_failed, step: place("server"), cause: "embeddings: connection refused by the provider"), message
    assert_includes message, @embeddings, "the restore re-embeds with the configured provider, and the words name it"
  end

  test "keeps the archives of a failed run and says what came back when the restore itself fails" do
    recreate_fails
    @hindsight.fail_next_import!("embeddings: connection refused by the provider")
    run = start

    run.execute_now

    message = step(run.reload, "server").message
    assert_includes message, "pasta de dados do Brain", "the words say where the archives are, never an absolute path"
    refute_match %r{/Users/|/private/}, message
    assert archive_of(run).exist?, "a failed run never deletes its archives"
    assert_equal @hindsight.archives.values.sole, archive_of(run).binread
    assert @hindsight.banks.key?(anchor_of(run)), "the anchor a dead restore left is the next export's to forget"
  end

  # D1, first half: the previous image is up and healthy, or nothing else runs and the bank stays.
  # The review's finding (#199): an archive of twenty-two bytes or more ending in a partial end record raised
  # (NoMethodError, TypeError) instead of answering false, so the words fell back to "um erro inesperado". The bank was
  # never deleted either way; now the words name the archive.
  test "answers false for a partial end record at the archive's end, and names the archive instead of an unexpected error" do
    whole = FakeHindsight.zip({ "manifest.json" => "{}" })
    [ 1, 10, 21 ].each do |length|
      path = Pathname(Dir.mktmpdir).join("memory.zip")
      path.binwrite(whole + whole.byteslice(-22, length))
      assert_not Memory::Update.whole_zip?(path), "#{length} bytes of an end record"
    end
    assert Memory::Update.whole_zip?(Pathname(Dir.mktmpdir).tap { |dir| (dir + "memory.zip").binwrite(whole) }.join("memory.zip")), "the whole archive stays whole"

    run = start
    append_a_partial_end_record_when_the_server_changes(run, 10)
    recreate_fails
    run.execute_now
    message = step(run.reload, "server").message
    assert_equal words(:restore_failed, step: place("server"), cause: not_whole(run)), message
    refute_includes message, I18n.t("runs.kinds.memory_update.causes.unexpected")
    assert_equal @memory_ids.sort, @hindsight.banks.fetch("brain")[:documents].keys.sort, "the bank is never deleted against it"
    assert_not_requested :delete, %r{/banks/brain\z}
  end

  # The review's finding (#199): a cause that came closed ("…não ficou saudável a tempo.") met the words' own period.
  test "does not double the period when the cause of a failed restore comes closed" do
    run = start
    @machine.answer(/ compose .* up /, DOWN)
    run.execute_now
    message = step(run.reload, "server").message
    assert_equal words(:restore_failed, step: place("server"), cause: cause_words("memory.runtime.failures.server_unhealthy")), message
    refute_includes message, "..", message
  end

  test "never deletes the memory bank when the previous image does not come up, and says where the archives are" do
    @machine.answer(/ compose .* up /, DOWN)
    run = start

    run.execute_now

    message = step(run.reload, "server").message
    assert_equal words(:restore_failed, step: place("server"), cause: cause_words("memory.runtime.failures.server_unhealthy")), message
    assert_equal @memory_ids.sort, @hindsight.banks.fetch("brain")[:documents].keys.sort, "the bank is still there"
    assert_not_requested :delete, %r{/banks/}
    assert_not_requested :post, %r{transfer/import}
    assert_equal 2, ups.size, "the recreate, then the way back that did not come up"
    assert archive_of(run).exist?
  end

  # D1, second half: the archive on disk is whole, or nothing is restored from it and the bank stays.
  test "never deletes the memory bank on an archive that is not whole, and says which archive and where" do
    run = start
    truncate_the_archive_when_the_server_changes(run)
    recreate_fails

    run.execute_now

    message = step(run.reload, "server").message
    assert_equal words(:restore_failed, step: place("server"), cause: not_whole(run)), message
    assert_equal @memory_ids.sort, @hindsight.banks.fetch("brain")[:documents].keys.sort, "the bank is still there"
    assert_not_requested :delete, %r{/banks/}
    assert_not_requested :post, %r{transfer/import}
    assert_equal [ PINNED, OLDER ], ups.map { it.env["BRAIN_HINDSIGHT_IMAGE"] }, "the previous image came up first"
  end

  test "tells a whole ZIP from a cut, a corrupted or a vaster one by its end records alone" do
    folder = Pathname(Dir.mktmpdir("brain-zip-"))
    whole = folder.join("whole.zip")
    whole.binwrite(FakeHindsight.zip({ "manifest.json" => "{\"bank_id\":\"brain\"}", "documents.json" => "pão de queijo" }))
    assert Memory::Update.whole_zip?(whole)
    empty = folder.join("empty.zip")
    empty.binwrite(FakeHindsight.zip({}))
    assert Memory::Update.whole_zip?(empty), "an archive of no entries is whole"

    bytes = whole.binread
    cut = folder.join("cut.zip")
    cut.binwrite(bytes.byteslice(0, bytes.bytesize - 7))
    headless = folder.join("headless.zip")
    headless.binwrite(bytes.byteslice(30..))
    assert_not Memory::Update.whole_zip?(cut), "the last bytes cut"
    assert_not Memory::Update.whole_zip?(headless), "a header cut off the front"

    lying = bytes.dup
    lying[-22, 4] = "PK\x05\x05".b   # no end record where the file ends
    vast = bytes.dup
    vast[-12, 2] = [ 0xFFFF ].pack("v")   # ZIP64's marker in the entry count
    count = bytes.dup
    count[-14, 4] = [ 3, 3 ].pack("v2")   # three entries claimed on the disk and in all, two listed
    other = folder.join("other.zip")
    [ lying, vast, count ].each do |data|
      other.binwrite(data)
      assert_not Memory::Update.whole_zip?(other)
    end

    other.binwrite("")
    assert_not Memory::Update.whole_zip?(other)
    other.binwrite("PK\x05\x06")
    assert_not Memory::Update.whole_zip?(other)
    assert_not Memory::Update.whole_zip?(folder.join("missing.zip"))
  ensure
    FileUtils.rm_rf(folder)
  end

  test "replaces the last update's archives at the next export, and never a failed run's" do
    succeeded_before, failed, last = %w[ concluido falhou concluido ].map do |status|
      acting_as(:owner) { Run.start(:memory_update) }.tap { it.update!(status:) }
    end
    root = @machine.data_dir.join("memory-archives")
    [ succeeded_before, failed, last ].each { |other| root.join(other.id.to_s).mkpath }
    root.join("notas").mkpath
    run = start

    acting_as(:owner) { Memory::Update.new(run).export }

    assert_equal [ failed.id.to_s, last.id.to_s, "notas", run.id.to_s ].sort, root.children.map { it.basename.to_s }.sort,
      "the successful update before the last goes; the last successful one, the failed run's and a folder no run owns stay"
  end

  test "refuses an unattended run and an agent alone before anything is exported" do
    run = start
    work = Run.kinds.fetch("memory_update")["export"].work

    { unattended: Brain::Error::ForbiddenPresence, agent: Brain::Error::GateRequired }.each do |who, error|
      acting_as(who) do
        refused = assert_raises(error, who.to_s) { Memory::Update.new(run).export }
        failure = assert_raises(Run::Failure, who.to_s) { work.call(run) }
        assert_equal refused.message, failure.message
      end
    end

    assert_not_requested :post, %r{transfer/export}
    assert_empty @machine.calls
    assert_predicate step(run, "export"), :pending?
  end

  test "continues at the server step after a restart, on the pin, and reuses the anchor a dead run left" do
    run = start
    acting_as(:owner) { Memory::Update.new(run).export }
    step(run, "export").finish(message: "feito antes da parada")
    # The dead run's restore, cut halfway: the anchor is there and the bank is gone.
    @hindsight.banks[anchor_of(run)] = { name: "x", config: {}, documents: {}, mental_models: {} }
    @hindsight.banks.delete("brain")

    run.execute_now

    assert_equal "falhou", run.reload.status
    assert_equal "feito", step(run, "export").state
    assert_equal [ PINNED, OLDER ], ups.map { it.env["BRAIN_HINDSIGHT_IMAGE"] }, "the recreate again on the pin, then the way back"
    assert_equal [ OLDER, nil ], [ @runtime.state.image, @runtime.state.previous_image ]
    assert_equal @memory_ids.sort, @hindsight.banks.fetch("brain")[:documents].keys.sort, "back from the archive through the anchor by its name"
    assert_not @hindsight.banks.key?(anchor_of(run)), "deleted at the end"
    assert_equal words(:rolled_back, step: place("verify"), memory: @memory_ids.size, knowledge: @knowledge_ids.size), step(run, "verify").message
  end

  private
    def start
      acting_as(:owner) { Run.start(:memory_update) }
    end

    def step(run, key) = run.steps.find_by(key:)

    def archive_of(run) = @machine.data_dir.join("memory-archives", run.id.to_s, "memory.zip")

    def anchor_of(run) = "brain-restauro-#{run.id}"

    def ups = @machine.commands_matching(/ compose .* up /)

    def pulls = @machine.commands_matching(/ compose .* pull /)

    def place(step) = I18n.t("runs.kinds.memory_update.places.#{step}")

    def words(key, **) = I18n.t("runs.kinds.memory_update.failures.#{key}", embeddings: @embeddings, **)

    def export_failed(cause:) = I18n.t("runs.kinds.memory_update.failures.export_failed", cause:)

    def not_whole(run) = I18n.t("runs.kinds.memory_update.failures.archive_not_whole", where: "memory-archives/#{run.id}/memory.zip")

    # The first `up` (the recreate on the pin) fails; the way back's comes up.
    def recreate_fails
      count = 0
      @machine.answer(/ compose .* up /, ->(_) { count += 1; count == 1 ? DOWN : true })
    end

    # The new image answers with the same count and another document: a store that lost one and gained a stranger's.
    def swap_a_document_on_recreate
      @machine.on_run = lambda do |call|
        if call.line.match?(/ compose .* up /)
          documents = @hindsight.banks.fetch("brain")[:documents]
          documents["SRC-9999"] = documents.delete(documents.keys.first)
        end
      end
    end

    # The archive on disk loses its last bytes as the server changes, as a disk that cut the write short would leave it.
    # Appends the first bytes of an end record to the archive when the server changes: a cut archive whose last
    # signature is not a record.
    def append_a_partial_end_record_when_the_server_changes(run, length)
      @machine.on_run = lambda do |call|
        if call.line.match?(/ compose .* up /)
          archive = archive_of(run)
          archive.binwrite(archive.binread + Memory::Update::ZIP_END.b + "0".b * (length - 4))
        end
      end
    end

    def cause_words(key) = I18n.t(key).chomp(".")

    def truncate_the_archive_when_the_server_changes(run)
      @machine.on_run = lambda do |call|
        if call.line.match?(/ compose .* up /)
          archive = archive_of(run)
          archive.binwrite(archive.binread.byteslice(0, archive.size - 7))
        end
      end
    end

    # D4: nothing on the server changes before step 2.
    def assert_nothing_changed
      assert_empty @machine.commands_matching(/ compose .* (pull|up) /), "nothing was pulled or recreated"
      assert_equal [ OLDER, nil ], [ @runtime.state.image, @runtime.state.previous_image ]
      assert_equal @memory_ids.sort, @hindsight.banks.fetch("brain")[:documents].keys.sort
      assert_equal @knowledge_ids.sort, @hindsight.knowledge_banks.fetch("brain-knowledge").keys.sort
      assert_not_requested :delete, %r{/banks/}
      assert_not_requested :post, %r{transfer/import}
      assert_not_requested :put, %r{/banks/brain-restauro}
    end
end
