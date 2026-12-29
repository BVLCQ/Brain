# A copy on the disk (spec/06 §6): a folder with the database, the files, the history and the setup as text, the declarative
# extensions' packages, and `manifest.json`, the list of all of it with each size and sha256. What it says is read from the folder and never trusted
# further than it is checked: a folder a cloud syncs may hold another computer's copies, half of one, or a file somebody
# changed.
class Backup::Copy
  # The second is the first with packages in it, which a Brain from before them does not read and leaves alone. A copy with none is
  # of the first, which every Brain reads.
  FORMAT, WITH_PACKAGES = 1, 2
  NAME = /\Abrain-backup-\d{4}-\d{2}-\d{2}-\d{6}(?:-\d{1,2})?\z/
  MANIFEST, DATABASE, EVENTS, SETTINGS = "manifest.json", "brain.sqlite3", "historico.jsonl", "configuracao.json"
  FILES, PACKAGES = "arquivos", "extensoes"
  # What systems drop by themselves in a folder somebody looked at. macOS also keeps a `._name` beside each `name` on a disk
  # not its own; one with no such neighbour is somebody's file.
  LITTER = /\A(?:\.DS_Store|Icon\r|desktop\.ini|Thumbs\.db)\z/i
  BESIDE = /\A\._(?=.)/
  # A list longer than this is no list of Brain's.
  MANIFEST_MAX = 64.megabytes
  WHYS = [ Backup::WEEKLY, Backup::ASKED, Backup::BEFORE_RESTORE ].freeze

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

    # The Core's versions a database written by this Brain has, without its extensions' (Backup::Restore::Origin#newer?).
    def core(path) = (Backup::Restore::Origin.schema_of(path) & Backup::Restore::Origin.known_schema).sort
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
  # The names of the packages in it; nil for one made before copies had them. And those Brain could not read when it made it.
  def packages = packages_said["packages"]
  def packages_left = packages_said["packages_left"].to_a

  # Every original its database names is in it, as Brain keeps it.
  def whole? = ok? && incomplete.zero?
  # Whether its list has this document, by its bytes: a row's checksum and size (Backup::Source#documents). A row with no
  # checksum is known by its place.
  def has?(document)
    contents.include?(document["checksum"] ? document.values_at("checksum", "byte_size") : document.values_at("path", "byte_size"))
  end

  # Whether its list has this document in any version, by the row it is of: as it came in, or as he left it.
  def version_of?(document) = rows.include?(document["id"])

  # Whether a cloud keeps the bytes of any of its files away from this disk.
  def bytes_away?
    manifest.to_h.fetch("entries", []).any? { in_the_cloud?(path.join(it["path"]).lstat) }
  end

  # Its date has not come yet: it was made while the clock was wrong. It counts for no week, and is the first to go.
  def ahead?(now = Current.time) = moment.present? && moment > now + Backup::AHEAD

  # Reads the whole copy back: what is on the disk is exactly what the list says, byte for byte, and the database opens,
  # sound, with the rows and the history the list counted. Raises Backup::Refused, which names for the log what did not match.
  def verify
    list = manifest or mismatch("no list")
    mismatch "the files are not the list's" unless on_disk == listed

    # What did not match is named by its place in the list: the log never carries a document's name.
    list["entries"].each.with_index(1) do |entry, position|
      file = path.join(entry["path"])
      mismatch "entry #{position} changed" unless file.size == entry["size"] && Digest::SHA256.file(file).hexdigest == entry["sha256"]
    end

    database = path.join(DATABASE)
    self.class.check_database(database)
    mismatch "the history" unless self.class.history(database) == list["events"] && path.join(EVENTS).each_line.count == list["events"]["count"]
    mismatch "the rows" unless Backup::Export.rows(database) == list["rows"]

    self
  rescue Errno::ENOENT
    mismatch "a file left while it was read"
  end

  # Whether the folder holds what Brain wrote and nothing else, by names and sizes: the owner's own file in it, or one he
  # changed, makes it his. With `every_byte`, by each digest too, but for a file whose bytes a cloud took away, which reading
  # would bring all back.
  def untouched?(every_byte: false)
    list = manifest
    !!list && on_disk == listed && list["entries"].all? do |entry|
      file = path.join(entry["path"])
      stat = file.lstat
      stat.size == entry["size"] && (!every_byte || in_the_cloud?(stat) || Digest::SHA256.file(file).hexdigest == entry["sha256"])
    end
  rescue SystemCallError, Backup::Refused
    false
  end

  # What Brain and the system put here, as the disk spells each, the only things Brain may delete: a file somebody else left
  # is never among them. Nil when there is no list to tell by.
  def deletable
    if manifest
      expected = listed.to_set
      entries.filter_map { |entry, relative| relative if expected.include?(normal(relative)) || litter?(entry, expected) } + [ MANIFEST ]
    end
  end

  # Whether every file of the list is still here: one half deleted is not.
  def all_here?
    manifest.present? && (listed - entries.map { |_, relative| normal(relative) }).empty?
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
    def packages_said = @packages_said ||= manifest.to_h.slice("packages", "packages_left")

    def contents
      @contents ||= manifest.to_h.fetch("entries", []).select { it["md5"] }.flat_map { |entry| [ entry["md5"], entry["path"].delete_prefix("#{FILES}/") ].map { [ it, entry["size"] ] } }.to_set
    end

    def rows
      @rows ||= manifest.to_h.fetch("entries", []).filter_map { it["id"] }.to_set
    end

    def mismatch(what)
      raise Backup::Refused.new(:check_failed, what:)
    end

    # What the page shows, kept while the list's file stays the same: parsing thousands of entries for a line is waste.
    def summary
      @summary ||= begin
        stat = path.join(MANIFEST).lstat
        # With the formats this Brain reads: what another version of it made of the same list is not its answer.
        key = [ "backup-copy", WITH_PACKAGES, path.to_s, stat.mtime.to_f, stat.size, stat.ino ]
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
      list.is_a?(Hash) && list["format"].in?([ FORMAT, WITH_PACKAGES ]) && %w[ mark token ].all? { list[it].is_a?(String) } && WHYS.include?(list["why"]) &&
        list["moment"].is_a?(String) && Time.iso8601(list["moment"]) && list["bytes"].is_a?(Integer) && list["rows"].is_a?(Hash) &&
        list["events"].is_a?(Hash) && (list["core"] || []).then { it.is_a?(Array) && it.all?(Integer) } && %w[ missing changed entries ].all? { list[it].is_a?(Array) } && (list["let_go"] || []).is_a?(Array) && entries?(list["entries"]) && packages?(list)
    end

    def entries?(entries)
      entries.all? { it.is_a?(Hash) && inside?(it["path"]) && it["size"].is_a?(Integer) && it["sha256"].to_s.match?(/\A\h{64}\z/) && kind?(it) } &&
        entries.map { it["path"] }.then { |paths| paths.uniq.size == paths.size && [ DATABASE, EVENTS, SETTINGS ].all? { paths.include?(it) } }
    end

    # A document has the row it is of, and a package's file is no document, nor larger than a whole package may be.
    def kind?(entry)
      case entry["path"].split("/").first
      when FILES then entry["md5"].is_a?(String) && entry["id"].is_a?(Integer)
      when PACKAGES then !entry.key?("md5") && !entry.key?("id") && entry["size"] <= Brain::Extensions::Declarative::Files::MAX_BYTES
      else true
      end
    end

    # The packages it names are those it has files of, and a copy of the first format has none.
    def packages?(list)
      there = list["entries"].filter_map { it["path"].split("/").then { |folder, name| name if folder == PACKAGES } }.uniq
      named, left = list.values_at("packages", "packages_left").map { it.nil? ? [] : it }
      left.is_a?(Array) && left.all?(String) && named.is_a?(Array) && named.all?(String) && named.sort == there.sort && there.any? == (list["format"] == WITH_PACKAGES)
    end

    # One of the three files by name, something under the files folder with no way out of it, or a file of a package's own layout,
    # which is letters, digits and `_` alone: no case, accent or `..` to be read another way.
    def inside?(relative)
      return false unless relative.is_a?(String) && relative.valid_encoding? && relative.exclude?("\0")

      parts = relative.split("/", -1)
      return Brain::Extensions::Declarative.name?(parts[1].to_s) && Brain::Extensions::Declarative::Files::LAYOUT.match?(parts.drop(2).join("/")) if parts.first == PACKAGES

      [ DATABASE, EVENTS, SETTINGS ].include?(relative) || (parts.first == FILES && parts.size > 1 && parts.none? { it.in?([ "", ".", ".." ]) })
    end

    # Every file under the folder but the list itself and the system's litter, by its path in it. Anything that is not a
    # plain file or folder, a link above all, is not a copy's.
    def on_disk
      expected = listed.to_set
      entries.filter_map do |entry, relative|
        relative = normal(relative)
        mismatch "something that is no plain file" unless entry.lstat.file?
        relative unless relative == MANIFEST || (expected.exclude?(relative) && litter?(entry, expected))
      end.sort
    end

    # What is under the folder and is no folder itself: each with its path in it, as the disk spells it.
    def entries
      path.find.filter_map { |entry| [ entry, entry.relative_path_from(path).to_s ] unless entry == path || entry.lstat.directory? }
    end

    def litter?(entry, expected)
      name = entry.basename.to_s
      return true if name.match?(LITTER)

      name.match?(BESIDE) && entry.dirname.join(name.sub(BESIDE, "")).then do |neighbour|
        neighbour.exist? || expected.include?(normal(neighbour.relative_path_from(path).to_s))
      end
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
