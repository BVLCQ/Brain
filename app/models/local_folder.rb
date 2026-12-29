# A folder of this computer where Brain writes files for the owner: where the copies go (Backup::Folder) and where the
# exports go (Export::Folder). Each is the one he typed, or one Brain makes in its data folder. His is judged when he saves
# it and again before anything is written there, as a disk may have been unplugged or a folder swapped since:
#
# - `~` stands for the home; anything else is an absolute path of a folder that exists;
# - a shortcut is followed once, when he saves: the real folder is what is kept and shown. One that turned into a shortcut
#   later is refused, so a link never moves where the files go;
# - it is not inside Brain's own folders (the data, the installed app), compared by the folders themselves and not by
#   their spelling, since a Mac's disk ignores case;
# - Brain can write in it, proved by writing.
#
# A folder a cloud service syncs is only a folder on this disk: accepted, and named when its address says so, which is all
# Brain has to tell one by (ADR-0025 item 12, ADR-0029 item 8).
#
# Each says the default one's `NAME`, the start of its `PROBE` and how it refuses (`.refused`), in its own words.
class LocalFolder
  MAX_LENGTH = 1024
  # Control characters, the line and paragraph separators, and the bidirectional marks: a path that holds one is not a
  # folder the owner meant to type.
  UNPRINTABLE = /[[:cntrl:]\u2028\u2029\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069]/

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

  class << self
    # The folder the owner typed, judged; the default one when he typed nothing or typed that one.
    def choose(text)
      path = address(text) { |reason| raise refused(reason) }
      if path.nil? || path == default_path.to_s || File.identical?(path, default_path)
        default.prepare
      else
        Demo.refuse_inside
        folder = real(path) || raise(refused(:folder_missing))
        # A shortcut may lead to a name that is no text, which no setting keeps.
        raise refused(:folder_invalid) unless folder.valid_encoding?

        new(folder).prepare
      end
    end

    def default
      new(default_path, default: true)
    end

    # A real path, so the folder is the same one whichever way the data folder is reached.
    def default_path
      data = Health::Checks.machine.data_dir
      (data.exist? ? data.realpath : data.expand_path).join(self::NAME)
    end

    # The whole address in a text he typed, `~` opened, or nil when he typed nothing. The block raises what is wrong with
    # it: `:folder_invalid` or `:folder_relative`.
    def address(text, home: Dir.home)
      text = text.to_s.dup.force_encoding(Encoding::UTF_8)
      yield :folder_invalid if !text.valid_encoding? || text.length > MAX_LENGTH || text.strip.match?(UNPRINTABLE)

      case text = text.strip
      when "" then nil
      when "~" then home
      when %r{\A~/} then File.join(home, text.delete_prefix("~/"))
      when %r{\A/} then text
      else yield :folder_relative
      end
    end

    # What a path is once its links are followed, or nil when nothing is there. Ruby calls a name that is no text binary, which
    # any bytes are valid as.
    def real(path)
      File.realpath(path).dup.force_encoding(Encoding::UTF_8)
    rescue SystemCallError
      nil
    end
  end

  attr_reader :path

  def initialize(path, default: false)
    @path, @default = Pathname(path), default
  end

  def default? = @default

  # What the settings keep: nothing for the default one.
  def stored = (to_s unless default?)

  def to_s = path.to_s

  # The same folder of the disk, however each address is spelled; by the address when one of them is not there now.
  def same?(other)
    path == other.path || File.identical?(path, other.path)
  end

  # Judges the folder as it is now, making the default one when it is missing, and answers it; raises why it cannot take a
  # file.
  def prepare
    path.mkpath(mode: 0o700) if default? && !path.exist? && !path.symlink?
    refuse :folder_missing unless path.exist?
    refuse :folder_not_one unless path.directory?
    refuse :folder_moved if path.symlink? || path.realpath != path
    refuse :folder_brains if !default? && inside_brain?

    try_writing
    self
  rescue Errno::EACCES, Errno::EPERM, Errno::EROFS
    refuse :folder_read_only
  rescue Errno::ENOSPC, Errno::EDQUOT
    refuse :disk_full
  rescue SystemCallError
    refuse path.directory? ? :disk_failed : :folder_missing
  end

  # The service that syncs it, or nil.
  def synced
    folders = to_s.scrub.split("/")
    known = SYNCED.find { |_, name| folders.any? { it.downcase.match?(name) } }&.first
    known || to_s.scrub[CLOUD_STORAGE, 1]&.split("-")&.first
  end

  # What Brain knows of where the files written here end up: the one reading that Privacidade, Portas and the backup's consent
  # say (ADR-0025 item 12). `:synced`, by its address; `:own`, Brain's folder in the data folder, while that is where an install puts
  # it; and `:unknown` of any other, since Mesa and Documentos may go to a cloud, and a network folder is another computer's.
  def whereabouts
    if synced then :synced
    elsif default? && Health::Checks.machine.data_dir_usual? then :own
    else :unknown
    end
  end

  private
    def refuse(reason) = raise(self.class.refused(reason))

    def inside_brain?
      own = [ Health::Checks.machine.data_dir, Rails.root, Update.app_dir ].compact.select(&:exist?)
      path.ascend.any? { |folder| own.any? { File.identical?(folder, it) } }
    end

    def try_writing
      probe = path.join("#{self.class::PROBE}-teste-#{SecureRandom.hex(4)}")
      File.open(probe, File::WRONLY | File::CREAT | File::EXCL, 0o600) { it.write("ok") }
      yield probe if block_given?
    ensure
      probe&.delete if probe&.exist?
    end
end
