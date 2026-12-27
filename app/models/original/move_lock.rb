# One act at a time on a moved file's place (P3-12c): the move, from before its commit until its files have left; the undo,
# from before it looks at the place until it has ended; and Saúde's fix. Each changes what is there, and none can tell by
# looking that another is halfway: between the commit and the leaving, the owner's file looks as if it had never moved.
#
# The lock is a file of Brain's own corner, named by the move's mark, which the captured event keeps. So every side finds
# the same one, whatever becomes of the original's stored file (filed under another kind, stored again). Its word says who
# holds it: `saindo` while a move's files are on their way out, `voltando` while an undo's, or Saúde's fix's, are on their
# way back. Whoever is refused reads that word to say why, and what is not an undo's word (none written yet, or a file
# that went between the two lines of `take`) is never answered as an undo. The system frees
# a dead holder's, in any thread or process.
#
# It cannot deadlock with SQLite's one write lock, or with another of these: nobody ever waits for it. Taken, the answer is
# nil, at once. The move and the undo take theirs first and the write lock after, always in that order; Saúde's fix, which
# runs in a transaction, asks with the write lock held, and what it cannot have it leaves alone.
class Original::MoveLock
  FOLDER = "travas"
  LEAVING = "saindo"
  # What an undo, or Saúde's fix, says in its lock: its files are on their way back.
  COMING_BACK = "voltando"
  # A lock file older than this, if nobody holds it, is a dead holder's.
  KEPT_FOR = 1.day

  # A restore is under way, or what it came to was not told yet: no file of the owner's may move.
  Restoring = Class.new(StandardError)

  class << self
    # The lock, or nil when another act has it. `leaving` says so to whoever is refused.
    def take(mark, leaving: false)
      folder.mkpath

      loop do
        file = File.open(folder.join(mark), File::RDWR | File::CREAT, 0o600)
        return file.close unless file.flock(File::LOCK_EX | File::LOCK_NB)
        return held(file, leaving) if current?(file)

        # Its last holder took the file away between the two lines.
        file.close
      end
    end

    # The lock for an act that takes a file of the owner's from its place or puts one back: the move, its undo and Saúde's fix.
    # None does while the Brain that runs may still be left for another (Backup::Restore.unsettled?): what it did to his file
    # would be in the history of a Brain that is no longer here, and nobody could tell him. It asks once it has the lock, and a
    # restore looks for the locks once it is under way, so one of the two always sees the other.
    def take_to_move(mark, leaving: false)
      refuse_a_restore
      lock = take(mark, leaving:)
      refuse_a_restore
      lock
    rescue Restoring
      lock&.release
      raise
    end

    def refuse_a_restore
      raise Restoring if Backup::Restore.unsettled?
    end

    # Whether somebody has it now, asked without taking it. The answer may change the moment it is given.
    def held?(mark)
      File.open(folder.join(mark), File::RDONLY) { !it.flock(File::LOCK_SH | File::LOCK_NB) }
    rescue Errno::ENOENT
      false
    end

    # Whether the move itself has it: its files are still on their way out.
    def leaving?(mark)
      folder.join(mark).read == LEAVING
    rescue SystemCallError
      false
    end

    # Whether an undo, or Saúde's fix, has it: its files are on their way back. Only this word says so. One that is not
    # written yet, or a file that went between the two lines of `take` while its holder still had the lock, is read as
    # no undo at all: whoever is refused is told to come back in an instant, never that an undo is under way.
    def coming_back?(mark)
      folder.join(mark).read == COMING_BACK
    rescue SystemCallError
      false
    end

    # The files dead holders left.
    def sweep
      folder.glob("*").each { |file| take(file.basename.to_s)&.release if file.mtime < KEPT_FOR.ago }
    rescue SystemCallError
      nil
    end

    private
      def folder
        Original::Shelf.workroom.join(FOLDER)
      end

      # Where not even that word fits on the disk, whoever asked gets the error, and no lock he would never let go.
      def held(file, leaving)
        lock = new(file)
        lock.say(leaving)
        lock
      rescue StandardError
        lock.release
        raise
      end

      def current?(file)
        File.identical?(file, file.path)
      end
  end

  def initialize(file)
    @file = file
  end

  def mark = File.basename(@file.path)

  # The open file, for a program that holds the lock with this process (Harness::Session.run).
  def to_io = @file

  # The word of whoever holds it: the move's while its files are on their way out, an undo's while they are on their way
  # back. An undo used to write nothing, and whoever found the lock taken read "not the move" as "an undo".
  def say(leaving)
    @file.truncate(0)
    @file.write(leaving ? LEAVING : COMING_BACK)
    @file.flush
  end

  # The file goes while it is still locked, so nobody takes a lock whose name is about to go.
  def release
    File.delete(@file.path) unless @file.closed?
  rescue SystemCallError
    nil
  ensure
    @file.close
  end
end
