# The undo of a move writes outside Brain (ADR-0003, P3-12c): the file goes back to the place its captured event names,
# with the bytes Brain stored, its permissions and its day, and never over anything. It is written whole beside its place,
# under a name only this original's event knows, flushed and checked, and put in place by a link, which the system refuses
# when the name is taken. That draft is the one file this ever deletes. A place it cannot go back to is answered with why,
# and the copy stays in Brain.
#
# It takes the move's lock (Original::MoveLock) before it looks at anything, and keeps it until the undo has ended. So the
# file it finds in the place is not one the move is about to take, and what it finds under a name of Brain's was left by a
# move or an undo that was cut: that is settled first, and the owner's own file, if it is the one there, is what goes back.
class Original::Return
  # The draft's name while it is written, beside the place.
  def self.name_of(mark) = "voltando-do-brain-#{mark}"

  # Why the file did not go back; `:in_place` is a file with these very bytes already there, which needs nothing, and
  # `:still_leaving` or `:coming_back` the move, or another undo of it, that has not ended, `:restoring` a restore that was not
  # told yet, and `:disk_away` a disk that is
  # not the one the file left (`:stick_away` one that could not take the file back anyway): this one touched nothing.
  attr_reader :refusal

  def initialize(original, event)
    moved = event.particulars["moved"]
    @event = event
    @original, @path, @mode, @mtime_ns = original, Pathname(event.particulars["moved_from"]), moved["mode"].to_i(8), moved["mtime_ns"]
    @mark, @volume, @one_way = moved["mark"], Original::Volume.from(moved["volume"]), moved["one_way"]
    @draft = @path.dirname.join(self.class.name_of(@mark))
  end

  # Writes the draft. It can take as long as the file is big, so it runs before the undo's transaction (Event#prepare_undo).
  def prepare
    @prepared = true
    @refusal = lock || settle_leftovers || obstacle || write
  rescue ActiveStorage::FileNotFoundError, Errno::ENOENT
    @refusal = :copy_missing
  rescue SystemCallError
    @refusal = :not_written
  rescue StandardError
    discard
    raise
  ensure
    take_draft_away unless @ready
  end

  # Another act has the file, a restore is not told yet, or its disk is unplugged: the undo is refused, and is good once that is over.
  def for_now? = refusal.in?(%i[ still_leaving coming_back restoring disk_away stick_away ])

  # Whether this undo put the file in its place, whatever became of its rows.
  def placed? = @placed

  # Whether the file is there, put by this undo or by one before it that was cut.
  def returned? = placed? || refusal == :in_place

  # What the owner is told of the file when the undo stopped halfway, as Original.not_returned says it when it ended.
  def report
    { "path" => @path.to_s, "why" => (refusal || :not_tried).to_s, "code" => @original.code }
  end

  # Whether the file is back in its place.
  def place
    prepare unless @prepared
    @refusal ||= obstacle || link
    refusal.nil? || refusal == :in_place
  rescue Errno::EEXIST
    @refusal = :occupied
    false
  rescue Errno::ENOTSUP, Errno::EOPNOTSUPP
    # exFAT and FAT have no hard links, and any other way in could write over a file that takes the name meanwhile.
    @refusal = :no_links
    false
  rescue SystemCallError
    @refusal = :not_written
    false
  ensure
    take_draft_away
  end

  # The undo has ended, whichever way: the next act may have the file.
  def discard
    take_draft_away
    @lock&.release
    @lock = nil
  end

  private
    def lock
      return if (@lock = Original::MoveLock.take_to_move(@mark))

      # Only an undo's own word says one is under way: at the end of a move the holder has let its file go and not yet its
      # lock, and a word that is not there must not be answered as an undo nobody pressed.
      Original::MoveLock.coming_back?(@mark) ? :coming_back : :still_leaving
    rescue Original::MoveLock::Restoring
      :restoring
    end

    def settle_leftovers
      Original::MoveLeftover.of(@event).each(&:clear)
      nil
    end

    # Only while the name still holds the file written here.
    def take_draft_away
      @draft.delete if @written && File.lstat(@draft).ino == @written
    rescue SystemCallError
      nil
    ensure
      @written = @ready = nil
    end

    # The place is free and is still where it was: on the same disk, or what is written there would be hidden when that one
    # is plugged in again; and with no link anywhere on the way there, which would take the file elsewhere. An event with
    # no disk kept says nothing of it, and none is compared.
    def obstacle
      folder = nearest_folder

      if @volume && straight?(folder) && Original::Volume.of(folder) != @volume
        @one_way ? :stick_away : :disk_away
      elsif (stat = lstat(@path))
        same_bytes?(stat) ? :in_place : :occupied
      elsif !straight?(folder)
        :elsewhere
      end
    end

    def nearest_folder
      @path.dirname.ascend.find { lstat(it) }
    end

    def straight?(folder)
      folder.lstat.directory? && folder.realpath == folder
    end

    def write
      @path.dirname.mkpath
      return :elsewhere unless straight?(@path.dirname)

      digest = Digest::SHA256.new
      File.open(ActiveStorage::Blob.service.path_for(@original.file.key), "rb") do |stored|
        File.open(@draft, File::WRONLY | File::CREAT | File::EXCL | File::NOFOLLOW, 0o600) do |draft|
          draft.binmode
          @written = draft.stat.ino
          while (chunk = stored.read(Original::Shelf::CHUNK)) do [ digest, draft ].each { it << chunk } end
          draft.chmod(@mode)
        end
      end
      # exFAT numbers a file by where its bytes begin, so an empty one gets another number as it is written.
      @written = File.lstat(@draft).ino
      # The bytes on their way and the bytes that landed: a stored file that went bad is not given back as the owner's.
      return :copy_damaged unless digest.hexdigest == @original.sha256 && draft_sha256 == @original.sha256

      File.lutime(Time.current.to_time, Time.at(0, @mtime_ns, :nsec), @draft)
      Original::Shelf.durable.file(@draft)
      @ready = Original::Drop::Entry.of(@draft, File.lstat(@draft))
      nil
    end

    def draft_sha256
      File.open(@draft, File::RDONLY | File::NOFOLLOW) { Original::Shelf.sha256_of(it) }
    end

    # Only the very file written and checked here ever takes the name.
    def link
      return :not_written unless @ready.same_file?(File.lstat(@draft))

      File.link(@draft, @path)
      @placed = true
      take_draft_away
      flush_folder
      nil
    end

    # The file is in its place by now, so a disk that refuses this takes nothing back from the answer.
    def flush_folder
      Original::Shelf.durable.dir(@path.dirname)
    rescue SystemCallError => error
      Rails.error.report(error, handled: true)
    end

    def same_bytes?(stat)
      stat.file? && stat.size == @original.file.byte_size && !Original::Drop::Reach.new.own_file?(stat) &&
        File.open(@path, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) { Original::Shelf.sha256_of(it) } == @original.sha256
    rescue SystemCallError
      false
    end

    def lstat(path)
      File.lstat(path)
    rescue Errno::ENOENT, Errno::ENOTDIR
      nil
    end
end
