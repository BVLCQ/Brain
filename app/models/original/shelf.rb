# Where the originals' files are put, on the disk under Active Storage (ADR-0006): a file is written whole and flushed in
# Brain's own corner, then moved to its key by one rename, inside the transaction of the row that names it, with its
# folders flushed before that commits. So no row names a file that is not there (apps/brain #86).
module Original::Shelf
  CHUNK = 1.megabyte

  # What flushes a file and a folder, the updater's; a test replaces it with a spy to prove the order.
  mattr_accessor :durable, default: Brain::Updater::Durable.new

  class << self
    # Brain's own corner of the originals' folder, on the same disk. A dot keeps it out of the folder the owner browses,
    # and out of Saúde's search for originals.
    def workroom
      root.join(".entrada")
    end

    # Moves `whole`, a flushed file of the workroom, to where the original's file lives under `key`. If the transaction is
    # rolled back, so is this: no row names the file. A file that is there already has the same bytes, since `key` is free
    # only then (Original.browsable_key), and it is not this save's: it is used as it is, and stays whatever becomes of
    # the row.
    def place(whole, key)
      target, placed = Pathname(ActiveStorage::Blob.service.path_for(key)), identity(whole)
      target.dirname.mkpath

      if target.file? && !target.symlink?
        durable.file(target)
      else
        ApplicationRecord.current_transaction.after_rollback { take_back(target, placed, key) }
        File.rename(whole, target)
      end
      target
    end

    # Deepest first, so no folder is on the disk before what it names.
    def flush_folders_of(*stored)
      stored.flat_map { folders_of(it) }.uniq.sort_by { -it.to_s.length }.each { durable.dir(it) }
    end

    def sha256_of(io)
      Digest::SHA256.new.tap { |digest| while (chunk = io.read(CHUNK)) do digest << chunk end }.hexdigest
    end

    # Whether what is left of `part` is the start of `whole`: a file that was cut, and nothing of anyone else's.
    def start_of?(part, whole)
      while (chunk = part.read(CHUNK))
        return false unless whole.read(chunk.bytesize) == chunk
      end
      true
    end

    private
      def root
        Pathname(ActiveStorage::Blob.service.root)
      end

      # The very file this save placed, and only while no row names it: a save of the same bytes that waited for this one
      # may have used it by then, or put its own there. A save looks and places with SQLite's one write lock held, so
      # while it is held here nothing changes between the look and the delete. Inside a transaction SQLite has ended there
      # is no lock to hold, so it waits for the outer rollback that has to follow.
      def take_back(target, placed, key)
        connection = ApplicationRecord.lease_connection
        return connection.current_transaction.after_rollback { take_back(target, placed, key) } if connection.transaction_gone?

        ApplicationRecord.transaction do
          connection.materialize_transactions
          File.delete(target) if target.exist? && identity(target) == placed && !ActiveStorage::Blob.exists?(key:)
        end
      rescue StandardError => error
        Rails.error.report(error, handled: true)
      end

      def identity(path)
        File.lstat(path).then { [ it.dev, it.ino ] }
      end

      # The folders a stored file is in, up to the originals' own.
      def folders_of(stored)
        Pathname(stored).dirname.ascend.take_while { it.to_s.start_with?(root.expand_path.to_s) }
      end
  end
end
