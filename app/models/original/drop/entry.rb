# One regular file a drop would take, as the walk found it: its one canonical path (Original::Drop::Plan) and what tells
# it from any other file, or from itself after a change. The move's ticket binds the whole of it, the copy is refused when
# the file it opened is not it, and the file is taken from its place only while it still is.
#
# The change time is in it because nothing sets it back: a file rewritten in place with its old modification time put
# back is another entry. A rename changes it too, so the check on a file already renamed (#same_file?) leaves it out and
# reads the bytes instead.
Original::Drop::Entry = Data.define(:path, :dev, :ino, :size, :mtime_ns, :ctime_ns, :mode) do
  def self.of(path, stat)
    new(path: path.to_s, **identity(stat))
  end

  def self.identity(stat)
    { dev: stat.dev, ino: stat.ino, size: stat.size, mtime_ns: nanoseconds(stat.mtime), ctime_ns: nanoseconds(stat.ctime),
      mode: stat.mode & 0o777 }
  end

  def self.nanoseconds(time)
    time.to_i * 1_000_000_000 + time.nsec
  end

  # The very file, untouched since the walk.
  def same?(stat)
    stat.file? && self.class.identity(stat) == to_h.except(:path)
  end

  # The same file with the same size and modification time, whatever its name is now.
  def same_file?(stat)
    stat.file? && self.class.identity(stat).slice(:dev, :ino, :size, :mtime_ns) == to_h.slice(:dev, :ino, :size, :mtime_ns)
  end

  def name = File.basename(path)

  # What an answer calls it, and what its original says of how it came (Original::ORIGINS).
  def source = path
  def origin = "copiado"

  def mtime
    Time.at(0, mtime_ns, :nsec)
  end

  # What the stored copy is readable by: never more people than the file was, and never a file that runs.
  def stored_mode
    (mode & 0o644) | 0o600
  end
end
