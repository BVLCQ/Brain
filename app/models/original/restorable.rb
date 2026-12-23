# An original's row can outlive its file (apps/brain #86): a file deleted by hand, or a save from before a capture stored
# its bytes first, when a full disk left the row with no file or with the start of one. The same bytes sent again are that
# original, and before anyone is told so its file is read: one that is missing, or was cut, is stored again from the bytes
# in hand. A file with other bytes was changed by hand, and Brain writes over nothing of the owner's, so that one is only
# named.
module Original::Restorable
  extend ActiveSupport::Concern

  class_methods do
    # The bytes of `io` as a file on Brain's own disk, whole and flushed, for the block to move into place. What the block
    # did not move goes. A disk that refuses any of it is refused in words, with nothing kept.
    def on_disk(io)
      whole = Original::Shelf.workroom.join(SecureRandom.hex(16))
      whole.dirname.mkpath
      whole.open(File::WRONLY | File::CREAT | File::EXCL, 0o644) { |copy| copy.binmode && IO.copy_stream(io, copy) }
      Original::Shelf.durable.file(whole)
      io.rewind

      yield whole
    rescue SystemCallError => error
      Rails.error.report(error, handled: true)
      raise refusal(:captured, :not_stored)
    ensure
      whole.delete if whole&.exist?
    end

    private
      # The same, with the block in a transaction and the folders of the file it kept flushed before the commit.
      def store_first(io)
        on_disk(io) do |whole|
          transaction do
            yield(whole).tap { Original::Shelf.flush_folders_of(ActiveStorage::Blob.service.path_for(it.file.key)) }
          end
        end
      end
  end

  # Whether the stored file is there, whole, with this original's bytes. It reads all of it.
  def file_whole?
    stored_file.file? && stored_file.size == file.byte_size && stored_file.open("rb") { Original::Shelf.sha256_of(it) } == sha256
  rescue SystemCallError
    false
  end

  # Moves `whole`, a file on Brain's own disk that has this original's bytes and is flushed, to where the original's is
  # kept. Answers where, or nil when a file with other bytes is there.
  def restore_file(whole)
    if !stored_file.exist? || cut_short?(whole)
      stored_file.dirname.mkpath
      File.rename(whole, stored_file)
      stored_file
    end
  end

  # This original, once its stored file is whole: stored again from these same bytes when it is not.
  def with_whole_file(io)
    tap { restore_from(io) unless file_whole? }
  end

  # The same, from the bytes a caller sends again (Original.capture).
  def restore_from(io)
    self.class.on_disk(io) do |whole|
      refuse_to(:captured, :file_changed) unless restore_file(whole)
      Original::Shelf.flush_folders_of(stored_file)
    end
  end

  private
    def stored_file
      Pathname(file.service.path_for(file.key))
    end

    def cut_short?(whole)
      stored_file.open("rb") { |part| File.open(whole, "rb") { Original::Shelf.start_of?(part, it) } }
    end
end
