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
    assert_equal({ removed: 2, kept: 0 }, shelf.prune(keep: 4, latest: @copies.last))
    assert_equal @copies.last(4).map(&:name).reverse, shelf.copies.map(&:name)
    assert_equal 4, folder.path.children.size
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

    assert_equal({ removed: 0, kept: 1 }, result)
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
    def another_brains(copy)
      list = JSON.parse(copy.path.join("manifest.json").read)
      copy.path.join("manifest.json").write(JSON.pretty_generate(list.merge("mark" => "f" * 32)))
      copy
    end
end
