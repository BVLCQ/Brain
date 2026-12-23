require "test_helper"

# The undo of a move (P3-12c, ADR-0003): the file back in its place with its bytes, its permissions and its day, never
# over anything, never through a link, and only by the owner's word; one that cannot go back is named with where its copy
# is.
class Original::ReturnTest < ActiveSupport::TestCase
  include DropFixtures

  DAY = Time.at(1_593_608_400, 123_456_789, :nsec)

  setup do
    @folder = drop_folder.join("contratos").tap(&:mkpath)
    @file = @folder.join("nota.md")
  end

  { 0o600 => "a file only he reads", 0o755 => "a script", 0o444 => "a file closed to writes" }.each do |mode, what|
    test "gives back #{what} with its permissions and its day" do
      event = move("# Nota", mode:)

      undone = undo(event)

      assert_equal [ "# Nota", mode, DAY ], [ @file.read, @file.stat.mode & 0o777, @file.mtime ]
      assert_equal @file.to_s, undone.particulars["moved_back"]
      assert_equal "descartado", event.eventable.reload.status
      assert_empty Original.not_returned([ undone ])
      assert_only_file
    end
  end

  test "flushes the file before it takes its name, and its folder after" do
    event = move("# Nota")
    log = []
    just_before(File, :link) { |_, to| log << [ :link, to.to_s ] }

    with_durable(DurableSpy.new(log)) { undo(event) }

    assert_equal [ :file, :link, :dir ], log.map(&:first)
    assert_match(/voltando-do-brain-\h{16}\z/, log.first.last)
    assert_equal [ @file.to_s, @folder.to_s ], log.last(2).map(&:last)
  end

  test "makes the folder again when it is gone" do
    event = move("# Nota")
    @folder.rmdir

    undo(event)

    assert_equal "# Nota", @file.read
  end

  # --- the place is taken ---------------------------------------------------------------------------------------------

  # What is in the place, and what must be there after the undo.
  TAKEN = {
    "a file" => ->(file, _) { file.write("outra coisa") },
    "a read-only file" => ->(file, _) { file.write("outra coisa") && file.chmod(0o400) },
    "an empty file" => ->(file, _) { file.write("") },
    "a folder" => ->(file, _) { file.mkdir },
    "a link to nothing" => ->(file, _) { File.symlink(file.dirname.join("destino.md"), file) },
    "a link to a file" => ->(file, other) { File.symlink(other, file) },
    "a second name of another file" => ->(file, other) { File.link(other, file) }
  }.freeze

  TAKEN.each do |what, plant|
    test "never writes over #{what} in the place, nor through it" do
      other = drop_file(drop_folder.join("de-outro.md"), "de outro")
      event = move("# Nota")
      plant.call(@file, other)
      before = describe(@file)

      assert_refused_return undo(event), "occupied"

      assert_equal before, describe(@file)
      assert_equal "de outro", other.read
      assert_not @folder.join("destino.md").exist?, "nothing is written through a link"
      assert_equal 1, @folder.children.size, "and Brain leaves nothing beside it"
    end

    test "never writes over #{what} that comes to the place after the look" do
      other = drop_file(drop_folder.join("de-outro.md"), "de outro")
      event = move("# Nota")
      before = nil
      just_before(File, :link) { |_, _| before = plant.call(@file, other) && describe(@file) } unless what.start_with?("a second")
      just_before(File, :lutime) { |*| before = plant.call(@file, other) && describe(@file) } if what.start_with?("a second")

      assert_refused_return undo(event), "occupied"

      assert_equal before, describe(@file)
      assert_equal "de outro", other.read
      assert_equal 1, @folder.children.size
    end
  end

  test "has nothing to do when the very file is in its place already, and names nothing" do
    event = move("# Nota")
    @file.write("# Nota")
    before = describe(@file)

    undone = undo(event)

    assert_equal [ @file.to_s, before ], [ undone.particulars["moved_back"], describe(@file) ]
    assert_only_file
  end

  # Closing a descriptor of a live database's file drops SQLite's locks on it (#89), so not even this look opens one.
  test "says the place is taken by a hard link to a live database, without opening it" do
    with_live_database do |database|
      drop_file(@file)
      File.truncate(@file, database.size)
      event = captured_event(drop(@file, move: true))
      File.link(database, @file)

      opened = opened_paths { assert_refused_return undo(event), "occupied" }

      assert_not_includes opened, @file.to_s
      assert_equal database.stat.ino, @file.stat.ino
    end
  end

  # --- the way there --------------------------------------------------------------------------------------------------

  test "never goes back through a link that took its folder's place, or its folder's folder's" do
    elsewhere = drop_folder
    elsewhere.join("contratos").mkpath

    [ @folder, @folder.dirname ].each do |folder|
      @folder.mkpath
      event = move("# Nota de #{folder.basename}")
      File.rename(folder, "#{folder}-antiga")
      File.symlink(elsewhere, folder)

      assert_refused_return undo(event), "elsewhere"
      assert_empty elsewhere.glob("**/*").select(&:file?)
    ensure
      File.delete(folder) if folder.symlink?
      File.rename("#{folder}-antiga", folder)
    end
  end

  test "never goes back through a link that took its folder's place once the draft was written" do
    event = move("# Nota")
    elsewhere = @file.dirname.dirname.join("outro-nome")
    just_before(Event, :transaction) do |*|
      File.rename(@file.dirname, elsewhere)
      File.symlink(elsewhere, @file.dirname)
    end

    acting_as(:owner) { Event.undo_together([ event ]) }

    assert_equal "elsewhere", event.eventable.events.order(:id).last.particulars["move_back_reason"]
    assert_not elsewhere.join(@file.basename).exist?
  end

  test "names a file whose folder takes no writes" do
    event = move("# Nota")
    @folder.chmod(0o500)
    skip "root writes anywhere" if @folder.writable?

    assert_refused_return undo(event), "not_written"
  end

  test "names a file whose disk has no hard links, and leaves nothing beside its place" do
    event = move("# Nota")
    just_before(File, :link) { raise Errno::ENOTSUP }

    assert_refused_return undo(event), "no_links"
    assert_empty @folder.children
  end

  test "never gives back bytes that are not the owner's" do
    event = move("# Nota")
    stored = Pathname(ActiveStorage::Blob.service.path_for(event.eventable.file.key))
    stored.write("# Nada")

    assert_refused_return undo(event), "copy_damaged"
    assert_empty @folder.children

    event = move("# Outra nota")
    File.delete(ActiveStorage::Blob.service.path_for(event.eventable.file.key))
    assert_refused_return undo(event), "copy_missing"
    assert_empty @folder.children
  end

  test "never gives back what the disk wrote wrong" do
    event = move("# Nota")
    just_before(Original::Shelf, :sha256_of) { |io| File.write(io.path, "# Nadx") }

    assert_refused_return undo(event), "copy_damaged"
    assert_empty @folder.children
  end

  # The stick is out, and its folder is still there, on the computer's own disk: a file put in it would be hidden once the
  # stick is back (PR #111's review).
  test "is refused while the file's disk is not the one in its place, with nothing written, and is good once it is back" do
    event = move("# Nota")
    @folder.rmdir

    with_another_disk_in_the_place do
      assert_no_difference -> { Event.count } do
        refusal = assert_raises(Event::Undoable::Refused) { undo(event) }
        assert_equal [ :disk_away, event.code ], [ refusal.key, refusal.record ]
        assert_match "não está no lugar dele", refusal.message
      end
      assert_not @folder.exist?
      assert event.eventable.reload.inbox?
      assert_empty Original::Shelf.workroom.join(Original::MoveLock::FOLDER).glob("*")
    end

    undo(event)
    assert_equal "# Nota", @file.read
  end

  test "is refused when the disk goes away between the draft and the place" do
    event = move("# Nota")
    just_before(Event, :transaction) { |*| disks { DropFixtures::Disks.other = Original::Volume.new(mount: "/", born: 3) } }

    refusal = assert_raises(Event::Undoable::Refused) { undo(event) }

    assert_equal :disk_away, refusal.key
    assert_empty @folder.children
  ensure
    DropFixtures::Disks.other = nil
  end

  # Moves recorded before the event kept the disk.
  test "gives back a file whose event names no disk, comparing none" do
    event = move("# Nota")
    kept = event.particulars
    event.define_singleton_method(:particulars) { kept.merge("moved" => kept["moved"].except("volume", "one_way")) }

    acting_as(:owner) { Event.undo_together([ event ]) }

    assert_equal "# Nota", @file.read
  end

  # --- two at once, and one cut ---------------------------------------------------------------------------------------

  test "takes away the draft of an undo that was cut, and gives the file back" do
    event = move("# Nota inteira")
    draft(event).write("# Not")

    undo(event)

    assert_equal "# Nota inteira", @file.read
    assert_only_file
  end

  # The two presses of one Desfazer (PR #53's third review): the second used to take the first one's finished draft for a
  # leftover, so the first linked whatever had its name by then.
  test "changes nothing while another undo of it has its draft ready, whoever asks, and that one ends" do
    event = move("# Nota inteira")
    just_before(Event, :transaction) do |*|
      ready = describe(draft(event))

      error = assert_raises(Brain::Error::Validation) { undo(event) }
      assert_match "já está sendo devolvido ao lugar por outro desfazer", error.message
      assert_equal "ok", Health::Checks.moves.level, "an undo under way is no leftover"
      assert_nil acting_as(:owner) { Health::Fix[:moves].run(Health::Checks.machine) }

      assert_equal ready, describe(draft(event)), "neither the second press nor Saúde touches it"
    end

    undone = undo(event)

    assert_equal [ "# Nota inteira", DAY ], [ @file.read, @file.mtime ]
    assert_empty Original.not_returned([ undone ])
    assert_only_file
  end

  test "lets the first of two batches end: the second stops at the first file it finds taken, with nothing prepared" do
    3.times { drop_file(@folder.join("#{it}.md")) }
    events = drop(@folder, move: true).captured.map { it.original.events.sole }
    just_before(Event, :transaction) do |*|
      assert_raises(Brain::Error::Validation) { acting_as(:owner) { Event.undo_together(Event.find(events.map(&:id)).reverse) } }
    end

    undone = acting_as(:owner) { Event.undo_together(Event.find(events.map(&:id))) }

    assert_empty Original.not_returned(undone)
    assert_equal %w[ 0.md 1.md 2.md ], @folder.children.map { it.basename.to_s }.sort
  end

  # So two undos of the same events never each hold what the other waits for, whatever order they were given in.
  test "takes a batch's locks from the oldest event on" do
    2.times { drop_file(@folder.join("#{it}.md")) }
    events = drop(@folder, move: true).captured.map { it.original.events.sole }
    locked = []
    note = ->(mark, **) { (locked << mark) && (just_before(Original::MoveLock, :take, &note) if locked.size < 2) }
    just_before(Original::MoveLock, :take, &note)

    acting_as(:owner) { Event.undo_together(events.sort_by(&:id).reverse) }

    assert_equal events.sort_by(&:id).map { it.particulars.dig("moved", "mark") }, locked
  end

  test "puts in place only the very file it wrote" do
    event = move("# Nota")
    just_before(Event, :transaction) do |*|
      draft(event).delete
      draft(event).write("# Not")
    end

    assert_refused_return undo(event), "not_written"

    assert_not @file.exist?
    assert_equal "# Not", draft(event).read, "and what is there is not Brain's to delete"
  end

  test "asks again after an undo that could not be, with nothing left locked" do
    event = move("# Nota")
    just_before(Event, :transaction) { |*| raise ActiveRecord::StatementTimeout, "database is locked" }
    assert_raises(ActiveRecord::StatementTimeout) { undo(event) }
    assert_empty @folder.children

    undo(event)

    assert_equal "# Nota", @file.read
  end

  test "leaves no draft when the undo around it is refused" do
    event = move("# Nota")
    undone = acting_as(:owner) { originals(:slack_forno).discard(reason: "ruído").tap(&:undo) }

    assert_raises(Event::Undoable::Refused) { acting_as(:owner) { Event.undo_together([ Event.find(event.id), undone ]) } }

    assert_equal "inbox", event.eventable.reload.status
    assert_empty @folder.children
  end

  test "takes back a batch, and names the one whose place is taken" do
    files = %w[ a b c ].map { drop_file(@folder.join("#{it}.md")) }
    events = drop(@folder, move: true).captured.map { it.original.events.sole }
    files.second.write("outra coisa")

    undone = acting_as(:owner) { Event.undo_together(events) }

    assert_equal [ "conteúdo de a.md", "outra coisa", "conteúdo de c.md" ], files.map(&:read)
    refused = Original.not_returned(undone).sole
    assert_equal [ files.second.to_s, "occupied", events.second.code ], refused.values_at("path", "why", "code")
  end

  # --- whose word it takes --------------------------------------------------------------------------------------------

  test "asks for the owner's word: an agent alone and an unattended run write nothing on his disk" do
    event = move("# Nota")

    assert_raises(Brain::Error::GateRequired) { undo(event, as: :agent) }
    assert_raises(Brain::Error::ForbiddenPresence) { undo(event, as: :unattended) }
    assert_empty @folder.children
    assert_equal "inbox", event.eventable.reload.status

    undo(event, as: :relay)
    assert_equal "# Nota", @file.read
  end

  # The move's undo writes in the owner's folders, so it asks for his voice whoever's act the event says it was.
  test "asks for the owner's word even for a move that is not on his name" do
    event = Event.find(move("# Nota").id)
    event.define_singleton_method(:by_owner?) { false }

    error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Event.undo_together([ event ], **provenance_of(:agent)) } }

    assert_match "devolver um arquivo movido ao lugar dele", error.message
    assert_empty @folder.children
  end

  private
    def move(text, mode: 0o644)
      drop_file(@file, text, mode:)
      File.utime(DAY, DAY, @file)
      captured_event(drop(@file, move: true)).tap { assert_not @file.exist? }
    end

    def undo(event, as: :owner)
      acting_as(as) { Event.undo_together([ Event.find(event.id) ], **provenance_of(as)) }.sole
    end

    def draft(event)
      @folder.join("voltando-do-brain-#{event.particulars.dig("moved", "mark")}")
    end

    def assert_refused_return(undone, why)
      refused = Original.not_returned([ undone ]).sole
      assert_equal [ @file.to_s, why, undone.code ], refused.values_at("path", "why", "code")
      assert_equal "descartado", undone.eventable.reload.status
      assert I18n.exists?("documents.drop_report.whys.#{why}", :"pt-BR")
    end

    def describe(path)
      stat = File.lstat(path)
      [ stat.ftype, stat.ino, stat.mode, stat.size, (File.readlink(path) if stat.symlink?), (File.read(path) if stat.file?) ]
    end

    def assert_only_file
      assert_equal [ @file.basename.to_s ], @folder.children.map { it.basename.to_s }
    end
end
