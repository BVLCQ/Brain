require "test_helper"

# The disk a moved file was on (P3-12c): the same one for all that is on it, whatever is deleted there, and one that an
# event keeps and reads back. Real sticks were tried by hand (docs/plan/checklists/P3-12.md).
class Original::VolumeTest < ActiveSupport::TestCase
  include DropFixtures

  Disk = Struct.new(:answer) do
    def pathconf(_) = answer.is_a?(Class) ? raise(answer) : answer
  end

  test "is one for a file, its folder and what is above it on the same disk, and comes back from an event's JSON" do
    file = drop_file(drop_folder.join("fotos/nota.md"))
    disk = Original::Volume.of(file)

    assert_equal disk, Original::Volume.of(file.dirname.dirname)
    assert file.to_s.start_with?(disk.mount)
    assert_equal file.dirname.lstat.dev, File.lstat(disk.mount).dev
    assert_equal disk, Original::Volume.from(JSON.parse(disk.to_h.to_json))
  end

  # As Linux's overlay does, where CI runs: only the numbers are a fake's, by name.
  test "is its folder's for a file that has a number of its own" do
    file = drop_file(drop_folder.join("nota.md"))
    folder = Original::Volume.of(file.dirname)
    lstat = Pathname.instance_method(:lstat)
    numbered = file.lstat.tap { |stat| stat.define_singleton_method(:dev) { -1 } }
    Pathname.define_method(:lstat) { self == file ? numbered : lstat.bind_call(self) }

    assert_equal folder, Original::Volume.of(file)
  ensure
    Pathname.define_method(:lstat, lstat)
  end

  test "is another where the disk is mounted elsewhere, or was made another day, and leaves out the day of the system's root" do
    disk = Original::Volume.new(mount: "/Volumes/PENDRIVE", born: 1)

    assert_not_equal disk, disk.with(mount: "/")
    assert_not_equal disk, disk.with(born: 2)
    assert_nil Original::Volume.of("/").born, "a system update makes it anew"
    assert_equal [ "PENDRIVE", "/" ], [ disk.name, Original::Volume.of("/").name ]
  end

  test "gives a file back only where one can have two names, and does not doubt a system that cannot say" do
    assert_not Original::Volume.links?(Disk.new(1))
    [ 32_767, nil, NotImplementedError, Errno::EINVAL ].each { assert Original::Volume.links?(Disk.new(it)), it.inspect }
    File.open(drop_file(drop_folder.join("nota.md"))) { |file| assert Original::Volume.links?(file) }
  end
end
