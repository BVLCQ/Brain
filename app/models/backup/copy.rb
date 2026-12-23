# A copy on the disk (spec/06 §6): a folder with the database, the files, the history and the setup as text, and
# `manifest.json`, the list of all of it with each size and sha256. What it says is read from the folder and never trusted
# further than it is checked: a folder a cloud syncs may hold another computer's copies, half of one, or a file somebody
# changed.
class Backup::Copy
  FORMAT = 1
  NAME = /\Abrain-backup-\d{4}-\d{2}-\d{2}-\d{6}(?:-\d{1,2})?\z/
  MANIFEST, DATABASE, EVENTS, SETTINGS, FILES = "manifest.json", "brain.sqlite3", "historico.jsonl", "configuracao.json", "arquivos"
  # What systems drop by themselves in a folder somebody looked at, or beside each file on a disk not their own.
  LITTER = /\A(?:\.DS_Store|\._.*|Icon\r|desktop\.ini|Thumbs\.db)\z/i
  # A list longer than this is no list of Brain's.
  MANIFEST_MAX = 64.megabytes
  WHYS = [ Backup::WEEKLY, Backup::ASKED ].freeze

  class << self
    # SQLite's own full look at a database file nothing has open: it raises what is wrong.
    def check_database(path)
      answer = Backup::Source.open(path) { it.execute("PRAGMA integrity_check(1)").flatten.first }
      raise Backup::Refused, :database_damaged unless answer == "ok"
    end

    def history(path)
      Backup::Source.open(path) { it.get_first_row("SELECT COUNT(*), COALESCE(MAX(id), 0) FROM events") }.then { |count, last| { "count" => count, "last" => last } }
    end

    def schema(path)
      Backup::Source.open(path) { it.get_first_value("SELECT MAX(version) FROM schema_migrations") }
    end
  end

  attr_reader :path

  def initialize(path)
    @path = Pathname(path)
  end

  def name = path.basename.to_s

  # `ok` for a copy whose list reads; `cloud` for one a cloud service keeps away from this disk until it is opened, which a
  # page never waits for; `broken` for a folder of the name with no list Brain can read.
  def state = summary["state"]

  def ok? = state == "ok"
  def cloud? = state == "cloud"
  def own? = ok? && summary["mark"] == Backup.mark
  def token = summary["token"]
  # When its database was taken: as the list says, or, for one Brain cannot read now, as its name does.
  def moment
    ok? ? Time.iso8601(summary["moment"]) : Current.zone.strptime(name[/\d{4}-\d{2}-\d{2}-\d{6}/], "%Y-%m-%d-%H%M%S")
  rescue ArgumentError
    nil
  end

  def why = summary["why"]
  def bytes = summary["bytes"]
  def files = summary["files"]
  def incomplete = summary["missing"].to_i

  # Reads the whole copy back: what is on the disk is exactly what the list says, byte for byte, and the database opens,
  # sound, with the rows and the history the list counted. Raises Backup::Refused, which names for the log what did not match.
  def verify
    list = manifest or mismatch("no list")
    mismatch "the files are not the list's" unless on_disk == listed

    list["entries"].each do |entry|
      file = path.join(entry["path"])
      mismatch "#{entry["path"]} changed" unless file.size == entry["size"] && Digest::SHA256.file(file).hexdigest == entry["sha256"]
    end

    database = path.join(DATABASE)
    self.class.check_database(database)
    mismatch "the history" unless self.class.history(database) == list["events"] && path.join(EVENTS).each_line.count == list["events"]["count"]
    mismatch "the rows" unless Backup::Export.rows(database) == list["rows"]

    self
  rescue Errno::ENOENT => gone
    mismatch gone.message
  end

  # Whether the folder holds what Brain wrote and nothing else, by names and sizes: the owner's own file in it, or one he
  # changed, makes it his.
  def untouched?
    list = manifest
    !!list && on_disk == listed && list["entries"].all? { path.join(it["path"]).size == it["size"] }
  rescue SystemCallError, Backup::Refused
    false
  end

  # "Mostrar na pasta" (O-08): the copy shown in its folder by the system's file manager, as Original::InFolder shows a
  # document: one fixed command with the path as its one argument, through no shell.
  def reveal(platform: Brain::Platform.current)
    Original::InFolder.launcher.call(
      case platform.kind
      when "apple_silicon", "intel_mac" then [ "open", "-R", path.to_s ]
      when "wsl2" then [ "explorer.exe", "\\\\wsl.localhost\\#{ENV.fetch("WSL_DISTRO_NAME", "Ubuntu")}#{path.dirname.to_s.tr("/", "\\")}" ]
      else [ "xdg-open", path.dirname.to_s ]
      end)
  rescue SystemCallError
    raise Brain::Error::Validation.new(I18n.t("backups.reveal.unavailable"), field: "name")
  end

  # The list, or nil when it is not one: read whole, its shape judged, no path in it that leaves the folder.
  def manifest
    file = path.join(MANIFEST)
    return unless file.lstat.file? && file.size <= MANIFEST_MAX

    list = JSON.parse(file.read(encoding: "UTF-8"))
    list if list?(list)
  rescue SystemCallError, JSON::ParserError, ArgumentError
    nil
  end

  private
    def mismatch(what)
      raise Backup::Refused.new(:check_failed, what:)
    end

    # What the page shows, kept while the list's file stays the same: parsing thousands of entries for a line is waste.
    def summary
      @summary ||= begin
        stat = path.join(MANIFEST).lstat
        key = [ "backup-copy", path.to_s, stat.mtime.to_f, stat.size, stat.ino ]
        Rails.cache.read(key) || (in_the_cloud?(stat) ? { "state" => "cloud" } : summarize.tap { Rails.cache.write(key, it) })
      rescue SystemCallError
        { "state" => "broken" }
      end
    end

    def summarize
      if (list = manifest)
        { "state" => "ok", "missing" => list["missing"].size + list["changed"].size,
          "files" => list["entries"].count { it["path"].start_with?("#{FILES}/") }, **list.slice("mark", "token", "moment", "why", "bytes") }
      else
        { "state" => "broken" }
      end
    end

    # macOS leaves a file's name and size and takes its bytes away (iCloud, Google Drive): it has no blocks on this disk.
    def in_the_cloud?(stat)
      stat.size.positive? && stat.blocks == 0 && RUBY_PLATFORM.include?("darwin")
    end

    def list?(list)
      list.is_a?(Hash) && list["format"] == FORMAT && %w[ mark token ].all? { list[it].is_a?(String) } && WHYS.include?(list["why"]) &&
        list["moment"].is_a?(String) && Time.iso8601(list["moment"]) && list["bytes"].is_a?(Integer) && list["rows"].is_a?(Hash) &&
        list["events"].is_a?(Hash) && %w[ missing changed entries ].all? { list[it].is_a?(Array) } && entries?(list["entries"])
    end

    def entries?(entries)
      entries.all? { it.is_a?(Hash) && inside?(it["path"]) && it["size"].is_a?(Integer) && it["sha256"].to_s.match?(/\A\h{64}\z/) } &&
        entries.map { it["path"] }.then { |paths| paths.uniq.size == paths.size && [ DATABASE, EVENTS, SETTINGS ].all? { paths.include?(it) } }
    end

    # One of the three files by name, or something under the files folder with no way out of it.
    def inside?(relative)
      return false unless relative.is_a?(String) && relative.valid_encoding? && relative.exclude?("\0")

      parts = relative.split("/", -1)
      [ DATABASE, EVENTS, SETTINGS ].include?(relative) || (parts.first == FILES && parts.size > 1 && parts.none? { it.in?([ "", ".", ".." ]) })
    end

    # Every file under the folder but the list itself and the system's litter, by its path in it. Anything that is not a
    # plain file or folder, a link above all, is not a copy's.
    def on_disk
      found, expected = [], listed.to_set
      path.find do |entry|
        next if entry == path || entry.lstat.directory?

        relative = normal(entry.relative_path_from(path).to_s)
        mismatch "#{relative} is no plain file" unless entry.lstat.file?
        found << relative unless relative == MANIFEST || (entry.basename.to_s.match?(LITTER) && expected.exclude?(relative))
      end
      found.sort
    end

    def listed
      manifest["entries"].map { normal(it["path"]) }.sort
    end

    # A disk may give a name back spelled another way: an accent in two pieces (HFS+), or the case of the folder that was
    # there first (`Meetings` and `meetings` are one folder on a Mac). The names are compared past both, one for one, and
    # each file is then opened by the list's own spelling and proved by its digest.
    def normal(relative)
      relative.dup.force_encoding(Encoding::UTF_8).then { it.valid_encoding? ? it.unicode_normalize(:nfc).downcase(:fold) : it }
    end
end
