require "test_helper"

# A move takes the owner's file away only after its row is committed and on the disk, and only while it is still the very
# file whose bytes Brain stored (P3-12c). Each test comes between two steps, as an editor, another program or a bad disk
# would.
class Original::Drop::DepartureTest < ActiveSupport::TestCase
  include DropFixtures

  setup do
    @folder = drop_folder
    @file = drop_file(@folder.join("nota.md"), "versão 1")
  end

  # --- the order ------------------------------------------------------------------------------------------------------

  test "flushes the copy, its folders and the committed log, in that order, before the file leaves" do
    log = []
    just_before(File, :rename) { log << [ :placed, nil ] }

    drop = with_durable(DurableSpy.new(log)) do |_spy|
      acting_as(:owner) do
        dropping = Original::Drop.new(paths: [ @file.to_s ], move: true).tap(&:stage)
        ApplicationRecord.transaction do
          dropping.record
          just_before(File, :rename) { |from, _| log << [ :leaves, from ] }
          assert @file.exist?, "the file is in its place while the transaction is open"
          assert_equal [ @file.to_s ], dropping.left_behind
        end
        dropping
      end
    end

    stored = Pathname(ActiveStorage::Blob.service.path_for(drop.captured.sole.original.file.key))
    steps = log.map(&:first)
    assert_equal [ :file, :placed ], steps.first(2)
    assert_match "/.entrada/", log.first.last
    assert_includes log, [ :dir, stored.dirname.to_s ]
    assert_includes log, [ :dir, File.expand_path(ActiveStorage::Blob.service.root) ]
    assert_equal [ :leaves, @file.to_s ], log.last
    assert_equal :commit, log[-2].first, "the commit reaches the disk before the file goes from it"
    assert_not @file.exist?
  end

  test "holds the lock of every file from before the commit until the last one left, and none after, however it ends" do
    2.times { drop_file(@folder.join("#{it}.md")) }
    marks = -> { Original.where(origin: "movido").map { it.events.sole.particulars.dig("moved", "mark") } }
    held = -> { marks.().count { |mark| Original::MoveLock.take(mark).tap { it&.release }.nil? } }
    seen = []
    note = ->(from, _) { from.start_with?(@folder.to_s) ? seen << held.() : nil; just_before(File, :rename, &note) }

    with_durable(DurableSpy.new) do |spy|
      spy.before_commit = -> { seen << held.() }
      acting_as(:owner) do
        dropping = Original::Drop.new(paths: [ @folder.to_s ], move: true).tap(&:stage)
        ApplicationRecord.transaction do
          dropping.record
          seen << held.()
          just_before(File, :rename, &note)
        end
      end
    end

    assert_equal [ 3 ] * 5, seen, "inside the transaction, once it commits, and as each file leaves"
    assert_equal [ 0, [] ], [ held.(), @folder.children ]

    drop_file(@file, "outra versão")
    just_before(File, :rename) { |*| just_before(File, :rename) { |*| raise NoMethodError, "a bug" } }
    assert_equal [ @file.to_s ], drop(@file, move: true).left_behind
    assert_equal 0, held.()
    assert_empty Original::Shelf.workroom.join(Original::MoveLock::FOLDER).glob("*")
  end

  test "keeps the file when the transaction around the move is rolled back, and leaves nothing of it in Brain" do
    acting_as(:owner) do
      ApplicationRecord.transaction do
        Original.drop(paths: [ @file.to_s ], move: true)
        raise ActiveRecord::Rollback
      end
    end

    assert_equal "versão 1", @file.read
    assert_empty Original.where(origin: "movido")
    assert_empty Pathname(ActiveStorage::Blob.service.root).glob("**/nota*.md"), "the placed copy goes with its row"
    assert_empty Original::Shelf.workroom.join(Original::MoveLock::FOLDER).glob("*"), "and so does its lock"
    assert_equal 1, drop(@file, move: true).captured.size, "and the move can be asked again"
  end

  test "stores nothing and takes nothing when the disk refuses the flush of the folders" do
    spy = DurableSpy.new
    spy.define_singleton_method(:dir) { |_path| raise Errno::EIO }

    error = assert_raises(Brain::Error::Validation) { with_durable(spy) { drop(@file, move: true) } }

    assert_match "nada foi trazido, e nenhum arquivo saiu do lugar", error.message
    assert @file.exist?
    assert_empty Original.where(origin: "movido")
  end

  test "keeps every file in its place when the commit cannot be flushed, and says so" do
    spy = DurableSpy.new
    spy.before_commit = -> { raise Original::Shelf::Disk::Busy, "1 of the log's 2 pages were copied" }

    result = with_durable(spy) { drop(@file, move: true) }

    assert_equal [ @file.to_s ], result.left_behind
    assert @file.exist?
  end

  # --- the file changed after its copy was checked --------------------------------------------------------------------

  # What the owner's program did, and what must be in the place afterwards.
  CHANGES = {
    "rewritten" => ->(file) { file.write("versão 2, maior") },
    "appended to" => ->(file) { file.open("a") { it << " e mais" } },
    "rewritten with the same size and time" => ->(file) { file.stat.mtime.then { |at| file.write("versão 2") && File.utime(at, at, file) } },
    "replaced by another file" => ->(file) { File.write("#{file}.novo", "versão 2") && File.rename("#{file}.novo", file) },
    "swapped for a link" => ->(file) { File.rename(file, "#{file}.era") && File.symlink("#{file}.era", file) },
    "swapped for a folder" => ->(file) { file.delete && file.mkdir && file.join("dentro.md").write("dentro") }
  }.freeze

  CHANGES.each do |change, act|
    test "keeps a file #{change} after its copy was checked, and says it stayed" do
      with_durable(DurableSpy.new) do |spy|
        spy.before_commit = -> { act.call(@file) }
        assert_stays drop(@file, move: true), change
      end
    end

    test "keeps a file #{change} in the instant before it is renamed" do
      result = acting_as(:owner) do
        dropping = Original::Drop.new(paths: [ @file.to_s ], move: true).tap(&:stage)
        ApplicationRecord.transaction do
          dropping.record
          just_before(File, :rename) { |from, _| act.call(@file) if from == @file.to_s }
        end
        dropping
      end

      assert_stays result, change
    end
  end

  # A disk with no hard links has no safe way to give the name back, so a file already seen to have changed keeps it.
  test "does not even rename a file it sees has changed" do
    spy = DurableSpy.new
    spy.before_commit = -> { @file.write("versão 2") }
    just_before(File, :link) { raise Errno::ENOTSUP }

    result = with_durable(spy) { drop(@file, move: true) }

    assert_equal [ [ @file.to_s ], [], "versão 2" ], [ result.left_behind, result.parked, @file.read ]
  end

  test "never takes what was written between the check and the delete" do
    writer = @file.open("a")
    # The first read is of Brain's copy, the second of the file under its private name.
    just_after(Original::Shelf, :sha256_of) { just_after(Original::Shelf, :sha256_of) { writer.tap { it << " tarde" }.flush } }

    result = drop(@file, move: true)

    assert_equal [ @file.to_s ], result.left_behind
    assert_equal "versão 1 tarde", @file.read
  ensure
    writer&.close
  end

  test "never takes the private name from a file that has it" do
    theirs = nil
    spy = DurableSpy.new
    spy.before_commit = lambda do
      mark = Original.find_by!(origin: "movido").events.sole.particulars.dig("moved", "mark")
      theirs = drop_file(@folder.join("saindo-para-o-brain-#{mark}"), "de outro")
    end

    result = with_durable(spy) { drop(@file, move: true) }

    assert_equal [ [ @file.to_s ], "versão 1", "de outro" ], [ result.left_behind, @file.read, theirs.read ]
  end

  # --- the bytes Brain would not keep ---------------------------------------------------------------------------------

  # An old font has nothing in its content and everything in its resource fork, which Brain does not store.
  test "leaves a file with a resource fork in its place, names it, and moves the rest" do
    font = with_fork(drop_file(@folder.join("Fonte"), ""), "a fonte inteira")

    result = drop(@folder, move: true)

    assert_equal [ [ @file.to_s ], [ font.to_s ] ], [ result.captured.map(&:source), result.forked ]
    assert_equal "a fonte inteira", fork_of(font)
    assert_not result.ok?
    assert_equal [ font.to_s ], drop(font).captured.map(&:source), "a copy takes nothing away, so it may bring it"
  end

  test "keeps a file that got a resource fork after its copy was checked" do
    spy = DurableSpy.new
    # With its day put back, since writing a fork moves it.
    spy.before_commit = -> { @file.mtime.then { |day| with_fork(@file, "posto depois") && File.utime(day, day, @file) } }

    result = with_durable(spy) { drop(@file, move: true) }

    assert_equal [ [ @file.to_s ], [], "versão 1", "posto depois" ], [ result.left_behind, result.parked, @file.read, fork_of(@file) ]
  end

  # On any system: what it cannot tell, it does not take.
  test "keeps a file when the system does not say whether it holds more" do
    just_before(Original::Drop, :forked?) { |*| raise Errno::EIO }
    result = drop(@file, move: true)
    assert_equal [ [], [ @file.to_s ] ], [ result.captured, result.failed ]

    just_before(Original::Drop, :forked?) { |*| just_before(Original::Drop, :forked?) { |*| raise Errno::EIO } }
    assert_equal [ @file.to_s ], drop(@file, move: true).left_behind
    assert_equal [ "versão 1", [ @file ] ], [ @file.read, @folder.children ]

    assert_equal false, Original::Drop.forked?(@file), "no fork, or a system with none"
    just_before(File, :size) { |*| raise Errno::EIO }
    assert_raises(Errno::EIO) { Original::Drop.forked?(@file) }
  end

  # Nearly every downloaded file has these, and they are the system's, or say so in the dialog.
  test "moves a file with a download's mark, tags and a comment" do
    skip "macOS's attributes" unless RUBY_PLATFORM.include?("darwin")
    %w[ com.apple.quarantine com.apple.metadata:_kMDItemUserTags com.apple.metadata:kMDItemFinderComment ].each do |name|
      assert system("/usr/bin/xattr", "-w", name, "0081;5f;Safari;", @file.to_s)
    end

    assert_equal [ @file.to_s ], drop(@file, move: true).captured.map(&:source)
    assert_not @file.exist?
  end

  test "keeps a line written to a file while the rest of its folder was still being copied" do
    log = drop_file(@folder.join("a-log.txt"), "linha 1\n")
    20.times { drop_file(@folder.join("b-#{it}.txt")) }
    dropping = acting_as(:owner) { Original::Drop.new(paths: [ @folder.to_s ], move: true).tap(&:stage) }
    log.open("a") { it << "linha 2\n" }

    acting_as(:owner) { dropping.record }

    assert_equal "linha 1\nlinha 2\n", log.read
    assert_equal [ log.to_s ], dropping.left_behind
    assert_equal 22, dropping.captured.size
  end

  test "does not bring a file that changed between the look and the copy" do
    dropping = acting_as(:owner) { Original::Drop.new(paths: [ @file.to_s ], move: true) }
    at = @file.stat.mtime
    @file.write("versão 2")
    File.utime(at, at, @file)

    acting_as(:owner) { dropping.record }

    assert_equal [ [], [ @file.to_s ] ], [ dropping.captured, dropping.failed ]
    assert_equal "versão 2", @file.read
  end

  test "does not bring a file that changed while it was copied" do
    big = drop_file(@folder.join("grande.txt"), "x" * 3.megabytes)
    dropping = acting_as(:owner) { Original::Drop.new(paths: [ big.to_s ], move: true) }
    # The copy looks at the file by its name, then at the one it has opened, and only then does it change.
    just_after(Original::Drop::Entry, :identity) { |*| just_after(Original::Drop::Entry, :identity) { |*| big.write("y" * 3.megabytes) } }

    acting_as(:owner) { dropping.record }

    assert_equal [ [], [ big.to_s ] ], [ dropping.captured, dropping.failed ]
    assert big.exist?
  end

  test "never follows a link swapped in for the file before the copy" do
    target = drop_file(@folder.join("segredo.txt"), "não é para trazer")
    dropping = acting_as(:owner) { Original::Drop.new(paths: [ @file.to_s ]) }
    @file.delete
    File.symlink(target, @file)

    acting_as(:owner) { dropping.record }

    assert_equal [ [], [ @file.to_s ] ], [ dropping.captured, dropping.failed ]
  end

  test "takes nothing away when the copy it has just stored no longer has the bytes" do
    spy = DurableSpy.new
    spy.before_commit = -> { stored(Original.find_by!(origin: "movido")).write("1 oãsrev") }

    result = with_durable(spy) { drop(@file, move: true) }

    assert_equal [ [ @file.to_s ], "versão 1" ], [ result.left_behind, @file.read ]
  end

  # On a full disk the search index can fail once the row is committed (#109).
  test "lets the file go when something else fails after the commit" do
    just_before(ActiveSearch::IndexingCallbacks, :after_commit) { |*| raise Errno::ENOSPC }

    result = drop(@file, move: true)

    assert_equal [ [], [] ], [ result.left_behind, @folder.children ]
    assert_equal [ Errno::ENOSPC ], take_after_commit_errors.map(&:class)
  end

  test "keeps the file and holds no lock when the server is stopped after the commit and the departure never runs" do
    just_before(ActiveSearch::IndexingCallbacks, :after_commit) { |*| raise Interrupt }

    assert_raises(Interrupt) { drop(@file, move: true) }

    assert_equal "versão 1", @file.read
    assert_empty Original::Shelf.workroom.join(Original::MoveLock::FOLDER).glob("*")
    acting_as(:owner) { Event.undo_together([ Original.find_by!(origin: "movido").events.sole ]) }
    assert_equal "versão 1", @file.read
  end

  test "keeps the file when Brain's copy is no longer there" do
    spy = DurableSpy.new
    spy.before_commit = -> { File.delete(ActiveStorage::Blob.service.path_for(Original.find_by!(origin: "movido").file.key)) }

    result = with_durable(spy) { drop(@file, move: true) }

    assert_equal [ @file.to_s ], result.left_behind
    assert @file.exist?
  end

  # --- a delete or a name refused -------------------------------------------------------------------------------------

  test "gives the file its name back when the system refuses the delete, and says it stayed" do
    just_before(File, :delete) { raise Errno::EPERM }

    result = drop(@file, move: true)

    assert_equal [ [ @file.to_s ], [] ], [ result.left_behind, result.parked ]
    assert_equal [ "nota.md" ], @folder.children.map { it.basename.to_s }
    assert_equal "versão 1", @file.read
  end

  test "never puts the file back over another that took its name, and names where it is" do
    just_before(File, :delete) { @file.write("outra nota") && raise(Errno::EPERM) }

    result = drop(@file, move: true)
    parked = result.parked.sole

    assert_equal @file.to_s, parked["path"]
    assert_match(/\Asaindo-para-o-brain-\h{16}\z/, parked["name"])
    assert_equal [ "outra nota", "versão 1" ], [ @file.read, @folder.join(parked["name"]).read ]
    assert_empty result.left_behind
  end

  test "never lists a file that stayed, or that waits under another name, as one that left for good" do
    parked, changed, left = %w[ a.md b.md c.md ].map { drop_file(@folder.join(it), "nota #{it}") }

    result = on_a_stick do
      with_durable(DurableSpy.new) do |spy|
        spy.before_commit = -> { changed.write("mudou") }
        just_before(File, :delete) { parked.write("outra nota") && raise(Errno::EPERM) }
        drop(parked, changed, left, move: true)
      end
    end

    assert_equal [ [ parked.to_s ], [ changed.to_s ], [ left.to_s ] ], [ result.parked.pluck("path"), result.left_behind, result.one_way ]
    assert result.parked.sole["by_hand"], "and he gives that one its name back, since Brain has no way to there"
  end

  test "keeps a file of a folder that no longer takes writes" do
    dropping = acting_as(:owner) { Original::Drop.new(paths: [ @file.to_s ], move: true).tap(&:stage) }
    @folder.chmod(0o500)
    skip "root writes anywhere" if @folder.writable?

    acting_as(:owner) { dropping.record }

    assert_equal [ @file.to_s ], dropping.left_behind
    assert @file.exist?
  end

  test "takes one name of a file that has two, and leaves the other" do
    other = @folder.join("outro nome.md")
    File.link(@file, other)

    result = drop(@file, other, move: true)

    assert_equal 1, result.captured.size
    assert_equal 1, result.duplicates.size, "the same bytes are one original, and the second name stays"
    assert_equal "versão 1", Pathname(result.duplicates.sole["path"]).read
  end

  test "keeps the copy of a file only its owner could read as closed as it was" do
    { 0o600 => 0o600, 0o644 => 0o644, 0o755 => 0o644, 0o640 => 0o640, 0o400 => 0o600 }.each do |mode, stored|
      result = drop(drop_file(@folder.join("arquivo-#{mode}.txt"), mode:))
      original = result.captured.sole.original
      assert_equal stored, stored_mode(original), format("%o", mode)

      original.update!(kind: "meetings")
      assert_equal stored, stored_mode(original.reload), "and keeps it so when it is filed under another kind"
    end
  end

  private
    def with_fork(file, bytes)
      skip "macOS's resource fork" unless RUBY_PLATFORM.include?("darwin")
      file.tap { File.binwrite("#{it}/..namedfork/rsrc", bytes) }
    end

    def fork_of(file)
      File.binread("#{file}/..namedfork/rsrc").force_encoding(Encoding::UTF_8)
    end

    def stored_mode(original)
      File.stat(ActiveStorage::Blob.service.path_for(original.file.key)).mode & 0o777
    end

    # The place holds exactly what the change left there, and nothing of Brain's is beside it.
    def assert_stays(result, change)
      assert_equal [ @file.to_s ], result.left_behind, change
      assert_empty result.parked
      assert_empty @folder.glob("saindo-*")

      case change
      when /link/ then assert_equal [ "#{@file}.era", "versão 1" ], [ File.readlink(@file), @file.read ]
      when /folder/ then assert_equal "dentro", @file.join("dentro.md").read
      when /appended/ then assert_equal "versão 1 e mais", @file.read
      else assert_match(/\Aversão 2/, @file.read)
      end
      assert_equal 1, result.captured.size, "the copy Brain checked stays in Brain"
    end
end
