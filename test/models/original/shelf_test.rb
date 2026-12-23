require "test_helper"

# Where an original's file is put, and how a save that is rolled back takes it out again (apps/brain #86).
class Original::ShelfTest < ActiveSupport::TestCase
  include DiskFixtures

  test "a save that is rolled back takes out the file it placed" do
    path = nil

    ApplicationRecord.transaction(requires_new: true) do
      path = stored(capture).tap { assert it.file? }
      raise ActiveRecord::Rollback
    end

    assert_not path.exist?
  end

  # Two saves of the same bytes have one key. The second waits for the first's lock and places its own file as soon as the
  # first is rolled back, before the first has taken anything out, and with its row still to commit.
  test "a save that is rolled back never takes out the file another save has placed under the same key" do
    path = nil

    ApplicationRecord.transaction(requires_new: true) do
      path = stored(capture)
      another = path.dirname.join("outra").tap { it.write("a ata") }
      File.rename(another, path)
      raise ActiveRecord::Rollback
    end

    assert_equal "a ata", path.read
  ensure
    path&.delete
  end

  test "looks and deletes with SQLite's write lock held, so no other save places a file between the two" do
    held = nil
    just_before(File, :delete) { |_| held = ApplicationRecord.connection.current_transaction.materialized? }

    ApplicationRecord.transaction(requires_new: true) do
      capture
      raise ActiveRecord::Rollback
    end

    assert held
  end

  test "leaves what is in the place when the save never got its file there" do
    path = placed_by_hand("a ata")
    outside = path.dirname.join("do-dono.md")
    File.rename(path, outside)
    File.symlink(outside, path)
    just_before(File, :rename) { |_, to| flunk "another place" unless to == path; raise Errno::ENOSPC }

    assert_raises(Brain::Error::Validation) { capture }

    assert path.symlink?
    assert_equal "a ata", outside.read
  ensure
    [ outside, path ].each { it&.delete if it&.exist? }
  end

  # By hand, or from a database put back from an older copy (PR #108's review).
  test "uses a file with the same bytes that no row names, and a save that fails leaves it there" do
    path = placed_by_hand("a ata")
    before = path.stat.ino

    ApplicationRecord.transaction(requires_new: true) { capture && raise(ActiveRecord::Rollback) }
    assert_equal [ before, "a ata" ], [ path.stat.ino, path.read ]

    original = capture
    assert_equal [ path, before ], [ stored(original), stored(original).stat.ino ]
    assert original.file_whole?
  ensure
    path&.delete
  end

  # The one that waited finds the first's file still in place, uses it, and has its row by the time the first looks.
  test "a save that is rolled back leaves its file to another save that has used it" do
    another = nil

    ApplicationRecord.transaction(requires_new: true) do
      ApplicationRecord.current_transaction.after_rollback { another = capture }
      capture
      raise ActiveRecord::Rollback
    end

    assert another.file_whole?
  end

  test "never uses a link: the original's file is Brain's own" do
    path = placed_by_hand("a ata")
    outside = path.dirname.join("do-dono.md")
    File.rename(path, outside)
    File.symlink(outside, path)

    original = capture

    assert_not stored(original).symlink?
    assert_equal [ "a ata" ] * 2, [ stored(original), outside ].map(&:read)
  ensure
    [ outside, path ].each { it&.delete if it&.exist? }
  end

  private
    # Where a capture of now would put its file.
    def placed_by_hand(text)
      Pathname(ActiveStorage::Blob.service.path_for(Original.browsable_key(filename: "ata.md", kind: "documents", captured_at: Time.current, sha256: "")))
        .tap { it.dirname.mkpath && it.write(text) }
    end

    def capture
      acting_as(:owner) { Original.capture(io: StringIO.new("a ata"), filename: "ata.md") }
    end
end
