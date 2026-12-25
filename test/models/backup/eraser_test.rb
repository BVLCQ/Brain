require "test_helper"

# What Brain takes off a disk, and what it says stayed (Backup::Eraser), on disks that lie about a name or refuse.
class Backup::EraserTest < ActiveSupport::TestCase
  setup { @folder = Pathname(Dir.mktmpdir("brain-eraser-")).join("copia").tap(&:mkpath) }
  teardown { FileUtils.rm_rf(@folder.dirname) }

  # exFAT on a Mac: a name is listed with its accent in two pieces, found by either spelling, and deleted only by its
  # one-piece one. The disk under the test may know one spelling alone (Linux), so the fake finds the entry itself.
  module ExFat
    extend self

    def children(folder) = Dir.children(entry(folder)).map { it.unicode_normalize(:nfd) }
    def folder?(path) = File.lstat(entry(path)).directory?
    def place(path) = Backup::Eraser::Disk.place(entry(path))
    def unlink(path) = composed(path) { File.unlink(it) }
    def rmdir(path) = composed(path) { Dir.rmdir(it) }

    def composed(path)
      raise Errno::ENOENT unless File.basename(path).unicode_normalized?(:nfc)
      yield entry(path)
    end

    # The path as the disk under the test spells it.
    def entry(path)
      return path if path == "/" || File.symlink?(path) || File.exist?(path)

      folder, name = entry(File.dirname(path)), File.basename(path)
      File.join(folder, Dir.children(folder).find { it.unicode_normalize(:nfc) == name.unicode_normalize(:nfc) } || name)
    end
  end

  test "deletes a name by the other spelling when the disk does not know the one it lists" do
    write "Reuni\u00E3o/ata \u00E9.md", "nota.md", "manifest.json"

    assert_equal 0, Backup::Eraser.new(@folder, disk: ExFat).call
    assert_not_predicate @folder, :exist?
  end

  test "says how many files a disk that refuses kept, whatever it answered, and leaves the list for the next time" do
    write "um.md", "dois/tres.md", "manifest.json"
    [ Errno::EACCES, Errno::EIO, Errno::ENOENT ].each do |refusal|
      disk = Backup::Eraser::Disk.dup.tap { |it| it.define_singleton_method(:unlink) { |path| path.end_with?("tres.md") ? raise(refusal) : (File.unlink(path) if File.exist?(path)) } }

      assert_equal 1, Backup::Eraser.new(@folder, disk:).call, refusal
      assert_equal %w[ dois manifest.json ], @folder.children(false).map(&:to_s).sort
    end
    assert_equal 0, Backup::Eraser.new(@folder).call
  end

  test "deletes only what it was told, however late the rest came" do
    write "um.md", "manifest.json", "bilhete.txt"

    assert_equal 1, Backup::Eraser.new(@folder, only: %w[ um.md manifest.json ]).call
    assert_equal %w[ bilhete.txt manifest.json ], @folder.children(false).map(&:to_s).sort
  end

  test "never follows a link out of the folder" do
    outside = @folder.dirname.join("fora").tap(&:mkpath)
    outside.join("meu.txt").write("meu")
    @folder.join("elo").make_symlink(outside)

    assert_equal 0, Backup::Eraser.new(@folder).call
    assert_equal "meu", outside.join("meu.txt").read
  end

  test "deletes nothing more in a folder that is another by then, or a link in its place" do
    outside = @folder.dirname.join("fora").tap(&:mkpath)
    [ ->(at) { at.make_symlink(outside) }, ->(at) { outside.rename(at) } ].each do |put|
      write "dois/a.md", "dois/b.md"
      outside.mkpath
      %w[ a.md b.md ].each { outside.join(it).write("meu") }
      moved, inside = false, @folder.join("dois")
      disk = Backup::Eraser::Disk.dup.tap do |it|
        it.define_singleton_method(:unlink) do |path|
          File.unlink(path)
          next if moved
          moved = true
          inside.rename(inside.dirname.dirname.join("levado"))
          put.call(inside)
        end
      end

      assert_operator Backup::Eraser.new(@folder, disk:).call, :>, 0
      assert_equal %w[ meu meu ], inside.children.sort.map(&:read)
      FileUtils.rm_rf([ @folder.dirname.join("levado"), inside ])
    end
  end

  private
    def write(*names)
      names.each { |name| @folder.join(name).tap { it.dirname.mkpath }.write(name) }
    end
end
