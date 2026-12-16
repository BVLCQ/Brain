require "test_helper"
require "open3"

# Issue #218: an installed Brain's SQLite files move from the data folder's root to its storage/ folder, by a rename,
# never deleting or writing over anything (spec/01 §3, spec/08 §2 step 4).
class Brain::StorageLocationTest < ActiveSupport::TestCase
  setup do
    @data_dir = Pathname(Dir.mktmpdir("brain-storage-"))
    @location = Brain::StorageLocation.new(@data_dir)
  end

  teardown { FileUtils.rm_rf(@data_dir) }

  test "moves each database at the root into storage, with its -wal and -shm, and makes storage the owner's alone" do
    Brain::StorageLocation::DATABASES.each { root_set(it) }

    report = @location.relocate!

    assert_equal Brain::StorageLocation::DATABASES, report.moved
    assert_empty report.conflicts
    Brain::StorageLocation::DATABASES.each do |name|
      [ "", "-wal", "-shm" ].each do |suffix|
        assert_equal "#{name}#{suffix}", @data_dir.join("storage/#{name}.sqlite3#{suffix}").read
        refute @data_dir.join("#{name}.sqlite3#{suffix}").exist?
      end
    end
    assert_equal 0o700, @data_dir.join("storage").stat.mode & 0o777
  end

  test "keeps a database's file and inode through the move, so SQLite opens the same rows" do
    db = @data_dir.join("production.sqlite3")
    SQLite3::Database.new(db.to_s).tap { it.execute_batch("PRAGMA journal_mode=WAL; CREATE TABLE fornadas (nome TEXT); INSERT INTO fornadas VALUES ('pão de fermentação natural');") }.close
    inode = db.stat.ino

    @location.relocate!

    moved = @data_dir.join("storage/production.sqlite3")
    assert_equal inode, moved.stat.ino
    reopened = SQLite3::Database.new(moved.to_s)
    assert_equal [ [ "pão de fermentação natural" ] ], reopened.execute("SELECT nome FROM fornadas")
  ensure
    reopened&.close
  end

  test "leaves both sets as they are when a database is in both places, and reports it" do
    root_set("production")
    storage_set("production")

    report = @location.relocate!

    assert_empty report.moved
    assert_equal %w[ production ], report.conflicts
    assert_equal %w[ production ], @location.conflicts
    [ "", "-wal", "-shm" ].each do |suffix|
      assert_equal "production#{suffix}", @data_dir.join("production.sqlite3#{suffix}").read
      assert_equal "storage production#{suffix}", @data_dir.join("storage/production.sqlite3#{suffix}").read
    end
  end

  test "refuses, and moves nothing, when a side file is in both places and storage has no main file" do
    root_set("production_queue")
    root_set("production_cache")
    @data_dir.join("storage").mkpath
    @data_dir.join("storage/production_queue.sqlite3-shm").write("storage shm")

    error = assert_raises(Brain::StorageLocation::Stray) { @location.relocate! }

    assert_includes error.message, "production_queue.sqlite3-shm"
    assert_equal "storage shm", @data_dir.join("storage/production_queue.sqlite3-shm").read
    assert @data_dir.join("production_queue.sqlite3").exist?
    assert @data_dir.join("production_cache.sqlite3").exist?, "a set moved while another was refused"
    assert_empty @location.conflicts
  end

  test "refuses a stray -wal, -shm or -journal in storage with no main file anywhere, so Brain never opens an empty set beside it" do
    @data_dir.join("storage").mkpath
    @data_dir.join("storage/production.sqlite3-journal").write("hot journal")

    assert_raises(Brain::StorageLocation::Stray) { @location.relocate! }
    assert_equal "hot journal", @data_dir.join("storage/production.sqlite3-journal").read
  end

  test "moves a -journal with its set and counts a set in both places only when each has its main file" do
    root_set("production")
    @data_dir.join("production.sqlite3-journal").write("production-journal")
    storage_set("production_cache")
    @data_dir.join("production_cache.sqlite3-wal").write("root wal, no root main")

    report = @location.relocate!

    assert_equal %w[ production ], report.moved
    assert_empty report.conflicts
    assert_equal "production-journal", @data_dir.join("storage/production.sqlite3-journal").read
  end

  # Issue #253: a rename refused midway. The sets are announced before they move, so the installer can give back the whole
  # one and the one cut short (its -wal moved, its main file not), and a run that is not undone finishes the cut one.
  test "announces each set before it moves, and a refused rename leaves every announced set restorable" do
    root_set("production")
    root_set("production_cache")
    announced = []
    refusing = Module.new do
      def rename(from, to) = from.to_s.end_with?("production_cache.sqlite3") ? raise(Errno::EACCES, from.to_s) : super
    end

    File.singleton_class.prepend(refusing)
    begin
      assert_raises(Errno::EACCES) { @location.relocate! { announced << it } }
    ensure
      # A prepended module cannot be removed: it stops refusing instead.
      refusing.module_eval { def rename(from, to) = super }
    end

    assert_equal %w[ production production_cache ], announced
    assert_equal "production_cache-wal", @data_dir.join("storage/production_cache.sqlite3-wal").read, "the cut set's -wal did not move"
    assert_equal "production_cache", @data_dir.join("production_cache.sqlite3").read

    assert_equal %w[ production production_cache ], @location.move_back!(announced)

    Brain::StorageLocation::DATABASES.first(2).each do |name|
      [ "", "-wal", "-shm" ].each { assert_equal "#{name}#{it}", @data_dir.join("#{name}.sqlite3#{it}").read }
    end
    assert_empty @data_dir.join("storage").children
  end

  test "finishes a rollback cut short on the next run: the main file goes back first, so it is a cut forward move" do
    root_set("production")
    @location.relocate!
    cut_after_main = Module.new do
      def rename(from, to) = from.to_s.end_with?("production.sqlite3-wal") ? raise(Errno::EACCES, from.to_s) : super
    end
    File.singleton_class.prepend(cut_after_main)
    begin
      assert_raises(Errno::EACCES) { @location.move_back!(%w[ production ]) }
    ensure
      cut_after_main.module_eval { def rename(from, to) = super }
    end

    assert_equal "production", @data_dir.join("production.sqlite3").read, "the main file did not go back first"
    assert_equal "production-wal", @data_dir.join("storage/production.sqlite3-wal").read

    assert_equal %w[ production ], @location.relocate!.moved
    [ "", "-wal", "-shm" ].each { assert_equal "production#{it}", @data_dir.join("storage/production.sqlite3#{it}").read }
    assert_empty @data_dir.glob("production.sqlite3*")
  end

  test "finishes a set cut short on the next run, with its -wal still beside its database" do
    root_set("production_cache")
    @data_dir.join("storage").mkpath
    File.rename(@data_dir.join("production_cache.sqlite3-wal"), @data_dir.join("storage/production_cache.sqlite3-wal"))

    assert_equal %w[ production_cache ], @location.relocate!.moved

    [ "", "-wal", "-shm" ].each { assert_equal "production_cache#{it}", @data_dir.join("storage/production_cache.sqlite3#{it}").read }
    assert_empty @data_dir.glob("production_cache.sqlite3*")
  end

  test "gives a moved set back to the root by a rename, side files first, and never writes over what is there" do
    root_set("production")
    root_set("production_cache")
    @location.relocate!
    inode = @data_dir.join("storage/production.sqlite3").stat.ino
    @data_dir.join("production_cache.sqlite3-wal").write("new at the root")

    back = @location.move_back!(%w[ production production_cache ])

    assert_equal %w[ production ], back
    assert_equal inode, @data_dir.join("production.sqlite3").stat.ino
    [ "", "-wal", "-shm" ].each { assert_equal "production#{it}", @data_dir.join("production.sqlite3#{it}").read }
    assert_empty @data_dir.join("storage").glob("production.sqlite3*")
    assert_equal "new at the root", @data_dir.join("production_cache.sqlite3-wal").read
    assert_equal "production_cache-wal", @data_dir.join("storage/production_cache.sqlite3-wal").read
    assert_equal [], @location.move_back!(%w[ nao-e-um-banco ../etc ]), "a name outside the four sets moved something"
  end

  test "gives the sets back from the install task, and names a set it could not give back" do
    root_set("production")
    @location.relocate!
    env = { "BRAIN_DATA_DIR" => @data_dir.to_s, "BRAIN_STORAGE_SETS" => "production" }

    stdout, stderr, status = Open3.capture3(env, "bin/rails", "brain:install:storage_back", chdir: Rails.root.to_s)
    assert status.success?, stderr
    assert_equal "back: production", stdout.strip
    assert_equal "production", @data_dir.join("production.sqlite3").read

    @location.relocate!
    @data_dir.join("production.sqlite3").write("in the way")
    _stdout, stderr, status = Open3.capture3(env, "bin/rails", "brain:install:storage_back", chdir: Rails.root.to_s)
    refute status.success?
    assert_includes stderr, "Não consegui devolver à pasta de dados: production"
  end

  test "does nothing when there is no database at the root, and makes no storage folder for it" do
    assert_equal Brain::StorageLocation::Report.new(moved: [], conflicts: []), @location.relocate!
    refute @data_dir.join("storage").exist?
  end

  test "moves only the databases left at the root, and a second run finds everything in place" do
    root_set("production_cache")
    storage_set("production")

    assert_equal %w[ production_cache ], @location.relocate!.moved
    assert_equal Brain::StorageLocation::Report.new(moved: [], conflicts: []), @location.relocate!
    assert_equal "storage production", @data_dir.join("storage/production.sqlite3").read
  end

  test "finishes a move cut short after the -wal went, so the -wal never stays apart from its database" do
    root_set("production")
    @data_dir.join("storage").mkpath
    File.rename(@data_dir.join("production.sqlite3-wal"), @data_dir.join("storage/production.sqlite3-wal"))

    assert_equal %w[ production ], @location.relocate!.moved
    [ "", "-wal", "-shm" ].each { assert_equal "production#{it}", @data_dir.join("storage/production.sqlite3#{it}").read }
    assert_empty @data_dir.glob("*.sqlite3*")
  end

  test "leaves a lone -wal at the root alone when its database already moved" do
    storage_set("production_cable")
    @data_dir.join("production_cable.sqlite3-wal").write("stray")

    report = @location.relocate!

    assert_empty report.moved
    assert_empty report.conflicts
    assert_equal "stray", @data_dir.join("production_cable.sqlite3-wal").read
  end

  test "moves the root's databases from the install task, with no Rails environment, and says what it did" do
    root_set("production")

    stdout, stderr, status = Open3.capture3({ "BRAIN_DATA_DIR" => @data_dir.to_s }, "bin/rails", "brain:install:storage", chdir: Rails.root.to_s)
    assert status.success?, stderr
    assert_equal "moving: production\nmoved: production", stdout.strip

    storage_set("production_cache")
    root_set("production_cache")
    stdout, _stderr, status = Open3.capture3({ "BRAIN_DATA_DIR" => @data_dir.to_s }, "bin/rails", "brain:install:storage", chdir: Rails.root.to_s)
    assert status.success?
    assert_equal [ "in place", "both: production_cache" ], stdout.lines.map(&:strip)
  end

  # The boot case: Puma moves them before the app opens a database, in production with a data directory only.
  test "moves the root's databases when Puma reads its config in production, and never in development" do
    root_set("production")

    load_puma_config("RAILS_ENV" => "development")
    assert @data_dir.join("production.sqlite3").exist?, "a development server moved a data directory's files"

    load_puma_config("RAILS_ENV" => "production")
    assert_equal "production", @data_dir.join("storage/production.sqlite3").read
  end

  # config/puma.rb moves the sets "before the app opens a database": that holds only while nothing in the boot (an
  # initializer, eager loading) touches Active Record. Boots production against a data directory holding a set at the
  # root, with the move not yet run: no connection, and no file made in storage/.
  test "boots production without opening a database or creating a database file, so the move in Puma's config comes first" do
    root_set("production")
    script = <<~RUBY
      require "./config/environment"
      pools = ActiveRecord::Base.connection_handler.connection_pool_list(:all)
      puts pools.sum { it.connections.size }
      puts Dir.glob(File.join(ENV.fetch("BRAIN_DATA_DIR"), "storage", "*")).size
    RUBY

    stdout, stderr, status = Open3.capture3({ "RAILS_ENV" => "production", "BRAIN_DATA_DIR" => @data_dir.to_s, "SECRET_KEY_BASE_DUMMY" => "1" },
      RbConfig.ruby, "-rbundler/setup", "-e", script, chdir: Rails.root.to_s)

    assert status.success?, stderr
    assert_equal [ "0", "0" ], stdout.lines.last(2).map(&:strip), "the boot opened a database before Puma's move"
    assert_equal "production", @data_dir.join("production.sqlite3").read
  end

  private
    def load_puma_config(env)
      script = %(Puma::Configuration.new({}, {}, ENV.to_h) { |_, file| file.load "config/puma.rb" }.load)
      _stdout, stderr, status = Open3.capture3(env.merge("BRAIN_DATA_DIR" => @data_dir.to_s), RbConfig.ruby, "-rbundler/setup", "-rpuma",
        "-rpuma/configuration", "-e", script, chdir: Rails.root.to_s)
      assert status.success?, stderr
    end

    def root_set(name)
      [ "", "-wal", "-shm" ].each { @data_dir.join("#{name}.sqlite3#{it}").write("#{name}#{it}") }
    end

    def storage_set(name)
      @data_dir.join("storage").mkpath
      [ "", "-wal", "-shm" ].each { @data_dir.join("storage/#{name}.sqlite3#{it}").write("storage #{name}#{it}") }
    end
end
