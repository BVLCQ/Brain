require "test_helper"
require_relative "../../support/login_service"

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

  # Issue #112: a REINDEX does not touch the search's table, and what made it are the records, which are whole.
  test "tells a fault of the search's table from one of the database" do
    file = @data_dir.join("search.sqlite3")
    db = SQLite3::Database.new(file.to_s)
    db.execute_batch("CREATE TABLE search_records (id); CREATE VIRTUAL TABLE search_records_fts USING fts5(title); INSERT INTO search_records_fts VALUES ('forno a lenha');")

    with_databases("primary" => file) do
      assert_equal [ "ok", false ], [ @machine.quick_check("primary"), @machine.search_damaged? ]
      db.execute("DELETE FROM search_records_fts_content")
      assert_equal [ "ok", true ], [ @machine.quick_check("primary"), @machine.search_damaged? ]
    end
  ensure
    db&.close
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

  test "keeps a copy of a database with a broken page as it is, the fault in it" do
    broken = scratch_database("broken", rows: 2_000)
    # A page in the middle, not the schema's.
    File.open(broken, "r+b") { |file| file.seek(4096 * 6) && file.write("\xAB".b * 4096) }
    folder = @data_dir.join("aside")

    with_databases("broken" => broken) do
      assert_not_equal "ok", @machine.quick_check("broken")
      assert_equal %w[ broken.sqlite3 ], @machine.keep_copy("broken", folder)
    end

    # Every page but the first, whose header counts the changes of each file.
    assert_equal broken.binread[4096..], folder.join("broken.sqlite3").binread[4096..]
    assert_equal 1, folder.children.size
  end

  # Issue #89: no copy is better than one made around SQLite, which drops the live connections' locks.
  test "refuses the copy of a file that reads as no database, whole or cut, and leaves nothing behind" do
    text, cut, stub, schema = @data_dir.join("text.sqlite3"), *%w[ cut stub schema ].map { scratch_database(it, rows: 2_000) }
    text.write("isto não é um banco de dados " * 200)
    File.truncate(cut, 4096 * 6)
    File.truncate(stub, 50)
    File.open(schema, "r+b") { |file| file.seek(100) && file.write("\xAB".b * 200) }

    with_databases("text" => text, "cut" => cut, "stub" => stub, "schema" => schema) do
      %w[ text cut stub schema ].each do |name|
        assert_not_equal "ok", @machine.quick_check(name)
        assert_refused(:unreadable, name)
        assert_raises(SQLite3::Exception, "what refuses the copy refuses the rebuild") { @machine.reindex(name) }
      end
    end
  end

  test "refuses the copy when its place cannot be written, the disk is full or another program holds the database" do
    live = scratch_database("live", rows: 1)
    folder = @data_dir.join("aside").tap(&:mkpath)
    folder.join("live.sqlite3").make_symlink("/nowhere/at/all.sqlite3")

    with_databases("live" => live) do
      assert_refused(:refused, "live", folder)

      holder = SQLite3::Database.new(live.to_s)
      holder.execute("BEGIN EXCLUSIVE")
      assert_refused(:busy, "live", folder)
      holder.execute("ROLLBACK")

      codes = SQLite3::Constants::ErrorCode
      { codes::FULL => :full, codes::CORRUPT | (1 << 8) => :unreadable, codes::IOERR | (1 << 8) => :refused, nil => :refused }.each do |code, reason|
        assert_equal reason, Health::Machine::CopyRefused.new("live", code).reason, code.inspect
      end
    ensure
      holder&.close
    end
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

  # Saúde's row of the matrix (Brain::Launcher::LoginMatrixTest).
  test "says of the login service what each meeting of the file, the system and the service makes of it" do
    assert_nil @machine.login_start, "a checkout has none"

    %w[ darwin24 linux-gnu ].each do |os|
      LoginService.each_cell(@data_dir.join("celulas"), os) do |fake, file, system, service, cell|
        fake.loaded = true
        assert_equal expected_service(os, file, system, service), installed(fake).service, cell
        assert_empty fake.acts, "#{cell}: a look changed something"
      end
    end
  end

  test "turns on again a service that something else turned off, and never another folder's" do
    { ours: true, other: false, none: false, unreadable: false }.each do |service, turned|
      fake = LoginService.new(@data_dir.join(service.to_s), system: :off, service:)
      assert_equal [ turned, turned ], [ installed(fake).enable_service, fake.opens_at_login ], service
    end
  end

  test "says launchd has the service in no session, and knows WSL2 by its kernel" do
    assert_equal :not_loaded, installed(LoginService.new(@data_dir.join("mac"))).service

    wsl = Brain::Launcher::Instance.new(env: {}, home: @data_dir, host_os: "linux-gnu", kernel_release: "6.6.87-microsoft-standard-WSL2")
    @machine.define_singleton_method(:launcher) { wsl }
    assert_equal "wsl", @machine.system_name
  end

  test "asks launchd for the service of this data folder's own name" do
    fake = LoginService.new(@data_dir.join("mac"), service: :none, data_dir: "minha")
    fake.instance.service_env_path.write("BRAIN_SERVICE=app.brain3.0f1e2d3c4b5a\n")
    fake.write_service(:ours)
    fake.loaded = true

    assert_equal :running, installed(fake).service
    assert_includes fake.runner.argv_text, "launchctl print gui/#{Process.uid}/app.brain3.0f1e2d3c4b5a"
    assert_not_includes fake.runner.argv_text, Brain::Launcher::Instance::LABEL
  end

  test "asks how much of the disk is free with a limit, and says nothing when it does not answer" do
    asked = []
    runner = Object.new
    runner.define_singleton_method(:run) { |*argv, **options| asked << [ argv.first, options[:timeout] ]; Brain::Launcher::Runner::Result.failed }
    @machine.define_singleton_method(:runner) { runner }

    assert_nil @machine.free_bytes
    assert_equal [ [ "df", Health::Machine::DISK_TIMEOUT ] ], asked
  end

  test "reads the zone from TZ when it names one" do
    zone, ENV["TZ"] = ENV["TZ"], "America/Sao_Paulo"

    assert_equal :env, @machine.zone_source
  ensure
    ENV["TZ"] = zone
  end

  # The one place that lets a page say that a folder of Brain's stays here (LocalFolder#whereabouts).
  test "knows the data folder an install makes, and no other, not even by a shortcut that stands there" do
    home = Pathname(File.realpath(@data_dir)).join("casa")
    usual, moved = %w[ .local/share/brain Library/Application\ Support/Brain ].map { |it| home.join(it).tap(&:mkpath) }, home.join("Documents/brain").tap(&:mkpath)
    @machine.define_singleton_method(:installed?) { true }

    usual.each { |dir| with_data_dir(dir) { assert @machine.data_dir_usual?(home:), dir.to_s } }
    with_data_dir(moved) { assert_not @machine.data_dir_usual?(home:) }
    usual.first.rmdir && usual.first.make_symlink(moved)
    with_data_dir(usual.first) { assert_not @machine.data_dir_usual?(home:), "a shortcut to another place" }
    with_data_dir(home.join("nada")) { assert_not @machine.data_dir_usual?(home:), "one that is not there" }

    @machine.define_singleton_method(:installed?) { false }
    with_data_dir(moved) { assert @machine.data_dir_usual?(home:), "a checkout's or the demo's is not his data" }
  end

  private
    # An installed Brain over a fake computer.
    def installed(fake)
      Health::Machine.new.tap do |machine|
        { installed?: true, launcher: fake.instance, runner: fake.runner }.each { |name, value| machine.define_singleton_method(name) { value } }
      end
    end

    def expected_service(os, file, system, service)
      return :none if os == "linux-gnu" && system == :absent
      return { none: :missing, other: :not_ours, unreadable: :unreadable }.fetch(service) unless service == :ours
      return file == :off ? :off : :not_loaded if system == :absent
      return file == :off ? :still_on : :running if system == :on

      file == :off ? :off : :disabled
    end

    def scratch_database(name, rows:)
      @data_dir.join("#{name}.sqlite3").tap do |file|
        database = SQLite3::Database.new(file.to_s)
        database.execute("CREATE TABLE fornadas (nome TEXT)")
        database.transaction { rows.times { database.execute("INSERT INTO fornadas VALUES ('pão de fermentação natural')") } }
        database.close
      end
    end

    def assert_refused(reason, name, folder = @data_dir.join("aside"))
      refusal = assert_raises(Health::Machine::CopyRefused) { @machine.keep_copy(name, folder) }

      assert_equal [ name, reason ], [ refusal.database, refusal.reason ]
      assert_not folder.exist?, "a refused copy leaves nothing behind"
    end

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
