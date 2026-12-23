require "test_helper"

# The inbox drop (E-16, P3-12, P3-12c): the owner's files and folders on this machine, copied or moved; a symlink is skipped
# and named, never followed; a hidden file is left out of a folder walk; bytes Brain already has are the duplicate dialog's,
# never stored again and never taken; and a move takes the file away only after its copy verifies, with Desfazer bringing
# it back. The drop is the owner's act at the model too: an agent asks, an unattended run never.
class Original::DroppableTest < ActiveSupport::TestCase
  include TaskTestHelper, DropFixtures

  TEXT = "# Ata da reforma da padaria"

  # A synthetic drop's tree: a file at the root, a nested folder, two links, a hidden file, and the bytes of a file
  # planted before the drop (a duplicate).
  def plant
    @root = drop_folder
    Dir.mkdir(@root.join("anotações"))
    File.write(@root.join("contrato.pdf"), "Contrato da reforma")
    File.write(@root.join("anotações/nota.md"), "# Nota da obra")
    File.write(@root.join(".oculto"), "o sistema escreve")
    File.symlink(@root.join("contrato.pdf"), @root.join("atalho"))
    File.symlink(@root, @root.join("pasta-ligada"))
  end

  test "copies a folder recursively and leaves every file where it is" do
    plant

    result = acting_as(:owner) { Original.drop(paths: [ @root.to_s ]) }

    assert_equal [ @root.join("anotações/nota.md").to_s, @root.join("contrato.pdf").to_s ].sort,
      result.captured.map(&:source).sort
    assert_equal %w[ copiado ], result.captured.map { it.original.origin }.uniq
    assert_empty result.duplicates
    assert_empty result.missing
    assert_empty result.failed
    assert result.ok?, result.inspect

    captured = result.captured.map(&:original)
    assert_equal %w[ documents documents ].sort, captured.map(&:kind).sort
    assert captured.all?(&:inbox?)
    assert File.exist?(@root.join("contrato.pdf").to_s), "a copy leaves the original where it was"
    assert File.exist?(@root.join("anotações/nota.md").to_s)
    assert_not result.captured.any? { it.original.file.filename.to_s == ".oculto" }, "a hidden file is left out of a walk"

    event = result.captured.first.original.events.where(action: "original_captured").sole
    assert_equal "copiado", event.particulars["origin"]
    assert_no_match @root.to_s, event.particulars.to_json, "the history does not keep the place it was copied from"
  end

  test "skips the links and names them, never following one" do
    plant

    result = acting_as(:owner) { Original.drop(paths: [ @root.to_s ]) }

    assert_equal [ @root.join("atalho").to_s, @root.join("pasta-ligada").to_s ], result.skipped.sort
    assert_equal 2, result.captured.size, "the links' targets are not taken through the link"
    assert_not result.captured.any? { it.source.end_with?("contrato.pdf") && it.original.file.filename.to_s != "contrato.pdf" }

    # A link named by itself, as a path of its own, is skipped and named the same way.
    own = acting_as(:owner) { Original.drop(paths: [ @root.join("atalho").to_s ]) }

    assert_empty own.captured
    assert_equal [ @root.join("atalho").to_s ], own.skipped
  end

  test "dates a captured file by its own day, not the drop's" do
    @root = drop_folder
    file = @root.join("ata antiga.txt")
    File.write(file, "de outubro")
    File.utime(Time.utc(2026, 10, 20, 9), Time.utc(2026, 10, 20, 9), file)

    result = acting_as(:owner) { Original.drop(paths: [ file.to_s ]) }

    assert_equal Time.utc(2026, 10, 20, 9).to_i, result.captured.sole.original.captured_at.to_i
  end

  test "names the paths that are not there and takes nothing of theirs" do
    @root = drop_folder
    absent = @root.join("ausente.pdf")

    result = acting_as(:owner) { Original.drop(paths: [ absent.to_s ]) }

    assert_empty result.captured
    assert_equal [ absent.to_s ], result.missing
    assert_not result.ok?
  end

  test "answers a file whose bytes Brain already has as a duplicate, storing nothing and touching nothing" do
    @root = drop_folder
    original = acting_as(:owner) do
      Original.capture(io: StringIO.new("Contrato da reforma"), filename: "contrato-da-obra.pdf")
    end
    file = @root.join("contrato.pdf")
    File.write(file, "Contrato da reforma")

    result = acting_as(:owner) { Original.drop(paths: [ file.to_s ]) }

    assert_empty result.captured
    assert_equal [ { "path" => file.to_s, "code" => original.code, "title" => "contrato-da-obra.pdf" } ], result.duplicates
    assert File.exist?(file.to_s), "a duplicate stays where it is"
    assert_equal 1, original.events.where(action: "original_captured").count, "nothing is stored again"
  end

  test "a file whose copy does not verify is named, with nothing stored of it, and the others come" do
    folder = drop_folder
    bad, good = drop_file(folder.join("a.pdf")), drop_file(folder.join("b.pdf"))
    before = stored_files
    spy = DurableSpy.new
    spy.define_singleton_method(:file) { |path| log.empty? ? super(path).tap { File.write(path, "o disco gravou outra coisa") } : super(path) }

    result = with_durable(spy) { drop(folder) }

    assert_equal [ [ bad.to_s ], [ good.to_s ] ], [ result.failed, result.captured.map(&:source) ]
    assert_equal [ stored(result.captured.sole.original).to_s ], stored_files - before
  end

  test "a file that changes while it is copied is named, never stored" do
    file = drop_file(drop_folder.join("nota.md"))
    dropping = acting_as(:owner) { Original::Drop.new(paths: [ file.to_s ]) }
    changed = false
    # The copy looks at the file by its name, then at the one it has opened, and only then does it change.
    just_after(Original::Drop::Entry, :identity) { |*| just_after(Original::Drop::Entry, :identity) { |*| changed = file.write("outra versão") } }

    acting_as(:owner) { dropping.record }

    assert changed
    assert_equal [ [ file.to_s ], [] ], [ dropping.failed, dropping.captured ]
  end

  test "copies the files with no transaction of its own open, flushes each and its folders before the commit, and leaves no draft" do
    file = drop_file(drop_folder.join("nota.md"))
    open = nil
    just_before(Original::Drop::Copy, :new) { |*| open = ApplicationRecord.connection.open_transactions }
    spy = DurableSpy.new
    before = stored_files

    drop = with_durable(spy) { drop(file) }

    assert_equal 1, open, "the test's own transaction and nothing else"
    assert_equal [ :file, *[ :dir ] * 4 ], spy.log.map(&:first)
    assert_equal [ stored(drop.captured.sole.original).to_s ], stored_files - before
  end

  test "stops reading a file that grows past what the plan saw, and names it" do
    file = drop_file(drop_folder.join("registro.log"))
    entry = acting_as(:owner) { Original::Drop.new(paths: [ file.to_s ]) }.plan.files.sole
    just_after(Original::Drop::Entry, :identity) { |*| just_after(Original::Drop::Entry, :identity) { |*| file.write("mais uma linha", mode: "a") } }

    error = assert_raises(Original::Drop::Copy::Changed) { Original::Drop::Copy.new(entry, file.dirname) }

    assert_equal "it grew while it was copied", error.message
    assert_equal [ file ], file.dirname.children
  end

  test "names a file Brain's disk had no room for as that, and the others come" do
    folder = drop_folder
    big, small = drop_file(folder.join("a.pdf")), drop_file(folder.join("b.pdf"))
    just_before(Original::Drop::Copy, :new) { |*| raise Errno::ENOSPC }

    result = drop(folder)

    assert_equal [ [ big.to_s ], [], [ small.to_s ] ], [ result.no_room, result.failed, result.captured.map(&:source) ]
    assert_not result.ok?
  end

  test "keeps the copies under way in a folder only Brain's user can open" do
    mode = nil
    just_before(Original::Drop::Copy, :new) { |_, staging| mode = staging.stat.mode & 0o777 }

    drop(drop_file(drop_folder.join("nota.md")))

    assert_equal 0o700, mode
  end

  test "says that an original it has was discarded, with the event that did it, and its undo brings it back" do
    file = drop_file(drop_folder.join("nota.md"))
    original = drop(file).captured.sole.original
    acting_as(:owner) { original.discard(reason: "ruído") }

    result = drop(file)

    assert_equal [ [], [], [ original.code ] ], [ result.captured, result.duplicates, result.discarded.pluck("code") ]
    acting_as(:owner) { Event.undo_together([ Event.find(result.discarded.sole["event"]) ]) }
    assert original.reload.inbox?
    assert_equal [ original.code ], drop(file).duplicates.pluck("code")
  end

  test "says both of a discarded original whose file was missing" do
    file = drop_file(drop_folder.join("nota.md"))
    original = drop(file).captured.sole.original
    acting_as(:owner) { original.discard(reason: "ruído") }
    stored(original).delete

    result = drop(file)

    assert_equal [ [ original.code ] ] * 2, [ result.restored, result.discarded ].map { it.pluck("code") }
  end

  test "a disk that refuses the drop halfway leaves none of it, in words" do
    folder = drop_folder
    2.times { drop_file(folder.join("#{it}.md")) }
    before = stored_files
    just_before(File, :rename) { |*| just_before(File, :rename) { |*| raise Errno::ENOSPC } }

    error = assert_no_difference([ -> { Original.count }, -> { Event.count } ]) { assert_raises(Brain::Error::Validation) { drop(folder) } }

    assert_match(/o disco recusou a gravação; nada foi trazido, e nenhum arquivo saiu do lugar\z/, error.message)
    assert_equal before, stored_files
  end

  test "keeps a file only the owner could read readable by him alone, wherever its kind takes it" do
    original = drop(drop_file(drop_folder.join("nota.md"), mode: 0o600)).captured.sole.original
    open = drop(drop_file(drop_folder.join("aberta.md"), mode: 0o755)).captured.sole.original

    assert_equal [ 0o600, 0o644 ], [ original, open ].map { stored(it).stat.mode & 0o777 }
    acting_as(:owner) { original.reclassify(kind: "notes") }
    assert_equal 0o600, stored(original.reload).stat.mode & 0o777
  end

  [ false, true ].each do |move|
    test "stores the file of a known original again on a #{move ? "move" : "copy"}, says so, and leaves the source" do
      file = drop_file(drop_folder.join("ata.md"), TEXT)
      original = known(TEXT).tap { stored(it).delete }

      result = drop(file, move:)

      assert_equal [ [], [], [ original.code ] ], [ result.captured, result.duplicates, result.restored.pluck("code") ]
      assert_equal [ TEXT, TEXT ], [ stored(original).read, file.read ]
      assert_equal [ original.code ], drop(file, move:).duplicates.pluck("code"), "now it is true that Brain has it"
      assert file.exist?, "and a duplicate stays too"
    end

    test "names a known original whose file was changed, on a #{move ? "move" : "copy"}, and touches neither" do
      file = drop_file(drop_folder.join("ata.md"), TEXT)
      original = known(TEXT)
      stored(original).write("# Ata mudada")

      result = drop(file, move:)

      assert_equal [ [], [], [], [ original.code ] ], [ result.captured, result.duplicates, result.restored, result.changed.pluck("code") ]
      assert_equal [ "# Ata mudada", TEXT ], [ stored(original).read, file.read ]
    end
  end

  test "sweeps the copies a drop that was cut left, a day on, and no other" do
    workroom = Original::Shelf.workroom
    old, fresh, report = %w[ antiga nova relatorios ].map { workroom.join(it).tap(&:mkpath) }
    [ old, report ].each { File.utime(2.days.ago.to_time, 2.days.ago.to_time, it) }

    drop(drop_file(drop_folder.join("nota.md")))

    assert_equal [ false, true, true ], [ old, fresh, report ].map(&:exist?)
  ensure
    FileUtils.rm_rf([ old, fresh, report ])
  end

  test "moves a file only after the copy verifies, and Desfazer takes it back" do
    file = drop_file(drop_folder.join("para-mover/nota.md"), "# Nota da obra")

    result = acting_as(:owner) { Original.drop(paths: [ file.dirname.to_s ], move: true) }
    taken = result.captured.sole

    assert_equal "movido", taken.original.origin
    assert_not file.exist?, "the verified source is taken away"
    assert file.dirname.directory?, "the folder itself stays"
    assert_equal file.to_s, taken.source
    event = taken.original.events.where(action: "original_captured").sole
    assert_equal file.to_s, event.particulars["moved_from"]

    acting_as(:owner) { Event.undo_together([ event ]) }

    assert_nil taken.original.key, "a drop is no snapshot: it has no key of one"
    assert_equal "# Nota da obra", File.read(file), "the undo moves the file back"
    assert_equal "descartado", taken.original.reload.status
    undo_event = taken.original.events.where(action: "original_discarded").sole
    assert_equal file.to_s, undo_event.particulars["moved_back"]
  end

  test "a move whose copy does not verify leaves the file where it was, and stores nothing" do
    file = drop_file(drop_folder.join("contrato.pdf"), "Contrato da reforma")
    spy = DurableSpy.new
    spy.before_file = ->(path) { File.write(path, "o disco gravou outra coisa") if path.include?("/.entrada/") }

    before = stored_files
    result = with_durable(spy) { drop(file, move: true) }

    assert_empty result.captured
    assert_equal [ file.to_s ], result.failed
    assert file.exist?, "an unverified copy never takes the source away"
    assert_empty Original.where(origin: "movido"), "a copy that does not verify stores no row"
    assert_equal before, stored_files, "and leaves no file"
  end

  test "refuses more files than one undoable change takes back" do
    @root = drop_folder
    (Original::Drop::Plan::MAX_FILES + 1).times { |n| File.write(@root.join("arquivo-#{n}.txt"), "x #{n}") }

    stored = Original.count
    error = assert_raises(Brain::Error::Validation) do
      acting_as(:owner) { Original.drop(paths: [ @root.to_s ]) }
    end

    assert_match "são mais de 50 arquivos de uma vez; traga em partes de até 50", error.message
    assert_equal "paths", error.details[:field]
    assert_equal stored, Original.count, "nothing was stored"
  end

  test "refuses a drop with no paths in Brain's words" do
    error = assert_raises(Brain::Error::Validation) { acting_as(:owner) { Original.drop(paths: [ "" ]) } }

    assert_equal "original_captured: diga o que trazer: o caminho de um arquivo ou de uma pasta", error.message
  end

  test "keeps names every system accepts, the line separators included" do
    @root = drop_folder
    [ "contrato\u2028reforma.pdf", "ata\u2029da\u0085obra.pdf" ].each_with_index do |name, n|
      File.write(@root.join(name), "o arquivo #{n}")
    end

    result = acting_as(:owner) { Original.drop(paths: [ @root.to_s ]) }

    assert_equal 2, result.captured.size
    assert result.ok?
    assert result.captured.all? { it.original.file.attached? && !it.original.file_missing? }
  end

  test "the drop answers to the owner, in person or relayed, never to an agent or an unattended run" do
    @root = drop_folder
    file = @root.join("ata.md")
    File.write(file, "Ata da obra")

    result = acting_as(:owner) { Original.drop(paths: [ file.to_s ]) }
    assert_equal "copiado", result.captured.sole.original.origin, "the owner, in person"

    acting_as(:relay) do
      assert_equal 1, Original.drop(paths: [ file.to_s ]).duplicates.size, "an agent relaying his words"
    end

    error = assert_raises(Brain::Error::GateRequired) { acting_as(:agent) { Original.drop(paths: [ file.to_s ]) } }
    assert_match "é do dono", error.message

    error = assert_raises(Brain::Error::ForbiddenPresence) do
      acting_as(:unattended) { Original.drop(paths: [ file.to_s ]) }
    end
    assert_match "original_captured", error.message
  end

  private
    def known(text)
      acting_as(:owner) { Original.capture(io: StringIO.new(text), filename: "ata.md") }
    end
end
