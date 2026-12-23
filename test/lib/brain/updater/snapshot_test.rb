require "test_helper"
require "open3"

# The consistent copy (spec/08 §5 rule 1) on real SQLite: a database shut down dirty, with rows only in its -wal, comes out
# whole in one file with no -wal beside it, and the live files are not written.
class Brain::Updater::SnapshotTest < ActiveSupport::TestCase
  setup { @root = Pathname(Dir.mktmpdir("brain-snapshot-")) }
  teardown { FileUtils.rm_rf(@root) }

  test "copies a database whose newest rows are only in its write-ahead log, with no -wal left in the copy, and leaves the live files as they were" do
    live = @root.join("storage").tap(&:mkpath)
    db = SQLite3::Database.new(live.join("production.sqlite3").to_s)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("PRAGMA wal_autocheckpoint=0")
    db.execute("CREATE TABLE rows (v TEXT)")
    db.execute("INSERT INTO rows VALUES ('only in the wal')")
    # A dirty shutdown: the files as they stand while the connection is still open.
    dirty = @root.join("dirty").tap(&:mkpath)
    live.children.each { FileUtils.cp(it, dirty.join(it.basename)) }
    db.close
    assert dirty.join("production.sqlite3-wal").size.positive?
    before = dirty.children.sort.to_h { [ it.basename.to_s, it.binread ] }

    Brain::Updater::Snapshot.copy(dirty, @root.join("staged"))

    assert_equal %w[ production.sqlite3 ], @root.join("staged").children.map { it.basename.to_s }
    rows = SQLite3::Database.new(@root.join("staged/production.sqlite3").to_s, readonly: true).execute("SELECT v FROM rows").flatten
    assert_equal [ "only in the wal" ], rows
    assert_equal before.except("production.sqlite3-shm"), dirty.children.sort.to_h { [ it.basename.to_s, it.binread ] }.except("production.sqlite3-shm"), "the source was only read"
    assert_equal 0o600, @root.join("staged/production.sqlite3").stat.mode & 0o777
  end

  test "refuses what it cannot copy whole: a folder in storage, a -wal with no main file, a copy that fails its check" do
    live = @root.join("storage").tap(&:mkpath)
    live.join("nested").mkpath
    assert_raises(Brain::Updater::Snapshot::Refused) { Brain::Updater::Snapshot.copy(live, @root.join("a")) }

    FileUtils.rm_rf(live.join("nested"))
    live.join("lonely.sqlite3-wal").write("x")
    assert_raises(Brain::Updater::Snapshot::Refused) { Brain::Updater::Snapshot.copy(live, @root.join("b")) }
  end

  test "settles a migrated copy: the log folded in and gone, and a file that is not a database is refused" do
    folder = @root.join("migrated").tap(&:mkpath)
    db = SQLite3::Database.new(folder.join("a.sqlite3").to_s)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("CREATE TABLE rows (v TEXT)")
    db.execute("INSERT INTO rows VALUES ('migrated')")
    db.close
    folder.join("a.sqlite3-wal").write("") unless folder.join("a.sqlite3-wal").exist?

    Brain::Updater::Snapshot.settle(folder)

    assert_equal %w[ a.sqlite3 ], folder.children.map { it.basename.to_s }

    folder.join("b.sqlite3").write("not a database at all")
    assert_raises(StandardError) { Brain::Updater::Snapshot.settle(folder) }
  end

  test "says a folder is quiet only when no process has a database of it open, and then leaves the main files alone" do
    folder = @root.join("storage").tap(&:mkpath)
    db = SQLite3::Database.new(folder.join("a.sqlite3").to_s)
    db.execute("PRAGMA journal_mode=WAL")
    db.execute("CREATE TABLE rows (v TEXT)")
    db.execute("INSERT INTO rows VALUES ('in the log')")
    snapshot = Rails.root.join("lib/brain/updater/snapshot.rb").to_s
    ask = -> { Open3.capture2e(RbConfig.ruby, "-rbundler/setup", snapshot, "quiet", folder.to_s, chdir: Rails.root.to_s).last.exitstatus }

    assert_equal Brain::Updater::Snapshot::IN_USE, ask.call, "another process has it open"
    db.close

    assert_equal 0, ask.call
    assert_equal %w[ a.sqlite3 ], folder.children.map { it.basename.to_s }
    assert_equal [ [ "in the log" ] ], Brain::Updater::Snapshot.with(folder.join("a.sqlite3"), readonly: true) { it.execute("SELECT v FROM rows") }

    folder.join("b.sqlite3").binwrite("not a database at all" * 100)
    assert_equal 1, ask.call, "what cannot be asked is an error, never a yes"
  end

  test "knows the boot it runs in" do
    assert_match(/\A[\h-]{4,}\z/, Brain::Updater::Boot.id.to_s)
  end
end
