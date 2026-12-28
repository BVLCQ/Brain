require "test_helper"
require "support/importing"
require "support/brain2_program"

# An import into a Brain that has records (P9-01c, spec/09 §3): another Brain is made beside, takes this one's place by the restore's own
# switch, and this one is kept whole, to go back to.
class Backup::Restore::FromImportTest < ActiveSupport::TestCase
  include Importing, Brain2Program

  IMPORTED = [ "Mandar a lista de insumos", "Pedir orçamento do forno" ]

  test "puts the imported Brain in the place of today's, whole, keeps today's whole, and goes back to it as often as he likes" do
    source
    old = [ 40, 20 ].map { make_copy(at: it.days.ago).name }
    his, folder = brain, picture_of(@brain2)
    state = import_over { mark_as "escrito depois da cópia" }

    assert_equal [ "succeeded", nil ], state.values_at("status", "reason"), state.inspect
    assert_equal %w[ done ], state["steps"].values.pluck("state").uniq
    assert_equal IMPORTED.sort, titles
    assert_equal folder, picture_of(@brain2), "his folder is only read"
    first_start
    assert_equal shelf.copies.map(&:name).sort, Backup::Restore.held_copies.sort, "the copies there were are of no Brain this one was, so no pruning takes them"
    kept = Backup::Restore.kept.sole
    assert_equal [ "escrito depois da cópia", his.second ], brain(kept.folder).first(2), "what was written after the copy is in the one that is kept"
    assert_equal [ Backup::BEFORE_RESTORE ], shelf.copies.reject { it.name.in?(old) }.map(&:why)
    assert_empty restores.children.map { it.basename.to_s }.grep_v(/\A(?:kept-\h+|job\.json|(?:restorer|preparation)\.lock)\z/)

    mark_as "escrito no importado"
    2.times do |time|
      assert_equal "succeeded", go_back["status"]
      assert_equal "escrito depois da cópia", brain.first
      assert_includes titles(Backup::Restore.kept.sole.folder), "escrito no importado", "and what he wrote in it is kept in its turn"
      make_copy(at: Time.current)
      assert_equal "succeeded", go_back["status"], "with a newer copy there, #{time}"
      assert_includes titles, "escrito no importado"
    end
  end

  test "an import again, of a Brain 2 that went on, takes the place of the imported one he has used since" do
    import_over
    first = Backup::Restore.kept.sole
    mark_as "do primeiro importado"
    @brain2.join("vault/PROCESSED/_ledger/events.jsonl").open("a") { it.puts event(10, "action.opened", id: "TASK-0009", data: { "title" => "Só no Brain 2 de hoje", "owner" => "voce" }).to_json }

    assert_equal "succeeded", import_over["status"], Backup::Restore.job.read.inspect
    assert_equal [ *IMPORTED, "Só no Brain 2 de hoje" ].sort, titles
    assert_equal 2, Backup::Restore.kept.size
    assert_includes titles(Backup::Restore.kept.find { it.name != first.name }.folder), "do primeiro importado"
    assert_equal "hoje", brain(first.folder).first
  end

  # The folder it is made in loses all but its database and files at the switch.
  test "the copy of a Brain 2 that does not match is where the new Brain finds it, and the Brain of before takes it away if it comes back" do
    hand_python
    write_program(@brain2, goals: {})
    assert_equal "succeeded", import_over["status"], Backup::Restore.job.read.inspect
    first_start

    copy = data.join(Brain2::Import::Copy::PLACE).children.sole
    assert_equal [ [ copy.basename.to_s, 1 ] ], rows_of("SELECT json_extract(arguments, '$.report.copy'), json_array_length(arguments, '$.report.goals') FROM runs WHERE kind = 'brain2_import'")
    assert_predicate copy.join("instance/vault/PLANNING/goals.md"), :file?

    Backup::TickJob.perform_now
    assert_not_predicate copy, :exist?, "this process has the rows of the Brain of before, whose report names none"
  end

  test "stops with nothing changed, in the importer's own words, when his folder or the import does not hold" do
    his = brain
    broken = -> { @brain2.join("vault/PROCESSED/_ledger/events.jsonl").open("a") { it.puts "{" } }
    { "changed since his yes" => [ -> { @brain2.join("vault/RAW/nova.md").write("nova") }, /mudou desde que você a conferiu/ ],
      "with the extension off meanwhile" => [ -> { acting_as(:owner) { Extension.find_by!(name: "brain2_import").turn_off } }, /./ ], "gone" => [ -> { FileUtils.mv(@brain2, "#{@brain2}-fora") }, /./ ], "with a line that does not read" => [ broken, /./ ] }.each do |what, (change, words)|
      state = import_over(&change)
      assert_equal %w[ failed import none ], state.values_at("status", "reason", "rollback"), what
      assert_match words, state["said"], what
      assert_not_includes state["said"], @workspace.to_s
      assert_includes Health::Checks.restore.cause, state["said"]
      assert_equal "pending", state.dig("steps", "safety", "state"), "#{what}: seen before anything is made" unless what.end_with?("read")
      nothing_changed his, what
      FileUtils.mv("#{@brain2}-fora", @brain2) if what == "gone"
      acting_as(:owner) { Extension.turn_on("brain2_import") }
    end
  end

  test "stops with nothing changed when the program that makes it dies, says no, or leaves less than the whole import" do
    his, whole = brain, Backup::Restore::FromImport.builder
    { "said nothing" => ->(_, _) { nil }, "said no" => ->(_, _) { { "import" => "falhou", "said" => "O disco encheu." } },
      "a full disk" => ->(_, _) { raise Errno::ENOSPC }, "with no report" => ->(data, order) { whole.call(data, order).tap { spoil(data, "UPDATE runs SET arguments = '{}'") } },
      "of another folder" => ->(data, order) { whole.call(data, order).tap { spoil(data, "UPDATE runs SET arguments = json_set(arguments, '$.fingerprint', 'outra')") } } }.each do |what, builder|
      Backup::Restore::FromImport.builder = builder
      state = import_over
      assert_equal %w[ failed none ], state.values_at("status", "rollback"), "#{what}: #{state.inspect}"
      assert_equal [ "import", "O disco encheu." ], state.values_at("reason", "said") if what == "said no"
      nothing_changed his, what
    end
  end

  test "a cut while the new one is made leaves today's in place, and the next start says so and takes what was half made away" do
    his = brain
    Backup::Restore::FromImport.builder = ->(data, _) { data.join("storage", primary).write("meio"); raise RunKinds::Crash }
    assert_raises(RunKinds::Crash) { import_over }
    assert restores.glob("staging-*").any?

    first_start
    assert_equal %w[ failed interrupted ], Backup::Restore.job.read.values_at("status", "reason")
    nothing_changed his, "cut"
    assert_equal "restore_failed", Event.order(:id).last.action
  end

  test "goes back by itself when the imported Brain does not come up" do
    his = brain
    @installation.app_dir.join("current/.marks").write("health")

    assert_equal "rolled_back", import_over["status"]
    assert_equal his.first(2), brain.first(2)
    assert_equal I18n.t("health.checks.restore.rolled_back", at: Backup::Restore.job.read.dig("plan", "at"), why: I18n.t("restores.reasons.health")), Health::Checks.restore.cause
  end

  test "is the owner's in person, one at a time, and beside nothing else" do
    him = plan
    PRESENCE_CASES.except(:owner).each_value { |voice| Current.set(presence: nil, via: "ui", **voice) { assert_raises(Brain::Error::GateRequired, Brain::Error::ForbiddenPresence) { him.start(by: Backup::InPerson.now) } } }
    in_person do
      him.start(by: Backup::InPerson.now)
      assert_equal I18n.t("restores.refusals.running"), assert_raises(Brain::Error::Validation) { plan.start(by: Backup::InPerson.now) }.message
      assert_equal I18n.t("imports.refusals.restoring"), Brain2::Import.busy
    end
    root, given = data, Uninstall.launcher
    Uninstall.launcher = -> { Brain::Launcher::Instance.new(env: { "BRAIN_DATA_DIR" => root.to_s }, home: root) }
    assert_includes Uninstall.new(items: %w[ service ]).tap(&:valid?).errors[:base], I18n.t("uninstalls.errors.restoring")
    event = Event.where(action: "restore_started").sole
    assert_match(/, importado do Brain 2\z/, event.particulars["at"])
    assert_not_includes event.to_json, @brain2.to_s
  ensure
    Uninstall.launcher = given if given
  end

  test "the program works only in a folder a restore is making, and for the owner in person" do
    order = { "folder" => @brain2.to_s, "importer" => "brain2_import", **Brain2::Import.look(@brain2.to_s)["found"].slice("fingerprint", "bytes") }
    owner = { "by" => { "presence" => "owner", "via" => "ui" } }

    assert_raises(ArgumentError) { Backup::Restore::FromImport.build({ **order, **owner }) }
    [ {}, { "by" => { "presence" => "agent", "via" => "ui" } }, { "by" => { "presence" => "owner", "via" => "mcp" } } ].each do |by|
      assert_equal I18n.t("restores.reasons.not_owner"), Backup::Restore::FromImport.build({ **order, **by })["said"]
    end
    assert_empty Run.where(kind: Brain2::Import::KIND)
  end

  test "keeps what is this computer's, turns on what holds the import, and shuts the rest, telling each" do
    in_person do
      Extension.turn_on("focus")
      Source.create!(kind: "slack", key: "slack-socios", window: "7d", enabled: false)
      DoorSetting.find_or_create_by!(door: "exports").update!(enabled: true)
      Preference.current.change_auto_sync(enabled: true)
      AccessToken.issue(name: "agente-demo", scopes: %w[ read ])
      MemorySetup.current.update!(mode: "embed", providers: { "embeddings" => "openai" })
      Credential.create!(key: "memory.embeddings", value: "segredo-demo")
    end
    turn_memory_on
    said = plan.lines.join("\n")
    [ "a extensão “Foco”", "Também será ligada, para ler as fontes do Brain 2: a extensão “Slack”.", "a porta Exportações para o Drive", "o Auto-sync", "“agente-demo”" ].each { assert_includes said, it }
    assert_equal "succeeded", import_over["status"]

    kept = Backup::Restore.kept.sole.folder.join("storage", primary)
    become data.join("storage", primary)
    Backup::Restore::Closing.settle
    assert_equal %w[ brain2_import processes slack ], Extension.on.order(:name).pluck(:name)
    assert_equal false, Source.find_by!(key: "slack-socios").enabled, "off here, so off there"
    assert_equal folder.to_s, Backup::Settings.current.folder
    assert_equal [ "openai", "segredo-demo" ], [ MemorySetup.current.providers["embeddings"], Credential.find_by!(key: "memory.embeddings").value ]
    assert_equal [ false, 0, false ], [ AutoSync::Settings.current.enabled, AccessToken.active.count, DoorSetting.where(enabled: true).exists? ]
    told = Backup::Restore::Closing.last.particulars
    assert_equal %w[ auto_sync door:exports extension:focus extension:hindsight ], told["goes_off"].keys.sort
    assert kept.file?
  end

  test "asks for the room of what comes, beside the room of the copy" do
    his = brain
    @health_machine.free_bytes = 1.terabyte
    needed = Backup::Source.new.bytes + Brain2::Import.room_for(Brain2::Import.look(@brain2.to_s)["found"]["bytes"]) + 2 * Backup::Work::MARGIN
    { needed - 1 => %w[ failed no_room ], needed => [ "succeeded", nil ] }.each do |free, ended|
      Backup::Folder.define_method(:free_bytes) { free }
      assert_equal ended, import_over.values_at("status", "reason"), free
      nothing_changed his, "no room" if ended.first == "failed"
    end
  ensure
    load Rails.root.join("app/models/backup/folder.rb")
  end

  test "what memory's server has of the Brain that was here is another's in the imported one, and of this one after a restore" do
    turn_memory_on
    import_over { memory(data.join("storage", primary), "TASK-0001" => "de hoje") }
    Memory::Document.delete_all
    Backup::Restore.arrive
    assert_equal "another", Memory.silence, "from the first start, before what follows it looked at whose they are"
    first_start
    assert_equal %w[ TASK-0001 ], Memory::Document.of_another.pluck(:document_id)
    assert_equal "another", Memory.silence

    Memory::Document.delete_all
    kept = restores.join("kept-#{restore(other_copy)["id"]}", "storage", primary)
    write_rows kept, %w[ events ]
    memory kept, "TASK-0001" => "de hoje"
    first_start
    assert_equal [ 1, 0 ], [ Memory::Document.count, Memory::Document.of_another.count ]
    assert_nil Memory.silence
  end

  test "on the way back memory answers nothing of the imported Brain, from the first start on" do
    turn_memory_on
    import_over { memory(data.join("storage", primary), "TASK-0001" => "de hoje") }
    first_start
    memory data.join("storage", primary), "TASK-0001" => "do importado"
    go_back
    memory_here "TASK-0001" => "de hoje"
    Memory::Document.update_all(stored_at: 1.day.ago)
    Backup::Restore.arrive

    assert_equal "another", Memory.silence, "though this Brain's own rows say that the document is its own"
    first_start
    assert_equal [ "another", %w[ TASK-0001 ] ], [ Memory.silence, Memory::Document.of_another.pluck(:document_id) ]
  end

  test "asks memory's server nothing when nobody can read what it has, until he rebuilds it" do
    turn_memory_on
    import_over
    Backup::Restore.kept.sole.folder.join("storage", primary).write("lixo")
    first_start

    assert_equal [ true, "untold" ], [ Backup::Restore.job.read["settled"], Memory.silence ]
    in_step
    assert_no_enqueued_jobs(only: Memory::SyncJob) { Backup::Restore::Outcome.ask_again }
  end

  test "whatever the process that makes it leaves is swept at each look, and none while one is at work" do
    import_over
    first_start
    left = restores.join("staging-#{SecureRandom.hex(6)}/files/ab")
    2.times do
      left.mkpath
      first_start
      assert_empty restores.glob("staging-*")
    end

    left.mkpath
    Backup::Restore.job.update { it.merge!("status" => "running", "settled" => false) }
    Backup::Restore::Outcome.settle
    assert left.directory?
  end

  test "the process stops once the Brain that asked for it is gone, or its database is" do
    stops, database = Queue.new, @workspace.join("sozinho.sqlite3").tap { it.write("banco") }
    watch = ->(parent) { Backup::Restore::FromImport.watch(parent, database, every: 0.01, stop: -> { stops << true }) }

    watch.call(Process.ppid + 1)
    assert_equal 1, stops.size, "at once, when it was gone already"
    thread = watch.call(Process.ppid)
    assert_nil stops.tap(&:clear).pop(timeout: 0.1)
    database.delete
    assert stops.pop(timeout: 5)
    thread.join
    watch.call(Process.ppid)
    assert_equal 1, stops.size, "nor does it begin with none"
  end

  test "the process stops when another database is in the place of its own" do
    stops, database, other = Queue.new, *%w[ seu outro ].map { |name| @workspace.join("#{name}.sqlite3").tap { it.write(name) } }
    thread = Backup::Restore::FromImport.watch(Process.ppid, database, every: 0.01, stop: -> { stops << true })
    File.rename(other, database)
    assert stops.pop(timeout: 5)
    thread.join
  end

  test "an import is no copy this Brain came back from, and a way back is one" do
    import_over
    first_start
    assert_equal true, Event.find_by!(action: "restore_applied").particulars["import"]
    assert_nil Backup::Restore.came_back_from(since: 1.day.ago)

    go_back
    first_start
    assert_equal Backup::Restore.job.read.dig("plan", "at"), Backup::Restore.came_back_from(since: 1.day.ago)
  end

  test "leaves the hours of the copies as the import brought them when he never set any here" do
    Preference.delete_all
    arriving = Backup::Restore::Side.live
    opened = { "backup_settings" => { "on" => true, **Backup::Settings.new("weekday" => 3, "time" => "05:00", "keep" => 4).state } }
    arriving.instance_variable_set(:@openings, opened)

    assert_equal 3, Backup::Restore::Openings.new(arriving, Backup::Restore::Side.live, back: false, imported: true).rows.dig("backup_settings", "weekday")
    in_person { [ { "keep" => 4 }, {} ].each { Preference.current.arrange_backup({ "folder" => nil, **Backup::Settings::DEFAULTS, **it }) } }
    assert_equal 7, Backup::Restore::Openings.new(arriving, Backup::Restore::Side.live, back: false, imported: true).rows.dig("backup_settings", "weekday"), "chosen, even as a new Brain has it"
  end

  # The one time the real programs run: this version's own db:prepare and import, each a process, in a scratch folder.
  test "the real program makes it, from empty databases to the report, and leaves his folder and this Brain alone" do
    Backup::Restore::FromImport.builder, Backup::Restore::Preparation.migrator = @builder, @before.third
    ENV["SECRET_KEY_BASE_DUMMY"] = "1"
    data.join("master.key").delete
    data.join("storage/queue.sqlite3").delete
    here, folder, state = Run.count, picture_of(@brain2), import_over

    assert_equal "succeeded", state["status"], state.inspect
    assert_equal IMPORTED.sort, titles
    assert_equal [ [ "concluido" ] ], rows_of("SELECT status FROM runs")
    assert_equal rows_of("SELECT key FROM active_storage_blobs").flatten.sort, files.find.select(&:file?).map { it.relative_path_from(files).to_s }.reject { it.start_with?(".") }.sort
    assert_equal %w[ brain2_import processes slack ], rows_of("SELECT name FROM extensions WHERE enabled ORDER BY name").flatten
    assert_equal [ folder, here ], [ picture_of(@brain2), Run.count ]

    left = restores.join("staging-#{SecureRandom.hex(6)}").tap(&:mkpath)
    alone = Brain::Launcher::Runner.new.run(RbConfig.ruby, "bin/rails", "import:beside", chdir: Rails.root, timeout: 120, stdin: JSON.generate("parent" => 1),
      env: { "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => left.to_s, "BRAIN_CORE_ONLY" => "1", "SOLID_QUEUE_IN_PUMA" => nil })
    assert_equal [ 1, "" ], [ alone.code, alone.out.strip ], "one that nobody waits for does nothing"
  ensure
    ENV.delete("SECRET_KEY_BASE_DUMMY")
  end

  private
    def spoil(data, sql) = Backup::Source.open(data.join("storage", primary), readonly: false) { it.execute(sql) }

    def nothing_changed(his, what)
      assert_equal his, brain, what
      assert_empty Backup::Restore.kept, what
      assert_empty restores.glob("staging-*"), what
    end
end
