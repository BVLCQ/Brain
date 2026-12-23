# A dropped file's copy, whole and on the disk before any row names it (review-pitfalls 10 and 11). It is made in a folder
# of its own inside Brain's files, outside the database's transaction, since a big file takes longer to copy than another
# writer waits for the lock; placing it under its key, inside the transaction, is one rename.
class Original::Drop::Copy
  # The file it opened is not the one the plan saw, or it changed while it was copied, or what was stored is not it.
  class Changed < StandardError; end

  attr_reader :entry, :sha256, :path

  def initialize(entry, folder)
    @entry = entry
    @path = Pathname(folder).join(SecureRandom.hex(8))
    write
    Original::Shelf.durable.file(@path)
    raise Changed, "the stored bytes" unless @path.open("rb") { Original::Shelf.sha256_of(it) } == sha256
  rescue StandardError
    @path.delete if @path&.exist?
    raise
  end

  # Puts it where the original's file lives, inside the transaction.
  def place(key)
    Original::Shelf.place(@path, key)
  end

  # The blob of the placed file. What it says of the bytes was read while they were copied.
  def blob(key)
    ActiveStorage::Blob.new(key:, filename: entry.name, byte_size: entry.size, checksum: @md5, content_type: @content_type,
      metadata: { identified: true })
  end

  private
    def write
      sha256, md5 = Digest::SHA256.new, Digest::MD5.new

      Original::Drop.open(entry) do |source|
        File.open(@path, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |stored|
          stored.binmode
          read = 0
          while (chunk = source.read(Original::Shelf::CHUNK))
            raise Changed, "it grew while it was copied" if (read += chunk.bytesize) > entry.size

            [ sha256, md5, stored ].each { it << chunk }
          end
          stored.chmod(entry.stored_mode)
        end
        raise Changed, "while it was copied" unless entry.same?(source.stat)
      end

      @sha256, @md5 = sha256.hexdigest, md5.base64digest
      @content_type = @path.open("rb") { Marcel::MimeType.for(it, name: entry.name) }
    end
end
