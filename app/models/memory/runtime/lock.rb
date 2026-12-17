# The container and volume lock (spec/05 §1): whatever creates, starts, recreates, pulls or rolls back a Compose
# project's container, or picks its port, holds an exclusive flock on the project's lock file for as long as it works.
# Taking it is one atomic call to the kernel, `LOCK_EX | LOCK_NB`, so two workers never both think they hold it, and it
# never waits: a second worker (a repair while the install runs, the watch while a repair runs) is told the server is
# busy, and leaves it alone. The system drops the lock when its holder dies, however it dies.
#
# The file is never removed: removing it while held would let a second process lock a new file of the same name.
class Memory::Runtime::Lock
  # Another worker holds the project's lock.
  class Busy < StandardError; end

  PROJECT = /\A[a-z0-9][a-z0-9_-]*\z/

  def initialize(directory, project)
    raise ArgumentError, "not a Compose project name: #{project.inspect}" unless PROJECT.match?(project.to_s)

    @path = Pathname(directory).join("tmp/memory/#{project}.lock")
  end

  def hold
    @path.dirname.mkpath

    File.open(@path, File::RDWR | File::CREAT, 0o600) do |file|
      raise Busy, "another worker holds #{@path.basename}" unless file.flock(File::LOCK_EX | File::LOCK_NB)

      begin
        yield
      ensure
        file.flock(File::LOCK_UN)
      end
    end
  end

  # Whether a worker holds the lock now; the answer may change the moment it is given, so it only decides whether to try.
  def held?
    File.open(@path, File::RDONLY) do |file|
      if file.flock(File::LOCK_SH | File::LOCK_NB)
        file.flock(File::LOCK_UN)
        false
      else
        true
      end
    end
  rescue Errno::ENOENT
    false
  end
end
