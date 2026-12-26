require "test_helper"

# Saúde's fixes (B-07, spec/08 §6): each is an owner act (ADR-0003), so the owner or an agent relaying him runs it, an
# agent alone or an unattended run is refused before anything changes, and each declares its undo or why it has none.
class Health::FixTest < ActiveSupport::TestCase
  include TaskTestHelper, DiskFixtures

  test "declares the undo, or why there is none, of every fix, never both" do
    assert_equal %w[ database instance memory moves originals search service storage ], Health::Fix.registry.keys.sort

    Health::Fix.registry.each_value do |fix|
      assert_equal (fix.check == "search" ? "fact" : "owner_act"), fix.act.kind, fix.check
      assert fix.act.undo.nil? ^ fix.act.irreversible.nil?, "#{fix.check} declares its undo or why it is irreversible, exactly one"
      assert_equal fix.act, Health::Fix.act_of(fix.action)
    end
    assert_equal %w[ originals storage ], Health::Fix.registry.values.select { it.act.undo }.map(&:check).sort
  end

  test "refuses a fix declared without its undo, with both, or with nothing to run" do
    assert_raises(ArgumentError) { Health::Fix.define(:oven, safe: true) { {} } }
    assert_raises(ArgumentError) { Health::Fix.define(:oven, safe: true, undo: ->(_event) { }, irreversible: "o pão já saiu") { {} } }
    assert_raises(ArgumentError) { Health::Fix.define(:oven, safe: true, irreversible: "o pão já saiu") }
    assert_not Health::Fix.registry.key?("oven")
  end

  test "marks safe only the fixes that delete nothing and need no decision of the owner's" do
    assert_equal %w[ instance originals search service ], Health::Fix.registry.values.select(&:safe?).map(&:check).sort
  end

  test "lets the owner and an agent relaying him fix, recording who did it" do
    { owner: [ "owner", nil ], relay: [ "agent", "pode registrar" ] }.each do |who, (presence, quote)|
      @health_machine.mode = 0o755

      event = acting_as(who) { Health::Fix[:instance].run(@health_machine) }

      assert_equal 0o700, @health_machine.mode
      assert_equal [ "health_instance_repaired", presence, quote, "Health::Fix" ], [ event.action, event.presence, event.quote, event.eventable_type ]
      assert_equal({ "mode_before" => "755", "check" => "instance" }, event.particulars)
    end
  end

  test "refuses an agent alone, an unattended run and nobody, before changing anything" do
    { agent: Brain::Error::GateRequired, unattended: Brain::Error::ForbiddenPresence }.each do |who, refusal|
      @health_machine.mode = 0o755

      assert_raises(refusal) { acting_as(who) { Health::Fix[:instance].run(@health_machine) } }
      assert_equal 0o755, @health_machine.mode, who
    end
    @health_machine.service = :disabled
    assert_raises(Brain::Error::ForbiddenPresence) { Health::Fix[:service].run(@health_machine) }

    assert_equal 0, @health_machine.enabled
    assert_empty Event.where("action LIKE 'health_%'")
  end

  # Issue #112: it writes only what Brain made from the records.
  test "lets anybody put the search right, and holds no transaction around it, so no save waits for the whole of it" do
    %i[ owner agent unattended ].each do |who|
      Search.repair
      Search.index.remove(tasks(:forno))
      open = ActiveRecord::Base.connection.open_transactions
      just_before(Search, :repair) { |*| assert_equal open, ActiveRecord::Base.connection.open_transactions }

      event = acting_as(who) { Health::Fix[:search].run(@health_machine) }
      assert_equal [ 1, "search" ], event.particulars.values_at("written", "check"), who
    end
    @health_machine.search_damaged = true
    whole = Search::Record.count
    assert_equal({ "damaged" => true, "written" => whole, "removed" => 0, "check" => "search" }, acting_as(:owner) { Health::Fix[:search].run(@health_machine) }.particulars)
  end

  # P5-01: the memory card's Reparar starts the live job of the repair Brain's watch named; never alone in the bulk fix.
  test "starts the job of the repair the watch named for the memory, once, as the owner's act" do
    state = Memory::Runtime::State.new(@health_machine.data_dir)
    state.update(watch: { "problem" => "server_unhealthy", "repair" => "recreate" })

    event = acting_as(:owner) { Health::Fix[:memory].run(@health_machine) }

    run = Run.find(event.particulars["run"])
    assert_equal [ "memory_repair_recreate", "owner" ], [ run.kind, run.presence ]
    assert_equal({ "repair" => "recreate", "run" => run.id, "check" => "memory" }, event.particulars)
    assert_not Health::Fix[:memory].safe?
    assert_nil acting_as(:owner) { Health::Fix[:memory].run(@health_machine) }, "a memory job already runs"
    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Health::Fix[:memory].run(@health_machine) } }

    state.update(watch: { "problem" => "server_missing", "repair" => "install" })
    acting_as(:owner) { run.cancel }
    assert_equal "memory_install", Run.find(acting_as(:owner) { Health::Fix[:memory].run(@health_machine) }.particulars["run"]).kind
  end

  # P5-10c: the watch's off look can leave a decider's stop for Saúde too, under its own entry.
  test "starts the decider's stop when the watch left it for Saúde, even with memory off" do
    state = Memory::Runtime::State.new(@health_machine.data_dir)
    state.update(watch: { "off" => true, "decider" => { "problem" => "decider_still_running", "repair" => "decider_stop" } })

    event = acting_as(:owner) { Health::Fix[:memory].run(@health_machine) }

    assert_equal "decider_stop", Run.find(event.particulars["run"]).kind
  end

  test "records nothing when there was nothing to fix" do
    assert_nil acting_as(:owner) { Health::Fix[:instance].run(@health_machine) }
    assert_nil acting_as(:owner) { Health::Fix[:database].run(@health_machine) }
    assert_nil acting_as(:owner) { Health::Fix[:memory].run(@health_machine) }
    assert_empty Event.where("action LIKE 'health_%'")
  end

  test "rebuilds the indexes of the databases that failed the quick check only" do
    @health_machine.quick_checks["queue"] = "row 3 missing from index"

    event = acting_as(:owner) { Health::Fix[:database].run(@health_machine) }

    assert_equal %w[ queue ], @health_machine.reindexed
    assert_equal %w[ queue ], event.particulars["databases"]
  end

  # The review of #248: REINDEX on a structurally broken database can overwrite live pages, so it is never run unasked
  # and a copy is kept first.
  test "keeps a copy of each broken database in storage-set-aside before the REINDEX, and says where" do
    @health_machine.quick_checks["queue"] = "row 3 missing from index"
    @health_machine.quick_checks["primary"] = "Page 4: btreeInitPage() returns error code 11"

    event = acting_as(:owner) { Health::Fix[:database].run(@health_machine) }

    assert_equal [ [ :copy, "primary" ], [ :copy, "queue" ], [ :reindex, "primary" ], [ :reindex, "queue" ] ], @health_machine.order
    folder = @health_machine.data_dir.join(event.particulars["copy"])
    assert_match %r{\Astorage-set-aside/\d{8}-\d{6}\z}, event.particulars["copy"]
    assert_equal %w[ primary.sqlite3 queue.sqlite3 ], folder.children.map { it.basename.to_s }.sort
    assert_equal %w[ primary.sqlite3 queue.sqlite3 ], event.particulars["files"].sort
  end

  test "runs no REINDEX when the copy cannot be made, and records nothing" do
    @health_machine.quick_checks["queue"] = "row 3 missing from index"
    @health_machine.define_singleton_method(:keep_copy) { |*| raise Errno::ENOSPC }

    assert_raises(Brain::Error::Validation) { acting_as(:owner) { Health::Fix[:database].run(@health_machine) } }

    assert_empty @health_machine.reindexed
    assert_empty Event.where("action LIKE 'health_%'")
  end

  # Issue #89: the copy is SQLite's or none, and the owner reads why there is none, whoever speaks for him.
  test "runs no REINDEX when SQLite refuses the copy, and says why in the owner's words" do
    codes = SQLite3::Constants::ErrorCode
    {
      codes::NOTADB => "o arquivo do banco fila de trabalhos não se lê mais como banco de dados. Refazer os índices não resolve isso. Feche o Brain",
      codes::BUSY => "outro programa está com o banco fila de trabalhos travado",
      codes::FULL => "o disco não tem espaço para a cópia do banco fila de trabalhos",
      codes::CANTOPEN => "o sistema não deixou fazer a cópia do banco fila de trabalhos"
    }.each do |code, why|
      @health_machine.quick_checks["queue"] = "file is not a database"
      @health_machine.define_singleton_method(:keep_copy) { |name, _folder| raise Health::Machine::CopyRefused.new(name, code) }

      %i[ owner relay ].each do |who|
        error = assert_raises(Brain::Error::Validation) { acting_as(who) { Health::Fix[:database].run(@health_machine) } }
        assert error.message.start_with?("O conserto não rodou e nada mudou: o Brain só mexe num banco de dados depois de guardar uma cópia, e #{why}"), error.message
      end
    end

    assert_empty @health_machine.reindexed
    assert_empty Event.where("action LIKE 'health_%'")
  end

  test "has no undo for the database fix, and its reason names the kept copy's folder" do
    @health_machine.quick_checks["queue"] = "row 3 missing from index"
    event = acting_as(:owner) { Health::Fix[:database].run(@health_machine) }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { event.undo } }
    assert_includes error.message, "na pasta storage-set-aside, ao lado de storage"
  end

  test "says the system refused a fix in plain words, never with its path" do
    @health_machine.mode = 0o755
    @health_machine.define_singleton_method(:protect_data_dir) { raise Errno::EPERM, "/Users/marina-demo/Library/Application Support/Brain" }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Health::Fix[:instance].run(@health_machine) } }

    assert_equal "Instância e pasta de dados: o sistema recusou o conserto. Nada foi apagado; tente de novo ou gere o pacote de suporte.", error.message
    assert_empty Event.where("action LIKE 'health_%'")
  end

  test "turns a systemd unit back on, and says so when the system refuses" do
    @health_machine.service = :disabled
    acting_as(:owner) { Health::Fix[:service].run(@health_machine) }
    assert_equal [ 1, :running ], [ @health_machine.enabled, @health_machine.service ]

    @health_machine.service, @health_machine.service_enables = :disabled, false
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Health::Fix[:service].run(@health_machine) } }
    assert_equal "O sistema não religou o serviço de login.", error.message
    assert_equal 1, Event.where(action: "health_service_repaired").count
  end

  test "leaves off a login start the owner turned off" do
    @health_machine.service = :off
    acting_as(:owner) { Health::Fix[:service].run(@health_machine) }
    assert_equal [ 0, :off ], [ @health_machine.enabled, @health_machine.service ]
  end

  # P-05: a file renamed or moved by hand in the originals' folder is found by its bytes and put back; the undo puts it
  # where the owner had it.
  test "puts a renamed original back where Brain stored it, and its undo puts it back where it was found" do
    original = originals(:manual_forno)
    stored = Pathname(ActiveStorage::Blob.service.path_for(original.file.key))
    renamed = stored.dirname.join("manual renomeado.md")
    File.rename(stored, renamed)

    event = acting_as(:owner) { Health::Fix[:originals].run(@health_machine) }

    assert stored.file?
    assert_not renamed.exist?
    assert_equal [ "SRC-0905" ], event.particulars["moves"].map { it["code"] }
    assert_equal "ok", Health::Checks.originals.level

    undone = acting_as(:owner) { event.undo }

    assert renamed.file?
    assert_not stored.exist?
    assert_equal [ "health_originals_undone" ], undone.map(&:action)
    assert event.undone?
  ensure
    FileUtils.rm_f(renamed)
  end

  test "never writes over a file the owner has put, since the fix, where the original was found" do
    stored = Pathname(ActiveStorage::Blob.service.path_for(originals(:manual_forno).file.key))
    renamed = stored.dirname.join("manual renomeado.md")
    bytes = stored.binread
    File.rename(stored, renamed)
    event = acting_as(:owner) { Health::Fix[:originals].run(@health_machine) }
    renamed.write("a lista nova do dono")

    acting_as(:owner) { event.undo }

    assert_equal [ "a lista nova do dono", bytes ], [ renamed.read, stored.binread ]
  ensure
    FileUtils.rm_f(renamed)
  end

  test "leaves the folder as it is when the missing file is nowhere in it, and never takes another original's file" do
    File.delete(ActiveStorage::Blob.service.path_for(originals(:manual_forno).file.key))

    assert_nil acting_as(:owner) { Health::Fix[:originals].run(@health_machine) }
    assert_equal [ originals(:manual_forno) ], Original.with_missing_file
  end

  # Issue #218: the root's copy of a database in both places moves into a folder of its own; nothing is deleted.
  test "sets the root's copy of a database in both places aside, and its undo brings it back" do
    data = @health_machine.data_dir
    data.join("storage").mkpath
    data.join("production.sqlite3").write("antigo")
    data.join("production.sqlite3-wal").write("antigo wal")
    data.join("storage/production.sqlite3").write("novo")

    event = acting_as(:owner) { Health::Fix[:storage].run(@health_machine) }

    assert_not data.join("production.sqlite3").exist?
    aside = data.glob("storage-set-aside/*/production.sqlite3*").map { it.basename.to_s }.sort
    assert_equal %w[ production.sqlite3 production.sqlite3-wal ], aside
    assert_equal "novo", data.join("storage/production.sqlite3").read
    assert_equal "ok", Health::Checks.storage.level

    acting_as(:owner) { event.undo }

    assert_equal [ "antigo", "antigo wal" ], [ data.join("production.sqlite3").read, data.join("production.sqlite3-wal").read ]
    assert_equal "aviso", Health::Checks.storage.level
  end

  test "refuses an agent alone the undo of a fix" do
    original = originals(:manual_forno)
    stored = Pathname(ActiveStorage::Blob.service.path_for(original.file.key))
    File.rename(stored, stored.dirname.join("outro nome.md"))
    event = acting_as(:owner) { Health::Fix[:originals].run(@health_machine) }

    assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { event.undo } }
    assert stored.file?
    assert_not event.undone?
  ensure
    FileUtils.rm_f(stored.dirname.join("outro nome.md"))
  end

  test "refuses to undo a fix that has no undo, with its reason" do
    @health_machine.mode = 0o755
    event = acting_as(:owner) { Health::Fix[:instance].run(@health_machine) }

    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { event.undo } }
    assert_includes error.message, "a pasta de dados volta a ser só sua"
  end
end
