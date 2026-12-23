require "test_helper"

# The copies in the owner's folder (Backup::Shelf), and the only ones Brain may take away.
class Backup::ShelfTest < ActiveSupport::TestCase
  include BackupWorkspace

  setup do
    source
    add_file("um")
    @copies = 6.times.map { |weeks| make_copy(at: (6 - weeks).weeks.ago) }
  end

  test "keeps the newest and takes the older ones away" do
    assert_equal Backup::Shelf::Pruned.new(removed: 2, kept: 0, stuck: []), shelf.prune(keep: 4, latest: @copies.last)
    assert_equal @copies.last(4).map(&:name).reverse, shelf.copies.map(&:name)
    assert_equal 4, folder.path.children.size
  end

  # The owner's rule for a disk that loses his originals (review of PR #106): the last copy that still has them stays.
  test "never takes the newest whole copy while the newer ones miss originals, week after week, and lets it go once there is another" do
    whole = @copies.last
    stored_path("um").rename(aside = @workspace.join("um-perdido"))

    10.times do |week|
      latest = make_copy(at: week.minutes.from_now)
      shelf.prune(keep: 4, latest:)
      assert_equal 1, latest.incomplete
      assert_includes shelf.copies.map(&:name), whole.name, "week #{week}"
      assert_operator shelf.copies.size, :<=, 5
    end
    assert_equal %w[ um ], whole.path.join("arquivos").find.select(&:file?).map { it.basename.to_s }

    aside.rename(stored_path("um"))
    back = make_copy(at: 20.minutes.from_now)
    shelf.prune(keep: 4, latest: back)
    assert_equal 0, back.incomplete
    assert_not_includes shelf.copies.map(&:name), whole.name, "there is another whole one"

    stored_path("um").delete
    6.times { |week| shelf.prune(keep: 4, latest: make_copy(at: (30 + week).minutes.from_now)) }
    assert_includes shelf.copies.map(&:name), back.name, "and it is the one that stays now"
  end

  test "never takes the one just made, even when the clock went back" do
    back = make_copy(at: 2.years.ago)
    shelf.prune(keep: 4, latest: back)

    assert_includes shelf.copies.map(&:name), back.name
    assert_equal 4, shelf.copies.size
  end

  test "never touches what is not its own finished copy" do
    outside = @workspace.join("fora").tap(&:mkpath)
    outside.join("meu.txt").write("meu")
    owners = folder.path.join("brain-backup-2020-01-01-000000").tap(&:mkpath)
    owners.join("fotos.txt").write("minhas")
    folder.path.join("brain-backup-2020-01-02-000000").make_symlink(outside)
    folder.path.join("brain-backup-2020-01-03-000000").make_symlink(@copies.last.path)
    folder.path.join("brain-backup-antigo").mkpath
    folder.path.join("Documentos").mkpath
    folder.path.join("brain-backup-2020-01-04-000000").write("um arquivo")
    foreign = another_brains(@copies.second)
    touched = @copies.first.tap { it.path.join("bilhete.txt").write("do dono") }
    kept = folder.path.children.map(&:to_s)

    result = shelf.prune(keep: 4, latest: @copies.last)

    assert_equal Backup::Shelf::Pruned.new(removed: 0, kept: 1, stuck: []), result
    assert_equal kept.sort, folder.path.children.map(&:to_s).sort
    assert_equal "meu", outside.join("meu.txt").read
    assert_path_exists foreign.path
    assert_path_exists touched.path
  end

  test "a copy leaves by a rename first, so one half deleted never looks whole" do
    renamed = []
    original = Brain::Updater::Durable.instance_method(:rename)
    Brain::Updater::Durable.define_method(:rename) { |from, to| renamed << File.basename(to); original.bind_call(self, from, to) }
    shelf.prune(keep: 4, latest: @copies.last)

    assert_equal 2, renamed.size
    assert(renamed.all? { it.start_with?(".brain-backup-saindo-") })
  ensure
    Brain::Updater::Durable.define_method(:rename, original)
  end

  test "sweeps only this Brain's own leftovers, and none of a copy under way" do
    mark = Backup.mark.first(8)
    mine = folder.path.join(".brain-backup-parcial-#{mark}-aa11").tap(&:mkpath)
    busy = folder.path.join(".brain-backup-parcial-#{mark}-bb22").tap(&:mkpath)
    leaving = folder.path.join(".brain-backup-saindo-#{mark}-cc33").tap(&:mkpath)
    others = folder.path.join(".brain-backup-parcial-00000000-dd44").tap(&:mkpath)
    link = folder.path.join(".brain-backup-parcial-#{mark}-ee55").tap { it.make_symlink(@copies.last.path) }

    shelf.sweep(busy: [ "bb22" ])

    assert_not_predicate mine, :exist?
    assert_not_predicate leaving, :exist?
    [ busy, others, link ].each { assert_predicate it, :exist? }
    assert_equal 6, shelf.copies.size
    @copies.last.verify
  end

  test "keeps a copy he changed or left a note in, at any moment before it goes" do
    file = @copies[0].path.join("arquivos").find.find(&:file?)
    file.binwrite("X" * file.size)
    @copies[1].path.join("._bilhete").write("do dono")
    kept = shelf.prune(keep: 4, latest: @copies.last)

    assert_equal [ 0, 2 ], [ kept.removed, kept.kept ]
    assert_equal @copies.map(&:name).sort, shelf.copies.map(&:name).sort
    @copies.last(4).each(&:verify)
  end

  test "keeps a copy whose note came between the look and the deletion, under its own name" do
    note = ->(leaving) { File.write(File.join(leaving, "bilhete.txt"), "do dono") if File.basename(leaving).start_with?(".brain-backup-saindo") }
    original = Brain::Updater::Durable.instance_method(:rename)
    Brain::Updater::Durable.define_method(:rename) { |from, to| original.bind_call(self, from, to); note.(to) }
    result = shelf.prune(keep: 5, latest: @copies.last)
    Brain::Updater::Durable.define_method(:rename, original)

    assert_equal [ 0, 1 ], [ result.removed, result.kept ]
    assert_equal "do dono", @copies.first.path.join("bilhete.txt").read
    assert_empty shelf.leftovers
  ensure
    Brain::Updater::Durable.define_method(:rename, original)
  end

  test "finishes what a kill left on its way out: a whole one with a note goes back, a half one goes, and never the note" do
    whole, half = @copies.first(2).map { |copy| copy.path.rename(place = leaving); place }
    whole.join("bilhete.txt").write("do dono")
    half.join("brain.sqlite3").delete
    half.join("lembrete.txt").write("do dono")

    shelf.sweep

    assert_equal @copies.first.name, shelf.copies.last.name
    assert_equal "do dono", shelf.copies.last.path.join("bilhete.txt").read
    assert_equal %w[ lembrete.txt manifest.json ], half.children(false).map(&:to_s).sort
    assert_equal [ half.basename.to_s ], shelf.leftovers
    half.join("lembrete.txt").delete
    shelf.sweep
    assert_empty shelf.leftovers
  end

  test "names a copy the disk did not let go whole, tries it again, and piles nothing up" do
    disk = Backup::Eraser::Disk
    unlink = disk.method(:unlink)
    disk.define_singleton_method(:unlink) { |path| path.end_with?("um") ? raise(Errno::EIO) : unlink.call(path) }
    result = shelf.prune(keep: 5, latest: @copies.last)

    assert_equal [ 0, 0, [ @copies.first.name ] ], result.deconstruct_keys(nil).values_at(:removed, :kept, :stuck)
    3.times { shelf.sweep }
    assert_equal 1, shelf.leftovers.size
    disk.define_singleton_method(:unlink, unlink)
    shelf.sweep
    assert_empty shelf.leftovers
  ensure
    disk.define_singleton_method(:unlink, unlink)
  end

  test "counts one dated in the future for nothing, and lets it go first" do
    ahead = make_copy(at: 2.years.from_now)
    assert_equal @copies.last.name, shelf.newest.name

    shelf.prune(keep: 4, latest: @copies.last)
    assert_equal @copies.last(4).map(&:name), shelf.copies.map(&:name).reverse
    assert_not_predicate ahead.path, :exist?
  end

  test "has no newest copy while all of them are dated in the future" do
    @copies.each { FileUtils.rm_rf(it.path) }
    make_copy(at: 2.years.from_now)

    assert_nil shelf.newest
  end

  test "leaves alone a copy whose list a cloud took away, which it cannot tell for its own" do
    manifest = @copies.first.path.join("manifest.json")
    away = Backup::Copy.new(@copies.first.path)
    away.define_singleton_method(:in_the_cloud?) { |_| true }
    Rails.cache.clear
    here = shelf
    here.instance_variable_set(:@copies, @copies.drop(1).reverse + [ away ])

    assert_equal "cloud", away.state
    assert_equal 1, here.prune(keep: 4, latest: @copies.last).removed
    assert_path_exists manifest
  end

  test "is empty for a folder that is not there" do
    gone = Backup::Shelf.new(Backup::Folder.new(@workspace.join("nada")))

    assert_empty gone.copies
    assert_nil gone.newest
    assert_nothing_raised { gone.sweep }
  end

  test "finds a copy by its name alone" do
    assert_equal @copies.first.path, shelf.find(@copies.first.name).path
    [ "", "../copias/#{@copies.first.name}", @copies.first.path.to_s, "vivo" ].each { assert_nil shelf.find(it), it }
  end

  private
    def leaving = folder.path.join(".brain-backup-saindo-#{Backup.mark.first(8)}-#{SecureRandom.hex(8)}")

    def another_brains(copy)
      list = JSON.parse(copy.path.join("manifest.json").read)
      copy.path.join("manifest.json").write(JSON.pretty_generate(list.merge("mark" => "f" * 32)))
      copy
    end
end
