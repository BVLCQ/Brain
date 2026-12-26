require "test_helper"
require_relative "../../../support/demo_fixtures"

# What may be deleted when a demo closes (P-17): the folder that proves to be a demo's, and nothing else, whatever stands in its
# place. Each case below is a folder that is not one, with a file that must be there after.
class Brain::Demo::FolderTest < ActiveSupport::TestCase
  include DemoFixtures
  include DiskFixtures

  Folder = Brain::Demo::Folder

  # What each case is, and the reason it must be refused for, so no case passes on another's rule.
  OTHERS = {
    "nothing at all" => [ "not a demo's name", ->(_) { "" } ],
    "the disk's root" => [ "not a demo's name", ->(_) { "/" } ],
    "the owner's data" => [ "not a demo's name", ->(_) { @owner } ],
    "a path that is not whole" => [ "not a demo's name", ->(demo) { demo.path.basename } ],
    "a way round through its name" => [ "not a demo's name", ->(demo) { "#{demo.path}/../owner" } ],
    "another name with its mark" => [ "not a demo's name", ->(demo) { @base.join("projeto").tap { File.rename(demo.path, it) } } ],
    "a link with a demo's name" => [ "not a folder", ->(demo) { @base.join("brain-demo-#{"a" * 12}-#{"b" * 16}").tap { it.make_symlink(demo.path) } } ],
    "a file with a demo's name" => [ "not a folder", ->(_) { @base.join("brain-demo-#{"a" * 12}-#{"b" * 16}").tap { it.write("meu") } } ],
    "a folder somebody else made, with no mark" => [ "Errno::ENOENT", ->(_) { impostor } ],
    "one with a mark copied from a demo" => [ "not its mark", ->(demo) { impostor(demo.path.join("mark").read) } ],
    "one with a mark that has its name and another's place" => [ "not its mark", ->(demo) { impostor("brain-demo-#{"a" * 12}-#{"b" * 16} #{demo.path.stat.ino}\n") } ],
    "one whose mark is a link" => [ "not its mark", ->(demo) {
      demo.path.join("mark").tap { |mark| File.rename(mark, @base.join("marca")) && mark.make_symlink(@base.join("marca")) } && demo.path } ],
    "one open to the others" => [ "not this user's alone", ->(demo) { demo.path.tap { it.chmod(0o755) } } ],
    "a demo moved away, with another in its place" => [ "not its mark", ->(demo) {
      demo.path.tap { |path| File.rename(path, @base.join("levada")); FileUtils.cp_r(@base.join("levada"), path); path.chmod(0o700) } } ]
  }.freeze

  OTHERS.each do |what, (why, make)|
    test "deletes nothing of #{what}" do
      demo = left_folder
      @owner.join("meu.txt").write("do dono")
      path = instance_exec(demo, &make)
      before = picture_of(@base)

      assert_equal why, Folder.new(path).problem
      assert_raises(Folder::Unproven) { Folder.new(path).delete }
      assert_equal before, picture_of(@base)
    end
  end

  test "deletes a demo's folder whole, its links as links, and nothing they lead to" do
    demo = left_folder
    outside = @owner.join("projetos").tap(&:mkdir).join("meu.txt").tap { it.write("do dono") }
    demo.data.join("atalho").make_symlink(outside.dirname)
    demo.path.join("atalho.txt").make_symlink(outside)
    File.link(outside, demo.data.join("outro-nome.txt"))
    demo.path.join(".escondido").write("x")
    before = picture_of(@owner)

    demo.delete
    assert_not demo.path.exist?
    assert_equal before, picture_of(@owner)
  end

  test "deletes none that is in use, by its supervisor or by a process of its Brain" do
    Folder::LOCKS.each do |name|
      demo = left_folder
      File.open(demo.path.join(name), File::RDWR | File::CREAT, 0o600) do |lock|
        lock.flock(File::LOCK_EX)
        assert demo.held?
        assert_raises(Folder::InUse) { demo.delete }
      end
      assert demo.data.join("storage/production.sqlite3").file?, name
      assert_not demo.held?
    end
  end

  test "deletes nothing of a folder put in its place between the look and the deletion" do
    demo = left_folder
    just_before(Dir, :open) do
      File.rename(demo.path, @base.join("levada"))
      @owner.join("meu.txt").write("do dono")
      FileUtils.cp(@base.join("levada/mark"), @owner)
      File.rename(@owner, demo.path)
    end

    assert_raises(Folder::Unproven) { demo.delete }
    assert_equal "do dono", demo.path.join("meu.txt").read
  end

  test "leaves a deletion cut short still a demo's, for the next look" do
    demo = left_folder
    just_after(File, :unlink) { raise Errno::EIO }
    assert_raises(Errno::EIO) { demo.delete }

    assert demo.proven?, demo.problem
    demo.delete
    assert_not demo.path.exist?
  end

  test "keeps its locks while there is anything else to delete" do
    demo = left_folder
    demo.path.join(Folder::BRAIN_LOCK).write("")
    demo.path.join("data/storage").chmod(0o500)
    assert_raises(Errno::EACCES) { demo.delete }

    assert_equal [ true ], Folder::LOCKS.map { demo.path.join(it).exist? }.uniq
    demo.path.join("data/storage").chmod(0o700)
  end

  test "lists this Brain's own, and never one that is still being made" do
    mine, other = left_folder, left_folder(key: "c" * 12)
    just_before(File, :lstat) { assert_equal [ mine.path ], listed, "it has its lock and no mark yet" }
    _, lock = Folder.create(base: @base, key: Folder.key(@owner))

    assert_equal 2, listed.size
    assert_not_includes listed, other.path
  ensure
    lock&.close
  end

  private
    def listed = Folder.all(base: @base, key: Folder.key(@owner)).map(&:path)

    def impostor(mark = nil)
      @base.join("brain-demo-#{"a" * 12}-#{"b" * 16}").tap do |path|
        path.mkdir(0o700)
        path.join("meu.txt").write("do dono")
        path.join("mark").write(mark) if mark
      end
    end
end
