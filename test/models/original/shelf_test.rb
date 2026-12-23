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
    path = Pathname(ActiveStorage::Blob.service.path_for("2026/12/documents/ata.md"))
    path.dirname.mkpath
    path.write("a ata")
    before = path.stat.ino
    just_before(File, :rename) { |_, to| flunk "another place" unless to == path; raise Errno::ENOSPC }

    travel_to(Time.utc(2026, 12, 14, 12)) { assert_raises(Brain::Error::Validation) { capture } }

    assert_equal before, path.stat.ino
  ensure
    path&.delete
  end

  private
    def capture
      acting_as(:owner) { Original.capture(io: StringIO.new("a ata"), filename: "ata.md") }
    end
end
