# What the originals' files ask of the disk: the updater's flush of a file and of a folder, and, before a move takes the
# owner's file, the flush of a commit, which is SQLite's alone. Brain never opens a live database's files itself: closing
# one drops the process's locks on it, and committed rows are lost (ADR-0001, apps/brain #89).
class Original::Shelf::Disk < Brain::Updater::Durable
  # A reader on an older moment of the database, or another writer, kept the log from being copied whole.
  class Busy < StandardError; end

  # A commit is in SQLite's log, which is flushed only now and then, so a power loss could still take the row back. Here
  # every committed page is copied into the database's own file, and SQLite flushes the log before it and the file after
  # it. On macOS that is the drive's own flush because `checkpoint_fullfsync` is on for every connection
  # (config/database.yml): turned on for this one call it would do nothing when SQLite had just copied the log by itself.
  def commit
    busy, pages, copied = ApplicationRecord.with_connection { it.select_rows("PRAGMA wal_checkpoint(FULL)").first }
    raise Busy, "#{copied} of the log's #{pages} pages were copied" unless busy.zero? && copied == pages
  end
end
