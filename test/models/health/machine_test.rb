require "test_helper"

# What Saúde's checks read of the machine (Health::Machine), on scratch files and folders only: the other checks' tests
# read FakeHealthMachine instead.
class Health::MachineTest < ActiveSupport::TestCase
  setup do
    @machine = Health::Machine.new
    @data_dir = Pathname(Dir.mktmpdir("brain-machine-"))
  end

  teardown { FileUtils.rm_rf(@data_dir) }

  test "runs SQLite's quick check and rebuilds the indexes of a database, and reads a file that is no database as broken" do
    good, bad = @data_dir.join("good.sqlite3"), @data_dir.join("bad.sqlite3")
    SQLite3::Database.new(good.to_s).tap { it.execute_batch("CREATE TABLE fornadas (nome TEXT); CREATE INDEX nomes ON fornadas (nome);") }.close
    bad.write("isto não é um banco de dados " * 200)

    with_databases("good" => good, "bad" => bad) do
      assert_equal "ok", @machine.quick_check("good")
      assert_not_equal "ok", @machine.quick_check("bad")
      @machine.reindex("good")
      assert_equal "ok", @machine.quick_check("good")
    end
  end

  # The copy a fix keeps before it rewrites a database (review of #248).
  test "keeps a consistent copy of a database in WAL mode with its newest rows, whole, and never over an existing file" do
    live = @data_dir.join("production.sqlite3")
    db = SQLite3::Database.new(live.to_s)
    db.execute_batch("PRAGMA journal_mode=WAL; PRAGMA wal_autocheckpoint=0; CREATE TABLE fornadas (nome TEXT); INSERT INTO fornadas VALUES ('pão de fermentação natural');")
    assert @data_dir.join("production.sqlite3-wal").size.positive?, "the row should still be in the -wal"
    folder = @data_dir.join("storage-set-aside/20261216-120000")

    with_databases("primary" => live) do
      assert_equal %w[ production.sqlite3 ], @machine.keep_copy("primary", folder)
      assert_raises(Errno::EEXIST) { @machine.keep_copy("primary", folder) }
    end

    copy = SQLite3::Database.new(folder.join("production.sqlite3").to_s, readonly: true)
    assert_equal [ [ "pão de fermentação natural" ] ], copy.execute("SELECT nome FROM fornadas")
    assert_equal "ok", copy.get_first_value("PRAGMA quick_check")
    assert_equal 0o700, folder.stat.mode & 0o777
    assert live.file?, "the original was touched"
  ensure
    copy&.close
    db&.close
  end

  test "copies a file that is no database as it lies, with its side files, instead of refusing" do
    bad = @data_dir.join("bad.sqlite3")
    bad.write("isto não é um banco de dados " * 200)
    @data_dir.join("bad.sqlite3-wal").write("wal")
    folder = @data_dir.join("aside")

    with_databases("bad" => bad) do
      assert_equal %w[ bad.sqlite3 bad.sqlite3-wal ], @machine.keep_copy("bad", folder).first(2)
    end

    assert_equal bad.read, folder.join("bad.sqlite3").read
    assert_equal "wal", folder.join("bad.sqlite3-wal").read
  end

  test "reads the data folder from BRAIN_DATA_DIR, and its mode, and makes it the owner's alone" do
    with_data_dir(@data_dir) do
      @data_dir.chmod(0o755)

      assert @machine.data_folder?
      assert_not @machine.installed?, "a test run is no installed Brain"
      assert_equal [ @data_dir, 0o755, true ], [ @machine.data_dir, @machine.data_dir_mode, @machine.data_dir_writable? ]

      @machine.protect_data_dir
      assert_equal 0o700, @machine.data_dir_mode
      assert_kind_of Integer, @machine.free_bytes
    end

    with_data_dir(nil) { assert_equal [ Rails.root.join("storage"), false ], [ @machine.data_dir, @machine.data_folder? ] }
  end

  test "says a checkout has no login service or installer status of its own, and where its log is" do
    assert_equal :checkout, @machine.service
    assert_nil @machine.install_status_file
    assert_equal Rails.root.join("log/test.log"), @machine.log_file
  end

  test "reads the zone from TZ when it names one" do
    zone, ENV["TZ"] = ENV["TZ"], "America/Sao_Paulo"

    assert_equal :env, @machine.zone_source
  ensure
    ENV["TZ"] = zone
  end

  private
    def with_databases(databases)
      @machine.define_singleton_method(:databases) { databases }
      yield
    end

    def with_data_dir(dir)
      previous, ENV["BRAIN_DATA_DIR"] = ENV["BRAIN_DATA_DIR"], dir&.to_s
      yield
    ensure
      previous ? ENV["BRAIN_DATA_DIR"] = previous : ENV.delete("BRAIN_DATA_DIR")
    end
end
