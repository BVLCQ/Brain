# Where the copies go (spec/06 §6): the folder the owner typed on Configurações › Backup, or `backups` in the data folder,
# the one Brain makes itself. The owner's is judged when he saves it and again before every step of a copy, as a disk may
# have been unplugged or a folder swapped since:
#
# - `~` stands for the home; anything else is an absolute path of a folder that exists;
# - a shortcut is followed once, when he saves: the real folder is what is kept and shown. One that turned into a shortcut
#   later is refused, so a link never moves where the copies go;
# - it is not inside Brain's own folders (the data, the installed app), compared by the folders themselves and not by
#   their spelling, since a Mac's disk ignores case;
# - Brain can write in it, proved by writing.
#
# A folder a cloud service syncs is only a folder on this disk: accepted, and named when its address says so, which is all
# Brain has to tell one by (ADR-0025 item 12).
class Backup::Folder
  NAME = "backups"
  MAX_LENGTH = Harness::ConfigFolder::MAX_LENGTH
  UNPRINTABLE = Harness::ConfigFolder::UNPRINTABLE

  # The services that keep a folder in step with an account, by a folder's name in the address: `Dropbox (Pessoal)`, a volume
  # called `GoogleDrive`. Better a warning too many than documents that go up unsaid.
  SYNCED = {
    "iCloud" => /\A(?:mobile documents|com~apple~clouddocs|icloud ?drive.*)\z/,
    "Google Drive" => /\A(?:google ?drive.*|my drive|meu drive)\z/,
    "Dropbox" => /\Adropbox(?:\W.*)?\z/,
    "OneDrive" => /\Aonedrive.*\z/,
    "Box" => /\Abox(?: sync|-box)?\z/,
    "Proton Drive" => /\Aproton ?drive.*\z/,
    "Nextcloud" => /\Anextcloud.*\z/,
    "ownCloud" => /\Aowncloud.*\z/,
    "MEGA" => /\Amega(?:sync.*)?\z/,
    "pCloud" => /\Apcloud.*\z/
  }.freeze
  # Where macOS keeps every cloud's folder, one per account: `<service>-<account>`.
  CLOUD_STORAGE = %r{/library/cloudstorage/([^/]+)}i

  attr_reader :path

  class << self
    def current(settings = Backup::Settings.current)
      settings.folder ? new(settings.folder) : default
    end

    def default
      new(default_path, default: true)
    end

    # The folder the owner typed, judged; the default one when he typed nothing or typed that one.
    def choose(text)
      text = text.to_s.dup.force_encoding(Encoding::UTF_8)
      raise Backup::Refused, :folder_invalid if !text.valid_encoding? || text.length > MAX_LENGTH || text.strip.match?(UNPRINTABLE)

      path = expand(text.strip)
      if path.nil? || path == default_path.to_s || File.identical?(path, default_path)
        default.prepare
      else
        Demo.refuse_inside
        new(real_folder(path)).prepare
      end
    end

    # A real path, so the folder is the same one whichever way the data folder is reached.
    def default_path
      data = Health::Checks.machine.data_dir
      (data.exist? ? data.realpath : data.expand_path).join(NAME)
    end

    private
      def expand(text)
        path = case text
        when "" then return
        when "~" then Dir.home
        when %r{\A~/} then File.join(Dir.home, text.delete_prefix("~/"))
        else text
        end
        raise Backup::Refused, :folder_relative unless path.start_with?("/")

        path
      end

      def real_folder(path)
        File.realpath(path)
      rescue SystemCallError
        raise Backup::Refused, :folder_missing
      end
  end

  def initialize(path, default: false)
    @path, @default = Pathname(path), default
  end

  def default? = @default

  # What the settings keep: nothing for the default one.
  def stored = (to_s unless default?)

  def to_s = path.to_s

  # Judges the folder as it is now, making the default one when it is missing, and answers it; raises why it cannot take a
  # copy.
  def prepare
    path.mkpath(mode: 0o700) if default? && !path.exist? && !path.symlink?
    raise Backup::Refused, :folder_missing unless path.exist?
    raise Backup::Refused, :folder_not_one unless path.directory?
    raise Backup::Refused, :folder_moved if path.symlink? || path.realpath != path
    raise Backup::Refused, :folder_brains if !default? && inside_brain?

    try_writing
    self
  rescue Errno::EACCES, Errno::EPERM, Errno::EROFS
    raise Backup::Refused, :folder_read_only
  rescue Errno::ENOSPC, Errno::EDQUOT
    raise Backup::Refused, :disk_full
  rescue SystemCallError
    raise Backup::Refused, :folder_missing
  end

  # Why the folder cannot take a copy now, in words, or nil. Nothing is written: the page only looks.
  def problem
    if default? && !path.exist? then nil
    elsif !path.directory? then Backup::Refused.new(:folder_missing).message
    elsif path.symlink? || path.realpath != path then Backup::Refused.new(:folder_moved).message
    elsif !path.writable? then Backup::Refused.new(:folder_read_only).message
    end
  rescue SystemCallError
    Backup::Refused.new(:folder_missing).message
  end

  # The service that syncs it, or nil.
  def synced
    folders = to_s.scrub.split("/")
    known = SYNCED.find { |_, name| folders.any? { it.downcase.match?(name) } }&.first
    known || to_s.scrub[CLOUD_STORAGE, 1]&.split("-")&.first
  end

  # Whether it is on the disk of the data folder, where the loss of one is the loss of both.
  def same_disk?
    path.stat.dev == Health::Checks.machine.data_dir.stat.dev
  rescue SystemCallError
    default?
  end

  # Bytes free where the copies go, or nil when the system does not say.
  def free_bytes
    out, status = Open3.capture2("df", "-Pk", to_s, err: File::NULL, close_others: true)
    kilobytes = out.lines.last.to_s[/\s\d+\s+\d+\s+(-?\d+)\s+\d+%/, 1]
    kilobytes.to_i * 1024 if status.success? && kilobytes
  rescue SystemCallError
    nil
  end

  private
    def inside_brain?
      own = [ Health::Checks.machine.data_dir, Rails.root, Update.app_dir ].compact.select(&:exist?)
      path.ascend.any? { |folder| own.any? { File.identical?(folder, it) } }
    end

    def try_writing
      probe = path.join(".brain-backup-teste-#{SecureRandom.hex(4)}")
      File.open(probe, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write("ok") }
    ensure
      probe&.delete if probe&.exist?
    end
end
