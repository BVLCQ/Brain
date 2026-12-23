# What a move, or its undo, cut halfway left in the owner's folder (P3-12c): his own file still under the name it leaves
# by (Original::Drop::Departure), or Brain's draft of a file going back (Original::Return). Both names come from the
# captured event, so nothing else in the folder is ever taken for one. While a move or an undo is under way it holds the
# lock (Original::MoveLock), and what it has under those names is no leftover. Saúde names each to the owner, and its fix
# settles it: his file gets its own name back, and the draft goes.
class Original::MoveLeftover
  class << self
    # Every one on the disk now.
    def all
      events = Event.where(action: "original_captured").where("json_extract(particulars, '$.moved.mark') IS NOT NULL").includes(:eventable)

      events.order(:id).flat_map { of(it) }.select(&:left?)
    end

    # What this move can have left: his file first, so it has its name back before a draft of it is looked at.
    def of(event) = [ Leaving, Returning ].map { it.new(event) }

    # Whether a name is one of these, whichever move it is of: a drop never takes one (Original::Drop::Reach).
    def name?(name) = NAMES.match?(name)
  end

  attr_reader :original, :path

  def initialize(event)
    @original, @path, @mark = event.eventable, event.particulars["moved_from"], event.particulars.dig("moved", "mark")
    @aside = File.join(File.dirname(path), self.class::NAMER.name_of(@mark))
  end

  # Whether it is Brain's draft of a file, and not the file.
  def draft? = is_a?(Returning)

  # The file as the owner knows it, and the name it has now, both without the folder.
  def name = Original::Drop.shown(File.basename(path))
  def name_now = File.basename(@aside)

  # It is there, and nobody is at work on it. Asked again under the lock, since whoever had it may have just ended.
  def left?
    there? && !!holding { there? }
  rescue SystemCallError
    # Brain's own corner takes no lock's file: it is still his file, or Brain's draft, and he is told of it.
    there?
  end

  # Whether only the owner can settle it: his file, on a disk where Brain has no safe way to give it its name back
  # (Original::Volume.links?).
  def by_hand?
    !draft? && File.lstat(@aside).file? &&
      File.open(@aside, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) { !Original::Volume.links?(it) }
  rescue SystemCallError
    false
  end

  # Settles it, unless a move or an undo is at work on it, or a restore was not told yet. Whoever has the lock already calls #clear.
  def settle
    !!holding(:take_to_move) { clear }
  rescue SystemCallError, Original::MoveLock::Restoring
    false
  end

  private
    def holding(taking = :take)
      lock = Original::MoveLock.public_send(taking, @mark)
      yield if lock
    ensure
      lock&.release
    end

    def there?
      File.lstat(@aside).present?
    rescue SystemCallError
      false
    end

  class Leaving < self
    NAMER = Original::Drop::Departure

    # The owner's file, whole, under its own name again; never over what took the name.
    def clear
      NAMER.bring_back(@aside, path)
    end
  end

  class Returning < self
    NAMER = Original::Return

    # Only while its bytes are the start of what Brain has.
    def clear
      File.open(ActiveStorage::Blob.service.path_for(original.file.key), "rb") do |stored|
        File.open(@aside, File::RDONLY | File::NOFOLLOW | File::NONBLOCK) do |draft|
          (draft.stat.file? && Original::Shelf.start_of?(draft, stored)).tap { File.delete(@aside) if it }
        end
      end
    rescue SystemCallError
      false
    end
  end

  NAMES = /\A(?:#{[ Leaving, Returning ].map { it::NAMER.name_of("") }.join("|")})\h{16}\z/i
end
