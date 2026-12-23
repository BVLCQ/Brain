# The owner's home, as Brain reads and writes an agent's files in it (F-09, spec/07 §6). The rules are SkillInstall's:
#
# - every path is under the home, and every folder on the way, existing or made, resolves inside it, so a link that
#   leads out of the home is refused before anything is written there;
# - a file in the way that is a link, or not a plain file, is refused: writing would replace the link, and a dotfiles
#   folder the owner keeps would lose it;
# - a file is written whole, through a temporary file and a rename, then the folder is synced, and it keeps the mode it
#   had;
# - a write names what it read, and is refused when the file changed in between: an agent that is open rewrites its own
#   config, and neither side's change may be lost in silence.
#
# The home is always given. Nothing here falls back to the process's own, so a test never touches the machine's.
class Harness::Home
  # A config file far bigger than any agent writes is not read.
  READ_LIMIT = 16.megabytes

  attr_reader :root

  def initialize(path)
    raise Harness::Refused.new(:home) if path.to_s.empty? || !File.directory?(path.to_s)

    @root = File.realpath(path.to_s)
  rescue SystemCallError
    raise Harness::Refused.new(:home)
  end

  def join(*parts)
    File.join(root, *parts)
  end

  # Whether `path` resolves inside the home (the home itself is not inside it).
  def inside?(path)
    File.realpath(path).start_with?("#{root}/")
  rescue SystemCallError
    false
  end

  # The file's bytes, or nil when there is none.
  def read(path)
    check_folders(File.dirname(path))
    if present?(path)
      refuse_unless_plain(path)
      raise Harness::Refused.new(:too_big, path:) if File.size(path) > READ_LIMIT

      File.binread(path)
    end
  rescue SystemCallError
    raise Harness::Refused.new(:unreadable, path:)
  end

  # The file's permission bits, or nil when there is none.
  def mode(path)
    File.stat(path).mode & 0o777 if present?(path)
  rescue SystemCallError
    raise Harness::Refused.new(:unreadable, path:)
  end

  # Writes `content` whole. `was` is what the caller read (nil: there was no file); the file is written only while it
  # is still that. It keeps the mode it had, or is 0600 when new; `mode` sets one instead. Missing folders are made
  # with `folder_mode`.
  def write(path, content, was:, mode: nil, folder_mode: 0o700)
    folder = ensure_folders(File.dirname(path), folder_mode)
    refuse_unless_plain(path) if present?(path)
    mode ||= self.mode(path) || 0o600
    temporary = File.join(folder, ".#{File.basename(path)}.#{SecureRandom.hex(6)}.tmp")

    File.open(temporary, File::WRONLY | File::CREAT | File::EXCL, 0o600) do |file|
      file.binmode
      file.write(content.b)
      file.flush
      file.fsync
    end
    File.chmod(mode, temporary)
    refuse_if_changed(path, was)
    File.rename(temporary, path)
    sync_folder(folder)
  rescue SystemCallError
    raise Harness::Refused.new(:unwritable, path:)
  ensure
    File.delete(temporary) if temporary && File.exist?(temporary)
  end

  # Removes the file while it is still what the caller read.
  def delete(path, was:)
    check_folders(File.dirname(path))
    refuse_if_changed(path, was)
    if present?(path)
      File.delete(path)
      sync_folder(File.dirname(path))
    end
  rescue SystemCallError
    raise Harness::Refused.new(:unwritable, path:)
  end

  # Removes a folder of Brain's own while it is empty: that one folder, never one above it (the owner may have had it
  # before Brain), never a link, never the home.
  def delete_empty_folder(folder)
    check_folders(folder)
    if folder.start_with?("#{root}/") && File.directory?(folder) && !File.symlink?(folder) && Dir.empty?(folder)
      Dir.rmdir(folder)
      sync_folder(File.dirname(folder))
    end
  rescue SystemCallError
    nil
  end

  # Brain's own folder is the owner's alone, whatever mode it was found with.
  def close_folder(folder)
    check_folders(folder)
    File.chmod(0o700, folder) if File.directory?(folder) && !File.symlink?(folder) && (File.stat(folder).mode & 0o777) != 0o700
  rescue SystemCallError
    raise Harness::Refused.new(:unwritable, path: folder)
  end

  private
    # Only "not there" is absent. A folder closed to Brain lets nobody look, which is an error of whoever asked: what it
    # holds may still be there (#138).
    def present?(path)
      File.lstat(path).present?
    rescue Errno::ENOENT, Errno::ENOTDIR
      false
    end

    def refuse_unless_plain(path)
      raise Harness::Refused.new(:link, path:) if File.symlink?(path) || !File.file?(path)
    end

    def refuse_if_changed(path, was)
      refuse_unless_plain(path) if present?(path)
      now = File.binread(path) if present?(path)
      raise Harness::Refused.new(:changed_meanwhile, path:) unless now == was
    end

    # Each folder from the home down to `folder` that exists resolves inside the home, before anything is read.
    def check_folders(folder)
      each_folder(folder) do |path|
        break unless present?(path)

        inside!(path)
      end
    end

    # The same, making each missing folder on the way, and returns the folder.
    def ensure_folders(folder, mode)
      each_folder(folder) do |path|
        Dir.mkdir(path, mode) unless present?(path)
        inside!(path)
      end
      folder
    end

    # The home itself has no folder on the way.
    def each_folder(folder)
      return if folder.to_s == root

      relative = folder.to_s.delete_prefix("#{root}/")
      if relative == folder.to_s || relative.empty? || relative.split("/", -1).intersect?([ "..", ".", "" ])
        raise Harness::Refused.new(:outside_home, path: folder)
      end

      relative.split("/").inject(root) do |parent, name|
        File.join(parent, name).tap { yield it }
      end
    end

    def inside!(path)
      raise Harness::Refused.new(:outside_home, path:) unless File.directory?(path) && inside?(path)
    end

    # The rename counts once the folder that holds it is on disk too (review-pitfalls entry 11). A filesystem that
    # cannot sync a folder says so, and the file is written all the same. It is Ruby's IO#fsync, with no
    # F_FULLFSYNC of Brain's own on macOS: ADR-0016 item 10 records the choice and its fallback.
    def sync_folder(folder)
      File.open(folder, File::RDONLY) { it.fsync }
    rescue Errno::EINVAL, Errno::EBADF, Errno::EACCES, Errno::ENOTSUP
      nil
    end
end
